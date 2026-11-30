import AppKit
import CoreGraphics
import Foundation
import Metal
import simd

public enum SpriteID: Int, CaseIterable, Sendable {
    // 512x512 Super-Cells along Top Row (y = 0..<512)
    case gorillaIdle = 0
    case gorillaBeatChest = 1
    case gorillaThrow = 2
    case gorillaFalling = 3

    // 256x256 Cells: Row 2 (y = 512..<768) — Hero Poses
    case heroIdle = 16
    case heroRun0 = 17
    case heroRun1 = 18
    case heroRun2 = 19
    case heroRun3 = 20
    case heroJump = 21
    case heroClimb0 = 22
    case heroClimb1 = 23

    // Row 3 (y = 768..<1024) — Hero Hammer/Death + Damsel + Portrait + Heart
    case heroHammerUp = 24
    case heroHammerDown = 25
    case heroDead = 26
    case heroPortrait = 27
    case damselIdle = 28
    case damselWave = 29
    case heartGlow = 30
    case hammerPickup = 31

    // Row 4 (y = 1024..<1280) — Architecture
    case girderSolid = 32
    case conveyorBelt = 33
    case ladderSolid = 34
    case ladderBrokenTop = 35
    case ladderBrokenBot = 36
    case elevatorCar = 37
    case rivetGold = 38
    case wallPillar = 39

    // Row 5 (y = 1280..<1536) — Barrels & Oil Drum
    case barrelSide0 = 40
    case barrelSide1 = 41
    case barrelBlue0 = 42
    case barrelBlue1 = 43
    case barrelFront = 44
    case oilDrum0 = 45
    case oilDrum1 = 46
    case pieTub = 47

    // Row 6 (y = 1536..<1792) — Enemies & Bonus Items
    case fireball0 = 48
    case fireball1 = 49
    case springExt = 50
    case springComp = 51
    case itemPurse = 52
    case itemParasol = 53
    case itemHat = 54
    case girderStub = 55

    // Row 7 (y = 1792..<2048) — VFX
    case softGlow = 56
    case sparkStreak = 57
    case shockwaveRing = 58
    case smokePuff = 59

    public var pixelRect: CGRect {
        if rawValue < 4 {
            return CGRect(x: CGFloat(rawValue * 512), y: 0, width: 512, height: 512)
        }
        let col = rawValue % 8
        let row = rawValue / 8
        return CGRect(x: CGFloat(col * 256), y: CGFloat(row * 256), width: 256, height: 256)
    }
}

public final class SpriteAtlasBuilder {
    public static let atlasSize = 2048

    public let albedoTexture: MTLTexture
    public let normalTexture: MTLTexture
    public let emissiveTexture: MTLTexture

    public init?(device: MTLDevice) {
        let size = Self.atlasSize
        let rgbaBytes = size * size * 4
        let grayBytes = size * size
        let rgbSpace = CGColorSpaceCreateDeviceRGB()
        let graySpace = CGColorSpaceCreateDeviceGray()

        var albedoData = [UInt8](repeating: 0, count: rgbaBytes)
        var heightData = [UInt8](repeating: 0, count: grayBytes)
        var emissiveData = [UInt8](repeating: 0, count: rgbaBytes)
        var normalData = [UInt8](repeating: 0, count: rgbaBytes)

        let success: Bool = albedoData.withUnsafeMutableBytes { albRaw in
            heightData.withUnsafeMutableBytes { hRaw in
                emissiveData.withUnsafeMutableBytes { emRaw in
                    guard let albCtx = CGContext(
                        data: albRaw.baseAddress,
                        width: size,
                        height: size,
                        bitsPerComponent: 8,
                        bytesPerRow: size * 4,
                        space: rgbSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    ),
                    let hCtx = CGContext(
                        data: hRaw.baseAddress,
                        width: size,
                        height: size,
                        bitsPerComponent: 8,
                        bytesPerRow: size,
                        space: graySpace,
                        bitmapInfo: CGImageAlphaInfo.none.rawValue
                    ),
                    let emCtx = CGContext(
                        data: emRaw.baseAddress,
                        width: size,
                        height: size,
                        bitsPerComponent: 8,
                        bytesPerRow: size * 4,
                        space: rgbSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    ) else {
                        return false
                    }

                    for c in [albCtx, hCtx, emCtx] {
                        c.translateBy(x: 0, y: CGFloat(size))
                        c.scaleBy(x: 1, y: -1)
                        c.setAllowsAntialiasing(true)
                        c.setShouldAntialias(true)
                    }

                    emCtx.setFillColor(CGColor(colorSpace: rgbSpace, components: [0, 0, 0, 0.30])!)
                    emCtx.fill(CGRect(x: 0, y: 0, width: size, height: size))

                    Self.paintAllCells(alb: albCtx, height: hCtx, em: emCtx, rgb: rgbSpace, gray: graySpace)
                    return true
                }
            }
        }

        guard success else { return nil }

        Self.generateSobelNormals(from: heightData, into: &normalData, size: size)

        guard let albTex = Self.makeTexture(device: device, data: albedoData, size: size),
              let normTex = Self.makeTexture(device: device, data: normalData, size: size),
              let emTex = Self.makeTexture(device: device, data: emissiveData, size: size) else {
            return nil
        }

        self.albedoTexture = albTex
        self.normalTexture = normTex
        self.emissiveTexture = emTex
    }

    public func uvRect(for id: SpriteID, insetPixels: Float = 1.5) -> SIMD4<Float> {
        let r = id.pixelRect
        let total = Float(Self.atlasSize)
        return SIMD4<Float>(
            (Float(r.minX) + insetPixels) / total,
            (Float(r.minY) + insetPixels) / total,
            (Float(r.maxX) - insetPixels) / total,
            (Float(r.maxY) - insetPixels) / total
        )
    }

    private static func makeTexture(device: MTLDevice, data: [UInt8], size: Int) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: size,
            height: size,
            mipmapped: true
        )
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        data.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                tex.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, withBytes: base, bytesPerRow: size * 4)
            }
        }
        if let queue = device.makeCommandQueue(),
           let cb = queue.makeCommandBuffer(),
           let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: tex)
            blit.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
        }
        return tex
    }

    private static func generateSobelNormals(from height: [UInt8], into normals: inout [UInt8], size: Int) {
        let strength: Float = 3.0
        height.withUnsafeBufferPointer { hPtr in
            normals.withUnsafeMutableBufferPointer { nPtr in
                let h = hPtr.baseAddress!
                let n = nPtr.baseAddress!

                for y in 0..<size {
                    let isTopBand = y < 512
                    let cellSize = isTopBand ? 512 : 256
                    let cMinY = (y / cellSize) * cellSize
                    let cMaxY = cMinY + cellSize - 1
                    for x in 0..<size {
                        let cMinX = (x / cellSize) * cellSize
                        let cMaxX = cMinX + cellSize - 1

                        func s(_ sx: Int, _ sy: Int) -> Float {
                            let cx = min(cMaxX, max(cMinX, sx))
                            let cy = min(cMaxY, max(cMinY, sy))
                            return Float(h[cy * size + cx]) / 255.0
                        }

                        let tl = s(x - 1, y - 1); let t = s(x, y - 1); let tr = s(x + 1, y - 1)
                        let l  = s(x - 1, y);                             let r  = s(x + 1, y)
                        let bl = s(x - 1, y + 1); let b = s(x, y + 1); let br = s(x + 1, y + 1)

                        let dx = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl)
                        let dy = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr)
                        var vec = simd_normalize(SIMD3<Float>(-dx * strength, -dy * strength, 1.0))
                        if !vec.x.isFinite || !vec.y.isFinite || !vec.z.isFinite {
                            vec = SIMD3<Float>(0, 0, 1)
                        }
                        let idx = (y * size + x) * 4
                        n[idx + 0] = UInt8(min(255, max(0, Int((vec.x * 0.5 + 0.5) * 255.0))))
                        n[idx + 1] = UInt8(min(255, max(0, Int((vec.y * 0.5 + 0.5) * 255.0))))
                        n[idx + 2] = UInt8(min(255, max(0, Int((vec.z * 0.5 + 0.5) * 255.0))))
                        n[idx + 3] = 255
                    }
                }
            }
        }
    }

    // MARK: - Brush Helpers

    private struct Brush {
        let alb: CGContext
        let h: CGContext
        let em: CGContext
        let rgb: CGColorSpace
        let gray: CGColorSpace

        func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return CGColor(colorSpace: rgb, components: [r, g, b, alpha])!
        }

        func grayCol(_ v: CGFloat, _ alpha: CGFloat = 1.0) -> CGColor {
            CGColor(colorSpace: gray, components: [v, alpha])!
        }

        func vGrad(_ ctx: CGContext, rect: CGRect, topHex: UInt32, botHex: UInt32, alpha: CGFloat = 1.0) {
            ctx.saveGState()
            ctx.clip(to: rect)
            let cols = [rgba(topHex, alpha), rgba(botHex, alpha)] as CFArray
            if let g = CGGradient(colorsSpace: rgb, colors: cols, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
            }
            ctx.restoreGState()
        }

        func hGrad(_ ctx: CGContext, rect: CGRect, leftHex: UInt32, midHex: UInt32, rightHex: UInt32) {
            ctx.saveGState()
            ctx.clip(to: rect)
            let cols = [rgba(leftHex), rgba(midHex), rgba(rightHex)] as CFArray
            if let g = CGGradient(colorsSpace: rgb, colors: cols, locations: [0, 0.45, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.midY), end: CGPoint(x: rect.maxX, y: rect.midY), options: [])
            }
            ctx.restoreGState()
        }

        func radialSphere(_ ctx: CGContext, rect: CGRect, hi: UInt32, mid: UInt32, dark: UInt32) {
            ctx.saveGState()
            ctx.addEllipse(in: rect)
            ctx.clip()
            let cols = [rgba(hi), rgba(mid), rgba(dark)] as CFArray
            let center = CGPoint(x: rect.minX + rect.width * 0.36, y: rect.minY + rect.height * 0.32)
            if let g = CGGradient(colorsSpace: rgb, colors: cols, locations: [0, 0.55, 1]) {
                ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: max(rect.width, rect.height) * 0.72, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            ctx.restoreGState()
        }

        func heightDome(_ rect: CGRect, peak: CGFloat = 0.85, base: CGFloat = 0.25) {
            h.saveGState()
            h.addEllipse(in: rect)
            h.clip()
            let cols = [grayCol(peak), grayCol((peak + base) * 0.5), grayCol(base)] as CFArray
            let c = CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * 0.34)
            if let g = CGGradient(colorsSpace: gray, colors: cols, locations: [0, 0.55, 1]) {
                h.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: max(rect.width, rect.height) * 0.68, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            h.restoreGState()
        }

        func strokeCurve(from a: CGPoint, to c: CGPoint, ctrl: CGPoint, width: CGFloat, hex: UInt32, alpha: CGFloat = 1.0, heightVal: CGFloat? = nil) {
            alb.setLineCap(.round)
            alb.setLineWidth(width)
            alb.setStrokeColor(rgba(hex, alpha))
            alb.beginPath()
            alb.move(to: a)
            alb.addQuadCurve(to: c, control: ctrl)
            alb.strokePath()
            if let hv = heightVal {
                h.setLineCap(.round)
                h.setLineWidth(width)
                h.setStrokeColor(grayCol(hv))
                h.beginPath()
                h.move(to: a)
                h.addQuadCurve(to: c, control: ctrl)
                h.strokePath()
            }
        }

        func setEmissive(_ hex: UInt32, intensity: CGFloat = 1.0, shininess: CGFloat = 0.80) {
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0 * intensity
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0 * intensity
            let b = CGFloat(hex & 0xFF) / 255.0 * intensity
            em.setFillColor(CGColor(colorSpace: rgb, components: [min(1, r), min(1, g), min(1, b), shininess])!)
            em.setStrokeColor(CGColor(colorSpace: rgb, components: [min(1, r), min(1, g), min(1, b), shininess])!)
        }

        func taperedLimb(
            from a: CGPoint,
            to c: CGPoint,
            r0: CGFloat,
            r1: CGFloat,
            hiHex: UInt32,
            midHex: UInt32,
            darkHex: UInt32,
            hBase: CGFloat = 0.34,
            hPeak: CGFloat = 0.82
        ) {
            let dx = c.x - a.x
            let dy = c.y - a.y
            let len = max(1.0, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len

            let path = CGMutablePath()
            path.move(to: CGPoint(x: a.x + nx * r0, y: a.y + ny * r0))
            path.addLine(to: CGPoint(x: c.x + nx * r1, y: c.y + ny * r1))
            path.addArc(center: c, radius: r1, startAngle: atan2(ny, nx), endAngle: atan2(-ny, -nx), clockwise: true)
            path.addLine(to: CGPoint(x: a.x - nx * r0, y: a.y - ny * r0))
            path.addArc(center: a, radius: r0, startAngle: atan2(-ny, -nx), endAngle: atan2(ny, nx), clockwise: true)
            path.closeSubpath()

            alb.saveGState()
            alb.addPath(path)
            alb.clip()
            let cols = [rgba(hiHex), rgba(midHex), rgba(darkHex)] as CFArray
            if let g = CGGradient(colorsSpace: rgb, colors: cols, locations: [0, 0.5, 1]) {
                alb.drawLinearGradient(g, start: CGPoint(x: a.x - nx * r0, y: a.y - ny * r0), end: CGPoint(x: a.x + nx * r0, y: a.y + ny * r0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            alb.restoreGState()
            alb.addPath(path)
            alb.setStrokeColor(rgba(0x140E10, 0.82))
            alb.setLineWidth(2.6)
            alb.strokePath()

            h.saveGState()
            h.addPath(path)
            h.clip()
            let hCols = [grayCol(hBase), grayCol(hPeak), grayCol(hBase * 0.85)] as CFArray
            if let hg = CGGradient(colorsSpace: gray, colors: hCols, locations: [0, 0.45, 1]) {
                h.drawLinearGradient(hg, start: CGPoint(x: a.x - nx * r0, y: a.y - ny * r0), end: CGPoint(x: a.x + nx * r0, y: a.y + ny * r0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            h.restoreGState()
        }
    }

    private static func paintCell(
        _ id: SpriteID,
        alb: CGContext,
        height: CGContext,
        em: CGContext,
        rgb: CGColorSpace,
        gray: CGColorSpace,
        draw: (Brush) -> Void
    ) {
        let r = id.pixelRect
        for c in [alb, height, em] {
            c.saveGState()
            c.clip(to: r)
            c.translateBy(x: r.minX, y: r.minY)
        }
        draw(Brush(alb: alb, h: height, em: em, rgb: rgb, gray: gray))
        for c in [alb, height, em] {
            c.restoreGState()
        }
    }

    private static func paintAllCells(alb: CGContext, height: CGContext, em: CGContext, rgb: CGColorSpace, gray: CGColorSpace) {
        // 512x512 Giant Killer Gorilla Poses
        paintCell(.gorillaIdle, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGorilla($0, pose: .idle) }
        paintCell(.gorillaBeatChest, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGorilla($0, pose: .beatChest) }
        paintCell(.gorillaThrow, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGorilla($0, pose: .throwBarrel) }
        paintCell(.gorillaFalling, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGorilla($0, pose: .falling) }

        // Hero Poses
        paintCell(.heroIdle, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .idle) }
        paintCell(.heroRun0, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .run(0)) }
        paintCell(.heroRun1, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .run(1)) }
        paintCell(.heroRun2, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .run(2)) }
        paintCell(.heroRun3, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .run(3)) }
        paintCell(.heroJump, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .jump) }
        paintCell(.heroClimb0, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .climb(0)) }
        paintCell(.heroClimb1, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .climb(1)) }
        paintCell(.heroHammerUp, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .hammerUp) }
        paintCell(.heroHammerDown, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .hammerDown) }
        paintCell(.heroDead, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHero($0, pose: .dead) }
        paintCell(.heroPortrait, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHeroPortrait($0) }

        // Damsel, Heart, Hammer Pickup
        paintCell(.damselIdle, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawDamsel($0, waving: false) }
        paintCell(.damselWave, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawDamsel($0, waving: true) }
        paintCell(.heartGlow, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHeart($0) }
        paintCell(.hammerPickup, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHammerItem($0) }

        // Architecture
        paintCell(.girderSolid, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGirderSolid($0) }
        paintCell(.conveyorBelt, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawConveyorBelt($0) }
        paintCell(.ladderSolid, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawLadder($0, mode: 0) }
        paintCell(.ladderBrokenTop, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawLadder($0, mode: 1) }
        paintCell(.ladderBrokenBot, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawLadder($0, mode: 2) }
        paintCell(.elevatorCar, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawElevatorCar($0) }
        paintCell(.rivetGold, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGoldenRivet($0) }
        paintCell(.wallPillar, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawWallPillar($0) }

        // Barrels, Oil Drum, Pie Tub
        paintCell(.barrelSide0, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawBarrelSide($0, blue: false, frame: 0) }
        paintCell(.barrelSide1, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawBarrelSide($0, blue: false, frame: 1) }
        paintCell(.barrelBlue0, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawBarrelSide($0, blue: true, frame: 0) }
        paintCell(.barrelBlue1, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawBarrelSide($0, blue: true, frame: 1) }
        paintCell(.barrelFront, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawBarrelFront($0) }
        paintCell(.oilDrum0, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawOilDrum($0, lit: false) }
        paintCell(.oilDrum1, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawOilDrum($0, lit: true) }
        paintCell(.pieTub, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawPieTub($0) }

        // Enemies & Bonus Collectibles
        paintCell(.fireball0, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawFireball($0, frame: 0) }
        paintCell(.fireball1, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawFireball($0, frame: 1) }
        paintCell(.springExt, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawSpring($0, compressed: false) }
        paintCell(.springComp, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawSpring($0, compressed: true) }
        paintCell(.itemPurse, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawPurse($0) }
        paintCell(.itemParasol, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawParasol($0) }
        paintCell(.itemHat, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawHat($0) }
        paintCell(.girderStub, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawGirderStub($0) }

        // VFX
        paintCell(.softGlow, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawSoftGlow($0) }
        paintCell(.sparkStreak, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawSparkStreak($0) }
        paintCell(.shockwaveRing, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawShockwaveRing($0) }
        paintCell(.smokePuff, alb: alb, height: height, em: em, rgb: rgb, gray: gray) { drawSmokePuff($0) }
    }

    // MARK: - Giant Sculpted Gorilla (512x512 cells)

    private enum GorillaPose {
        case idle, beatChest, throwBarrel, falling
    }

    private static func drawGorilla(_ b: Brush, pose: GorillaPose) {
        let furHi: UInt32 = 0xAA663C
        let furMid: UInt32 = 0x62341A
        let furDark: UInt32 = 0x240F05
        let skinHi: UInt32 = 0xF7C49E
        let skinMid: UInt32 = 0xC67D53
        let skinDark: UInt32 = 0x69391F

        let isFalling = (pose == .falling)
        let centerY: CGFloat = 266

        // Stocky muscular hind thighs, calves & gripping knuckles/feet
        let lFoot = CGPoint(x: 156, y: isFalling ? 105 : 464)
        let rFoot = CGPoint(x: 356, y: isFalling ? 105 : 464)
        let lHip = CGPoint(x: 188, y: isFalling ? 222 : 344)
        let rHip = CGPoint(x: 324, y: isFalling ? 222 : 344)
        let lKnee = CGPoint(x: 162, y: isFalling ? 160 : 408)
        let rKnee = CGPoint(x: 350, y: isFalling ? 160 : 408)
        b.taperedLimb(from: lHip, to: lKnee, r0: 46, r1: 35, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.84)
        b.taperedLimb(from: lKnee, to: lFoot, r0: 36, r1: 25, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.78)
        b.taperedLimb(from: rHip, to: rKnee, r0: 46, r1: 35, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.84)
        b.taperedLimb(from: rKnee, to: rFoot, r0: 36, r1: 25, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.78)

        // Fur locks on calves & articulated grasping ape toes
        for (kPos, sgn) in [(lKnee, -1.0), (rKnee, 1.0)] {
            b.strokeCurve(from: kPos, to: CGPoint(x: kPos.x + CGFloat(sgn) * 18, y: kPos.y + 30), ctrl: CGPoint(x: kPos.x + CGFloat(sgn) * 26, y: kPos.y + 12), width: 7, hex: furHi, alpha: 0.65, heightVal: 0.86)
        }
        for (fx, sgn) in [(lFoot.x - 28, -1.0), (rFoot.x - 16, 1.0)] {
            let fRect = CGRect(x: fx, y: lFoot.y - 16, width: 66, height: 34)
            b.radialSphere(b.alb, rect: fRect, hi: skinHi, mid: skinMid, dark: skinDark)
            b.heightDome(fRect, peak: 0.88, base: 0.36)
            for t in 0..<4 {
                let tx = fRect.minX + 12 + CGFloat(t) * 12
                let toeRect = CGRect(x: tx, y: fRect.maxY - 14, width: 11, height: 14)
                b.radialSphere(b.alb, rect: toeRect, hi: skinHi, mid: skinMid, dark: skinDark)
                b.heightDome(toeRect, peak: 0.90, base: 0.45)
            }
            _ = sgn
        }

        // Broad Hunched Silverback / Mountain Gorilla Torso Silhouette with Trapezius Ridge
        let shoulderPath = CGMutablePath()
        shoulderPath.move(to: CGPoint(x: 102, y: centerY + 26))
        shoulderPath.addCurve(to: CGPoint(x: 196, y: 108), control1: CGPoint(x: 92, y: 158), control2: CGPoint(x: 132, y: 120))
        shoulderPath.addQuadCurve(to: CGPoint(x: 256, y: 88), control: CGPoint(x: 224, y: 86))
        shoulderPath.addQuadCurve(to: CGPoint(x: 316, y: 108), control: CGPoint(x: 288, y: 86))
        shoulderPath.addCurve(to: CGPoint(x: 410, y: centerY + 26), control1: CGPoint(x: 380, y: 120), control2: CGPoint(x: 420, y: 158))
        shoulderPath.addQuadCurve(to: CGPoint(x: 354, y: centerY + 126), control: CGPoint(x: 404, y: centerY + 104))
        shoulderPath.addQuadCurve(to: CGPoint(x: 158, y: centerY + 126), control: CGPoint(x: 256, y: centerY + 148))
        shoulderPath.addQuadCurve(to: CGPoint(x: 102, y: centerY + 26), control: CGPoint(x: 108, y: centerY + 104))
        shoulderPath.closeSubpath()

        b.alb.saveGState()
        b.alb.addPath(shoulderPath)
        b.alb.clip()
        let torsoCols = [b.rgba(furHi), b.rgba(furMid), b.rgba(furDark)] as CFArray
        if let g = CGGradient(colorsSpace: b.rgb, colors: torsoCols, locations: [0, 0.52, 1]) {
            b.alb.drawLinearGradient(g, start: CGPoint(x: 230, y: 88), end: CGPoint(x: 256, y: 402), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        // Sculpted Pectoral Plates & Ribbed Sternum / Abdomen
        let belly = CGRect(x: 174, y: 242, width: 164, height: 130)
        b.radialSphere(b.alb, rect: belly, hi: skinHi, mid: skinMid, dark: skinDark)
        let chestL = CGRect(x: 156, y: 180, width: 98, height: 84)
        let chestR = CGRect(x: 258, y: 180, width: 98, height: 84)
        b.radialSphere(b.alb, rect: chestL, hi: skinHi, mid: skinMid, dark: skinDark)
        b.radialSphere(b.alb, rect: chestR, hi: skinHi, mid: skinMid, dark: skinDark)
        // Pectoral & Abdominal crease lines
        b.strokeCurve(from: CGPoint(x: 162, y: 248), to: CGPoint(x: 254, y: 246), ctrl: CGPoint(x: 208, y: 266), width: 4.5, hex: skinDark, alpha: 0.72, heightVal: 0.28)
        b.strokeCurve(from: CGPoint(x: 258, y: 246), to: CGPoint(x: 350, y: 248), ctrl: CGPoint(x: 304, y: 266), width: 4.5, hex: skinDark, alpha: 0.72, heightVal: 0.28)
        b.strokeCurve(from: CGPoint(x: 256, y: 188), to: CGPoint(x: 256, y: 344), ctrl: CGPoint(x: 256, y: 266), width: 3.5, hex: skinDark, alpha: 0.45, heightVal: 0.34)
        // Coarse fur tuft strokes along shoulders & flanks
        for i in 0..<7 {
            let fy = 148 + CGFloat(i) * 22
            b.strokeCurve(from: CGPoint(x: 118, y: fy), to: CGPoint(x: 166, y: fy + 16), ctrl: CGPoint(x: 138, y: fy + 14), width: 5, hex: furHi, alpha: 0.55)
            b.strokeCurve(from: CGPoint(x: 394, y: fy), to: CGPoint(x: 346, y: fy + 16), ctrl: CGPoint(x: 374, y: fy + 14), width: 5, hex: furDark, alpha: 0.65)
        }
        b.alb.restoreGState()

        b.alb.addPath(shoulderPath)
        b.alb.setStrokeColor(b.rgba(0x160904, 0.92))
        b.alb.setLineWidth(6)
        b.alb.strokePath()

        b.h.saveGState()
        b.h.addPath(shoulderPath)
        b.h.clip()
        let hCols = [b.grayCol(0.92), b.grayCol(0.72), b.grayCol(0.32)] as CFArray
        if let hg = CGGradient(colorsSpace: b.gray, colors: hCols, locations: [0, 0.55, 1]) {
            b.h.drawLinearGradient(hg, start: CGPoint(x: 256, y: 88), end: CGPoint(x: 256, y: 400), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        b.h.restoreGState()
        b.heightDome(chestL, peak: 0.94, base: 0.50)
        b.heightDome(chestR, peak: 0.94, base: 0.50)
        b.heightDome(belly, peak: 0.88, base: 0.45)

        // Sculpted Gorilla Head, Crested Cranium, Furrowed Brow & Snarling Jaw
        let headY: CGFloat = isFalling ? 344 : 134
        let skullPath = CGMutablePath()
        skullPath.move(to: CGPoint(x: 186, y: headY + 16))
        skullPath.addCurve(to: CGPoint(x: 256, y: headY - 72), control1: CGPoint(x: 178, y: headY - 40), control2: CGPoint(x: 214, y: headY - 74))
        skullPath.addCurve(to: CGPoint(x: 326, y: headY + 16), control1: CGPoint(x: 298, y: headY - 74), control2: CGPoint(x: 334, y: headY - 40))
        skullPath.addQuadCurve(to: CGPoint(x: 256, y: headY + 62), control: CGPoint(x: 316, y: headY + 58))
        skullPath.addQuadCurve(to: CGPoint(x: 186, y: headY + 16), control: CGPoint(x: 196, y: headY + 58))
        skullPath.closeSubpath()

        b.alb.saveGState()
        b.alb.addPath(skullPath)
        b.alb.clip()
        b.radialSphere(b.alb, rect: CGRect(x: 184, y: headY - 72, width: 144, height: 136), hi: furHi, mid: furMid, dark: furDark)
        // Ears peeking cleanly
        b.alb.restoreGState()
        for ex in [186.0, 310.0] {
            b.radialSphere(b.alb, rect: CGRect(x: ex, y: headY - 12, width: 20, height: 28), hi: skinHi, mid: skinMid, dark: skinDark)
        }
        b.heightDome(CGRect(x: 186, y: headY - 70, width: 140, height: 130), peak: 0.96, base: 0.45)

        // Cheek & Jaw Tan Mask
        let faceMask = CGRect(x: 202, y: headY - 26, width: 108, height: 84)
        b.radialSphere(b.alb, rect: faceMask, hi: skinHi, mid: skinMid, dark: skinDark)

        // Heavy Sculpted Furrowed Brow Ridge (organic curved arch, never a flat bar)
        let browPath = CGMutablePath()
        browPath.move(to: CGPoint(x: 196, y: headY - 22))
        browPath.addQuadCurve(to: CGPoint(x: 256, y: headY - 14), control: CGPoint(x: 226, y: headY - 38))
        browPath.addQuadCurve(to: CGPoint(x: 316, y: headY - 22), control: CGPoint(x: 286, y: headY - 38))
        browPath.addQuadCurve(to: CGPoint(x: 256, y: headY - 6), control: CGPoint(x: 288, y: headY - 18))
        browPath.addQuadCurve(to: CGPoint(x: 196, y: headY - 22), control: CGPoint(x: 224, y: headY - 18))
        browPath.closeSubpath()
        b.alb.saveGState(); b.alb.addPath(browPath); b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: 196, y: headY - 38, width: 120, height: 34), topHex: furHi, botHex: furDark)
        b.alb.restoreGState()
        b.h.saveGState(); b.h.addPath(browPath); b.h.setFillColor(b.grayCol(0.98)); b.h.fillPath(); b.h.restoreGState()

        // Deep Eye Sockets + Piercing Amber-White Eyes
        for (ex, tiltX) in [(227.0, 1.0), (285.0, -1.0)] {
            b.alb.setFillColor(b.rgba(0x1E0D06, 0.85))
            b.alb.fillEllipse(in: CGRect(x: ex - 16, y: headY - 20, width: 32, height: 22))
            let eRect = CGRect(x: ex - 12, y: headY - 17, width: 24, height: 15)
            b.alb.setFillColor(b.rgba(0xFFFFFF))
            b.alb.fillEllipse(in: eRect)
            b.alb.setFillColor(b.rgba(0x9C3D0E))
            b.alb.fillEllipse(in: CGRect(x: ex - 6 + tiltX, y: headY - 15, width: 11, height: 11))
            b.alb.setFillColor(b.rgba(0x160704))
            b.alb.fillEllipse(in: CGRect(x: ex - 3.5 + tiltX, y: headY - 13, width: 6, height: 7))
            b.alb.setFillColor(b.rgba(0xFFFFFF))
            b.alb.fillEllipse(in: CGRect(x: ex + 1, y: headY - 14, width: 3, height: 3))
            b.setEmissive(0xFFF0B8, intensity: 0.40, shininess: 0.96)
            b.em.fillEllipse(in: eRect)
            b.em.setFillColor(b.rgba(0x000000))
            b.em.fillEllipse(in: CGRect(x: ex - 4 + tiltX, y: headY - 14, width: 8, height: 9))
        }

        // Flared Nostril Ridge & Snarling Gritted Mouth + Fangs
        b.strokeCurve(from: CGPoint(x: 230, y: headY - 2), to: CGPoint(x: 282, y: headY - 2), ctrl: CGPoint(x: 256, y: headY - 10), width: 4, hex: skinDark, alpha: 0.65, heightVal: 0.88)
        b.alb.setFillColor(b.rgba(0x3B180A))
        b.alb.fillEllipse(in: CGRect(x: 239, y: headY - 1, width: 11, height: 9))
        b.alb.fillEllipse(in: CGRect(x: 262, y: headY - 1, width: 11, height: 9))
        let mouthRect = CGRect(x: 218, y: headY + 13, width: 76, height: 30)
        b.alb.setFillColor(b.rgba(0x2B050A))
        b.alb.fillEllipse(in: mouthRect)
        // Tongue glint + Curved upper teeth & sharp canines
        b.alb.setFillColor(b.rgba(0xA82438))
        b.alb.fillEllipse(in: CGRect(x: 234, y: mouthRect.maxY - 14, width: 44, height: 12))
        b.alb.setFillColor(b.rgba(0xF5EEDA))
        for tx in stride(from: CGFloat(236), through: CGFloat(270), by: 8.5) {
            b.alb.fill(CGRect(x: tx, y: mouthRect.minY + 3, width: 6.5, height: 7))
        }
        b.alb.setFillColor(b.rgba(0xFFFDF2))
        for fx in [227.0, 285.0] {
            b.alb.beginPath()
            b.alb.move(to: CGPoint(x: fx - 6, y: mouthRect.minY + 3))
            b.alb.addLine(to: CGPoint(x: fx, y: mouthRect.minY + 19))
            b.alb.addLine(to: CGPoint(x: fx + 6, y: mouthRect.minY + 3))
            b.alb.closePath()
            b.alb.fillPath()
        }

        // Massive Multi-Jointed Ape Arms (Broad Deltoid Shoulder -> Sculpted Bicep/Forearm -> Articulated Fists)
        let lSho = CGPoint(x: 130, y: 176)
        let rSho = CGPoint(x: 382, y: 176)
        let lElb: CGPoint
        let lFist: CGPoint
        let rElb: CGPoint
        let rFist: CGPoint

        switch pose {
        case .idle:
            lElb = CGPoint(x: 66, y: 274);  lFist = CGPoint(x: 92, y: 406)
            rElb = CGPoint(x: 446, y: 274); rFist = CGPoint(x: 420, y: 406)
        case .beatChest:
            lElb = CGPoint(x: 70, y: 244);  lFist = CGPoint(x: 194, y: 248)
            rElb = CGPoint(x: 442, y: 206); rFist = CGPoint(x: 318, y: 216)
        case .throwBarrel:
            lElb = CGPoint(x: 74, y: 260);  lFist = CGPoint(x: 108, y: 370)
            rElb = CGPoint(x: 440, y: 198); rFist = CGPoint(x: 432, y: 316)
        case .falling:
            lElb = CGPoint(x: 62, y: 142);  lFist = CGPoint(x: 76, y: 56)
            rElb = CGPoint(x: 450, y: 142); rFist = CGPoint(x: 436, y: 56)
        }

        // Deltoid Shoulder Caps
        for sPos in [lSho, rSho] {
            let sRect = CGRect(x: sPos.x - 46, y: sPos.y - 36, width: 92, height: 84)
            b.radialSphere(b.alb, rect: sRect, hi: furHi, mid: furMid, dark: furDark)
            b.heightDome(sRect, peak: 0.92, base: 0.44)
        }
        b.taperedLimb(from: lSho, to: lElb, r0: 45, r1: 37, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.86)
        b.taperedLimb(from: lElb, to: lFist, r0: 38, r1: 27, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.84)
        b.taperedLimb(from: rSho, to: rElb, r0: 45, r1: 37, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.86)
        b.taperedLimb(from: rElb, to: rFist, r0: 38, r1: 27, hiHex: furHi, midHex: furMid, darkHex: furDark, hPeak: 0.84)

        // Forearm fur ridges
        for (a, e, sgn) in [(lSho, lElb, -1.0), (rSho, rElb, 1.0)] {
            b.strokeCurve(from: a, to: CGPoint(x: e.x + CGFloat(sgn) * 14, y: e.y - 12), ctrl: CGPoint(x: (a.x + e.x) * 0.5 + CGFloat(sgn) * 26, y: (a.y + e.y) * 0.5), width: 6, hex: furHi, alpha: 0.55)
        }

        // Heavy Sculpted Knuckled Hands & Fingers
        for (fPos, sgn) in [(lFist, -1.0), (rFist, 1.0)] {
            let fRect = CGRect(x: fPos.x - 32, y: fPos.y - 26, width: 64, height: 52)
            b.radialSphere(b.alb, rect: fRect, hi: skinHi, mid: skinMid, dark: skinDark)
            b.heightDome(fRect, peak: 0.90, base: 0.40)
            for k in 0..<4 {
                let kx = fPos.x - 20 + CGFloat(k) * 13
                let kr = CGRect(x: kx - 6, y: fPos.y + 8, width: 12, height: 14)
                b.radialSphere(b.alb, rect: kr, hi: skinHi, mid: skinMid, dark: skinDark)
                b.heightDome(kr, peak: 0.94, base: 0.48)
            }
            let thumbRect = CGRect(x: fPos.x + CGFloat(-sgn) * 24 - 9, y: fPos.y - 8, width: 18, height: 16)
            b.radialSphere(b.alb, rect: thumbRect, hi: skinHi, mid: skinMid, dark: skinDark)
        }

        if pose == .throwBarrel {
            // Grasped Oak Barrel with Curved Staves & Iron Hoops resting under right palm
            b.alb.saveGState()
            let rect = CGRect(x: 356, y: 292, width: 112, height: 112)
            let p = CGPath(roundedRect: rect, cornerWidth: 26, cornerHeight: 34, transform: nil)
            b.alb.addPath(p); b.alb.clip()
            b.vGrad(b.alb, rect: rect, topHex: 0xEDA352, botHex: 0x4D1E04)
            b.alb.setFillColor(b.rgba(0xDCE6F5))
            b.alb.fill(CGRect(x: rect.minX + 20, y: rect.minY, width: 10, height: rect.height))
            b.alb.fill(CGRect(x: rect.maxX - 30, y: rect.minY, width: 10, height: rect.height))
            b.alb.restoreGState()
            b.heightDome(rect, peak: 0.94, base: 0.35)
        }
    }

    // MARK: - Realistic Human Hero (Multi-Jointed Overalls, Cap, Mustache & Hammer)

    private enum HeroPose: Equatable {
        case idle, run(Int), jump, climb(Int), hammerUp, hammerDown, dead
    }

    private static func drawHeroHead(_ b: Brush, center: CGPoint, scale s: CGFloat, tilt: CGFloat) {
        b.alb.saveGState()
        b.h.saveGState()
        b.alb.translateBy(x: center.x, y: center.y)
        b.alb.rotate(by: tilt)
        b.h.translateBy(x: center.x, y: center.y)
        b.h.rotate(by: tilt)

        // Neck
        b.vGrad(b.alb, rect: CGRect(x: -7 * s, y: 12 * s, width: 14 * s, height: 13 * s), topHex: 0xC4845E, botHex: 0xE2A67E)

        // Human Profile Jaw/Face (facing right)
        let facePath = CGMutablePath()
        facePath.move(to: CGPoint(x: -14 * s, y: -12 * s))
        facePath.addQuadCurve(to: CGPoint(x: 15 * s, y: -10 * s), control: CGPoint(x: 0, y: -18 * s))
        facePath.addLine(to: CGPoint(x: 20 * s, y: 2 * s))
        facePath.addLine(to: CGPoint(x: 16 * s, y: 6 * s))
        facePath.addQuadCurve(to: CGPoint(x: 12 * s, y: 16 * s), control: CGPoint(x: 16 * s, y: 14 * s))
        facePath.addQuadCurve(to: CGPoint(x: -12 * s, y: 11 * s), control: CGPoint(x: -2 * s, y: 17 * s))
        facePath.closeSubpath()

        b.alb.saveGState()
        b.alb.addPath(facePath)
        b.alb.clip()
        b.radialSphere(b.alb, rect: CGRect(x: -18 * s, y: -18 * s, width: 40 * s, height: 38 * s), hi: 0xFFE3CB, mid: 0xE0A27A, dark: 0x965B3B)
        b.alb.restoreGState()
        b.heightDome(CGRect(x: -16 * s, y: -16 * s, width: 34 * s, height: 34 * s), peak: 0.90, base: 0.42)

        // Eye + Mustache
        b.alb.setFillColor(b.rgba(0xFFFFFF))
        b.alb.fillEllipse(in: CGRect(x: 6 * s, y: -5 * s, width: 7 * s, height: 5.5 * s))
        b.alb.setFillColor(b.rgba(0x162438))
        b.alb.fillEllipse(in: CGRect(x: 9 * s, y: -4.2 * s, width: 3.5 * s, height: 4 * s))
        // Classic thick dark mustache under nose
        b.alb.setFillColor(b.rgba(0x2B1914))
        b.alb.fillEllipse(in: CGRect(x: 6 * s, y: 5 * s, width: 13 * s, height: 5.5 * s))

        // Dark back hair
        b.alb.setFillColor(b.rgba(0x2B1D1B))
        b.alb.fillEllipse(in: CGRect(x: -17 * s, y: -10 * s, width: 12 * s, height: 18 * s))

        // Red Peaked Workman Cap + White Emblem + Visor Bill
        let crown = CGRect(x: -17 * s, y: -25 * s, width: 35 * s, height: 20 * s)
        b.radialSphere(b.alb, rect: crown, hi: 0xFF6B78, mid: 0xE62238, dark: 0x820D1B)
        b.alb.setFillColor(b.rgba(0xFFEBE8))
        b.alb.fillEllipse(in: CGRect(x: 2 * s, y: -21 * s, width: 9 * s, height: 8 * s))
        // Forward Cap Brim
        let brim = CGRect(x: 2 * s, y: -12 * s, width: 24 * s, height: 7 * s)
        b.vGrad(b.alb, rect: brim, topHex: 0xB31424, botHex: 0x6E0A14)
        b.h.setFillColor(b.grayCol(0.92))
        b.h.fill(crown)

        b.h.restoreGState()
        b.alb.restoreGState()
    }

    private static func drawHeroPortrait(_ b: Brush) {
        let collar = CGRect(x: 68, y: 184, width: 120, height: 48)
        b.vGrad(b.alb, rect: collar, topHex: 0x2674E6, botHex: 0x103578)
        drawHeroHead(b, center: CGPoint(x: 128, y: 124), scale: 1.75, tilt: 0)
    }

    private static func drawHero(_ b: Brush, pose: HeroPose) {
        if case .dead = pose {
            drawHeroHead(b, center: CGPoint(x: 128, y: 92), scale: 1.1, tilt: 0)
            b.taperedLimb(from: CGPoint(x: 128, y: 122), to: CGPoint(x: 68, y: 88), r0: 10, r1: 7, hiHex: 0xFF6B78, midHex: 0xE62238, darkHex: 0x820D1B)
            b.taperedLimb(from: CGPoint(x: 128, y: 122), to: CGPoint(x: 188, y: 88), r0: 10, r1: 7, hiHex: 0xFF6B78, midHex: 0xE62238, darkHex: 0x820D1B)
            b.taperedLimb(from: CGPoint(x: 112, y: 170), to: CGPoint(x: 74, y: 222), r0: 11, r1: 8, hiHex: 0x4DA6FF, midHex: 0x1E5CE6, darkHex: 0x0B246E)
            b.taperedLimb(from: CGPoint(x: 144, y: 170), to: CGPoint(x: 182, y: 222), r0: 11, r1: 8, hiHex: 0x4DA6FF, midHex: 0x1E5CE6, darkHex: 0x0B246E)
            return
        }

        var torsoCenter = CGPoint(x: 126, y: 120)
        var torsoTilt: CGFloat = 0.04
        var headCenter = CGPoint(x: 130, y: 54)
        var isClimb = false

        var bHip = CGPoint(x: 116, y: 156); var bKnee = CGPoint(x: 108, y: 194); var bAnkle = CGPoint(x: 102, y: 228)
        var fHip = CGPoint(x: 134, y: 156); var fKnee = CGPoint(x: 142, y: 194); var fAnkle = CGPoint(x: 142, y: 228)
        var bSho = CGPoint(x: 116, y: 94);  var bElb  = CGPoint(x: 98, y: 120);  var bHand  = CGPoint(x: 104, y: 144)
        var fSho = CGPoint(x: 132, y: 94);  var fElb  = CGPoint(x: 138, y: 124); var fHand  = CGPoint(x: 158, y: 136)

        switch pose {
        case .idle:
            break
        case let .run(frame):
            torsoTilt = 0.14
            torsoCenter = CGPoint(x: 128, y: 122)
            headCenter = CGPoint(x: 135, y: 56)
            switch frame % 4 {
            case 0:
                bHip = CGPoint(x: 114, y: 156); bKnee = CGPoint(x: 94, y: 192);  bAnkle = CGPoint(x: 70, y: 224)
                fHip = CGPoint(x: 134, y: 156); fKnee = CGPoint(x: 162, y: 186); fAnkle = CGPoint(x: 178, y: 220)
                bElb = CGPoint(x: 148, y: 122); bHand = CGPoint(x: 174, y: 114)
                fElb = CGPoint(x: 104, y: 126); fHand = CGPoint(x: 84, y: 142)
            case 1:
                bHip = CGPoint(x: 116, y: 156); bKnee = CGPoint(x: 110, y: 194); bAnkle = CGPoint(x: 98, y: 226)
                fHip = CGPoint(x: 134, y: 156); fKnee = CGPoint(x: 150, y: 184); fAnkle = CGPoint(x: 138, y: 214)
            case 2:
                bHip = CGPoint(x: 116, y: 156); bKnee = CGPoint(x: 158, y: 186); bAnkle = CGPoint(x: 176, y: 222)
                fHip = CGPoint(x: 132, y: 156); fKnee = CGPoint(x: 94, y: 192);  fAnkle = CGPoint(x: 72, y: 224)
                bElb = CGPoint(x: 96, y: 124);  bHand = CGPoint(x: 78, y: 144)
                fElb = CGPoint(x: 156, y: 118); fHand = CGPoint(x: 180, y: 114)
            default:
                bHip = CGPoint(x: 116, y: 156); bKnee = CGPoint(x: 148, y: 184); bAnkle = CGPoint(x: 138, y: 214)
                fHip = CGPoint(x: 132, y: 156); fKnee = CGPoint(x: 110, y: 194); fAnkle = CGPoint(x: 100, y: 226)
            }
        case .jump:
            torsoTilt = 0.16
            headCenter = CGPoint(x: 136, y: 50)
            bHip = CGPoint(x: 114, y: 150); bKnee = CGPoint(x: 90, y: 184);  bAnkle = CGPoint(x: 68, y: 204)
            fHip = CGPoint(x: 134, y: 150); fKnee = CGPoint(x: 168, y: 174); fAnkle = CGPoint(x: 184, y: 208)
            fElb = CGPoint(x: 158, y: 84);  fHand = CGPoint(x: 176, y: 56) // Classic Donkey Kong fist up!
            bElb = CGPoint(x: 94, y: 120);  bHand = CGPoint(x: 74, y: 142)
        case let .climb(frame):
            isClimb = true
            let alt = frame == 0
            bHip = CGPoint(x: 112, y: 156); fHip = CGPoint(x: 144, y: 156)
            bKnee = CGPoint(x: 98, y: alt ? 176 : 196);  bAnkle = CGPoint(x: 104, y: alt ? 206 : 230)
            fKnee = CGPoint(x: 158, y: alt ? 196 : 176); fAnkle = CGPoint(x: 152, y: alt ? 230 : 206)
            bSho = CGPoint(x: 104, y: 92); fSho = CGPoint(x: 152, y: 92)
            bElb = CGPoint(x: 80, y: alt ? 68 : 94);  bHand = CGPoint(x: 86, y: alt ? 44 : 84)
            fElb = CGPoint(x: 176, y: alt ? 94 : 68); fHand = CGPoint(x: 170, y: alt ? 84 : 44)
        case .hammerUp:
            torsoTilt = -0.06
            fElb = CGPoint(x: 138, y: 74); fHand = CGPoint(x: 132, y: 46)
            bElb = CGPoint(x: 106, y: 82); bHand = CGPoint(x: 122, y: 50)
        case .hammerDown:
            torsoTilt = 0.24
            headCenter = CGPoint(x: 138, y: 60)
            fElb = CGPoint(x: 164, y: 124); fHand = CGPoint(x: 186, y: 142)
            bElb = CGPoint(x: 148, y: 126); bHand = CGPoint(x: 178, y: 144)
        case .dead:
            break
        }

        // Far Leg + Boot + Far Arm
        b.taperedLimb(from: bHip, to: bKnee, r0: 11, r1: 8.5, hiHex: 0x3582D6, midHex: 0x1445A8, darkHex: 0x071C54, hPeak: 0.65)
        b.taperedLimb(from: bKnee, to: bAnkle, r0: 8.5, r1: 6.5, hiHex: 0x3582D6, midHex: 0x1445A8, darkHex: 0x071C54, hPeak: 0.65)
        b.vGrad(b.alb, rect: CGRect(x: bAnkle.x - 10, y: bAnkle.y - 4, width: 28, height: 18), topHex: 0x6E4C36, botHex: 0x291A10)
        if !isClimb {
            b.taperedLimb(from: bSho, to: bElb, r0: 8.5, r1: 7.0, hiHex: 0xD92B3A, midHex: 0xA81624, darkHex: 0x5C0811, hPeak: 0.64)
            b.taperedLimb(from: bElb, to: bHand, r0: 6.2, r1: 5.0, hiHex: 0xDEA782, midHex: 0xB87E5B, darkHex: 0x7A4E34, hPeak: 0.64)
        }

        // Near Leg + Boot
        b.taperedLimb(from: fHip, to: fKnee, r0: 11.5, r1: 9.0, hiHex: 0x5EE4FF, midHex: 0x1F6BFF, darkHex: 0x0A2B7A, hPeak: 0.86)
        b.taperedLimb(from: fKnee, to: fAnkle, r0: 8.8, r1: 6.8, hiHex: 0x5EE4FF, midHex: 0x1F6BFF, darkHex: 0x0A2B7A, hPeak: 0.86)
        b.vGrad(b.alb, rect: CGRect(x: fAnkle.x - 10, y: fAnkle.y - 4, width: 32, height: 18), topHex: 0x8A6044, botHex: 0x362214)

        // Torso: Crimson Shirt + Royal-Blue Bib Overalls + Brass Buttons
        b.alb.saveGState()
        b.h.saveGState()
        b.alb.translateBy(x: torsoCenter.x, y: torsoCenter.y)
        b.alb.rotate(by: torsoTilt)
        b.h.translateBy(x: torsoCenter.x, y: torsoCenter.y)
        b.h.rotate(by: torsoTilt)

        let bodyRect = CGRect(x: -22, y: -32, width: 44, height: 66)
        b.vGrad(b.alb, rect: CGRect(x: -22, y: -32, width: 44, height: 34), topHex: 0xFF4D5E, botHex: 0xB81424)
        b.vGrad(b.alb, rect: CGRect(x: -22, y: -6, width: 44, height: 40), topHex: 0x3D8CFF, botHex: 0x1445A8)
        // Straps + brass buttons
        b.alb.setFillColor(b.rgba(0x286CE6))
        b.alb.fill(CGRect(x: -16, y: -30, width: 10, height: 26))
        b.alb.fill(CGRect(x: 6, y: -30, width: 10, height: 26))
        if !isClimb {
            b.alb.setFillColor(b.rgba(0xFFE04B))
            b.alb.fillEllipse(in: CGRect(x: -13, y: -8, width: 7, height: 7))
            b.alb.fillEllipse(in: CGRect(x: 7, y: -8, width: 7, height: 7))
        }
        b.h.setFillColor(b.grayCol(0.84))
        b.h.fill(bodyRect)
        b.h.restoreGState()
        b.alb.restoreGState()

        // Head
        if isClimb {
            b.radialSphere(b.alb, rect: CGRect(x: 106, y: 26, width: 44, height: 44), hi: 0xFF6B78, mid: 0xE62238, dark: 0x820D1B)
            b.taperedLimb(from: bSho, to: bElb, r0: 8.5, r1: 7.0, hiHex: 0xFF6B78, midHex: 0xE62238, darkHex: 0x820D1B)
            b.taperedLimb(from: bElb, to: bHand, r0: 6.2, r1: 5.0, hiHex: 0xFFE3C8, midHex: 0xE2A67E, darkHex: 0x996242)
        } else {
            drawHeroHead(b, center: headCenter, scale: 1.0, tilt: torsoTilt * 0.5)
        }

        // Near Arm
        b.taperedLimb(from: fSho, to: fElb, r0: 8.8, r1: 7.2, hiHex: 0xFF6B78, midHex: 0xE62238, darkHex: 0x820D1B)
        b.taperedLimb(from: fElb, to: fHand, r0: 6.4, r1: 5.2, hiHex: 0xFFE3C8, midHex: 0xE2A67E, darkHex: 0x996242)
        b.alb.setFillColor(b.rgba(0xFFEBD6))
        b.alb.fillEllipse(in: CGRect(x: fHand.x - 6, y: fHand.y - 6, width: 12, height: 12))

        // Swinging Forged Iron Sledgehammer when held
        if pose == .hammerUp {
            b.taperedLimb(from: fHand, to: CGPoint(x: fHand.x - 4, y: 8), r0: 4.5, r1: 4.5, hiHex: 0xFFE070, midHex: 0xC47B2B, darkHex: 0x5E310A)
            let hx = fHand.x - 24
            let oct = CGMutablePath()
            oct.move(to: CGPoint(x: hx + 6, y: 2)); oct.addLine(to: CGPoint(x: hx + 36, y: 2))
            oct.addLine(to: CGPoint(x: hx + 44, y: 9)); oct.addLine(to: CGPoint(x: hx + 44, y: 21))
            oct.addLine(to: CGPoint(x: hx + 36, y: 28)); oct.addLine(to: CGPoint(x: hx + 6, y: 28))
            oct.addLine(to: CGPoint(x: hx - 2, y: 21)); oct.addLine(to: CGPoint(x: hx - 2, y: 9))
            oct.closeSubpath()
            b.alb.saveGState(); b.alb.addPath(oct); b.alb.clip()
            b.vGrad(b.alb, rect: CGRect(x: hx - 2, y: 2, width: 46, height: 26), topHex: 0xFFFFFF, botHex: 0x3D4C66)
            b.alb.setFillColor(b.rgba(0xFFE033)); b.alb.fill(CGRect(x: hx + 16, y: 2, width: 10, height: 26))
            b.alb.restoreGState()
            b.h.saveGState(); b.h.addPath(oct); b.h.setFillColor(b.grayCol(0.95)); b.h.fillPath(); b.h.restoreGState()
            b.setEmissive(0xFFE64B, intensity: 0.55, shininess: 0.96)
            b.em.addPath(oct); b.em.fillPath()
        } else if pose == .hammerDown {
            let headTip = CGPoint(x: 240, y: 158)
            b.taperedLimb(from: fHand, to: headTip, r0: 4.5, r1: 4.5, hiHex: 0xFFE070, midHex: 0xC47B2B, darkHex: 0x5E310A)
            let head = CGRect(x: 218, y: 138, width: 28, height: 44)
            let oct = CGPath(roundedRect: head, cornerWidth: 7, cornerHeight: 7, transform: nil)
            b.alb.saveGState(); b.alb.addPath(oct); b.alb.clip()
            b.hGrad(b.alb, rect: head, leftHex: 0xFFFFFF, midHex: 0x94A8C7, rightHex: 0x36445C)
            b.alb.setFillColor(b.rgba(0xFFE033)); b.alb.fill(CGRect(x: 218, y: 155, width: 28, height: 10))
            b.alb.restoreGState()
            b.h.saveGState(); b.h.addPath(oct); b.h.setFillColor(b.grayCol(0.95)); b.h.fillPath(); b.h.restoreGState()
            b.setEmissive(0xFFE64B, intensity: 0.72, shininess: 0.96)
            b.em.addPath(oct); b.em.fillPath()
        }
    }

    // MARK: - Damsel / Pauline & Heart & Bonus Collectibles

    private static func drawDamsel(_ b: Brush, waving: Bool) {
        // Cascading Sculpted Blonde Hair Waves (back curl mass + shoulder tendrils)
        let hairBack = CGMutablePath()
        hairBack.move(to: CGPoint(x: 96, y: 58))
        hairBack.addCurve(to: CGPoint(x: 128, y: 34), control1: CGPoint(x: 96, y: 38), control2: CGPoint(x: 112, y: 34))
        hairBack.addCurve(to: CGPoint(x: 160, y: 58), control1: CGPoint(x: 144, y: 34), control2: CGPoint(x: 160, y: 38))
        hairBack.addCurve(to: CGPoint(x: 168, y: 120), control1: CGPoint(x: 170, y: 80), control2: CGPoint(x: 174, y: 102))
        hairBack.addQuadCurve(to: CGPoint(x: 128, y: 126), control: CGPoint(x: 148, y: 130))
        hairBack.addQuadCurve(to: CGPoint(x: 88, y: 120), control: CGPoint(x: 108, y: 130))
        hairBack.addCurve(to: CGPoint(x: 96, y: 58), control1: CGPoint(x: 82, y: 102), control2: CGPoint(x: 86, y: 80))
        hairBack.closeSubpath()
        b.alb.saveGState(); b.alb.addPath(hairBack); b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: 86, y: 34, width: 84, height: 96), topHex: 0xFFF399, botHex: 0xB8730B)
        b.alb.restoreGState()
        b.heightDome(CGRect(x: 90, y: 36, width: 76, height: 88), peak: 0.90, base: 0.42)

        // Tapered Legs (thigh + knee + calf) + Rose-Pink Strapped Pumps
        for (hipX, footX, dirX) in [(CGFloat(117), CGFloat(114), CGFloat(-1)), (CGFloat(139), CGFloat(142), CGFloat(1))] {
            let hip = CGPoint(x: hipX, y: 178)
            let knee = CGPoint(x: hipX + dirX * 2, y: 204)
            let ankle = CGPoint(x: footX, y: 230)
            b.taperedLimb(from: hip, to: knee, r0: 8.5, r1: 6.5, hiHex: 0xFFE5CE, midHex: 0xE6AD88, darkHex: 0x9E6444)
            b.taperedLimb(from: knee, to: ankle, r0: 6.6, r1: 4.5, hiHex: 0xFFE5CE, midHex: 0xE6AD88, darkHex: 0x9E6444)
            let shoe = CGMutablePath()
            shoe.move(to: CGPoint(x: ankle.x - 7, y: ankle.y - 2))
            shoe.addLine(to: CGPoint(x: ankle.x + 10, y: ankle.y + 4))
            shoe.addQuadCurve(to: CGPoint(x: ankle.x + 12, y: ankle.y + 11), control: CGPoint(x: ankle.x + 15, y: ankle.y + 8))
            shoe.addLine(to: CGPoint(x: ankle.x - 8, y: ankle.y + 11))
            shoe.closeSubpath()
            b.alb.saveGState(); b.alb.addPath(shoe); b.alb.clip()
            b.vGrad(b.alb, rect: CGRect(x: ankle.x - 9, y: ankle.y - 2, width: 24, height: 14), topHex: 0xFF6BB2, botHex: 0xA8125C)
            b.alb.restoreGState()
        }

        // Neck + Upper Chest / Collarbone
        b.vGrad(b.alb, rect: CGRect(x: 120, y: 88, width: 16, height: 18), topHex: 0xE2A67E, botHex: 0xFFE5CE)
        b.radialSphere(b.alb, rect: CGRect(x: 109, y: 96, width: 38, height: 22), hi: 0xFFE5CE, mid: 0xE6AD88, dark: 0xA86E4E)

        // Sculpted Magenta Evening Gown (fitted bodice + belted sash + pleated A-line silk skirt)
        let dress = CGMutablePath()
        dress.move(to: CGPoint(x: 112, y: 104))
        dress.addQuadCurve(to: CGPoint(x: 128, y: 108), control: CGPoint(x: 120, y: 102))
        dress.addQuadCurve(to: CGPoint(x: 144, y: 104), control: CGPoint(x: 136, y: 102))
        dress.addQuadCurve(to: CGPoint(x: 142, y: 134), control: CGPoint(x: 146, y: 120))
        dress.addCurve(to: CGPoint(x: 170, y: 196), control1: CGPoint(x: 152, y: 146), control2: CGPoint(x: 168, y: 174))
        dress.addQuadCurve(to: CGPoint(x: 128, y: 202), control: CGPoint(x: 150, y: 204))
        dress.addQuadCurve(to: CGPoint(x: 86, y: 196), control: CGPoint(x: 106, y: 204))
        dress.addCurve(to: CGPoint(x: 114, y: 134), control1: CGPoint(x: 88, y: 174), control2: CGPoint(x: 104, y: 146))
        dress.addQuadCurve(to: CGPoint(x: 112, y: 104), control: CGPoint(x: 110, y: 120))
        dress.closeSubpath()

        b.alb.saveGState()
        b.alb.addPath(dress)
        b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: 86, y: 102, width: 84, height: 102), topHex: 0xFF7BC2, botHex: 0x9E0E56)
        // Fabric pleat highlights & shadows
        for fx in stride(from: CGFloat(100), through: CGFloat(156), by: 14) {
            b.strokeCurve(from: CGPoint(x: 128 + (fx - 128) * 0.45, y: 136), to: CGPoint(x: fx, y: 200), ctrl: CGPoint(x: 128 + (fx - 128) * 0.72, y: 168), width: 4.5, hex: 0xFFADD8, alpha: 0.48, heightVal: 0.92)
        }
        // Pearl/gold waist sash
        b.alb.setFillColor(b.rgba(0xFFF0B8))
        b.alb.fill(CGRect(x: 112, y: 131, width: 32, height: 6))
        b.alb.restoreGState()
        b.alb.addPath(dress); b.alb.setStrokeColor(b.rgba(0x4A0626, 0.7)); b.alb.setLineWidth(2.4); b.alb.strokePath()
        b.h.saveGState(); b.h.addPath(dress); b.h.setFillColor(b.grayCol(0.80)); b.h.fillPath(); b.h.restoreGState()

        // Graceful Sculpted Arms & Forearms + Hands
        let lSho = CGPoint(x: 109, y: 107); let rSho = CGPoint(x: 147, y: 107)
        let lElb = waving ? CGPoint(x: 88, y: 88) : CGPoint(x: 90, y: 122)
        let rElb = waving ? CGPoint(x: 168, y: 88) : CGPoint(x: 166, y: 122)
        let lHand = waving ? CGPoint(x: 78, y: 62) : CGPoint(x: 92, y: 140)
        let rHand = waving ? CGPoint(x: 178, y: 62) : CGPoint(x: 164, y: 140)
        b.taperedLimb(from: lSho, to: lElb, r0: 6.0, r1: 5.0, hiHex: 0xFFE5CE, midHex: 0xE6AD88, darkHex: 0x9E6444)
        b.taperedLimb(from: lElb, to: lHand, r0: 4.8, r1: 3.8, hiHex: 0xFFE5CE, midHex: 0xE6AD88, darkHex: 0x9E6444)
        b.taperedLimb(from: rSho, to: rElb, r0: 6.0, r1: 5.0, hiHex: 0xFFE5CE, midHex: 0xE6AD88, darkHex: 0x9E6444)
        b.taperedLimb(from: rElb, to: rHand, r0: 4.8, r1: 3.8, hiHex: 0xFFE5CE, midHex: 0xE6AD88, darkHex: 0x9E6444)
        b.alb.setFillColor(b.rgba(0xFFEBD6))
        b.alb.fillEllipse(in: CGRect(x: lHand.x - 4.5, y: lHand.y - 4.5, width: 9, height: 9))
        b.alb.fillEllipse(in: CGRect(x: rHand.x - 4.5, y: rHand.y - 4.5, width: 9, height: 9))

        // Face, Eyes, Rose Lips & Swept Golden Bangs
        let face = CGRect(x: 109, y: 54, width: 38, height: 40)
        b.radialSphere(b.alb, rect: face, hi: 0xFFE8D4, mid: 0xE6AD88, dark: 0xA86E4E)
        b.heightDome(face, peak: 0.90, base: 0.48)
        for ex in [120.0, 136.0] {
            b.alb.setFillColor(b.rgba(0xFFFFFF)); b.alb.fillEllipse(in: CGRect(x: ex - 4.2, y: 70, width: 8.4, height: 6))
            b.alb.setFillColor(b.rgba(0x1B4670)); b.alb.fillEllipse(in: CGRect(x: ex - 2.4, y: 70.5, width: 4.8, height: 5))
            b.alb.setFillColor(b.rgba(0xFFFFFF)); b.alb.fillEllipse(in: CGRect(x: ex - 1, y: 71, width: 2, height: 2))
        }
        b.alb.setFillColor(b.rgba(0xE0366F)); b.alb.fillEllipse(in: CGRect(x: 124, y: 84, width: 8, height: 4.5))
        // Front swept bangs & crown shine
        b.strokeCurve(from: CGPoint(x: 106, y: 66), to: CGPoint(x: 128, y: 54), ctrl: CGPoint(x: 112, y: 50), width: 10, hex: 0xFFF399, alpha: 0.95)
        b.strokeCurve(from: CGPoint(x: 128, y: 54), to: CGPoint(x: 150, y: 66), ctrl: CGPoint(x: 144, y: 50), width: 10, hex: 0xF5B82E, alpha: 0.95)
    }

    private static func drawHeart(_ b: Brush) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 128, y: 204))
        p.addCurve(to: CGPoint(x: 42, y: 92), control1: CGPoint(x: 68, y: 162), control2: CGPoint(x: 34, y: 126))
        p.addArc(center: CGPoint(x: 84, y: 86), radius: 42, startAngle: .pi, endAngle: 0, clockwise: false)
        p.addArc(center: CGPoint(x: 172, y: 86), radius: 42, startAngle: .pi, endAngle: 0, clockwise: false)
        p.addCurve(to: CGPoint(x: 128, y: 204), control1: CGPoint(x: 222, y: 126), control2: CGPoint(x: 188, y: 162))
        p.closeSubpath()

        b.alb.saveGState()
        b.alb.addPath(p)
        b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: 38, y: 40, width: 180, height: 170), topHex: 0xFF85B8, botHex: 0xE0144C)
        b.alb.restoreGState()
        b.setEmissive(0xFF4785, intensity: 0.75, shininess: 0.92)
        b.em.addPath(p)
        b.em.fillPath()
    }

    private static func drawHammerItem(_ b: Brush) {
        b.taperedLimb(from: CGPoint(x: 128, y: 230), to: CGPoint(x: 128, y: 84), r0: 11, r1: 10, hiHex: 0xFFE378, midHex: 0xB86E24, darkHex: 0x5E310A)
        // Leather grip wrap near pommel
        b.vGrad(b.alb, rect: CGRect(x: 115, y: 178, width: 26, height: 44), topHex: 0x7A2418, botHex: 0x3D100A)
        // Forged Chamfered Steel Sledgehammer Head
        let head = CGRect(x: 42, y: 34, width: 172, height: 72)
        let oct = CGMutablePath()
        oct.move(to: CGPoint(x: head.minX + 16, y: head.minY))
        oct.addLine(to: CGPoint(x: head.maxX - 16, y: head.minY))
        oct.addLine(to: CGPoint(x: head.maxX, y: head.minY + 14))
        oct.addLine(to: CGPoint(x: head.maxX, y: head.maxY - 14))
        oct.addLine(to: CGPoint(x: head.maxX - 16, y: head.maxY))
        oct.addLine(to: CGPoint(x: head.minX + 16, y: head.maxY))
        oct.addLine(to: CGPoint(x: head.minX, y: head.maxY - 14))
        oct.addLine(to: CGPoint(x: head.minX, y: head.minY + 14))
        oct.closeSubpath()

        b.alb.saveGState(); b.alb.addPath(oct); b.alb.clip()
        b.vGrad(b.alb, rect: head, topHex: 0xFFFFFF, botHex: 0x3D4C66)
        b.alb.setFillColor(b.rgba(0xFFE033, 0.92))
        b.alb.fill(CGRect(x: head.minX + 18, y: head.minY, width: 14, height: head.height))
        b.alb.fill(CGRect(x: head.maxX - 32, y: head.minY, width: 14, height: head.height))
        // Steel socket collar
        b.hGrad(b.alb, rect: CGRect(x: 108, y: head.minY, width: 40, height: head.height), leftHex: 0x4E607D, midHex: 0xDCE8FF, rightHex: 0x2F3B4F)
        b.alb.restoreGState()
        b.alb.addPath(oct); b.alb.setStrokeColor(b.rgba(0x162238, 0.85)); b.alb.setLineWidth(4); b.alb.strokePath()
        b.h.saveGState(); b.h.addPath(oct); b.h.setFillColor(b.grayCol(0.95)); b.h.fillPath(); b.h.restoreGState()
        b.setEmissive(0xFFE033, intensity: 0.65, shininess: 0.96)
        b.em.addPath(oct); b.em.fillPath()
    }

    // MARK: - Architecture & Industrial Props

    private static func drawGirderSolid(_ b: Brush) {
        let topY: CGFloat = 24
        let botY: CGFloat = 232
        let web = CGRect(x: 0, y: topY + 26, width: 256, height: (botY - topY) - 52)
        b.vGrad(b.alb, rect: web, topHex: 0x3C485E, botHex: 0x263042)
        b.h.setFillColor(b.grayCol(0.28))
        b.h.fill(web)

        for (sa, sb) in [(CGFloat(8), CGFloat(124)), (CGFloat(132), CGFloat(248))] {
            for diag in 0..<2 {
                let p0 = diag == 0 ? CGPoint(x: sa, y: topY + 38) : CGPoint(x: sa, y: botY - 38)
                let p1 = diag == 0 ? CGPoint(x: sb, y: botY - 38) : CGPoint(x: sb, y: topY + 38)
                b.alb.setLineCap(.round)
                b.alb.setLineWidth(18)
                b.alb.setStrokeColor(b.rgba(0x8CA2C4))
                b.alb.move(to: p0); b.alb.addLine(to: p1); b.alb.strokePath()
                b.alb.setLineWidth(6)
                b.alb.setStrokeColor(b.rgba(0xD8E8FF, 0.85))
                b.alb.move(to: CGPoint(x: p0.x, y: p0.y - 3)); b.alb.addLine(to: CGPoint(x: p1.x, y: p1.y - 3)); b.alb.strokePath()
                b.h.setLineCap(.round); b.h.setLineWidth(18); b.h.setStrokeColor(b.grayCol(0.62))
                b.h.move(to: p0); b.h.addLine(to: p1); b.h.strokePath()
            }
        }

        b.vGrad(b.alb, rect: CGRect(x: 0, y: topY, width: 256, height: 38), topHex: 0xF2F7FF, botHex: 0x6D82A6)
        b.vGrad(b.alb, rect: CGRect(x: 0, y: botY - 34, width: 256, height: 34), topHex: 0x9BB0D1, botHex: 0x3D4C66)
        b.h.setFillColor(b.grayCol(0.90)); b.h.fill(CGRect(x: 0, y: topY, width: 256, height: 38))
        b.h.setFillColor(b.grayCol(0.76)); b.h.fill(CGRect(x: 0, y: botY - 34, width: 256, height: 34))

        for rx in stride(from: CGFloat(20), through: CGFloat(236), by: 44) {
            for ry in [topY + 18, botY - 17] {
                let rr = CGRect(x: rx - 7, y: ry - 7, width: 14, height: 14)
                b.radialSphere(b.alb, rect: rr, hi: 0xFFFFFF, mid: 0x8EA3C4, dark: 0x2F3B4F)
                b.heightDome(rr, peak: 0.98, base: 0.75)
            }
        }
    }

    private static func drawGirderStub(_ b: Brush) {
        drawGirderSolid(b)
        b.alb.setFillColor(b.rgba(0xFF7B1C))
        b.alb.fill(CGRect(x: 0, y: 24, width: 24, height: 208))
        b.alb.fill(CGRect(x: 232, y: 24, width: 24, height: 208))
        b.setEmissive(0xFF7B1C, intensity: 0.95, shininess: 0.9)
        b.em.fill(CGRect(x: 0, y: 24, width: 20, height: 208))
        b.em.fill(CGRect(x: 236, y: 24, width: 20, height: 208))
    }

    private static func drawConveyorBelt(_ b: Brush) {
        let track = CGRect(x: 0, y: 34, width: 256, height: 188)
        b.vGrad(b.alb, rect: track, topHex: 0x424B5E, botHex: 0x161B24)
        b.h.setFillColor(b.grayCol(0.72)); b.h.fill(track)
        // Ribbed treads + rollers
        for x in stride(from: CGFloat(12), through: CGFloat(244), by: 36) {
            b.alb.setFillColor(b.rgba(0xFFB854, 0.88))
            b.alb.fill(CGRect(x: x, y: 42, width: 14, height: 24))
            b.alb.fill(CGRect(x: x, y: 190, width: 14, height: 24))
            let rRect = CGRect(x: x - 6, y: 108, width: 32, height: 40)
            b.radialSphere(b.alb, rect: rRect, hi: 0xD2E0F5, mid: 0x5D7294, dark: 0x1F2838)
            b.heightDome(rRect, peak: 0.92, base: 0.5)
        }
        b.setEmissive(0xFF9C2E, intensity: 0.45, shininess: 0.85)
        b.em.fill(CGRect(x: 0, y: 46, width: 256, height: 12))
    }

    private static func drawLadder(_ b: Brush, mode: Int) { // 0 solid, 1 top-broken, 2 bot-broken
        let railL: CGFloat = 46, railR: CGFloat = 186, railW: CGFloat = 24
        let yMin: CGFloat = (mode == 2) ? 90 : 0
        let yMax: CGFloat = (mode == 1) ? 166 : 256

        for ry in stride(from: CGFloat(26), through: CGFloat(230), by: 51) where ry >= yMin && ry <= yMax {
            let rr = CGRect(x: railL + 10, y: ry - 10, width: railR - railL + 4, height: 20)
            b.vGrad(b.alb, rect: rr, topHex: 0xFFFFFF, botHex: 0x5A728F)
            b.h.setFillColor(b.grayCol(0.84)); b.h.fill(rr)
        }
        for rx in [railL, railR] {
            let rr = CGRect(x: rx, y: yMin, width: railW, height: yMax - yMin)
            b.hGrad(b.alb, rect: rr, leftHex: 0x5A728F, midHex: 0xFFFFFF, rightHex: 0x3D4C66)
            b.h.setFillColor(b.grayCol(0.90)); b.h.fill(rr)
        }
    }

    private static func drawElevatorCar(_ b: Brush) {
        let base = CGRect(x: 10, y: 64, width: 236, height: 128)
        b.vGrad(b.alb, rect: base, topHex: 0xE8F4FF, botHex: 0x395075)
        b.alb.setFillColor(b.rgba(0xFFE033, 0.92))
        b.alb.fill(CGRect(x: 18, y: 76, width: 220, height: 24))
        b.h.setFillColor(b.grayCol(0.88)); b.h.fill(base)
        b.setEmissive(0x62ECFF, intensity: 0.65, shininess: 0.92)
        b.em.fill(CGRect(x: 34, y: 120, width: 188, height: 18))
    }

    private static func drawGoldenRivet(_ b: Brush) {
        let cap = CGRect(x: 24, y: 62, width: 208, height: 132)
        b.vGrad(b.alb, rect: CGRect(x: 78, y: 130, width: 100, height: 96), topHex: 0xFFCC33, botHex: 0x7A4B00)
        b.radialSphere(b.alb, rect: cap, hi: 0xFFF9B8, mid: 0xFFE033, dark: 0x995E00)
        b.heightDome(cap, peak: 0.98, base: 0.48)
        b.setEmissive(0xFFE033, intensity: 0.80, shininess: 0.96)
        b.em.fillEllipse(in: cap.insetBy(dx: 28, dy: 24))
    }

    private static func drawWallPillar(_ b: Brush) {
        let body = CGRect(x: 16, y: 0, width: 224, height: 256)
        b.hGrad(b.alb, rect: body, leftHex: 0x1E2638, midHex: 0x516485, rightHex: 0x1B2230)
        b.h.setFillColor(b.grayCol(0.65)); b.h.fill(body)
        b.setEmissive(0xC8F0FF, intensity: 0.50, shininess: 0.85)
        b.em.fill(CGRect(x: 122, y: 38, width: 12, height: 64))
        b.em.fill(CGRect(x: 122, y: 154, width: 12, height: 64))
    }

    // MARK: - Barrels, Fireballs, Oil Drum, Pie Tub, Springs, Collectibles

    private static func drawBarrelSide(_ b: Brush, blue: Bool, frame: Int) {
        let body = CGRect(x: 24, y: 36, width: 208, height: 184)
        let path = CGPath(roundedRect: body, cornerWidth: 44, cornerHeight: 58, transform: nil)
        b.alb.saveGState()
        b.alb.addPath(path)
        b.alb.clip()
        if blue {
            b.vGrad(b.alb, rect: body, topHex: 0x6FD6FF, botHex: 0x0E2468)
        } else {
            b.vGrad(b.alb, rect: body, topHex: 0xF5AE58, botHex: 0x4A1D04)
        }
        // Bowed Oak Wood Stave Planks + Specular Sheen shifting with roll frame
        let shift: CGFloat = frame == 0 ? 0 : 18
        for y in stride(from: body.minY + 14 + shift, through: body.maxY - 8, by: 36) {
            b.strokeCurve(from: CGPoint(x: body.minX, y: y), to: CGPoint(x: body.maxX, y: y), ctrl: CGPoint(x: body.midX, y: y + (y < body.midY ? -7 : 7)), width: 4.5, hex: 0x160904, alpha: 0.78, heightVal: 0.25)
            b.strokeCurve(from: CGPoint(x: body.minX + 12, y: y + 4), to: CGPoint(x: body.maxX - 12, y: y + 4), ctrl: CGPoint(x: body.midX, y: y + (y < body.midY ? -3 : 11)), width: 2.2, hex: blue ? 0x9CEEFF : 0xFFD99E, alpha: 0.42)
        }
        // Heavy Riveted Steel / Neon-Cyan Binding Hoops
        let hoopLo: UInt32 = blue ? 0x1780A8 : 0x5C6F8F
        let hoopHi: UInt32 = blue ? 0xA8FFFF : 0xFFFFFF
        for hx in [CGFloat(64), CGFloat(172)] {
            b.vGrad(b.alb, rect: CGRect(x: hx, y: body.minY, width: 20, height: body.height), topHex: hoopHi, botHex: hoopLo)
            for ry in stride(from: body.minY + 26 + shift * 0.5, through: body.maxY - 22, by: 46) {
                b.alb.setFillColor(b.rgba(0x162238)); b.alb.fillEllipse(in: CGRect(x: hx + 6, y: ry - 4, width: 8, height: 8))
            }
        }
        b.alb.restoreGState()

        b.alb.addPath(path)
        b.alb.setStrokeColor(b.rgba(0x160A04))
        b.alb.setLineWidth(4.5)
        b.alb.strokePath()
        b.heightDome(body, peak: 0.94, base: 0.30)

        if blue {
            b.setEmissive(0x38E8FF, intensity: 0.78, shininess: 0.96)
            b.em.fill(CGRect(x: 68, y: 44, width: 12, height: 168))
            b.em.fill(CGRect(x: 176, y: 44, width: 12, height: 168))
        }
    }

    private static func drawBarrelFront(_ b: Brush) {
        let rim = CGRect(x: 34, y: 34, width: 188, height: 188)
        b.radialSphere(b.alb, rect: rim, hi: 0xDCE8FF, mid: 0x4E5C75, dark: 0x1A2233)
        let inner = rim.insetBy(dx: 18, dy: 18)
        b.radialSphere(b.alb, rect: inner, hi: 0xF5AE58, mid: 0x994F18, dark: 0x471E06)
        b.alb.saveGState(); b.alb.addEllipse(in: inner); b.alb.clip()
        for px in stride(from: inner.minX + 26, through: inner.maxX - 18, by: 28) {
            b.alb.setStrokeColor(b.rgba(0x2B1104, 0.75)); b.alb.setLineWidth(3.5)
            b.alb.move(to: CGPoint(x: px, y: inner.minY)); b.alb.addLine(to: CGPoint(x: px, y: inner.maxY)); b.alb.strokePath()
        }
        b.alb.restoreGState()
        b.heightDome(rim, peak: 0.92, base: 0.35)
    }

    private static func drawOilDrum(_ b: Brush, lit: Bool) {
        let drum = CGRect(x: 42, y: 82, width: 172, height: 160)
        b.hGrad(b.alb, rect: drum, leftHex: 0x143D80, midHex: 0x3D9EFF, rightHex: 0x0C224A)
        b.alb.setStrokeColor(b.rgba(0x9BCFFF, 0.85))
        b.alb.setLineWidth(6)
        b.alb.stroke(CGRect(x: 38, y: 128, width: 180, height: 6))
        b.alb.stroke(CGRect(x: 38, y: 188, width: 180, height: 6))
        b.alb.setFillColor(b.rgba(0xFFE033))
        b.alb.fill(CGRect(x: 82, y: 144, width: 92, height: 34))
        b.h.setFillColor(b.grayCol(0.84)); b.h.fill(drum)

        if lit {
            drawFlameShape(b, center: CGPoint(x: 128, y: 64), width: 132, height: 92, flip: false)
        }
    }

    private static func drawFlameShape(_ b: Brush, center: CGPoint, width: CGFloat, height: CGFloat, flip: Bool) {
        let sway: CGFloat = flip ? -14 : 14
        let x0 = center.x - width * 0.5
        let x1 = center.x + width * 0.5
        let yBot = center.y + height * 0.44
        let yTop = center.y - height * 0.58

        // Outer Roaring Crimson-Red Lick-Flames
        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: center.x, y: yBot))
        outer.addCurve(to: CGPoint(x: x0 + 6, y: center.y + 8), control1: CGPoint(x: center.x - width * 0.38, y: yBot), control2: CGPoint(x: x0, y: center.y + 34))
        outer.addQuadCurve(to: CGPoint(x: x0 + width * 0.14, y: yTop + 34), control: CGPoint(x: x0 - 4, y: center.y - 16))
        outer.addQuadCurve(to: CGPoint(x: x0 + width * 0.30, y: center.y - 24), control: CGPoint(x: x0 + width * 0.24, y: yTop + 56))
        outer.addCurve(to: CGPoint(x: center.x + sway, y: yTop), control1: CGPoint(x: center.x - 16, y: center.y - 54), control2: CGPoint(x: center.x + sway * 1.4, y: yTop + 16))
        outer.addCurve(to: CGPoint(x: x1 - width * 0.28, y: center.y - 22), control1: CGPoint(x: center.x + width * 0.18, y: yTop + 18), control2: CGPoint(x: x1 - width * 0.30, y: center.y - 44))
        outer.addQuadCurve(to: CGPoint(x: x1 - width * 0.12, y: yTop + 26), control: CGPoint(x: x1 - width * 0.16, y: yTop + 46))
        outer.addQuadCurve(to: CGPoint(x: x1 - 6, y: center.y + 8), control: CGPoint(x: x1 + 6, y: center.y - 14))
        outer.addCurve(to: CGPoint(x: center.x, y: yBot), control1: CGPoint(x: x1, y: center.y + 34), control2: CGPoint(x: center.x + width * 0.38, y: yBot))
        outer.closeSubpath()

        b.alb.saveGState(); b.alb.addPath(outer); b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: x0 - 8, y: yTop, width: width + 16, height: height + 10), topHex: 0xFF2B1C, botHex: 0xFF9C1A)
        b.alb.restoreGState()

        // Inner Gold-Amber Tongue
        let midP = CGMutablePath()
        midP.move(to: CGPoint(x: center.x, y: yBot - 8))
        midP.addCurve(to: CGPoint(x: center.x - sway * 0.7, y: yTop + 22), control1: CGPoint(x: center.x - width * 0.36, y: center.y + 12), control2: CGPoint(x: center.x - width * 0.24, y: center.y - 26))
        midP.addCurve(to: CGPoint(x: center.x, y: yBot - 8), control1: CGPoint(x: center.x + width * 0.24, y: center.y - 24), control2: CGPoint(x: center.x + width * 0.36, y: center.y + 12))
        midP.closeSubpath()
        b.alb.saveGState(); b.alb.addPath(midP); b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: x0, y: yTop + 16, width: width, height: height), topHex: 0xFFB82E, botHex: 0xFFF799)
        b.alb.restoreGState()

        // Floating Ember Sparks above crown
        for (ex, ey, er) in [(x0 + width * 0.20, yTop + 14, 5.0), (x1 - width * 0.18, yTop + 8, 4.5), (center.x - sway, yTop - 6, 4.0)] {
            b.alb.setFillColor(b.rgba(0xFFEE88)); b.alb.fillEllipse(in: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2))
            b.setEmissive(0xFFE033, intensity: 1.0, shininess: 0.98)
            b.em.fillEllipse(in: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2))
        }

        b.heightDome(CGRect(x: x0 + 8, y: center.y - height * 0.2, width: width - 16, height: height * 0.65), peak: 0.90, base: 0.30)
        b.setEmissive(0xFF7B1C, intensity: 0.98, shininess: 0.98)
        b.em.addPath(outer); b.em.fillPath()
    }

    private static func drawFireball(_ b: Brush, frame: Int) {
        drawFlameShape(b, center: CGPoint(x: 128, y: 128), width: 176, height: 184, flip: frame == 1)
        // Incandescent white-gold core around face
        b.radialSphere(b.alb, rect: CGRect(x: 84, y: 112, width: 88, height: 74), hi: 0xFFFFCC, mid: 0xFFD645, dark: 0xFF7B1C)
        // Furrowed Fierce Flame Brows & Mischievous Slanted Eyes
        for (ex, sgn) in [(104.0, 1.0), (152.0, -1.0)] {
            b.alb.setFillColor(b.rgba(0xFFFFFF))
            b.alb.fillEllipse(in: CGRect(x: ex - 12, y: 120, width: 24, height: 22))
            b.alb.setFillColor(b.rgba(0x160604))
            b.alb.fillEllipse(in: CGRect(x: ex - 5 + sgn * 2, y: 125, width: 10, height: 12))
            b.alb.setStrokeColor(b.rgba(0x520906)); b.alb.setLineWidth(5); b.alb.setLineCap(.round)
            b.alb.move(to: CGPoint(x: ex - 13, y: 118 - sgn * 5)); b.alb.addLine(to: CGPoint(x: ex + 13, y: 118 + sgn * 5)); b.alb.strokePath()
            b.em.setFillColor(b.rgba(0x000000))
            b.em.fillEllipse(in: CGRect(x: ex - 5 + sgn * 2, y: 125, width: 10, height: 12))
        }
    }

    private static func drawPieTub(_ b: Brush) {
        let pan = CGRect(x: 24, y: 104, width: 208, height: 108)
        b.vGrad(b.alb, rect: pan, topHex: 0xFFE378, botHex: 0x8F4D12)
        b.alb.setFillColor(b.rgba(0xD8E4F5))
        b.alb.fill(CGRect(x: 14, y: 104, width: 228, height: 20))
        b.h.setFillColor(b.grayCol(0.84)); b.h.fill(pan)
        b.setEmissive(0xFFB838, intensity: 0.50, shininess: 0.9)
        b.em.fill(CGRect(x: 42, y: 112, width: 172, height: 22))
    }

    private static func drawSpring(_ b: Brush, compressed: Bool) {
        let topY: CGFloat = compressed ? 114 : 34
        let botY: CGFloat = 226
        let step = (botY - topY) / 4.0
        b.alb.setLineCap(.round)
        b.alb.setLineWidth(18)
        for i in 0..<4 {
            let y0 = topY + CGFloat(i) * step
            let y1 = y0 + step
            b.alb.setStrokeColor(b.rgba(0xFF4764))
            b.alb.move(to: CGPoint(x: 56, y: y0))
            b.alb.addLine(to: CGPoint(x: 200, y: (y0 + y1) * 0.5))
            b.alb.addLine(to: CGPoint(x: 56, y: y1))
            b.alb.strokePath()
        }
        b.h.setLineCap(.round); b.h.setLineWidth(18); b.h.setStrokeColor(b.grayCol(0.88))
        for i in 0..<4 {
            let y0 = topY + CGFloat(i) * step
            b.h.move(to: CGPoint(x: 56, y: y0)); b.h.addLine(to: CGPoint(x: 200, y: y0 + step * 0.5)); b.h.strokePath()
        }
        b.alb.setFillColor(b.rgba(0xFFF0B8))
        b.alb.fill(CGRect(x: 52, y: topY - 10, width: 152, height: 18))
        b.setEmissive(0xFFE033, intensity: 0.65, shininess: 0.95)
        b.em.fill(CGRect(x: 52, y: topY - 10, width: 152, height: 18))
    }

    private static func drawPurse(_ b: Brush) {
        b.alb.setStrokeColor(b.rgba(0xFFE033)); b.alb.setLineWidth(12)
        b.alb.strokeEllipse(in: CGRect(x: 92, y: 42, width: 72, height: 64))
        let bag = CGRect(x: 52, y: 84, width: 152, height: 132)
        b.vGrad(b.alb, rect: bag, topHex: 0xFF6BC2, botHex: 0xA81868)
        b.alb.setFillColor(b.rgba(0xFFE033)); b.alb.fill(CGRect(x: 112, y: 84, width: 32, height: 22))
        b.setEmissive(0xFF6BC2, intensity: 0.55, shininess: 0.9)
        b.em.fill(CGRect(x: 70, y: 100, width: 116, height: 96))
    }

    private static func drawParasol(_ b: Brush) {
        b.taperedLimb(from: CGPoint(x: 128, y: 100), to: CGPoint(x: 128, y: 226), r0: 6, r1: 6, hiHex: 0xFFFFFF, midHex: 0xC47B2B, darkHex: 0x5E310A)
        let dome = CGMutablePath()
        dome.addArc(center: CGPoint(x: 128, y: 132), radius: 88, startAngle: .pi, endAngle: 0, clockwise: false)
        dome.closeSubpath()
        b.alb.saveGState(); b.alb.addPath(dome); b.alb.clip()
        b.vGrad(b.alb, rect: CGRect(x: 40, y: 44, width: 176, height: 90), topHex: 0xFF70B8, botHex: 0x38F6FF)
        b.alb.restoreGState()
        b.setEmissive(0x38F6FF, intensity: 0.50, shininess: 0.9)
        b.em.addPath(dome); b.em.fillPath()
    }

    private static func drawHat(_ b: Brush) {
        b.vGrad(b.alb, rect: CGRect(x: 68, y: 68, width: 120, height: 106), topHex: 0xFF70B8, botHex: 0xA81868)
        b.alb.setFillColor(b.rgba(0xFFE033))
        b.alb.fill(CGRect(x: 68, y: 146, width: 120, height: 16))
        b.vGrad(b.alb, rect: CGRect(x: 34, y: 166, width: 188, height: 26), topHex: 0xFF94C8, botHex: 0x8F1454)
        b.setEmissive(0xFF70B8, intensity: 0.50, shininess: 0.9)
        b.em.fill(CGRect(x: 68, y: 146, width: 120, height: 16))
    }

    // MARK: - VFX

    private static func drawSoftGlow(_ b: Brush) {
        let cols = [b.rgba(0xFFFFFF, 1.0), b.rgba(0xFFFFFF, 0.45), b.rgba(0xFFFFFF, 0.08), b.rgba(0xFFFFFF, 0.0)] as CFArray
        if let g = CGGradient(colorsSpace: b.rgb, colors: cols, locations: [0, 0.25, 0.65, 1]) {
            b.alb.drawRadialGradient(g, startCenter: CGPoint(x: 128, y: 128), startRadius: 0, endCenter: CGPoint(x: 128, y: 128), endRadius: 118, options: [])
        }
    }

    private static func drawSparkStreak(_ b: Brush) {
        let halo = [b.rgba(0xFFFFFF, 0.8), b.rgba(0xFFFFFF, 0.0)] as CFArray
        if let g = CGGradient(colorsSpace: b.rgb, colors: halo, locations: [0, 1]) {
            b.alb.drawRadialGradient(g, startCenter: CGPoint(x: 196, y: 128), startRadius: 2, endCenter: CGPoint(x: 165, y: 128), endRadius: 96, options: [])
        }
        b.alb.beginPath()
        b.alb.move(to: CGPoint(x: 16, y: 128))
        b.alb.addQuadCurve(to: CGPoint(x: 238, y: 128), control: CGPoint(x: 180, y: 98))
        b.alb.addQuadCurve(to: CGPoint(x: 16, y: 128), control: CGPoint(x: 180, y: 158))
        b.alb.closePath()
        b.alb.setFillColor(b.rgba(0xFFFFFF, 1.0))
        b.alb.fillPath()
    }

    private static func drawShockwaveRing(_ b: Brush) {
        let cols = [b.rgba(0xFFFFFF, 0.0), b.rgba(0xFFFFFF, 0.14), b.rgba(0xFFFFFF, 0.96), b.rgba(0xFFFFFF, 0.55), b.rgba(0xFFFFFF, 0.0)] as CFArray
        if let g = CGGradient(colorsSpace: b.rgb, colors: cols, locations: [0.0, 0.62, 0.78, 0.90, 1.0]) {
            b.alb.drawRadialGradient(g, startCenter: CGPoint(x: 128, y: 128), startRadius: 0, endCenter: CGPoint(x: 128, y: 128), endRadius: 118, options: [])
        }
    }

    private static func drawSmokePuff(_ b: Brush) {
        for (lx, ly, lr) in [(128.0, 128.0, 86.0), (92.0, 134.0, 62.0), (164.0, 134.0, 60.0)] {
            let cols = [b.rgba(0xFFFFFF, 0.42), b.rgba(0xFFFFFF, 0.14), b.rgba(0xFFFFFF, 0.0)] as CFArray
            if let g = CGGradient(colorsSpace: b.rgb, colors: cols, locations: [0, 0.55, 1]) {
                b.alb.drawRadialGradient(g, startCenter: CGPoint(x: lx, y: ly), startRadius: 0, endCenter: CGPoint(x: lx, y: ly), endRadius: lr, options: [])
            }
        }
    }
}
