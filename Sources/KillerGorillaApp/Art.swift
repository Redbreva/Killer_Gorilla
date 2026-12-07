import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// High-resolution procedural vector art for KILLER GORILLA.
/// Drawn in y-up design coordinates and scaled smoothly into the 4K mip-mapped texture atlas.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    // MARK: - Core Graphics Helpers

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    static func path(_ pts: [(CGFloat, CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: CGPoint(x: f.0, y: f.1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        if close { p.closeSubpath() }
        return p
    }

    static func bezier(_ start: (CGFloat, CGFloat), _ segs: [(c1: (CGFloat, CGFloat), c2: (CGFloat, CGFloat), to: (CGFloat, CGFloat))],
                       close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: start.0, y: start.1))
        for s in segs {
            p.addCurve(to: CGPoint(x: s.to.0, y: s.to.1),
                       control1: CGPoint(x: s.c1.0, y: s.c1.1),
                       control2: CGPoint(x: s.c2.0, y: s.c2.1))
        }
        if close { p.closeSubpath() }
        return p
    }

    static func linear(_ ctx: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, locations: [CGFloat]? = nil) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    static func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat, locations: [CGFloat]? = nil,
                       clip: CGPath? = nil) {
        ctx.saveGState()
        if let clip { ctx.addPath(clip); ctx.clip() }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    static func stroke(_ ctx: CGContext, _ p: CGPath, _ c: CGColor, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func fill(_ ctx: CGContext, _ p: CGPath, _ c: CGColor) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(c)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func line(_ ctx: CGContext, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: CGColor, _ w: CGFloat) {
        stroke(ctx, path([a, b], close: false), c, w)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    static func hazard(_ ctx: CGContext, _ clip: CGPath, from x0: CGFloat, to x1: CGFloat, y0: CGFloat, y1: CGFloat,
                       width: CGFloat, a: CGColor, b: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        ctx.setFillColor(a)
        ctx.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        ctx.setFillColor(b)
        var x = x0 - (y1 - y0)
        while x < x1 {
            ctx.addPath(path([(x, y0), (x + width, y0), (x + width + (y1 - y0), y1), (x + (y1 - y0), y1)]))
            ctx.fillPath()
            x += width * 2
        }
        ctx.restoreGState()
    }

    static func rivets(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], r: CGFloat) {
        for p in pts {
            radial(ctx, [rgb(0.95, 0.96, 1.0), rgb(0.32, 0.34, 0.38)],
                   center: CGPoint(x: p.0 - r * 0.3, y: p.1 + r * 0.3), radius: r * 1.25,
                   clip: circle(p.0, p.1, r))
            stroke(ctx, circle(p.0, p.1, r), ink, max(0.35, r * 0.25))
        }
    }

    static func text(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, color: CGColor,
                     font: String = "AvenirNextCondensed-Heavy", kern: CGFloat = 0) {
        let f = CTFontCreateWithName(font as CFString, size, nil)
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): kern
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: p.x - CGFloat(w) / 2, y: p.y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    static let ink = rgb(0.05, 0.04, 0.05)

    // MARK: - Atlas Registration

    static func cgImage(named name: String) -> CGImage? {
        guard let b64 = SpriteBankData.hiResSpritesPNG[name],
              let data = Data(base64Encoded: b64) as CFData?,
              let src = CGImageSourceCreateWithData(data, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return img
    }

    private static func addHiRes(_ name: String, _ w: Int, _ h: Int, design: CGSize, add: Add,
                                 fallback: @escaping (CGContext) -> Void) {
        if let img = cgImage(named: name) {
            add(name, w, h, nil) { ctx in
                ctx.saveGState()
                ctx.interpolationQuality = .high
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                ctx.restoreGState()
            }
        } else {
            add(name, w, h, design, fallback)
        }
    }

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }

        // Killer Gorilla poses (PS5 3D CG sprite bank with procedural fallback)
        addHiRes("gorillaIdle",   384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .idle) }
        addHiRes("gorillaChest0", 384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .chest0) }
        addHiRes("gorillaChest1", 384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .chest1) }
        addHiRes("gorillaGrab",   384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .grab) }
        addHiRes("gorillaThrow",  384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .throwBarrel) }
        addHiRes("gorillaFall",   384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .fall) }
        addHiRes("gorillaKO",     384, 346, design: CGSize(width: 100, height: 90), add: add) { ctx in drawGorilla(ctx, pose: .ko) }
        add("gorillaEyeGlow", 320, 288, CGSize(width: 100, height: 90), drawGorillaEyeGlow)

        // Hero (Mario / Workman) poses (PS5 3D CG sprite bank with procedural fallback)
        addHiRes("heroIdle",       256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .idle) }
        addHiRes("heroWalk0",      256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .walk0) }
        addHiRes("heroWalk1",      256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .walk1) }
        addHiRes("heroJump",       256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .jump) }
        addHiRes("heroClimb0",     256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .climb0) }
        addHiRes("heroClimb1",     256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .climb1) }
        addHiRes("heroHit",        256, 288, design: CGSize(width: 48, height: 54), add: add) { ctx in drawHero(ctx, pose: .hit) }
        addHiRes("heroHammerUp",   320, 272, design: CGSize(width: 70, height: 60), add: add) { ctx in drawHeroHammer(ctx, down: false) }
        addHiRes("heroHammerDown", 320, 272, design: CGSize(width: 70, height: 60), add: add) { ctx in drawHeroHammer(ctx, down: true) }
        add("heroHammerArcGlow", 280, 240, CGSize(width: 70, height: 60), drawHammerArcGlow)

        // Damsel / Pauline & Callout (PS5 3D CG sprite bank with procedural fallback)
        addHiRes("damsel0", 224, 272, design: CGSize(width: 44, height: 54), add: add) { ctx in drawDamsel(ctx, frame: 0) }
        addHiRes("damsel1", 224, 272, design: CGSize(width: 44, height: 54), add: add) { ctx in drawDamsel(ctx, frame: 1) }
        add("helpCallout", 192, 88, CGSize(width: 64, height: 28), drawHelpCallout)

        // Stage Structures
        add("girderTile", 256, 64, CGSize(width: 64, height: 16), drawGirderTile)
        add("conveyorTile", 256, 64, CGSize(width: 64, height: 16), drawConveyorTile)
        add("conveyorRoller", 96, 96, CGSize(width: 24, height: 24), drawConveyorRoller)
        add("ladderSeg", 128, 128, CGSize(width: 32, height: 32), drawLadderSeg)
        add("ladderBrokenTop", 128, 96, CGSize(width: 32, height: 24), drawLadderBrokenTop)
        add("ladderBrokenBot", 128, 96, CGSize(width: 32, height: 24), drawLadderBrokenBot)
        add("elevatorDeck", 240, 64, CGSize(width: 60, height: 16), drawElevatorDeck)
        add("pulleyWheel", 112, 112, CGSize(width: 28, height: 28), drawPulleyWheel)

        // Oil Drum, Foundry Furnace & Stacks
        add("oilDrum", 192, 224, CGSize(width: 48, height: 56), drawOilDrum)
        add("furnace", 224, 224, CGSize(width: 56, height: 56), drawFurnace)
        add("furnaceGlow", 224, 224, CGSize(width: 56, height: 56), drawFurnaceGlow)
        add("oilFlame0", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawFlameCluster(ctx, frame: 0) }
        add("oilFlame1", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawFlameCluster(ctx, frame: 1) }
        add("barrelStack", 192, 192, CGSize(width: 48, height: 48), drawBarrelStack)

        // Barrels & Enemies
        add("barrelRoll", 144, 144, CGSize(width: 36, height: 36)) { ctx in drawBarrelRoll(ctx, blue: false) }
        add("barrelDrop", 160, 128, CGSize(width: 40, height: 32)) { ctx in drawBarrelDrop(ctx, blue: false) }
        add("barrelBlueRoll", 144, 144, CGSize(width: 36, height: 36)) { ctx in drawBarrelRoll(ctx, blue: true) }
        add("barrelBlueDrop", 160, 128, CGSize(width: 40, height: 32)) { ctx in drawBarrelDrop(ctx, blue: true) }
        add("barrelBlueGlow", 144, 144, CGSize(width: 36, height: 36), drawBarrelBlueGlow)
        add("fireball0", 160, 176, CGSize(width: 40, height: 44)) { ctx in drawFireball(ctx, frame: 0) }
        add("fireball1", 160, 176, CGSize(width: 40, height: 44)) { ctx in drawFireball(ctx, frame: 1) }
        add("fireballGlow", 160, 176, CGSize(width: 40, height: 44), drawFireballGlow)
        add("springOpen", 144, 160, CGSize(width: 36, height: 40)) { ctx in drawSpring(ctx, compressed: false) }
        add("springComp", 144, 160, CGSize(width: 36, height: 40)) { ctx in drawSpring(ctx, compressed: true) }
        add("pieTub", 160, 112, CGSize(width: 40, height: 28), drawPieTub)

        // Pickups & Rivets
        add("hammer", 144, 144, CGSize(width: 36, height: 36), drawHammerItem)
        add("hammerGlow", 144, 144, CGSize(width: 36, height: 36), drawHammerGlow)
        add("rivet", 112, 112, CGSize(width: 28, height: 28), drawRivet)
        add("rivetGlow", 112, 112, CGSize(width: 28, height: 28), drawRivetGlow)
        add("purse", 128, 128, CGSize(width: 32, height: 32), drawPurse)
        add("parasol", 144, 144, CGSize(width: 36, height: 36), drawParasol)
        add("hat", 144, 112, CGSize(width: 36, height: 28), drawHat)

        // FX & UI
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        for i in 0..<4 { add("debris\(i)", 64, 64, CGSize(width: 20, height: 20)) { ctx in drawDebris(ctx, seed: i) } }
        add("bolt", 128, 32, CGSize(width: 4, height: 1), drawBolt)
        add("vignetteBar", 64, 16, nil, drawVignetteBar)
        add("reticle", 64, 64, CGSize(width: 32, height: 32), drawReticle)

        // Title Logo
        add("logo", 1200, 280, CGSize(width: 1200, height: 280), drawLogo)

        // Authentic 1981 Arcade / BBC Micro 8-bit sprites (used in BBC MICRO & ARCADE CRT)
        registerRetro(add)
    }

    // MARK: - Killer Gorilla

    enum GorillaPose { case idle, chest0, chest1, grab, throwBarrel, fall, ko }

    static func drawGorilla(_ ctx: CGContext, pose: GorillaPose) {
        if pose == .fall || pose == .ko {
            ctx.saveGState()
            ctx.translateBy(x: 50, y: 44)
            ctx.scaleBy(x: 1, y: -1)
            ctx.translateBy(x: -50, y: -44)
        }

        let furDeep = rgb(0.09, 0.05, 0.04)
        let furDark = rgb(0.17, 0.09, 0.06)
        let furMid  = rgb(0.34, 0.18, 0.12)
        let furLit  = rgb(0.56, 0.32, 0.20)
        let furRim  = rgb(0.74, 0.48, 0.34)
        let mantleSilver = rgb(0.52, 0.45, 0.43)
        let skinDeep = rgb(0.11, 0.07, 0.07)
        let skinDark = rgb(0.20, 0.13, 0.12)
        let skinMid  = rgb(0.39, 0.26, 0.22)
        let skinLit  = rgb(0.58, 0.40, 0.33)
        let skinSpec = rgb(0.72, 0.54, 0.46)

        func drawFurStrands(in region: CGRect, count: Int, dir: CGPoint, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            ctx.saveGState()
            for _ in 0..<count {
                let x = region.minX + CGFloat(rng.unit()) * region.width
                let y = region.minY + CGFloat(rng.unit()) * region.height
                let len = 3.0 + CGFloat(rng.unit()) * 4.5
                let isLight = rng.unit() > 0.48
                let c = isLight ? rgb(0.68, 0.44, 0.30, 0.34) : rgb(0.07, 0.03, 0.02, 0.38)
                line(ctx, (x, y), (x + dir.x * len, y + dir.y * len), c, 0.85)
            }
            ctx.restoreGState()
        }

        // Back / far arm (before torso)
        switch pose {
        case .grab:
            let armR = bezier((62, 56), [
                ((78, 52), (84, 34), (75, 20)),
                ((72, 14), (62, 13), (58, 20)),
                ((64, 30), (62, 42), (56, 48))
            ])
            linear(ctx, armR, [furLit, furMid, furDark], CGPoint(x: 78, y: 50), CGPoint(x: 60, y: 18))
            stroke(ctx, armR, ink, 1.6)
        case .throwBarrel:
            let rearArm = bezier((34, 58), [
                ((16, 63), (8, 50), (13, 33)),
                ((15, 26), (24, 28), (27, 37)),
                ((27, 45), (32, 50), (38, 50))
            ])
            linear(ctx, rearArm, [furMid, furDark, furDeep], CGPoint(x: 16, y: 58), CGPoint(x: 24, y: 32))
            stroke(ctx, rearArm, ink, 1.6)
        default:
            break
        }

        // Squatting muscular thighs, calves & gripping feet
        let legSpread: CGFloat = pose == .fall ? 16 : 0
        for side in [-1.0 as CGFloat, 1.0] {
            let cx: CGFloat = 50 + side * (22 + legSpread * 0.4)
            let thigh = bezier((50 + side * 11, 35), [
                ((cx + side * 16, 35), (cx + side * 18, 18), (cx + side * 7, 10)),
                ((cx - side * 5, 8), (cx - side * 11, 13), (cx - side * 8, 22)),
                ((50 + side * 4, 23), (50 + side * 6, 30), (50 + side * 11, 35))
            ])
            linear(ctx, thigh, [furLit, furMid, furDark, furDeep],
                   CGPoint(x: cx - side * 2, y: 35), CGPoint(x: cx + side * 4, y: 9))
            ctx.saveGState()
            ctx.addPath(thigh); ctx.clip()
            drawFurStrands(in: CGRect(x: cx - 14, y: 10, width: 28, height: 24), count: 22,
                           dir: CGPoint(x: side * 0.4, y: -0.9), seed: UInt64(side > 0 ? 11 : 12))
            ctx.restoreGState()
            stroke(ctx, thigh, ink, 1.6)

            // Gripping dark-skinned foot & articulated splayed toes
            let fx = cx + side * 2
            let foot = bezier((fx - 11, 8), [
                ((fx - 12, 14), (fx + 11, 15), (fx + 13, 8)),
                ((fx + 11, 4.5), (fx - 9, 4.5), (fx - 11, 8))
            ])
            linear(ctx, foot, [skinLit, skinMid, skinDark], CGPoint(x: fx, y: 14), CGPoint(x: fx, y: 4.5))
            stroke(ctx, foot, ink, 1.4)
            for t in -2...2 {
                let tx = fx + CGFloat(t) * 3.8
                fill(ctx, ellipse(tx, 6.2, 1.5, 1.1), skinLit)
                stroke(ctx, ellipse(tx, 6.2, 1.5, 1.1), ink, 0.85)
            }
        }

        // Broad silverback muscular torso with textured fur contour
        let lean: CGFloat = pose == .throwBarrel ? 5 : (pose == .grab ? -4 : 0)
        let torso = bezier((22 + lean, 48), [
            ((15 + lean, 67), (32 + lean, 79), (50 + lean, 78)),
            ((68 + lean, 79), (85 + lean, 67), (78 + lean, 48)),
            ((75 + lean, 33), (66 + lean, 23), (50 + lean, 23)),
            ((34 + lean, 23), (25 + lean, 33), (22 + lean, 48))
        ])
        linear(ctx, torso, [mantleSilver, furLit, furMid, furDark],
               CGPoint(x: 50 + lean, y: 79), CGPoint(x: 50 + lean, y: 23), locations: [0, 0.28, 0.65, 1])
        ctx.saveGState()
        ctx.addPath(torso); ctx.clip()
        drawFurStrands(in: CGRect(x: 20 + lean, y: 25, width: 60, height: 52), count: 55,
                       dir: CGPoint(x: 0.0, y: -1.0), seed: 202)
        // Trapezius highlight shoulders
        radial(ctx, [rgb(0.84, 0.72, 0.68, 0.28), rgb(0.5, 0.4, 0.4, 0)],
               center: CGPoint(x: 34 + lean, y: 72), radius: 18)
        radial(ctx, [rgb(0.84, 0.72, 0.68, 0.28), rgb(0.5, 0.4, 0.4, 0)],
               center: CGPoint(x: 66 + lean, y: 72), radius: 18)
        ctx.restoreGState()
        stroke(ctx, torso, ink, 1.8)

        // Sculpted bare leathery pectoral chest + abdominal muscles
        let chest = bezier((30 + lean, 50), [
            ((30 + lean, 61), (47 + lean, 60), (50 + lean, 55)),
            ((53 + lean, 60), (70 + lean, 61), (70 + lean, 50)),
            ((68 + lean, 35), (61 + lean, 26), (50 + lean, 26)),
            ((39 + lean, 26), (32 + lean, 35), (30 + lean, 50))
        ])
        linear(ctx, chest, [skinLit, skinMid, skinDark], CGPoint(x: 50 + lean, y: 61), CGPoint(x: 50 + lean, y: 26))
        ctx.saveGState()
        ctx.addPath(chest); ctx.clip()
        radial(ctx, [rgb(skinSpec.components![0], skinSpec.components![1], skinSpec.components![2], 0.45), rgb(0.3, 0.2, 0.18, 0)],
               center: CGPoint(x: 41 + lean, y: 54), radius: 12)
        radial(ctx, [rgb(skinSpec.components![0], skinSpec.components![1], skinSpec.components![2], 0.45), rgb(0.3, 0.2, 0.18, 0)],
               center: CGPoint(x: 59 + lean, y: 54), radius: 12)
        ctx.restoreGState()
        stroke(ctx, chest, ink, 1.3)
        let pecs = bezier((32 + lean, 45), [
            ((39 + lean, 42), (47 + lean, 44), (50 + lean, 51)),
            ((53 + lean, 44), (61 + lean, 42), (68 + lean, 45))
        ], close: false)
        stroke(ctx, pecs, skinDeep, 1.5)
        line(ctx, (50 + lean, 52), (50 + lean, 28), rgb(0.11, 0.06, 0.06, 0.72), 1.15)
        for abY in [39.0 as CGFloat, 33.5] {
            let ab = bezier((40 + lean, abY), [((45 + lean, abY - 1.5), (55 + lean, abY - 1.5), (60 + lean, abY))], close: false)
            stroke(ctx, ab, rgb(0.12, 0.07, 0.06, 0.55), 1.0)
        }

        // Sagittal crested skull & ears
        let hx = 50 + lean, hy: CGFloat = 69
        for s in [-1.0 as CGFloat, 1.0] {
            fill(ctx, ellipse(hx + s * 13.5, hy + 1, 2.8, 3.8), skinMid)
            stroke(ctx, ellipse(hx + s * 13.5, hy + 1, 2.8, 3.8), ink, 1.2)
            fill(ctx, ellipse(hx + s * 13.3, hy + 1, 1.3, 2.1), skinDeep)
        }
        let skull = bezier((hx - 14, hy - 3), [
            ((hx - 16, hy + 10), (hx - 9, hy + 17), (hx - 4, hy + 17)),
            ((hx - 1, hy + 20.5), (hx + 1, hy + 20.5), (hx + 4, hy + 17)),
            ((hx + 9, hy + 17), (hx + 16, hy + 10), (hx + 14, hy - 3)),
            ((hx + 11, hy - 12.5), (hx - 11, hy - 12.5), (hx - 14, hy - 3))
        ])
        linear(ctx, skull, [mantleSilver, furLit, furMid, furDark],
               CGPoint(x: hx, y: hy + 20), CGPoint(x: hx, y: hy - 12), locations: [0, 0.25, 0.65, 1])
        stroke(ctx, skull, ink, 1.6)

        // Realistic leathery gorilla face mask, heavy brow, nose bridge & furrowed jaw
        let face = bezier((hx - 11.2, hy - 1), [
            ((hx - 11.2, hy + 7.2), (hx - 4, hy + 8.5), (hx, hy + 5.5)),
            ((hx + 4, hy + 8.5), (hx + 11.2, hy + 7.2), (hx + 11.2, hy - 1)),
            ((hx + 10.2, hy - 11.5), (hx - 10.2, hy - 11.5), (hx - 11.2, hy - 1))
        ])
        linear(ctx, face, [skinLit, skinMid, skinDark, skinDeep], CGPoint(x: hx, y: hy + 8), CGPoint(x: hx, y: hy - 11.5))
        stroke(ctx, face, ink, 1.2)

        // Heavy overhanging supraorbital brow ridge + glare shadow
        let brow = path([(hx - 10.5, hy + 3.2), (hx - 3.2, hy + 1.1), (hx, hy + 2.8), (hx + 3.2, hy + 1.1), (hx + 10.5, hy + 3.2),
                         (hx + 8.8, hy + 6.2), (hx, hy + 4.8), (hx - 8.8, hy + 6.2)])
        linear(ctx, brow, [skinLit, skinDark, skinDeep], CGPoint(x: hx, y: hy + 6), CGPoint(x: hx, y: hy + 1))
        stroke(ctx, brow, ink, 0.9)

        // Eyes with realistic iris/sclera/catchlight (or X when KO'd)
        if pose == .ko {
            for s in [-1.0 as CGFloat, 1.0] {
                let ex = hx + s * 4.5, ey = hy + 1.3
                line(ctx, (ex - 2.2, ey - 1.8), (ex + 2.2, ey + 1.8), rgb(1, 0.9, 0.4), 1.4)
                line(ctx, (ex - 2.2, ey + 1.8), (ex + 2.2, ey - 1.8), rgb(1, 0.9, 0.4), 1.4)
            }
        } else {
            for s in [-1.0 as CGFloat, 1.0] {
                let ex = hx + s * 4.6, ey = hy + 0.9
                fill(ctx, ellipse(ex, ey, 2.8, 1.8), rgb(0.05, 0.02, 0.02))
                fill(ctx, ellipse(ex, ey, 2.2, 1.3), rgb(0.95, 0.92, 0.85))
                fill(ctx, circle(ex, ey, 1.25), rgb(0.85, 0.46, 0.06))
                fill(ctx, circle(ex, ey, 0.65), rgb(0.05, 0.02, 0.02))
                fill(ctx, circle(ex - 0.5, ey + 0.45, 0.45), rgb(1, 1, 1))
            }
        }

        // Broad sculpted muzzle & nostrils
        let muzzle = ellipse(hx, hy - 2.5, 5.8, 2.5)
        linear(ctx, muzzle, [skinSpec, skinMid, skinDark], CGPoint(x: hx, y: hy), CGPoint(x: hx, y: hy - 5))
        stroke(ctx, ellipse(hx - 2.3, hy - 2.4, 1.4, 1.0), ink, 0.9)
        fill(ctx, ellipse(hx - 2.3, hy - 2.4, 1.1, 0.8), rgb(0.06, 0.03, 0.03))
        stroke(ctx, ellipse(hx + 2.3, hy - 2.4, 1.4, 1.0), ink, 0.9)
        fill(ctx, ellipse(hx + 2.3, hy - 2.4, 1.1, 0.8), rgb(0.06, 0.03, 0.03))

        // Snarling jaw & articulated fangs
        let roar = (pose == .chest0 || pose == .chest1 || pose == .throwBarrel || pose == .fall)
        if roar {
            let mouth = ellipse(hx, hy - 7.1, 7.2, 3.6)
            fill(ctx, mouth, rgb(0.24, 0.04, 0.05))
            fill(ctx, ellipse(hx, hy - 8.9, 4.4, 1.6), rgb(0.75, 0.24, 0.26))
            stroke(ctx, mouth, ink, 1.2)
            for tx in [-5.0, -2.2, 0.0, 2.2, 5.0] as [CGFloat] {
                let fh: CGFloat = abs(tx) > 3.5 ? 3.0 : 1.5
                fill(ctx, path([(hx + tx - 1.0, hy - 4.4), (hx + tx + 1.0, hy - 4.4), (hx + tx, hy - 4.4 - fh)]), rgb(0.98, 0.96, 0.88))
                fill(ctx, path([(hx + tx - 0.85, hy - 9.8), (hx + tx + 0.85, hy - 9.8), (hx + tx, hy - 9.8 + fh * 0.8)]), rgb(0.98, 0.96, 0.88))
            }
        } else {
            let mouth = path([(hx - 6.5, hy - 6.6), (hx, hy - 5.2), (hx + 6.5, hy - 6.6), (hx + 4, hy - 8.7), (hx - 4, hy - 8.7)])
            fill(ctx, mouth, rgb(0.14, 0.05, 0.05))
            stroke(ctx, mouth, ink, 1.1)
            for tx in [-4.5 as CGFloat, 4.5] {
                fill(ctx, path([(hx + tx - 1.0, hy - 6.3), (hx + tx + 1.0, hy - 6.3), (hx + tx, hy - 8.1)]), rgb(0.96, 0.94, 0.86))
            }
        }

        // Foreground Muscular Furred Arms & Articulated Hands
        func drawForeArm(shoulder: (CGFloat, CGFloat), elbow: (CGFloat, CGFloat), fist: (CGFloat, CGFloat), fistR: CGFloat = 7.6) {
            let sx = shoulder.0, sy = shoulder.1
            let ex = elbow.0, ey = elbow.1
            let fx = fist.0, fy = fist.1
            let skel = CGMutablePath()
            skel.move(to: CGPoint(x: sx, y: sy))
            skel.addQuadCurve(to: CGPoint(x: fx, y: fy), control: CGPoint(x: ex, y: ey))
            let p = skel.copy(strokingWithWidth: 14.5, lineCap: .round, lineJoin: .round, miterLimit: 2)

            linear(ctx, p, [furRim, furLit, furMid, furDark],
                   CGPoint(x: sx, y: sy + 8), CGPoint(x: fx, y: fy - 6))
            ctx.saveGState()
            ctx.addPath(p); ctx.clip()
            drawFurStrands(in: p.boundingBox, count: 24,
                           dir: CGPoint(x: (fx - sx) * 0.03, y: (fy - sy) * 0.03),
                           seed: UInt64(abs(Int(sx * 17 + fy))))
            ctx.restoreGState()
            stroke(ctx, p, ink, 1.7)

            let inward: CGFloat = fist.0 >= 50 ? -1 : 1
            let kn = bezier((fist.0 - fistR, fist.1 - fistR * 0.2), [
                ((fist.0 - fistR * 1.05, fist.1 + fistR * 0.78), (fist.0 - fistR * 0.35, fist.1 + fistR * 1.05), (fist.0, fist.1 + fistR * 0.98)),
                ((fist.0 + fistR * 0.45, fist.1 + fistR * 1.05), (fist.0 + fistR * 1.05, fist.1 + fistR * 0.72), (fist.0 + fistR, fist.1 - fistR * 0.15)),
                ((fist.0 + fistR * 0.85, fist.1 - fistR * 0.92), (fist.0 - fistR * 0.85, fist.1 - fistR * 0.92), (fist.0 - fistR, fist.1 - fistR * 0.2))
            ])
            linear(ctx, kn, [skinLit, skinMid, skinDark],
                   CGPoint(x: fist.0 - 3, y: fist.1 + fistR), CGPoint(x: fist.0 + 3, y: fist.1 - fistR))
            stroke(ctx, kn, ink, 1.45)
            for k in [-0.46 as CGFloat, 0.0, 0.46] {
                let fx = fist.0 + k * fistR
                line(ctx, (fx, fist.1 + fistR * 0.72), (fx, fist.1 + fistR * 0.04), ink, 0.95)
            }
            let thumb = ellipse(fist.0 + inward * fistR * 0.58, fist.1 - fistR * 0.38, fistR * 0.42, fistR * 0.32)
            linear(ctx, thumb, [skinLit, skinMid],
                   CGPoint(x: fist.0 + inward * fistR * 0.5, y: fist.1),
                   CGPoint(x: fist.0 + inward * fistR * 0.5, y: fist.1 - fistR * 0.7))
            stroke(ctx, thumb, ink, 1.0)
        }

        switch pose {
        case .idle:
            drawForeArm(shoulder: (26, 56), elbow: (12, 34), fist: (18, 12))
            drawForeArm(shoulder: (74, 56), elbow: (88, 34), fist: (82, 12))
        case .chest0:
            drawForeArm(shoulder: (26, 56), elbow: (14, 42), fist: (41, 44), fistR: 7)
            drawForeArm(shoulder: (74, 56), elbow: (90, 62), fist: (82, 74), fistR: 7)
        case .chest1:
            drawForeArm(shoulder: (74, 56), elbow: (86, 42), fist: (59, 44), fistR: 7)
            drawForeArm(shoulder: (26, 56), elbow: (10, 62), fist: (18, 74), fistR: 7)
        case .grab:
            ctx.saveGState()
            ctx.translateBy(x: 11, y: 12)
            ctx.scaleBy(x: 0.72, y: 0.72)
            drawBarrelDrop(ctx, blue: false)
            ctx.restoreGState()
            drawForeArm(shoulder: (26, 54), elbow: (14, 34), fist: (24, 24), fistR: 7)
        case .throwBarrel:
            drawForeArm(shoulder: (76, 58), elbow: (92, 54), fist: (90, 38), fistR: 8)
        case .fall, .ko:
            drawForeArm(shoulder: (26, 56), elbow: (8, 66), fist: (16, 80), fistR: 7)
            drawForeArm(shoulder: (74, 56), elbow: (92, 66), fist: (84, 80), fistR: 7)
        }

        if pose == .fall || pose == .ko {
            ctx.restoreGState()
            if pose == .ko {
                for i in 0..<3 {
                    let sx = 34 + CGFloat(i) * 16, sy = 76 + sin(CGFloat(i) * 1.4) * 5
                    fill(ctx, circle(sx, sy, 3.2), rgb(1.0, 0.9, 0.25))
                    stroke(ctx, circle(sx, sy, 3.2), ink, 0.9)
                }
            }
        }
    }

    static func drawGorillaEyeGlow(_ ctx: CGContext) {
        for s in [-1.0 as CGFloat, 1.0] {
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 0.9, 0.5, 0)], center: CGPoint(x: 50 + s * 4.6, y: 70), radius: 7)
        }
    }

    // MARK: - Hero (Ironworker)

    enum HeroPose { case idle, walk0, walk1, jump, climb0, climb1, hit }

    static func drawHero(_ ctx: CGContext, pose: HeroPose) {
        if pose == .climb0 || pose == .climb1 {
            drawHeroClimb(ctx, alt: pose == .climb1)
            return
        }
        drawHeroSide(ctx, pose: pose, withHammer: false, hammerDown: false)
    }

    static func drawHeroHammer(_ ctx: CGContext, down: Bool) {
        ctx.saveGState()
        // Center hero horizontally around x=26 in 70x60 design space
        ctx.translateBy(x: 2, y: 0)
        drawHeroSide(ctx, pose: down ? .walk1 : .walk0, withHammer: true, hammerDown: down)
        ctx.restoreGState()
    }

    private static func drawHeroSide(_ ctx: CGContext, pose: HeroPose, withHammer: Bool, hammerDown: Bool) {
        let capHi    = rgb(1.00, 0.38, 0.30)
        let capRed   = rgb(0.88, 0.14, 0.13)
        let capDark  = rgb(0.46, 0.06, 0.06)
        let shirtLit = rgb(0.95, 0.24, 0.18)
        let shirtDark = rgb(0.54, 0.08, 0.08)
        let denimHi  = rgb(0.36, 0.58, 0.96)
        let denimLit = rgb(0.24, 0.44, 0.84)
        let denimDark = rgb(0.11, 0.19, 0.42)
        let skinHi   = rgb(1.00, 0.83, 0.68)
        let skin     = rgb(0.95, 0.72, 0.54)
        let skinShade = rgb(0.72, 0.48, 0.33)
        let gloveLit = rgb(0.98, 0.98, 1.00)
        let gloveShade = rgb(0.72, 0.75, 0.82)
        let bootLit  = rgb(0.48, 0.28, 0.14)
        let bootBrown = rgb(0.32, 0.17, 0.08)
        let bootDark = rgb(0.14, 0.07, 0.03)
        let hairDark = rgb(0.22, 0.11, 0.06)
        let hairLit  = rgb(0.38, 0.20, 0.10)

        let bob: CGFloat = (pose == .walk0 || pose == .jump) ? 1.5 : (pose == .hit ? -2 : 0)
        let tilt: CGFloat = pose == .hit ? -0.35 : 0
        if tilt != 0 {
            ctx.saveGState()
            ctx.translateBy(x: 24, y: 20)
            ctx.rotate(by: tilt)
            ctx.translateBy(x: -24, y: -20)
        }

        // Back arm + glove (unless dual-wielding hammer)
        if !withHammer {
            let bArmPts: [(CGFloat, CGFloat)]
            let bFist: (CGFloat, CGFloat)
            switch pose {
            case .walk0: bArmPts = [(21, 31 + bob), (14, 24 + bob), (17, 21 + bob), (24, 28 + bob)]; bFist = (15.5, 22.0 + bob)
            case .walk1: bArmPts = [(21, 31 + bob), (29, 25 + bob), (32, 27 + bob), (25, 32 + bob)]; bFist = (31.0, 26.2 + bob)
            case .jump:  bArmPts = [(21, 32 + bob), (12, 27 + bob), (14, 24 + bob), (22, 28 + bob)]; bFist = (13.0, 25.0 + bob)
            default:     bArmPts = [(20, 31 + bob), (15, 22 + bob), (18, 20 + bob), (23, 28 + bob)]; bFist = (16.2, 20.5 + bob)
            }
            fill(ctx, path(bArmPts), shirtDark)
            stroke(ctx, path(bArmPts), ink, 1.05)
            fill(ctx, circle(bFist.0, bFist.1, 2.3), gloveShade)
            stroke(ctx, circle(bFist.0, bFist.1, 2.3), ink, 0.9)
        }

        // Tailored denim legs & stitched leather work boots (feet planted around y = 4)
        func drawLeg(hip: (CGFloat, CGFloat), foot: (CGFloat, CGFloat), shade: Bool) {
            let leg = path([(hip.0 - 4.2, hip.1), (hip.0 + 4.2, hip.1), (foot.0 + 3.6, foot.1 + 4.2), (foot.0 - 3.6, foot.1 + 4.2)])
            linear(ctx, leg, shade ? [denimDark, rgb(0.07, 0.12, 0.28)] : [denimHi, denimLit, denimDark],
                   CGPoint(x: hip.0 - 2, y: hip.1), CGPoint(x: foot.0 + 3, y: foot.1 + 4))
            stroke(ctx, leg, ink, 1.15)
            // Denim pant cuff & gold stitch
            line(ctx, (foot.0 - 3.2, foot.1 + 5.2), (foot.0 + 3.2, foot.1 + 5.2), rgb(0.88, 0.72, 0.30, 0.65), 0.7)
            let boot = bezier((foot.0 - 3.6, foot.1 + 0.8), [
                ((foot.0 - 4.0, foot.1 + 4.8), (foot.0 - 1.0, foot.1 + 5.8), (foot.0 + 2.2, foot.1 + 5.2)),
                ((foot.0 + 5.6, foot.1 + 4.8), (foot.0 + 6.4, foot.1 + 2.4), (foot.0 + 5.6, foot.1 + 0.6)),
                ((foot.0 + 3.0, foot.1 + 0.1), (foot.0 - 1.5, foot.1 + 0.1), (foot.0 - 3.6, foot.1 + 0.8))
            ])
            linear(ctx, boot, shade ? [bootBrown, bootDark] : [bootLit, bootBrown, bootDark],
                   CGPoint(x: foot.0, y: foot.1 + 5.5), CGPoint(x: foot.0 + 2, y: foot.1))
            stroke(ctx, boot, ink, 1.15)
            // Molded rubber lug sole
            line(ctx, (foot.0 - 3.2, foot.1 + 0.6), (foot.0 + 5.3, foot.1 + 0.6), rgb(0.08, 0.05, 0.04), 1.35)
        }

        switch pose {
        case .walk0:
            drawLeg(hip: (22, 20 + bob), foot: (15, 5), shade: true)
            drawLeg(hip: (25, 20 + bob), foot: (31, 4), shade: false)
        case .walk1:
            drawLeg(hip: (25, 20 + bob), foot: (17, 4), shade: true)
            drawLeg(hip: (22, 20 + bob), foot: (28, 5), shade: false)
        case .jump:
            drawLeg(hip: (21, 22 + bob), foot: (13, 10), shade: true)
            drawLeg(hip: (26, 22 + bob), foot: (32, 9), shade: false)
        default:
            drawLeg(hip: (20, 20 + bob), foot: (19, 4), shade: true)
            drawLeg(hip: (26, 20 + bob), foot: (27, 4), shade: false)
        }

        // Athletic torso: tailored crimson cotton work shirt + denim overalls bib
        let torso = bezier((16.8, 21 + bob), [
            ((15.8, 31 + bob), (19, 36.2 + bob), (24, 36.2 + bob)),
            ((29, 36.2 + bob), (32.2, 31 + bob), (31.2, 21 + bob)),
            ((29, 18 + bob), (19, 18 + bob), (16.8, 21 + bob))
        ])
        linear(ctx, torso, [shirtLit, capRed, shirtDark], CGPoint(x: 19, y: 36 + bob), CGPoint(x: 29, y: 19 + bob))
        stroke(ctx, torso, ink, 1.25)

        let overalls = path([(17.8, 29.5 + bob), (21.6, 29.5 + bob), (21.6, 34.4 + bob), (25.2, 34.4 + bob), (25.2, 28.4 + bob),
                             (30.4, 28.4 + bob), (31.2, 18.8 + bob), (16.8, 18.8 + bob)])
        linear(ctx, overalls, [denimHi, denimLit, denimDark], CGPoint(x: 20, y: 34 + bob), CGPoint(x: 29, y: 19 + bob))
        stroke(ctx, overalls, ink, 1.15)
        // Overall pocket stitch & specular brass button
        line(ctx, (19, 25 + bob), (28, 25 + bob), rgb(0.90, 0.74, 0.28, 0.55), 0.7)
        radial(ctx, [rgb(1, 0.98, 0.78), rgb(0.95, 0.72, 0.14), rgb(0.55, 0.36, 0.04)],
               center: CGPoint(x: 23.0, y: 29.1 + bob), radius: 1.8, clip: circle(23.5, 28.6 + bob, 1.35))
        stroke(ctx, circle(23.5, 28.6 + bob, 1.35), ink, 0.55)

        // Realistic sculpted head, ear, sideburn, expressive iris & mustache
        let head = bezier((17.0, 41.2 + bob), [
            ((16.8, 46.8 + bob), (20.8, 48.6 + bob), (25.0, 48.2 + bob)),
            ((29.5, 47.8 + bob), (31.6, 44.2 + bob), (31.2, 39.2 + bob)),
            ((30.8, 35.6 + bob), (27.6, 34.2 + bob), (24.0, 34.4 + bob)),
            ((20.0, 34.6 + bob), (17.2, 37.2 + bob), (17.0, 41.2 + bob))
        ])
        linear(ctx, head, [skinHi, skin, skinShade], CGPoint(x: 22, y: 47 + bob), CGPoint(x: 28, y: 34.5 + bob))
        stroke(ctx, head, ink, 1.2)
        // Rosy cheek warmth
        radial(ctx, [rgb(0.95, 0.42, 0.35, 0.32), rgb(0.95, 0.42, 0.35, 0)],
               center: CGPoint(x: 26.2, y: 39.2 + bob), radius: 3.4)
        // Ear & hair/sideburn
        fill(ctx, ellipse(18.6, 40.4 + bob, 1.8, 2.5), skin)
        stroke(ctx, ellipse(18.6, 40.4 + bob, 1.8, 2.5), ink, 0.9)
        let hair = bezier((16.8, 42.5 + bob), [
            ((15.4, 41.2 + bob), (15.6, 37.6 + bob), (17.6, 37.2 + bob)),
            ((18.6, 38.0 + bob), (18.4, 41.0 + bob), (20.0, 42.6 + bob)),
            ((18.6, 43.2 + bob), (17.4, 43.0 + bob), (16.8, 42.5 + bob))
        ])
        linear(ctx, hair, [hairLit, hairDark], CGPoint(x: 17, y: 43 + bob), CGPoint(x: 17, y: 37 + bob))
        stroke(ctx, hair, ink, 0.85)
        // Sideburn beside ear
        fill(ctx, rect(19.8, 38.8 + bob, 1.8, 3.6, r: 0.7), hairDark)

        // Sculpted nose & textured scalloped mustache
        let nose = ellipse(31.1, 40.4 + bob, 2.6, 2.2)
        linear(ctx, nose, [skinHi, skin, skinShade], CGPoint(x: 30.6, y: 41.8 + bob), CGPoint(x: 32.0, y: 38.5 + bob))
        stroke(ctx, nose, ink, 1.05)

        let stache = bezier((24.6, 37.8 + bob), [
            ((26.2, 39.4 + bob), (29.2, 39.5 + bob), (32.3, 37.8 + bob)),
            ((32.5, 36.2 + bob), (30.6, 35.8 + bob), (29.6, 36.7 + bob)),
            ((28.6, 35.7 + bob), (27.2, 35.8 + bob), (26.4, 36.6 + bob)),
            ((25.5, 36.0 + bob), (24.4, 36.6 + bob), (24.6, 37.8 + bob))
        ])
        linear(ctx, stache, [hairLit, hairDark], CGPoint(x: 28, y: 39.4 + bob), CGPoint(x: 28, y: 36 + bob))
        stroke(ctx, stache, ink, 0.9)

        // Expressive eye (sclera, cobalt iris, pupil, specular glint, eyebrow)
        fill(ctx, ellipse(27.5, 42.5 + bob, 1.35, 1.75), rgb(0.98, 0.99, 1.0))
        stroke(ctx, ellipse(27.5, 42.5 + bob, 1.35, 1.75), ink, 0.65)
        fill(ctx, ellipse(27.8, 42.4 + bob, 0.85, 1.2), rgb(0.14, 0.44, 0.92))
        fill(ctx, circle(27.9, 42.4 + bob, 0.52), ink)
        fill(ctx, circle(27.5, 43.0 + bob, 0.35), rgb(1, 1, 1))
        line(ctx, (25.6, 44.6 + bob), (28.8, 44.3 + bob), hairDark, 1.0)

        // Tailored Workman Cap with visor shadow, stitch seam & emblem
        line(ctx, (23.6, 44.1 + bob), (31.0, 43.5 + bob), rgb(0.12, 0.04, 0.04, 0.32), 1.4) // brim cast shadow
        let dome = bezier((16.2, 44.2 + bob), [((17.0, 52.0 + bob), (29.5, 52.0 + bob), (31.4, 44.2 + bob)),
                                               ((26.2, 43.1 + bob), (19.8, 43.4 + bob), (16.2, 44.2 + bob))])
        linear(ctx, dome, [capHi, capRed, capDark], CGPoint(x: 21, y: 51.5 + bob), CGPoint(x: 27, y: 43 + bob))
        stroke(ctx, dome, ink, 1.25)
        // Panel seam curve
        let seam = bezier((21.5, 51.0 + bob), [((23.0, 48.0 + bob), (23.2, 45.5 + bob), (22.8, 43.6 + bob))], close: false)
        stroke(ctx, seam, rgb(0.42, 0.05, 0.05, 0.5), 0.7)
        let visor = bezier((23.8, 44.3 + bob), [((28.4, 45.3 + bob), (34.4, 44.3 + bob), (35.8, 42.4 + bob)),
                                              ((31.2, 42.1 + bob), (26.2, 42.8 + bob), (23.8, 44.3 + bob))])
        linear(ctx, visor, [capRed, capDark], CGPoint(x: 29, y: 45 + bob), CGPoint(x: 30, y: 42 + bob))
        stroke(ctx, visor, ink, 1.15)
        fill(ctx, circle(26.2, 47.0 + bob, 1.85), rgb(1, 0.98, 0.95))
        stroke(ctx, circle(26.2, 47.0 + bob, 1.85), ink, 0.55)
        fill(ctx, circle(26.2, 47.0 + bob, 0.9), capRed)

        // Foreground Arm + White Work Glove (or Sledgehammer Swing)
        if withHammer {
            if hammerDown {
                let arm = path([(21, 32 + bob), (33, 29 + bob), (33, 24 + bob), (20, 27 + bob)])
                linear(ctx, arm, [shirtLit, shirtDark], CGPoint(x: 24, y: 32 + bob), CGPoint(x: 24, y: 24 + bob))
                stroke(ctx, arm, ink, 1.2)
                fill(ctx, circle(34, 26.5 + bob, 3.0), gloveLit)
                stroke(ctx, circle(34, 26.5 + bob, 3.0), ink, 1.05)
                let handle = rect(33, 25 + bob, 18, 3.2, r: 1.2)
                linear(ctx, handle, [rgb(0.85, 0.62, 0.32), rgb(0.45, 0.28, 0.12)], CGPoint(x: 40, y: 29 + bob), CGPoint(x: 40, y: 24 + bob))
                stroke(ctx, handle, ink, 1.1)
                let headR = rect(47, 17 + bob, 11, 17, r: 2.5)
                linear(ctx, headR, [rgb(0.84, 0.87, 0.94), rgb(0.44, 0.48, 0.56), rgb(0.20, 0.23, 0.30)],
                       CGPoint(x: 48, y: 34 + bob), CGPoint(x: 56, y: 18 + bob))
                stroke(ctx, headR, ink, 1.35)
                line(ctx, (49, 32 + bob), (56, 32 + bob), rgb(1, 0.95, 0.78, 0.85), 1.4)
            } else {
                let arm = path([(21, 32 + bob), (25, 44 + bob), (29, 43 + bob), (25, 30 + bob)])
                linear(ctx, arm, [shirtLit, shirtDark], CGPoint(x: 21, y: 40 + bob), CGPoint(x: 28, y: 32 + bob))
                stroke(ctx, arm, ink, 1.2)
                fill(ctx, circle(27, 45 + bob, 2.9), gloveLit)
                stroke(ctx, circle(27, 45 + bob, 2.9), ink, 1.05)
                let handle = rect(25.2, 44 + bob, 3.4, 10, r: 1.2)
                linear(ctx, handle, [rgb(0.85, 0.62, 0.32), rgb(0.45, 0.28, 0.12)], CGPoint(x: 25, y: 48 + bob), CGPoint(x: 29, y: 48 + bob))
                stroke(ctx, handle, ink, 1.0)
                let headR = rect(18, 49 + bob, 18, 9, r: 2.4)
                linear(ctx, headR, [rgb(0.86, 0.89, 0.95), rgb(0.45, 0.49, 0.56), rgb(0.22, 0.25, 0.32)],
                       CGPoint(x: 22, y: 58 + bob), CGPoint(x: 32, y: 49 + bob))
                stroke(ctx, headR, ink, 1.3)
            }
        } else {
            let fArm: [(CGFloat, CGFloat)]
            let fist: (CGFloat, CGFloat)
            switch pose {
            case .walk0: fArm = [(22, 31 + bob), (30, 26 + bob), (32, 29 + bob), (24, 34 + bob)]; fist = (32, 27.5 + bob)
            case .walk1: fArm = [(22, 31 + bob), (15, 25 + bob), (17, 22 + bob), (24, 28 + bob)]; fist = (16, 23.5 + bob)
            case .jump:  fArm = [(23, 30 + bob), (32, 34 + bob), (37, 45 + bob), (33, 46 + bob), (29, 36 + bob), (22, 33 + bob)]; fist = (36.5, 46.5 + bob)
            default:     fArm = [(21, 31 + bob), (27, 22 + bob), (30, 23 + bob), (24, 32 + bob)]; fist = (28.5, 22 + bob)
            }
            let ap = path(fArm)
            linear(ctx, ap, [shirtLit, capRed, shirtDark], CGPoint(x: 22, y: 34 + bob), CGPoint(x: fist.0, y: fist.1))
            stroke(ctx, ap, ink, 1.2)
            let glove = circle(fist.0, fist.1, 2.75)
            linear(ctx, glove, [gloveLit, gloveShade], CGPoint(x: fist.0 - 1, y: fist.1 + 1.5), CGPoint(x: fist.0 + 1.5, y: fist.1 - 1.5))
            stroke(ctx, glove, ink, 1.05)
        }

        if tilt != 0 { ctx.restoreGState() }
    }

    static func drawHammerArcGlow(_ ctx: CGContext) {
        let arc = CGMutablePath()
        arc.addArc(center: CGPoint(x: 36, y: 28), radius: 22, startAngle: 1.1, endAngle: -0.25, clockwise: true)
        stroke(ctx, arc, rgb(1.0, 0.85, 0.25, 0.95), 6.0)
        stroke(ctx, arc, rgb(1.0, 0.98, 0.85, 1.0), 2.5)
    }

    private static func drawHeroClimb(_ ctx: CGContext, alt: Bool) {
        let capRed = rgb(0.92, 0.18, 0.16)
        let capDark = rgb(0.55, 0.08, 0.08)
        let shirtRed = rgb(0.84, 0.18, 0.15)
        let denimLit = rgb(0.28, 0.48, 0.88)
        let denimDark = rgb(0.13, 0.22, 0.48)
        let bootBrown = rgb(0.36, 0.20, 0.10)

        let lFootY: CGFloat = alt ? 4 : 8
        let rFootY: CGFloat = alt ? 8 : 4
        let lHandY: CGFloat = alt ? 41 : 33
        let rHandY: CGFloat = alt ? 33 : 41

        // Arms gripping ladder rails with white work gloves
        for (ax, ay, sx) in [(13.5 as CGFloat, lHandY, 17.5 as CGFloat), (34.5, rHandY, 30.5)] {
            let ap = path([(sx, 32), (ax - 1.5, ay), (ax + 1.5, ay), (sx + (ax > 24 ? -2 : 2), 28)])
            linear(ctx, ap, [shirtRed, capDark], CGPoint(x: ax, y: ay), CGPoint(x: sx, y: 28))
            stroke(ctx, ap, ink, 1.2)
            fill(ctx, circle(ax, ay, 2.5), rgb(0.96, 0.97, 1.0))
            stroke(ctx, circle(ax, ay, 2.5), ink, 1.0)
        }

        // Legs & boots
        for (lx, fy) in [(19.5 as CGFloat, lFootY), (28.5, rFootY)] {
            let lp = rect(lx - 3.3, fy + 3, 6.6, 17 - (fy - 4) * 0.5, r: 2)
            linear(ctx, lp, [denimLit, denimDark], CGPoint(x: lx, y: 20), CGPoint(x: lx, y: fy + 3))
            stroke(ctx, lp, ink, 1.2)
            let bp = rect(lx - 3.6, fy, 7.2, 5, r: 1.8)
            fill(ctx, bp, bootBrown)
            stroke(ctx, bp, ink, 1.1)
        }

        // Back of shirt & denim overall straps (X pattern!)
        let shirt = rect(16, 20, 16, 15, r: 4)
        linear(ctx, shirt, [shirtRed, capDark], CGPoint(x: 24, y: 35), CGPoint(x: 24, y: 20))
        stroke(ctx, shirt, ink, 1.3)
        let pants = rect(16.5, 17, 15, 9, r: 2)
        linear(ctx, pants, [denimLit, denimDark], CGPoint(x: 24, y: 26), CGPoint(x: 24, y: 17))
        stroke(ctx, pants, ink, 1.2)
        line(ctx, (19, 25), (29, 34), denimLit, 2.8)
        line(ctx, (29, 25), (19, 34), denimLit, 2.8)
        line(ctx, (19, 25), (29, 34), ink, 0.8)
        line(ctx, (29, 25), (19, 34), ink, 0.8)

        // Back of head & red cap
        fill(ctx, circle(24, 40, 6.8), rgb(0.26, 0.14, 0.08))
        stroke(ctx, circle(24, 40, 6.8), ink, 1.2)
        let cap = bezier((17, 41), [((18, 49), (30, 49), (31, 41)), ((27, 40), (21, 40), (17, 41))])
        linear(ctx, cap, [rgb(1, 0.34, 0.28), capRed, capDark], CGPoint(x: 24, y: 48), CGPoint(x: 24, y: 40))
        stroke(ctx, cap, ink, 1.3)
    }

    // MARK: - Damsel / Pauline

    static func drawDamsel(_ ctx: CGContext, frame: Int) {
        let dressHi   = rgb(1.00, 0.62, 0.84)
        let dressLit  = rgb(1.00, 0.36, 0.66)
        let dressMid  = rgb(0.84, 0.14, 0.46)
        let dressDark = rgb(0.42, 0.05, 0.22)
        let hairHi    = rgb(1.00, 0.90, 0.56)
        let hairLit   = rgb(0.96, 0.74, 0.30)
        let hairDark  = rgb(0.58, 0.34, 0.08)
        let skinHi    = rgb(1.00, 0.88, 0.78)
        let skin      = rgb(0.98, 0.78, 0.64)
        let skinShade = rgb(0.80, 0.56, 0.44)

        let bob: CGFloat = frame == 1 ? 1.5 : 0
        // Slender legs & strappy pink heels
        for sx in [18.5 as CGFloat, 25.5] {
            let shoe = bezier((sx - 2.3, 4), [((sx - 2.4, 8), (sx + 2.4, 8), (sx + 2.3, 4)), ((sx + 1.5, 3.2), (sx - 1.5, 3.2), (sx - 2.3, 4))])
            linear(ctx, shoe, [dressLit, dressDark], CGPoint(x: sx, y: 8), CGPoint(x: sx, y: 3.5))
            stroke(ctx, shoe, ink, 0.95)
            let calf = rect(sx - 1.75, 7.5, 3.5, 7.5)
            linear(ctx, calf, [skinHi, skin, skinShade], CGPoint(x: sx - 1.5, y: 12), CGPoint(x: sx + 1.5, y: 10))
        }

        // Voluminous wavy golden-blonde hair silhouette behind shoulders
        let hairBack = bezier((13.0, 31 + bob), [
            ((10.5, 44 + bob), (17, 52 + bob), (22, 51 + bob)),
            ((27, 52 + bob), (33.5, 44 + bob), (31.0, 31 + bob)),
            ((28.5, 29 + bob), (26.0, 31 + bob), (22, 31.5 + bob)),
            ((18.0, 31 + bob), (15.5, 29 + bob), (13.0, 31 + bob))
        ])
        linear(ctx, hairBack, [hairHi, hairLit, hairDark], CGPoint(x: 18, y: 51 + bob), CGPoint(x: 26, y: 31 + bob))
        stroke(ctx, hairBack, ink, 1.15)
        for s in [-1.0 as CGFloat, 1.0] {
            let lock = bezier((22 + s * 6, 46 + bob), [((22 + s * 9, 41 + bob), (22 + s * 7.5, 36 + bob), (22 + s * 8.2, 32 + bob))], close: false)
            stroke(ctx, lock, hairHi, 1.0)
        }

        // Multi-pleated satin rose-pink evening skirt
        let skirt = bezier((17.8, 28 + bob), [
            ((13.8, 18 + bob), (10.5, 13 + bob), (10.8, 11.8 + bob)),
            ((18, 9.8 + bob), (26, 9.8 + bob), (33.2, 11.8 + bob)),
            ((33.5, 13 + bob), (30.2, 18 + bob), (26.2, 28 + bob))
        ])
        linear(ctx, skirt, [dressHi, dressLit, dressMid, dressDark],
               CGPoint(x: 17, y: 27 + bob), CGPoint(x: 29, y: 11 + bob))
        ctx.saveGState()
        ctx.addPath(skirt); ctx.clip()
        for px in stride(from: -1.0 as CGFloat, through: 1.0, by: 0.4) {
            line(ctx, (22 + px * 3.8, 27 + bob), (22 + px * 9.5, 11 + bob),
                 px < 0 ? rgb(1, 0.72, 0.88, 0.42) : rgb(0.32, 0.03, 0.16, 0.45), 1.15)
        }
        ctx.restoreGState()
        stroke(ctx, skirt, ink, 1.2)

        // Tailored white silk waist belt & bow knot
        fill(ctx, rect(17.3, 26.2 + bob, 9.4, 2.6, r: 1.1), rgb(1, 0.97, 0.99))
        stroke(ctx, rect(17.3, 26.2 + bob, 9.4, 2.6, r: 1.1), ink, 0.75)

        // Satin fitted bodice
        let bodice = path([(16.8, 36.2 + bob), (27.2, 36.2 + bob), (26.2, 28.2 + bob), (17.8, 28.2 + bob)])
        linear(ctx, bodice, [dressHi, dressLit, dressMid], CGPoint(x: 19, y: 36 + bob), CGPoint(x: 26, y: 28 + bob))
        stroke(ctx, bodice, ink, 1.15)

        // Slender articulated waving arms + hands
        let lY: CGFloat = (frame == 1 ? 45 : 39) + bob
        let rY: CGFloat = (frame == 0 ? 44 : 38) + bob
        for (sx, ex, ey) in [(17.0 as CGFloat, 10.0 as CGFloat, lY), (27.0, 34.0, rY)] {
            line(ctx, (sx, 34 + bob), (ex, ey), ink, 3.8)
            line(ctx, (sx, 34 + bob), (ex, ey), skin, 2.7)
            line(ctx, (sx, 34.6 + bob), (ex, ey + 0.5), skinHi, 0.9)
            fill(ctx, circle(ex, ey, 1.9), skin)
            stroke(ctx, circle(ex, ey, 1.9), ink, 0.7)
        }

        // Neck, sculpted face, cobalt eyes, rosy cheeks & pearl earrings
        fill(ctx, rect(20.6, 35.5 + bob, 2.8, 3.0), skinShade)
        let face = ellipse(22, 41.2 + bob, 5.4, 5.8)
        linear(ctx, face, [skinHi, skin, skinShade], CGPoint(x: 20, y: 45 + bob), CGPoint(x: 25, y: 36 + bob))
        stroke(ctx, face, ink, 1.05)
        radial(ctx, [rgb(0.98, 0.45, 0.58, 0.30), rgb(0.98, 0.45, 0.58, 0)],
               center: CGPoint(x: 18.8, y: 40 + bob), radius: 2.0)
        radial(ctx, [rgb(0.98, 0.45, 0.58, 0.30), rgb(0.98, 0.45, 0.58, 0)],
               center: CGPoint(x: 25.2, y: 40 + bob), radius: 2.0)
        // Pearl stud earrings
        fill(ctx, circle(16.6, 40.2 + bob, 0.95), rgb(1, 0.98, 0.92))
        fill(ctx, circle(27.4, 40.2 + bob, 0.95), rgb(1, 0.98, 0.92))
        // Expressive eyes + lashes + lipstick smile
        for ex in [19.9 as CGFloat, 24.1] {
            fill(ctx, ellipse(ex, 41.8 + bob, 1.1, 1.25), rgb(1, 1, 1))
            fill(ctx, circle(ex, 41.7 + bob, 0.72), rgb(0.16, 0.48, 0.94))
            fill(ctx, circle(ex, 41.7 + bob, 0.35), ink)
            fill(ctx, circle(ex - 0.25, 42.1 + bob, 0.22), rgb(1, 1, 1))
            line(ctx, (ex - 1.1, 42.8 + bob), (ex + 1.1, 42.8 + bob), ink, 0.65)
        }
        line(ctx, (20.4, 38.4 + bob), (23.6, 38.4 + bob), dressMid, 1.2)
        // Glossy front bangs framing forehead
        let bangs = bezier((16.4, 43.2 + bob), [((19, 48.5 + bob), (26.2, 47.6 + bob), (27.6, 42.6 + bob)),
                                              ((24, 44.8 + bob), (20, 44.8 + bob), (16.4, 43.2 + bob))])
        linear(ctx, bangs, [hairHi, hairLit], CGPoint(x: 20, y: 48 + bob), CGPoint(x: 24, y: 43 + bob))
        stroke(ctx, bangs, ink, 0.85)
    }

    static func drawHelpCallout(_ ctx: CGContext) {
        let p = bezier((10, 6), [
            ((4, 6), (2, 10), (2, 15)),
            ((2, 22), (6, 26), (12, 26)),
            ((54, 26), (54, 26), (54, 26)),
            ((60, 26), (62, 22), (62, 15)),
            ((62, 10), (58, 6), (52, 6)),
            ((22, 6), (18, 1), (12, 2))
        ])
        linear(ctx, p, [rgb(1, 0.96, 0.85), rgb(0.95, 0.82, 0.45)], CGPoint(x: 32, y: 26), CGPoint(x: 32, y: 2))
        stroke(ctx, p, ink, 1.8)
        text(ctx, "HELP!", at: CGPoint(x: 32, y: 9.5), size: 15, color: rgb(0.85, 0.08, 0.14), kern: 1.0)
    }

    // MARK: - Stage Structures

    static func drawGirderTile(_ ctx: CGContext) {
        // Neutral bright-silver/steel I-beam tile so sprite tinting colours each stage vividly
        let topFlange = rect(0, 12.2, 64, 3.6)
        linear(ctx, topFlange, [rgb(1, 1, 1), rgb(0.75, 0.78, 0.84)], CGPoint(x: 0, y: 15.8), CGPoint(x: 0, y: 12.2))

        let botFlange = rect(0, 0.2, 64, 3.3)
        linear(ctx, botFlange, [rgb(0.68, 0.70, 0.76), rgb(0.40, 0.42, 0.48)], CGPoint(x: 0, y: 3.5), CGPoint(x: 0, y: 0.2))

        // Recessed shadow web
        fill(ctx, rect(0, 3.5, 64, 8.7), rgb(0.24, 0.25, 0.30))

        // Warren-truss diagonal struts + specular edge
        for x0 in [0.0 as CGFloat, 16, 32, 48] {
            let s1 = path([(x0, 3.5), (x0 + 3.2, 3.5), (x0 + 11.2, 12.2), (x0 + 8.0, 12.2)])
            fill(ctx, s1, rgb(0.68, 0.71, 0.78))
            stroke(ctx, s1, ink, 0.5)
            let s2 = path([(x0 + 8.0, 12.2), (x0 + 11.2, 12.2), (x0 + 16.0, 3.5), (x0 + 12.8, 3.5)])
            fill(ctx, s2, rgb(0.48, 0.50, 0.56))
            stroke(ctx, s2, ink, 0.5)
        }
        line(ctx, (0, 15.4), (64, 15.4), rgb(1, 1, 1, 0.9), 0.9)
        line(ctx, (0, 12.2), (64, 12.2), ink, 0.7)
        line(ctx, (0, 3.5), (64, 3.5), ink, 0.7)
        line(ctx, (0, 0.4), (64, 0.4), ink, 0.8)
        rivets(ctx, [(8, 14), (24, 14), (40, 14), (56, 14), (16, 1.8), (48, 1.8)], r: 0.9)
    }

    static func drawConveyorTile(_ ctx: CGContext) {
        let track = rect(0, 1.5, 64, 13, r: 2)
        linear(ctx, track, [rgb(0.55, 0.58, 0.65), rgb(0.22, 0.24, 0.29), rgb(0.40, 0.42, 0.48)],
               CGPoint(x: 0, y: 14.5), CGPoint(x: 0, y: 1.5))
        stroke(ctx, track, ink, 0.9)
        // Raised chevron tread lugs
        for x in stride(from: 2 as CGFloat, to: 64, by: 8) {
            fill(ctx, rect(x, 13.8, 4.5, 2.0, r: 0.6), rgb(0.88, 0.90, 0.96))
            stroke(ctx, rect(x, 13.8, 4.5, 2.0, r: 0.6), ink, 0.5)
            fill(ctx, rect(x + 2, 5.0, 3.5, 6.0, r: 0.8), rgb(0.75, 0.56, 0.20, 0.75))
        }
        rivets(ctx, [(8, 8), (24, 8), (40, 8), (56, 8)], r: 1.3)
    }

    static func drawConveyorRoller(_ ctx: CGContext) {
        let p = circle(12, 12, 10.5)
        linear(ctx, p, [rgb(0.82, 0.85, 0.90), rgb(0.28, 0.30, 0.35)], CGPoint(x: 6, y: 18), CGPoint(x: 18, y: 6))
        stroke(ctx, p, ink, 1.2)
        for k in 0..<4 {
            let a = CGFloat(k) * .pi / 4
            line(ctx, (12 - cos(a) * 8, 12 - sin(a) * 8), (12 + cos(a) * 8, 12 + sin(a) * 8), ink, 1.0)
        }
        fill(ctx, circle(12, 12, 3.2), rgb(0.95, 0.72, 0.22))
        stroke(ctx, circle(12, 12, 3.2), ink, 1.0)
    }

    static func drawLadderSeg(_ ctx: CGContext) {
        for rx in [4.0 as CGFloat, 25.0] {
            let rail = rect(rx, 0, 3.2, 32)
            linear(ctx, rail, [rgb(0.92, 0.95, 1.0), rgb(0.45, 0.50, 0.58)], CGPoint(x: rx, y: 0), CGPoint(x: rx + 3.2, y: 0))
            stroke(ctx, rail, ink, 0.6)
        }
        for ry in [4.0 as CGFloat, 14.5, 25.0] {
            let rung = rect(6.2, ry, 19.6, 3.2, r: 1.0)
            linear(ctx, rung, [rgb(1, 1, 1), rgb(0.55, 0.60, 0.68)], CGPoint(x: 16, y: ry + 3.2), CGPoint(x: 16, y: ry))
            stroke(ctx, rung, ink, 0.7)
        }
    }

    static func drawLadderBrokenTop(_ ctx: CGContext) {
        for rx in [4.0 as CGFloat, 25.0] {
            let h: CGFloat = rx < 10 ? 19 : 16
            let rail = path([(rx, 24), (rx + 3.2, 24), (rx + 3.2, 24 - h), (rx + 1.4, 24 - h - 2.4), (rx, 24 - h)])
            linear(ctx, rail, [rgb(0.9, 0.94, 1.0), rgb(0.45, 0.5, 0.58)], CGPoint(x: rx, y: 24), CGPoint(x: rx + 3, y: 6))
            stroke(ctx, rail, ink, 0.7)
        }
        let rung = rect(6.2, 16, 19.6, 3.2, r: 1.0)
        linear(ctx, rung, [rgb(1, 1, 1), rgb(0.55, 0.60, 0.68)], CGPoint(x: 16, y: 19), CGPoint(x: 16, y: 16))
        stroke(ctx, rung, ink, 0.7)
    }

    static func drawLadderBrokenBot(_ ctx: CGContext) {
        for rx in [4.0 as CGFloat, 25.0] {
            let h: CGFloat = rx < 10 ? 16 : 19
            let rail = path([(rx, 0), (rx + 3.2, 0), (rx + 3.2, h), (rx + 1.5, h + 2.4), (rx, h)])
            linear(ctx, rail, [rgb(0.9, 0.94, 1.0), rgb(0.45, 0.5, 0.58)], CGPoint(x: rx, y: h), CGPoint(x: rx + 3, y: 0))
            stroke(ctx, rail, ink, 0.7)
        }
        let rung = rect(6.2, 5, 19.6, 3.2, r: 1.0)
        linear(ctx, rung, [rgb(1, 1, 1), rgb(0.55, 0.60, 0.68)], CGPoint(x: 16, y: 8), CGPoint(x: 16, y: 5))
        stroke(ctx, rung, ink, 0.7)
    }

    static func drawElevatorDeck(_ ctx: CGContext) {
        let deck = rect(1, 2, 58, 12, r: 2.5)
        hazard(ctx, deck, from: 1, to: 59, y0: 2, y1: 14, width: 6, a: rgb(0.96, 0.68, 0.12), b: rgb(0.14, 0.14, 0.16))
        fill(ctx, rect(1, 9.5, 58, 4.5, r: 1), rgb(0.86, 0.88, 0.94))
        line(ctx, (2, 13.5), (58, 13.5), rgb(1, 1, 1), 1.0)
        stroke(ctx, deck, ink, 1.2)
        rivets(ctx, [(6, 5.5), (30, 5.5), (54, 5.5)], r: 1.4)
    }

    static func drawPulleyWheel(_ ctx: CGContext) {
        let rim = circle(14, 14, 11.5)
        linear(ctx, rim, [rgb(0.85, 0.88, 0.94), rgb(0.28, 0.30, 0.36)], CGPoint(x: 8, y: 22), CGPoint(x: 20, y: 6))
        stroke(ctx, rim, ink, 1.3)
        fill(ctx, circle(14, 14, 6.5), rgb(0.18, 0.20, 0.24))
        stroke(ctx, circle(14, 14, 6.5), ink, 1.0)
        fill(ctx, circle(14, 14, 2.5), rgb(0.95, 0.76, 0.24))
        stroke(ctx, circle(14, 14, 2.5), ink, 0.8)
    }

    // MARK: - Oil Drum, Furnace & Stacks

    static func drawOilDrum(_ ctx: CGContext) {
        let body = rect(6, 2, 36, 48, r: 4)
        linear(ctx, body, [rgb(0.14, 0.24, 0.56), rgb(0.28, 0.48, 0.88), rgb(0.10, 0.16, 0.40)],
               CGPoint(x: 6, y: 26), CGPoint(x: 42, y: 26), locations: [0, 0.32, 1])
        stroke(ctx, body, ink, 1.6)
        // Corrugated steel hoops
        for hy in [14.0 as CGFloat, 34.0, 47.0] {
            let hoop = rect(5, hy, 38, 3.2, r: 1.4)
            linear(ctx, hoop, [rgb(0.65, 0.74, 0.96), rgb(0.18, 0.28, 0.58)], CGPoint(x: 5, y: hy + 3), CGPoint(x: 43, y: hy))
            stroke(ctx, hoop, ink, 1.0)
        }
        // Stencil band + "OIL"
        fill(ctx, rect(9, 20, 30, 11, r: 1.5), rgb(0.92, 0.62, 0.14))
        stroke(ctx, rect(9, 20, 30, 11, r: 1.5), ink, 0.9)
        text(ctx, "OIL", at: CGPoint(x: 24, y: 21.5), size: 10.5, color: ink, kern: 0.8)
    }

    static func drawFurnace(_ ctx: CGContext) {
        let shell = bezier((6, 2), [((6, 40), (14, 50), (28, 50)), ((42, 50), (50, 40), (50, 2))])
        linear(ctx, shell, [rgb(0.45, 0.42, 0.44), rgb(0.20, 0.18, 0.22), rgb(0.10, 0.09, 0.12)],
               CGPoint(x: 12, y: 46), CGPoint(x: 44, y: 6))
        stroke(ctx, shell, ink, 1.8)
        // Glowing furnace hearth grate
        let hearth = rect(14, 6, 28, 22, r: 6)
        linear(ctx, hearth, [rgb(1.0, 0.92, 0.45), rgb(1.0, 0.42, 0.08), rgb(0.45, 0.08, 0.04)],
               CGPoint(x: 28, y: 8), CGPoint(x: 28, y: 28))
        stroke(ctx, hearth, ink, 1.4)
        for gx in [20.0 as CGFloat, 28.0, 36.0] {
            line(ctx, (gx, 6), (gx, 27), rgb(0.12, 0.08, 0.08), 2.2)
        }
        rivets(ctx, [(12, 34), (28, 44), (44, 34)], r: 1.6)
    }

    static func drawFurnaceGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.82, 0.32, 1), rgb(1, 0.32, 0.04, 0)], center: CGPoint(x: 28, y: 17), radius: 22)
    }

    static func drawFlameCluster(_ ctx: CGContext, frame: Int) {
        let shift: CGFloat = frame == 1 ? 3 : -3
        let outer = bezier((8, 4), [
            ((4, 16), (10 + shift, 28), (20 - shift * 0.5, 38)),
            ((28 + shift, 26), (36, 16), (32, 4)),
            ((24, 2), (16, 2), (8, 4))
        ])
        linear(ctx, outer, [rgb(1, 0.92, 0.35), rgb(1, 0.42, 0.06), rgb(0.85, 0.12, 0.02)],
               CGPoint(x: 20, y: 6), CGPoint(x: 20, y: 38))
        stroke(ctx, outer, rgb(0.45, 0.08, 0.02, 0.8), 1.0)
        let core = bezier((14, 5), [((12, 14), (17 - shift * 0.5, 22), (20 + shift * 0.4, 29)),
                                    ((24, 21), (28, 13), (26, 5))])
        fill(ctx, core, rgb(1.0, 0.96, 0.72))
    }

    static func drawBarrelStack(_ ctx: CGContext) {
        func upright(_ x: CGFloat, _ y: CGFloat) {
            let b = rect(x, y, 20, 23, r: 3)
            linear(ctx, b, [rgb(0.62, 0.38, 0.18), rgb(0.46, 0.25, 0.10), rgb(0.28, 0.14, 0.05)],
                   CGPoint(x: x, y: y + 12), CGPoint(x: x + 20, y: y + 12))
            stroke(ctx, b, ink, 1.3)
            for sx in [x + 6, x + 10, x + 14] { line(ctx, (sx, y + 1), (sx, y + 22), rgb(0.22, 0.10, 0.04, 0.6), 0.7) }
            fill(ctx, rect(x - 0.5, y + 4.5, 21, 2.5), rgb(0.24, 0.26, 0.30))
            fill(ctx, rect(x - 0.5, y + 15.5, 21, 2.5), rgb(0.24, 0.26, 0.30))
        }
        upright(3, 2); upright(25, 2); upright(3, 24); upright(25, 24)
    }

    // MARK: - Barrels, Fireballs, Springs & Pie Tubs

    static func drawBarrelRoll(_ ctx: CGContext, blue: Bool) {
        let c = CGPoint(x: 18, y: 18)
        let outer = circle(18, 18, 15)
        if blue {
            linear(ctx, outer, [rgb(0.45, 0.78, 1.0), rgb(0.18, 0.42, 0.85), rgb(0.08, 0.16, 0.42)],
                   CGPoint(x: 8, y: 28), CGPoint(x: 28, y: 8))
        } else {
            linear(ctx, outer, [rgb(0.84, 0.54, 0.26), rgb(0.58, 0.32, 0.13), rgb(0.32, 0.16, 0.06)],
                   CGPoint(x: 8, y: 28), CGPoint(x: 28, y: 8))
        }
        stroke(ctx, outer, ink, 1.6)
        // Concentric iron rim & plank grooves so rotation reads clearly
        stroke(ctx, circle(18, 18, 11.5), rgb(0.16, 0.18, 0.22), 2.4)
        for dy in [-6.0 as CGFloat, 0, 6.0] {
            line(ctx, (7, 18 + dy), (29, 18 + dy), rgb(0.14, 0.07, 0.03, 0.55), 0.9)
        }
        // Bung plug / off-center rivet cluster so spin is crisp
        fill(ctx, circle(c.x + 5, c.y + 4, 2.4), blue ? rgb(0.65, 0.96, 1.0) : rgb(0.22, 0.12, 0.06))
        stroke(ctx, circle(c.x + 5, c.y + 4, 2.4), ink, 0.8)
        fill(ctx, circle(c.x - 5, c.y - 4, 1.8), rgb(0.82, 0.85, 0.90))
        stroke(ctx, circle(c.x - 5, c.y - 4, 1.8), ink, 0.7)
    }

    static func drawBarrelDrop(_ ctx: CGContext, blue: Bool) {
        let drum = bezier((6, 5), [((2, 11), (2, 21), (6, 27)), ((14, 30), (26, 30), (34, 27)),
                                   ((38, 21), (38, 11), (34, 5)), ((26, 2), (14, 2), (6, 5))])
        if blue {
            linear(ctx, drum, [rgb(0.45, 0.80, 1.0), rgb(0.18, 0.42, 0.86), rgb(0.08, 0.16, 0.42)],
                   CGPoint(x: 20, y: 30), CGPoint(x: 20, y: 2))
        } else {
            linear(ctx, drum, [rgb(0.86, 0.56, 0.26), rgb(0.58, 0.32, 0.12), rgb(0.32, 0.16, 0.06)],
                   CGPoint(x: 20, y: 30), CGPoint(x: 20, y: 2))
        }
        stroke(ctx, drum, ink, 1.6)
        for rx in [11.0 as CGFloat, 26.5] {
            fill(ctx, rect(rx, 2.5, 2.8, 27, r: 1), rgb(0.22, 0.24, 0.28))
            stroke(ctx, rect(rx, 2.5, 2.8, 27, r: 1), ink, 0.8)
        }
        line(ctx, (7, 16), (33, 16), rgb(0.12, 0.06, 0.02, 0.5), 1.0)
    }

    static func drawBarrelBlueGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(0.35, 0.88, 1.0, 0.95), rgb(0.1, 0.45, 1.0, 0)], center: CGPoint(x: 18, y: 18), radius: 17)
    }

    static func drawFireball(_ ctx: CGContext, frame: Int) {
        let sway: CGFloat = frame == 1 ? 3.5 : -3.5
        let flame = bezier((9, 6), [
            ((4, 15), (6 + sway, 28), (12 - sway * 0.4, 37)),
            ((16, 31), (18 + sway * 0.5, 41), (22, 42)),
            ((25 - sway * 0.5, 33), (32 + sway * 0.4, 36), (33, 25)),
            ((36, 16), (34, 8), (28, 5)),
            ((22, 3), (15, 3), (9, 6))
        ])
        linear(ctx, flame, [rgb(1.0, 0.95, 0.35), rgb(1.0, 0.44, 0.08), rgb(0.84, 0.12, 0.04)],
               CGPoint(x: 20, y: 6), CGPoint(x: 20, y: 40))
        stroke(ctx, flame, rgb(0.30, 0.04, 0.02), 1.4)

        // Glowing core + fierce cartoon-arcade eyes
        fill(ctx, ellipse(20, 14, 9, 8.5), rgb(1.0, 0.88, 0.35))
        for s in [-1.0 as CGFloat, 1.0] {
            let ex = 20 + s * 4.2, ey: CGFloat = 15.5
            fill(ctx, ellipse(ex, ey, 2.6, 3.0), rgb(1, 1, 1))
            stroke(ctx, ellipse(ex, ey, 2.6, 3.0), ink, 0.9)
            fill(ctx, circle(ex + s * 0.4, ey - 0.3, 1.3), ink)
            line(ctx, (ex - 2.6, ey + 3.2 - s * 1.2), (ex + 2.6, ey + 2.0 + s * 1.2), ink, 1.3)
        }
    }

    static func drawFireballGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1.0, 0.85, 0.32, 0.95), rgb(1.0, 0.30, 0.05, 0)], center: CGPoint(x: 20, y: 18), radius: 20)
    }

    static func drawSpring(_ ctx: CGContext, compressed: Bool) {
        let topY: CGFloat = compressed ? 22 : 35
        let botY: CGFloat = 5
        // Tempered steel zigzag coils
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 11, y: botY + 2))
        let turns = 4
        for i in 0...turns {
            let frac = CGFloat(i) / CGFloat(turns)
            let y = botY + 2 + (topY - botY - 4) * frac
            p.addLine(to: CGPoint(x: i % 2 == 0 ? 27 : 9, y: y))
        }
        stroke(ctx, p, ink, 5.2)
        stroke(ctx, p, rgb(0.84, 0.88, 0.95), 3.0)
        // Weighted steel end caps
        for cy in [botY - 2, topY - 1.5] {
            let cap = rect(7, cy, 22, 4.5, r: 1.5)
            linear(ctx, cap, [rgb(1, 0.78, 0.25), rgb(0.75, 0.38, 0.06)], CGPoint(x: 8, y: cy + 4), CGPoint(x: 28, y: cy))
            stroke(ctx, cap, ink, 1.2)
        }
    }

    static func drawPieTub(_ ctx: CGContext) {
        let basin = path([(6, 20), (34, 20), (30, 4), (10, 4)])
        linear(ctx, basin, [rgb(0.68, 0.72, 0.78), rgb(0.28, 0.30, 0.36)], CGPoint(x: 8, y: 20), CGPoint(x: 30, y: 4))
        stroke(ctx, basin, ink, 1.5)
        let rim = rect(4, 19, 32, 4.5, r: 1.5)
        fill(ctx, rim, rgb(0.85, 0.88, 0.92))
        stroke(ctx, rim, ink, 1.2)
        // Hot overflowing cement/pie batter
        let batter = bezier((7, 23.5), [((12, 27), (18, 25), (20, 26.5)), ((23, 27.5), (29, 25.5), (33, 23.5))])
        linear(ctx, batter, [rgb(1.0, 0.90, 0.65), rgb(0.95, 0.62, 0.22)], CGPoint(x: 20, y: 27), CGPoint(x: 20, y: 23))
        stroke(ctx, batter, ink, 1.0)
    }

    // MARK: - Pickups & Golden Rivets

    static func drawHammerItem(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: 18, y: 18)
        ctx.rotate(by: -0.35)
        ctx.translateBy(x: -18, y: -18)
        let handle = rect(16, 4, 4, 22, r: 1.5)
        linear(ctx, handle, [rgb(0.86, 0.62, 0.30), rgb(0.45, 0.26, 0.10)], CGPoint(x: 16, y: 14), CGPoint(x: 20, y: 14))
        stroke(ctx, handle, ink, 1.2)
        let head = rect(7, 21, 22, 11, r: 2.8)
        linear(ctx, head, [rgb(0.86, 0.90, 0.96), rgb(0.28, 0.32, 0.40)], CGPoint(x: 12, y: 32), CGPoint(x: 24, y: 21))
        stroke(ctx, head, ink, 1.5)
        line(ctx, (9, 30), (27, 30), rgb(1, 1, 1, 0.85), 1.3)
        ctx.restoreGState()
    }

    static func drawHammerGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1.0, 0.85, 0.28, 0.95), rgb(1.0, 0.5, 0.1, 0)], center: CGPoint(x: 18, y: 20), radius: 17)
    }

    static func drawRivet(_ ctx: CGContext) {
        let pin = rect(10.5, 2, 7, 14, r: 1.5)
        linear(ctx, pin, [rgb(1.0, 0.84, 0.24), rgb(0.72, 0.46, 0.08)], CGPoint(x: 10.5, y: 9), CGPoint(x: 17.5, y: 9))
        stroke(ctx, pin, ink, 1.2)
        let head = bezier((4, 15), [((4, 24), (24, 24), (24, 15)), ((20, 14), (8, 14), (4, 15))])
        linear(ctx, head, [rgb(1.0, 0.98, 0.72), rgb(0.98, 0.72, 0.14), rgb(0.68, 0.42, 0.06)],
               CGPoint(x: 8, y: 23), CGPoint(x: 20, y: 14))
        stroke(ctx, head, ink, 1.5)
        line(ctx, (8, 20.5), (16, 21.5), rgb(1, 1, 1, 0.9), 1.2)
    }

    static func drawRivetGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1.0, 0.92, 0.38, 1.0), rgb(1.0, 0.65, 0.08, 0)], center: CGPoint(x: 14, y: 17), radius: 13.5)
    }

    static func drawPurse(_ ctx: CGContext) {
        let handle = CGMutablePath()
        handle.addArc(center: CGPoint(x: 16, y: 20), radius: 6, startAngle: 0, endAngle: .pi, clockwise: false)
        stroke(ctx, handle, rgb(0.95, 0.80, 0.24), 2.4)
        let bag = path([(6, 20), (26, 20), (28, 6), (4, 6)])
        linear(ctx, bag, [rgb(1.0, 0.35, 0.72), rgb(0.75, 0.12, 0.46)], CGPoint(x: 8, y: 20), CGPoint(x: 24, y: 6))
        stroke(ctx, bag, ink, 1.4)
        fill(ctx, rect(14, 17, 4, 4, r: 1), rgb(1, 0.9, 0.3))
        stroke(ctx, rect(14, 17, 4, 4, r: 1), ink, 0.8)
    }

    static func drawParasol(_ ctx: CGContext) {
        line(ctx, (18, 4), (18, 27), rgb(0.86, 0.70, 0.32), 2.0)
        let hook = CGMutablePath()
        hook.addArc(center: CGPoint(x: 15.5, y: 5), radius: 2.5, startAngle: 0, endAngle: .pi, clockwise: true)
        stroke(ctx, hook, rgb(0.86, 0.70, 0.32), 2.0)
        let canopy = bezier((4, 19), [((8, 32), (28, 32), (32, 19)),
                                      ((27, 21.5), (22, 18), (18, 21.5)),
                                      ((14, 18), (9, 21.5), (4, 19))])
        linear(ctx, canopy, [rgb(1.0, 0.40, 0.62), rgb(0.28, 0.86, 0.96)], CGPoint(x: 6, y: 30), CGPoint(x: 30, y: 19))
        stroke(ctx, canopy, ink, 1.4)
        fill(ctx, circle(18, 30.5, 1.8), rgb(1, 0.92, 0.3))
    }

    static func drawHat(_ ctx: CGContext) {
        let brim = ellipse(18, 9, 14.5, 4.2)
        linear(ctx, brim, [rgb(0.95, 0.25, 0.32), rgb(0.55, 0.08, 0.14)], CGPoint(x: 8, y: 12), CGPoint(x: 28, y: 6))
        stroke(ctx, brim, ink, 1.3)
        let crown = rect(9.5, 10, 17, 11, r: 4)
        linear(ctx, crown, [rgb(1.0, 0.32, 0.38), rgb(0.68, 0.10, 0.18)], CGPoint(x: 12, y: 21), CGPoint(x: 24, y: 10))
        stroke(ctx, crown, ink, 1.3)
        fill(ctx, rect(9.5, 10.5, 17, 2.8), rgb(1.0, 0.85, 0.28))
        let plume = bezier((24, 14), [((29, 17), (34, 24), (31, 25)), ((28, 22), (25, 18), (24, 14))])
        fill(ctx, plume, rgb(1, 0.95, 0.88))
        stroke(ctx, plume, ink, 0.8)
    }

    // MARK: - FX Sprites

    static func drawDot(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.55), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, locations: [0, 0.35, 1])
    }

    static func drawSpark(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 2, y: 0.5), radius: 2, clip: rect(0, 0, 4, 1, r: 0.5))
    }

    static func drawSmoke(_ ctx: CGContext) {
        var r = SplitMix(seed: 19)
        for _ in 0..<8 {
            let x = 0.35 + CGFloat(r.unit()) * 0.3, y = 0.35 + CGFloat(r.unit()) * 0.3
            let rad = 0.2 + CGFloat(r.unit()) * 0.18
            radial(ctx, [rgb(1, 1, 1, 0.18), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        let r: CGFloat = 0.44
        stroke(ctx, circle(0.5, 0.5, r), rgb(1, 1, 1, 0.9), 0.055)
        stroke(ctx, circle(0.5, 0.5, r), rgb(1, 1, 1, 0.25), 0.12)
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.45)
        line(ctx, (0.04, 0.5), (0.96, 0.5), rgb(1, 1, 1, 0.85), 0.03)
        line(ctx, (0.5, 0.14), (0.5, 0.86), rgb(1, 1, 1, 0.85), 0.025)
    }

    static func drawBolt(_ ctx: CGContext) {
        let p = rect(0, 0.2, 4, 0.6, r: 0.3)
        fill(ctx, p, rgb(1, 1, 1, 0.95))
    }

    static func drawDebris(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 41))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 4 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.5
            let rad = 3.5 + CGFloat(r.unit()) * 5.5
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad * 0.72))
        }
        let p = path(pts)
        linear(ctx, p, [rgb(0.82, 0.62, 0.38), rgb(0.38, 0.24, 0.14)], CGPoint(x: 4, y: 16), CGPoint(x: 16, y: 4))
        stroke(ctx, p, ink, 0.9)
    }

    static func drawVignetteBar(_ ctx: CGContext) {
        linear(ctx, rect(0, 0, 64, 16),
               [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               CGPoint(x: 0, y: 8), CGPoint(x: 64, y: 8), locations: [0, 0.2, 0.8, 1])
    }

    static func drawReticle(_ ctx: CGContext) {
        let c = rgb(1, 0.85, 0.35, 0.9)
        stroke(ctx, circle(16, 16, 9), c, 1.4)
        for a in [0 as CGFloat, .pi / 2, .pi, 3 * .pi / 2] {
            line(ctx, (16 + cos(a) * 11, 16 + sin(a) * 11), (16 + cos(a) * 15, 16 + sin(a) * 15), c, 1.5)
        }
        fill(ctx, circle(16, 16, 1.8), rgb(1, 1, 1))
    }

    // MARK: - Title Logo

    static func drawLogo(_ ctx: CGContext) {
        // Riveted steel I-beam backing bar behind the title
        let beam = rect(60, 26, 1080, 38, r: 6)
        linear(ctx, beam, [rgb(0.75, 0.22, 0.24), rgb(0.38, 0.08, 0.10), rgb(0.18, 0.04, 0.05)],
               CGPoint(x: 60, y: 64), CGPoint(x: 60, y: 26))
        stroke(ctx, beam, rgb(0.04, 0.03, 0.04), 3.0)
        for i in 0..<11 {
            rivets(ctx, [(110 + CGFloat(i) * 98, 45)], r: 5.5)
        }

        var fontSize: CGFloat = 136
        let kern: CGFloat = 5
        func makeLogoLine(_ size: CGFloat) -> (CTLine, Double) {
            let f = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, size, nil)
            let attr = NSAttributedString(string: "KILLER GORILLA", attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): f,
                NSAttributedString.Key(kCTKernAttributeName as String): kern
            ])
            let line = CTLineCreateWithAttributedString(attr)
            return (line, CTLineGetTypographicBounds(line, nil, nil, nil))
        }
        var (ctLine, w) = makeLogoLine(fontSize)
        if w > 1060 {
            fontSize = floor(fontSize * CGFloat(1060.0 / w))
            (ctLine, w) = makeLogoLine(fontSize)
        }
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2, y: 88)

        // Outer amber-red glow & thick ink border
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(20)
        ctx.setStrokeColor(rgb(1.0, 0.42, 0.08, 0.35))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.setLineWidth(10)
        ctx.setStrokeColor(rgb(0.04, 0.03, 0.04, 1))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()

        // Clipped chrome-amber-crimson arcade metallic gradient fill
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 0.98, 0.85), rgb(1.0, 0.82, 0.22), rgb(0.95, 0.32, 0.12), rgb(0.68, 0.08, 0.18), rgb(1.0, 0.78, 0.35)] as CFArray,
                           locations: [0, 0.32, 0.52, 0.74, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 245), end: CGPoint(x: 0, y: 82), options: [])
        // Steel horizon sheen bands
        ctx.setFillColor(rgb(0.05, 0.03, 0.04, 0.35))
        ctx.fill(CGRect(x: 0, y: 146, width: 1200, height: 3.5))
        ctx.restoreGState()

        // Crisp bright rim highlight stroke
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.8)
        ctx.setStrokeColor(rgb(1, 0.96, 0.82, 0.82))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }
}

/// Deterministic PRNG for procedural art & particle effects.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
