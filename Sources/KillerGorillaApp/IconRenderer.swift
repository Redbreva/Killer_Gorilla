import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Renders the 1024px app icon directly from Art.swift (`KillerGorillaApp --icon <file.png>`).
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let S = CGFloat(size)
        let inset: CGFloat = 100
        let tile = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

        // Drop shadow outside squircle
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.55))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.05, 0.03, 0.05))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()

        // Sunset construction skyline backdrop
        Art.linear(ctx, shape, [Art.rgb(0.25, 0.25, 0.55), Art.rgb(0.66, 0.36, 0.52), Art.rgb(0.98, 0.62, 0.38)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.55, 1])

        // Distant skyline silhouettes with warm lit windows
        var rng = SplitMix(seed: 25)
        // A hazier row of towers further off
        ctx.setFillColor(Art.rgb(0.52, 0.28, 0.44))
        var far = SplitMix(seed: 7)
        for fx in stride(from: inset - 30, to: S - inset, by: 54) {
            ctx.fill(CGRect(x: fx, y: inset, width: 55, height: 250 + CGFloat(far.unit()) * 170))
        }
        for bx in stride(from: inset, to: S - inset, by: 68) {
            let bh = 220 + CGFloat(rng.unit()) * 250
            let bRect = CGRect(x: bx, y: inset, width: 62, height: bh)
            ctx.setFillColor(Art.rgb(0.27, 0.17, 0.36, 0.92))
            ctx.fill(bRect)
            for wy in stride(from: inset + 24, to: inset + bh - 24, by: 22) {
                for wx in stride(from: bx + 10, to: bx + 48, by: 16) where rng.unit() > 0.65 {
                    ctx.setFillColor(Art.rgb(1.0, 0.84, 0.48, 0.75))
                    ctx.fill(CGRect(x: wx, y: wy, width: 7, height: 11))
                }
            }
        }

        // Rising embers
        for _ in 0..<45 {
            let x = inset + CGFloat(rng.unit()) * tile.width
            let y = inset + CGFloat(rng.unit()) * tile.height
            Art.radial(ctx, [Art.rgb(1.0, 0.65, 0.22, 0.8), Art.rgb(1.0, 0.3, 0.05, 0)],
                       center: CGPoint(x: x, y: y), radius: 3 + CGFloat(rng.unit()) * 6)
        }

        // Crimson steel girder beams (no simplistic spheres/tubes!)
        func drawCrimsonGirder(center: CGPoint, length: CGFloat, angle: CGFloat, height h: CGFloat) {
            ctx.saveGState()
            ctx.translateBy(x: center.x, y: center.y)
            ctx.rotate(by: angle)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            let count = max(1, Int(ceil(length / (h * 4))))
            let segW = length / CGFloat(count)
            for i in 0..<count {
                ctx.saveGState()
                ctx.translateBy(x: -length / 2 + CGFloat(i) * segW, y: -h / 2)
                ctx.scaleBy(x: segW / 64, y: h / 16)
                Art.drawGirderTile(ctx)
                ctx.restoreGState()
            }
            ctx.setBlendMode(.sourceAtop)
            ctx.setFillColor(Art.rgb(0.92, 0.16, 0.20, 0.55))
            ctx.fill(CGRect(x: -length / 2, y: -h / 2, width: length, height: h))
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }

        drawCrimsonGirder(center: CGPoint(x: 520, y: 230), length: 880, angle: 0.07, height: 48)
        drawCrimsonGirder(center: CGPoint(x: 500, y: 508), length: 880, angle: -0.05, height: 48)
        drawCrimsonGirder(center: CGPoint(x: 745, y: 745), length: 240, angle: 0.0, height: 34)

        // Hero leaping from bottom beam
        Art.radial(ctx, [Art.rgb(1.0, 0.85, 0.45, 0.45), Art.rgb(1.0, 0.5, 0.1, 0)],
                   center: CGPoint(x: 710, y: 345), radius: 130)
        if let heroImg = Art.cgImage(named: "heroJump") {
            ctx.saveGState()
            ctx.interpolationQuality = .high
            ctx.translateBy(x: 710, y: 358)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(heroImg, in: CGRect(x: -102, y: -115, width: 204, height: 230))
            ctx.restoreGState()
        } else {
            ctx.saveGState()
            ctx.translateBy(x: 710, y: 266)
            ctx.scaleBy(x: -3.9, y: 3.9)
            ctx.translateBy(x: -24, y: -4)
            Art.drawHero(ctx, pose: .jump)
            ctx.restoreGState()
        }

        // Princess calling for help on upper platform
        Art.radial(ctx, [Art.rgb(1.0, 0.45, 0.78, 0.35), Art.rgb(1.0, 0.2, 0.5, 0)],
                   center: CGPoint(x: 745, y: 815), radius: 95)
        if let damselImg = Art.cgImage(named: "damsel1") {
            ctx.saveGState()
            ctx.interpolationQuality = .high
            ctx.draw(damselImg, in: CGRect(x: 745 - 66, y: 756, width: 132, height: 160))
            ctx.restoreGState()
        } else {
            ctx.saveGState()
            ctx.translateBy(x: 745, y: 760)
            ctx.scaleBy(x: 2.8, y: 2.8)
            ctx.translateBy(x: -22, y: -4)
            Art.drawDamsel(ctx, frame: 1)
            ctx.restoreGState()
        }

        // Tumbling barrel on lower beam
        ctx.saveGState()
        ctx.translateBy(x: 340, y: 280)
        ctx.rotate(by: -0.4)
        ctx.scaleBy(x: 3.4, y: 3.4)
        ctx.translateBy(x: -18, y: -18)
        Art.drawBarrelRoll(ctx, blue: false)
        ctx.restoreGState()

        // Killer Gorilla beating chest on upper girder!
        Art.radial(ctx, [Art.rgb(1.0, 0.38, 0.18, 0.45), Art.rgb(0.8, 0.1, 0.05, 0)],
                   center: CGPoint(x: 470, y: 710), radius: 220)
        if let kongImg = Art.cgImage(named: "gorillaChest0") {
            ctx.saveGState()
            ctx.interpolationQuality = .high
            ctx.draw(kongImg, in: CGRect(x: 470 - 205, y: 506, width: 410, height: 370))
            ctx.restoreGState()
        } else {
            ctx.saveGState()
            ctx.translateBy(x: 470, y: 515)
            ctx.scaleBy(x: 4.4, y: 4.4)
            ctx.translateBy(x: -50, y: -6)
            Art.drawGorilla(ctx, pose: .chest0)
            ctx.restoreGState()
        }

        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(1, 0.82, 0.6, 0.22), 5)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
