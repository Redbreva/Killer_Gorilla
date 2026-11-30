import AppKit
import Foundation
import KillerGorillaCore
import Metal

private func savePreviewPNG(_ cgImage: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "KillerGorillaPreview", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try pngData.write(to: url)
}

@MainActor
private func runPreviewExport(outputDir: String) -> Never {
    guard let device = MTLCreateSystemDefaultDevice(),
          let renderer = MetalRenderer(device: device, colorPixelFormat: .bgra8Unorm) else {
        fputs("Failed to initialize Metal preview renderer\n", stderr)
        exit(1)
    }

    let outURL = URL(fileURLWithPath: outputDir, isDirectory: true)
    try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
    let size = CGSize(width: 900, height: 960)

    let titleEngine = GameEngine()
    guard let titleImg = renderer.renderOffscreenImage(engine: titleEngine, time: 2.2, pixelSize: size) else {
        exit(1)
    }

    let s1 = GameEngine()
    s1.loadStageForTesting(.girders, round: 1)
    s1.addPointsForTesting(3_400)
    let g0 = s1.blueprint.girders[0]
    let g1 = s1.blueprint.girders[1]
    let g2 = s1.blueprint.girders[2]
    let g3 = s1.blueprint.girders[3]
    s1.setHeroForTesting(pos: Vec2(310, g1.y(atX: 310)))
    s1.spawnTestBarrel(pos: Vec2(420, g1.y(atX: 420)), kind: .normal, dir: -1)
    s1.spawnTestBarrel(pos: Vec2(240, g2.y(atX: 240)), kind: .blueFlaming, dir: 1)
    s1.spawnTestBarrel(pos: Vec2(480, g3.y(atX: 480)), kind: .normal, dir: 1)
    s1.spawnTestFireball(pos: Vec2(210, g0.y(atX: 210)), dirX: 1)
    s1.update(dt: 1.0 / 60.0, input: PlayerInput(moveX: 1.0))
    guard let stage1Img = renderer.renderOffscreenImage(engine: s1, time: 3.4, pixelSize: size) else {
        exit(1)
    }

    let s4 = GameEngine()
    s4.loadStageForTesting(.rivets, round: 1)
    s4.addPointsForTesting(8_900)
    s4.setHeroForTesting(pos: Vec2(224, 572))
    s4.update(dt: 1.0 / 60.0)
    s4.setHeroForTesting(pos: Vec2(496, 462))
    s4.update(dt: 1.0 / 60.0)
    s4.setHeroForTesting(pos: Vec2(310, 462))
    s4.spawnTestFireball(pos: Vec2(160, 572), dirX: 1)
    s4.spawnTestFireball(pos: Vec2(540, 352), dirX: -1)
    s4.update(dt: 1.0 / 60.0, input: PlayerInput(moveX: 1.0))
    guard let stage4Img = renderer.renderOffscreenImage(engine: s4, time: 4.1, pixelSize: size) else {
        exit(1)
    }

    do {
        try savePreviewPNG(titleImg, to: outURL.appendingPathComponent("title.png"))
        try savePreviewPNG(stage1Img, to: outURL.appendingPathComponent("stage1.png"))
        try savePreviewPNG(stage4Img, to: outURL.appendingPathComponent("stage4.png"))
        print("Exported Killer Gorilla GPU previews to \(outURL.path)")
    } catch {
        fputs("Failed writing previews: \(error)\n", stderr)
        exit(1)
    }
    exit(0)
}

MainActor.assumeIsolated {
    if let idx = CommandLine.arguments.firstIndex(of: "--render-preview"),
       idx + 1 < CommandLine.arguments.count {
        runPreviewExport(outputDir: CommandLine.arguments[idx + 1])
    }

    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
