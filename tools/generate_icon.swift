import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output-png-path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: colorSpace, components: [r, g, b, alpha])!
}

func radialGlow(center: CGPoint, radius: CGFloat, hex: UInt32, peakAlpha: CGFloat) {
    let cols = [rgba(hex, peakAlpha), rgba(hex, peakAlpha * 0.35), rgba(hex, 0)] as CFArray
    if let g = CGGradient(colorsSpace: colorSpace, colors: cols, locations: [0, 0.42, 1]) {
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}

func radialSphere(rect: CGRect, hi: UInt32, mid: UInt32, dark: UInt32) {
    ctx.saveGState()
    ctx.addEllipse(in: rect)
    ctx.clip()
    let cols = [rgba(hi), rgba(mid), rgba(dark)] as CFArray
    let center = CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY - rect.height * 0.30)
    if let g = CGGradient(colorsSpace: colorSpace, colors: cols, locations: [0, 0.55, 1]) {
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: max(rect.width, rect.height) * 0.72, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    ctx.restoreGState()
}

func vGrad(rect: CGRect, topHex: UInt32, botHex: UInt32) {
    ctx.saveGState()
    ctx.clip(to: rect)
    let cols = [rgba(topHex), rgba(botHex)] as CFArray
    if let g = CGGradient(colorsSpace: colorSpace, colors: cols, locations: [0, 1]) {
        ctx.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    }
    ctx.restoreGState()
}

func taperedLimb(from a: CGPoint, to c: CGPoint, r0: CGFloat, r1: CGFloat, hi: UInt32, mid: UInt32, dark: UInt32) {
    let dx = c.x - a.x, dy = c.y - a.y
    let len = max(1, hypot(dx, dy))
    let nx = -dy / len, ny = dx / len
    let p = CGMutablePath()
    p.move(to: CGPoint(x: a.x + nx * r0, y: a.y + ny * r0))
    p.addLine(to: CGPoint(x: c.x + nx * r1, y: c.y + ny * r1))
    p.addArc(center: c, radius: r1, startAngle: atan2(ny, nx), endAngle: atan2(-ny, -nx), clockwise: true)
    p.addLine(to: CGPoint(x: a.x - nx * r0, y: a.y - ny * r0))
    p.addArc(center: a, radius: r0, startAngle: atan2(-ny, -nx), endAngle: atan2(ny, nx), clockwise: true)
    p.closeSubpath()
    ctx.saveGState()
    ctx.addPath(p)
    ctx.clip()
    let cols = [rgba(hi), rgba(mid), rgba(dark)] as CFArray
    if let g = CGGradient(colorsSpace: colorSpace, colors: cols, locations: [0, 0.5, 1]) {
        ctx.drawLinearGradient(g, start: CGPoint(x: a.x - nx * r0, y: a.y - ny * r0), end: CGPoint(x: a.x + nx * r0, y: a.y + ny * r0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    ctx.restoreGState()
}

let iconRect = CGRect(x: 24, y: 24, width: 976, height: 976)
let clipPath = CGPath(roundedRect: iconRect, cornerWidth: 224, cornerHeight: 224, transform: nil)
ctx.addPath(clipPath)
ctx.clip()

// Nocturnal Metropolitan Skyline Backdrop (Y-up Quartz)
vGrad(rect: iconRect, topHex: 0x05081A, botHex: 0x1D0A1C)
radialGlow(center: CGPoint(x: 780, y: 800), radius: 420, hex: 0x38F6FF, peakAlpha: 0.24)
radialSphere(rect: CGRect(x: 690, y: 720, width: 170, height: 170), hi: 0xDCEEFF, mid: 0x7FA8D9, dark: 0x263B59)
radialGlow(center: CGPoint(x: 290, y: 610), radius: 460, hex: 0xFF385A, peakAlpha: 0.25)

// Skyscraper silhouettes
for (bx, bw, bh) in [(60.0, 120.0, 360.0), (200.0, 150.0, 440.0), (540.0, 140.0, 390.0), (720.0, 160.0, 460.0), (880.0, 110.0, 320.0)] {
    ctx.setFillColor(rgba(0x090D1C, 0.88))
    ctx.fill(CGRect(x: bx, y: 24, width: bw, height: bh))
}

// Crimson Steel Truss Girders (sloping slightly)
func drawGirder(x0: CGFloat, y0: CGFloat, x1: CGFloat, y1: CGFloat) {
    let ang = atan2(y1 - y0, x1 - x0)
    let len = hypot(x1 - x0, y1 - y0)
    ctx.saveGState()
    ctx.translateBy(x: x0, y: y0)
    ctx.rotate(by: ang)
    vGrad(rect: CGRect(x: 0, y: 12, width: len, height: 34), topHex: 0x4A1222, botHex: 0x240610)
    ctx.setLineCap(.round); ctx.setLineWidth(10); ctx.setStrokeColor(rgba(0xD92B4B))
    for tx in stride(from: CGFloat(8), to: len - 54, by: 64) {
        ctx.move(to: CGPoint(x: tx, y: 12)); ctx.addLine(to: CGPoint(x: tx + 64, y: 46))
        ctx.move(to: CGPoint(x: tx + 64, y: 12)); ctx.addLine(to: CGPoint(x: tx, y: 46))
    }
    ctx.strokePath()
    vGrad(rect: CGRect(x: 0, y: 44, width: len, height: 14), topHex: 0xFF8AA0, botHex: 0xC91A3B)
    vGrad(rect: CGRect(x: 0, y: 0, width: len, height: 14), topHex: 0xE63554, botHex: 0x7A0B1E)
    ctx.restoreGState()
}

drawGirder(x0: 36, y0: 190, x1: 988, y1: 145)
drawGirder(x0: 36, y0: 495, x1: 988, y1: 525)

// Giant Muscular Sculpted Killer Gorilla on Upper Girder
let gx: CGFloat = 330
let gy: CGFloat = 534
// Hind legs & ape feet gripping girder
taperedLimb(from: CGPoint(x: gx - 64, y: gy + 118), to: CGPoint(x: gx - 88, y: gy + 24), r0: 44, r1: 28, hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
taperedLimb(from: CGPoint(x: gx + 64, y: gy + 118), to: CGPoint(x: gx + 88, y: gy + 24), r0: 44, r1: 28, hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
radialSphere(rect: CGRect(x: gx - 116, y: gy + 2, width: 62, height: 34), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)
radialSphere(rect: CGRect(x: gx + 54, y: gy + 2, width: 62, height: 34), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)

// Broad hunched mountain gorilla trapezius + torso
let torsoPath = CGMutablePath()
torsoPath.move(to: CGPoint(x: gx - 144, y: gy + 166))
torsoPath.addCurve(to: CGPoint(x: gx, y: gy + 324), control1: CGPoint(x: gx - 154, y: gy + 266), control2: CGPoint(x: gx - 82, y: gy + 326))
torsoPath.addCurve(to: CGPoint(x: gx + 144, y: gy + 166), control1: CGPoint(x: gx + 82, y: gy + 326), control2: CGPoint(x: gx + 154, y: gy + 266))
torsoPath.addQuadCurve(to: CGPoint(x: gx, y: gy + 74), control: CGPoint(x: gx + 124, y: gy + 74))
torsoPath.addQuadCurve(to: CGPoint(x: gx - 144, y: gy + 166), control: CGPoint(x: gx - 124, y: gy + 74))
torsoPath.closeSubpath()
ctx.saveGState(); ctx.addPath(torsoPath); ctx.clip()
vGrad(rect: CGRect(x: gx - 150, y: gy + 72, width: 300, height: 260), topHex: 0xAA663C, botHex: 0x240F05)
// Pectoral & abdominal chest plates
radialSphere(rect: CGRect(x: gx - 78, y: gy + 90, width: 156, height: 130), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)
radialSphere(rect: CGRect(x: gx - 92, y: gy + 164, width: 92, height: 76), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)
radialSphere(rect: CGRect(x: gx + 2, y: gy + 164, width: 92, height: 76), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)
ctx.restoreGState()

// Sculpted Head, Crested Crown, Arched Brow & Snarling Fangs
radialSphere(rect: CGRect(x: gx - 68, y: gy + 268, width: 136, height: 126), hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
radialSphere(rect: CGRect(x: gx - 50, y: gy + 272, width: 100, height: 80), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)
let browP = CGMutablePath()
browP.move(to: CGPoint(x: gx - 58, y: gy + 330))
browP.addQuadCurve(to: CGPoint(x: gx, y: gy + 322), control: CGPoint(x: gx - 30, y: gy + 344))
browP.addQuadCurve(to: CGPoint(x: gx + 58, y: gy + 330), control: CGPoint(x: gx + 30, y: gy + 344))
browP.addQuadCurve(to: CGPoint(x: gx, y: gy + 314), control: CGPoint(x: gx + 28, y: gy + 326))
browP.addQuadCurve(to: CGPoint(x: gx - 58, y: gy + 330), control: CGPoint(x: gx - 28, y: gy + 326))
browP.closeSubpath()
ctx.saveGState(); ctx.addPath(browP); ctx.clip()
vGrad(rect: CGRect(x: gx - 60, y: gy + 312, width: 120, height: 34), topHex: 0xAA663C, botHex: 0x240F05)
ctx.restoreGState()
for ex in [gx - 24, gx + 24] {
    ctx.setFillColor(rgba(0x1C0A06)); ctx.fillEllipse(in: CGRect(x: ex - 13, y: gy + 304, width: 26, height: 18))
    ctx.setFillColor(rgba(0xFFFFFF)); ctx.fillEllipse(in: CGRect(x: ex - 10, y: gy + 307, width: 20, height: 13))
    ctx.setFillColor(rgba(0x1C0A06)); ctx.fillEllipse(in: CGRect(x: ex - 4, y: gy + 309, width: 8, height: 9))
}
ctx.setFillColor(rgba(0x2B050A)); ctx.fillEllipse(in: CGRect(x: gx - 32, y: gy + 276, width: 64, height: 26))
ctx.setFillColor(rgba(0xFFFDF2))
for fx in [gx - 20, gx + 20] {
    ctx.move(to: CGPoint(x: fx - 5, y: gy + 298)); ctx.addLine(to: CGPoint(x: fx, y: gy + 284)); ctx.addLine(to: CGPoint(x: fx + 5, y: gy + 298)); ctx.closePath(); ctx.fillPath()
}

// Heavy Deltoids, Forearms & Knuckles
radialSphere(rect: CGRect(x: gx - 160, y: gy + 196, width: 86, height: 82), hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
radialSphere(rect: CGRect(x: gx + 74, y: gy + 196, width: 86, height: 82), hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
taperedLimb(from: CGPoint(x: gx - 116, y: gy + 238), to: CGPoint(x: gx - 178, y: gy + 144), r0: 42, r1: 34, hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
taperedLimb(from: CGPoint(x: gx - 178, y: gy + 144), to: CGPoint(x: gx - 122, y: gy + 52), r0: 34, r1: 26, hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
taperedLimb(from: CGPoint(x: gx + 116, y: gy + 238), to: CGPoint(x: gx + 174, y: gy + 176), r0: 42, r1: 34, hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
taperedLimb(from: CGPoint(x: gx + 174, y: gy + 176), to: CGPoint(x: gx + 72, y: gy + 162), r0: 34, r1: 26, hi: 0xAA663C, mid: 0x62341A, dark: 0x240F05)
radialSphere(rect: CGRect(x: gx - 150, y: gy + 26, width: 58, height: 48), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)
radialSphere(rect: CGRect(x: gx + 44, y: gy + 138, width: 58, height: 48), hi: 0xF7C49E, mid: 0xC67D53, dark: 0x69391F)

// Rolling Oak Barrel with Hoops & Staves on lower deck
let bx: CGFloat = 530
let by: CGFloat = 216
let bRect = CGRect(x: bx - 54, y: by - 44, width: 108, height: 108)
let bPath = CGPath(roundedRect: bRect, cornerWidth: 26, cornerHeight: 34, transform: nil)
ctx.saveGState(); ctx.addPath(bPath); ctx.clip()
vGrad(rect: bRect, topHex: 0xF5AE58, botHex: 0x4A1D04)
ctx.setFillColor(rgba(0xE8F1FF))
ctx.fill(CGRect(x: bx - 32, y: bRect.minY, width: 12, height: bRect.height))
ctx.fill(CGRect(x: bx + 20, y: bRect.minY, width: 12, height: bRect.height))
ctx.restoreGState()

// Realistic Human Hero leaping on right with Blue Overalls, Red Cap, Mustache & Octagonal Sledgehammer
let hx: CGFloat = 760
let hy: CGFloat = 236
taperedLimb(from: CGPoint(x: hx - 12, y: hy + 88), to: CGPoint(x: hx - 48, y: hy + 22), r0: 18, r1: 13, hi: 0x3582D6, mid: 0x1445A8, dark: 0x071C54)
taperedLimb(from: CGPoint(x: hx + 16, y: hy + 88), to: CGPoint(x: hx + 52, y: hy + 30), r0: 18, r1: 13, hi: 0x5EE4FF, mid: 0x1F6BFF, dark: 0x0A2B7A)
radialSphere(rect: CGRect(x: hx - 66, y: hy + 6, width: 34, height: 20), hi: 0x8A6044, mid: 0x4D3220, dark: 0x291A10)
radialSphere(rect: CGRect(x: hx + 36, y: hy + 14, width: 36, height: 20), hi: 0x8A6044, mid: 0x4D3220, dark: 0x291A10)
vGrad(rect: CGRect(x: hx - 30, y: hy + 126, width: 62, height: 46), topHex: 0xFF4D5E, botHex: 0xB81424)
vGrad(rect: CGRect(x: hx - 30, y: hy + 86, width: 62, height: 50), topHex: 0x3D8CFF, botHex: 0x1445A8)
radialSphere(rect: CGRect(x: hx - 26, y: hy + 174, width: 54, height: 58), hi: 0xFFE3CB, mid: 0xE0A27A, dark: 0x965B3B)
ctx.setFillColor(rgba(0x2B1914)); ctx.fillEllipse(in: CGRect(x: hx - 22, y: hy + 186, width: 22, height: 10))
radialSphere(rect: CGRect(x: hx - 30, y: hy + 206, width: 62, height: 32), hi: 0xFF6B78, mid: 0xE62238, dark: 0x820D1B)
vGrad(rect: CGRect(x: hx - 44, y: hy + 202, width: 32, height: 10), topHex: 0xB31424, botHex: 0x6E0A14)
// Swinging Sledgehammer
radialGlow(center: CGPoint(x: hx - 92, y: hy + 256), radius: 120, hex: 0xFFE033, peakAlpha: 0.45)
taperedLimb(from: CGPoint(x: hx - 16, y: hy + 152), to: CGPoint(x: hx - 86, y: hy + 242), r0: 9, r1: 8, hi: 0xFFE378, mid: 0xB86E24, dark: 0x5E310A)
let hamOct = CGMutablePath()
hamOct.move(to: CGPoint(x: hx - 118, y: hy + 226)); hamOct.addLine(to: CGPoint(x: hx - 60, y: hy + 226))
hamOct.addLine(to: CGPoint(x: hx - 50, y: hy + 236)); hamOct.addLine(to: CGPoint(x: hx - 50, y: hy + 256))
hamOct.addLine(to: CGPoint(x: hx - 60, y: hy + 266)); hamOct.addLine(to: CGPoint(x: hx - 118, y: hy + 266))
hamOct.addLine(to: CGPoint(x: hx - 128, y: hy + 256)); hamOct.addLine(to: CGPoint(x: hx - 128, y: hy + 236))
hamOct.closeSubpath()
ctx.saveGState(); ctx.addPath(hamOct); ctx.clip()
vGrad(rect: CGRect(x: hx - 128, y: hy + 226, width: 78, height: 40), topHex: 0xFFFFFF, botHex: 0x3D4C66)
ctx.setFillColor(rgba(0xFFE033)); ctx.fill(CGRect(x: hx - 96, y: hy + 226, width: 14, height: 40))
ctx.restoreGState()

// Outer Beveled Metallic Frame
ctx.resetClip()
ctx.addPath(clipPath)
ctx.setStrokeColor(rgba(0xFF6B85, 0.72))
ctx.setLineWidth(10)
ctx.strokePath()

guard let cgImage = ctx.makeImage() else { exit(1) }
let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else { exit(1) }
let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outURL)
print("Generated Killer Gorilla icon at \(outputPath)")
