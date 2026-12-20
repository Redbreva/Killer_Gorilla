import AppKit
import BBCFrame
import ImageIO
import Metal
import KillerGorillaCore
import UniformTypeIdentifiers

/// Renders staged screenshots headlessly (`KillerGorillaApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        // The BBC frame at 2x: a 2048 x 1536 picture over the 128-pixel strip.
        let points = FrameLayout.logical
        let px = (w: 2048, h: 1664)
        let layout = FrameLayout.fit(points)
        scene.debugSetView(layout.picture.size, pixelHeight: layout.picture.height * 2)
        scene.stripRect = layout.strip
        scene.hostViewSize = points
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            frame.picturePx = layout.picturePixels(viewSize: points, targetWidth: px.w, targetHeight: px.h)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4, space: cs,
                                      bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        // The title page, its F5-F7 pages, and the BBC Micro title
        scene.debugAdvanceTitle(3)
        shoot("00_title")
        scene.pressKey(5)
        shoot("07_high_scores")
        scene.pressKey(6)
        shoot("08_controls")
        scene.pressKey(7)
        shoot("09_scoring")
        scene.displayMode = .micro
        shoot("10_scoring_micro")
        scene.pressKey(7)
        shoot("10_title_micro")
        scene.displayMode = .modern

        // 25M Girder Site in action (mid-climb / jump over approaching barrel)
        let e = scene.engine
        scene.startGame()
        scene.debugPump(input: PlayerInput(), seconds: 2.2) // clear intro into playing
        e.spawnTestBarrel(pos: Vec2(210, e.blueprint.girders[4].y(atX: 210) - 10), kind: .normal)
        e.spawnTestBarrel(pos: Vec2(450, e.blueprint.girders[2].y(atX: 450) - 10), kind: .blueFlaming)
        e.spawnTestBarrel(pos: Vec2(250, e.blueprint.girders[0].y(atX: 250) - 10), kind: .normal)
        e.spawnTestFireball(pos: Vec2(480, e.blueprint.girders[1].y(atX: 480)), dirX: -1)
        scene.debugPump(input: PlayerInput(moveX: 1, moveY: 0, jumpPressed: false), seconds: 0.45)
        scene.debugPump(input: PlayerInput(moveX: 1, moveY: 0, jumpPressed: true), seconds: 0.14)
        shoot("02_girders")

        // 50M Conveyor Foundry
        e.loadStageForTesting(.pieFactory, round: 1)
        scene.debugPump(input: PlayerInput(moveX: 1, moveY: 0, jumpPressed: false), seconds: 2.2)
        e.spawnTestFireball(pos: Vec2(240, e.blueprint.girders[1].y(atX: 240)), dirX: 1)
        scene.debugPump(input: PlayerInput(), seconds: 0.4)
        shoot("03_foundry")

        // 75M Elevator Tower
        e.loadStageForTesting(.elevators, round: 1)
        scene.debugPump(input: PlayerInput(moveX: 1, moveY: 0, jumpPressed: false), seconds: 0.75)
        shoot("04_elevators")

        // 100M Rivet Summit
        e.loadStageForTesting(.rivets, round: 1)
        scene.debugPump(input: PlayerInput(moveX: 1, moveY: 0, jumpPressed: false), seconds: 2.0)
        e.spawnTestFireball(pos: Vec2(420, e.blueprint.girders[1].y(atX: 420)), dirX: -1)
        scene.debugPump(input: PlayerInput(), seconds: 0.4)
        shoot("05_rivets")

        // The BBC Micro picture, and the pause screen
        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern
        scene.debugPause()
        shoot("12_pause")
        // F11 with a score that makes the table: the initials
        e.addPointsForTesting(30_000)
        scene.pressKey(11)
        shoot("13_initials")
    }
}
