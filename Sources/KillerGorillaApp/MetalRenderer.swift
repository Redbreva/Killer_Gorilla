import AppKit
import CoreGraphics
import Foundation
import KillerGorillaCore
import Metal
import MetalKit
import simd

@MainActor
public final class MetalRenderer: NSObject {
    public let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private let sceneTexture: MTLTexture
    private let bloomHalfTexture: MTLTexture
    private let bloomPingTexture: MTLTexture
    private let bloomPongTexture: MTLTexture

    private let backdropPipeline: MTLRenderPipelineState
    private let litSpritePipeline: MTLRenderPipelineState
    private let additivePipeline: MTLRenderPipelineState
    private let uiPanelPipeline: MTLRenderPipelineState
    private let textPipeline: MTLRenderPipelineState
    private let bloomExtractPipeline: MTLRenderPipelineState
    private let bloomBlurPipeline: MTLRenderPipelineState
    private let postPipeline: MTLRenderPipelineState

    private let atlas: SpriteAtlasBuilder
    private let textCache: TextAtlasRenderer

    private var litVertices: [LitSpriteVertex] = []
    private var additiveVertices: [LitSpriteVertex] = []
    private var panelVertices: [UIPanelVertex] = []
    private var lights: [SceneLight] = []

    private struct TextDrawCmd {
        let texture: MTLTexture
        let vertices: [TextVertex]
    }
    private var textCommands: [TextDrawCmd] = []

    private struct AmbientMote {
        var pos: SIMD2<Float>
        var vel: SIMD2<Float>
        var size: Float
        var phase: Float
    }

    private var startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    private var lastRenderTime: Float = 0
    private var ambientMotes: [AmbientMote] = []

    public var displayMode: DisplayMode = .modernHD
    public var isMuted: Bool = false
    public var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public var connectedControllerName: String?
    public var mouseTargetLogical: Vec2?

    public init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
        self.device = device
        guard let queue = device.makeCommandQueue() else { return nil }
        self.commandQueue = queue

        guard let atlas = SpriteAtlasBuilder(device: device) else {
            NSLog("KillerGorilla SpriteAtlasBuilder init failed")
            return nil
        }
        self.atlas = atlas
        self.textCache = TextAtlasRenderer(device: device)

        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: MetalShaderSource.source, options: nil)
        } catch {
            NSLog("KillerGorilla Metal shader compile error: \(error)")
            return nil
        }

        func makeHDRTarget(w: Int, h: Int) -> MTLTexture? {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float,
                width: w,
                height: h,
                mipmapped: false
            )
            desc.usage = [.renderTarget, .shaderRead]
            desc.storageMode = .private
            return device.makeTexture(descriptor: desc)
        }

        guard let sTex = makeHDRTarget(w: 1800, h: 1920),
              let bHalf = makeHDRTarget(w: 900, h: 960),
              let bPing = makeHDRTarget(w: 450, h: 480),
              let bPong = makeHDRTarget(w: 450, h: 480) else {
            return nil
        }
        self.sceneTexture = sTex
        self.bloomHalfTexture = bHalf
        self.bloomPingTexture = bPing
        self.bloomPongTexture = bPong

        func enablePremultiplied(_ att: MTLRenderPipelineColorAttachmentDescriptor) {
            att.isBlendingEnabled = true
            att.sourceRGBBlendFactor = .one
            att.destinationRGBBlendFactor = .oneMinusSourceAlpha
            att.sourceAlphaBlendFactor = .one
            att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }

        func enableAdditive(_ att: MTLRenderPipelineColorAttachmentDescriptor) {
            att.isBlendingEnabled = true
            att.sourceRGBBlendFactor = .one
            att.destinationRGBBlendFactor = .one
            att.sourceAlphaBlendFactor = .one
            att.destinationAlphaBlendFactor = .one
        }

        let backdropDesc = MTLRenderPipelineDescriptor()
        backdropDesc.vertexFunction = library.makeFunction(name: "backdropVertex")
        backdropDesc.fragmentFunction = library.makeFunction(name: "backdropFragment")
        backdropDesc.colorAttachments[0].pixelFormat = .rgba16Float

        let litDesc = MTLRenderPipelineDescriptor()
        litDesc.vertexFunction = library.makeFunction(name: "litSpriteVertex")
        litDesc.fragmentFunction = library.makeFunction(name: "litSpriteFragment")
        litDesc.colorAttachments[0].pixelFormat = .rgba16Float
        enablePremultiplied(litDesc.colorAttachments[0])

        let addDesc = MTLRenderPipelineDescriptor()
        addDesc.vertexFunction = library.makeFunction(name: "litSpriteVertex")
        addDesc.fragmentFunction = library.makeFunction(name: "additiveVFXFragment")
        addDesc.colorAttachments[0].pixelFormat = .rgba16Float
        enableAdditive(addDesc.colorAttachments[0])

        let panelDesc = MTLRenderPipelineDescriptor()
        panelDesc.vertexFunction = library.makeFunction(name: "uiPanelVertex")
        panelDesc.fragmentFunction = library.makeFunction(name: "uiPanelFragment")
        panelDesc.colorAttachments[0].pixelFormat = .rgba16Float
        enablePremultiplied(panelDesc.colorAttachments[0])

        let textDesc = MTLRenderPipelineDescriptor()
        textDesc.vertexFunction = library.makeFunction(name: "textVertex")
        textDesc.fragmentFunction = library.makeFunction(name: "textFragment")
        textDesc.colorAttachments[0].pixelFormat = .rgba16Float
        enablePremultiplied(textDesc.colorAttachments[0])

        let extractDesc = MTLRenderPipelineDescriptor()
        extractDesc.vertexFunction = library.makeFunction(name: "postVertex")
        extractDesc.fragmentFunction = library.makeFunction(name: "bloomExtractFragment")
        extractDesc.colorAttachments[0].pixelFormat = .rgba16Float

        let blurDesc = MTLRenderPipelineDescriptor()
        blurDesc.vertexFunction = library.makeFunction(name: "postVertex")
        blurDesc.fragmentFunction = library.makeFunction(name: "bloomBlurFragment")
        blurDesc.colorAttachments[0].pixelFormat = .rgba16Float

        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.vertexFunction = library.makeFunction(name: "postVertex")
        postDesc.fragmentFunction = library.makeFunction(name: "postFragment")
        postDesc.colorAttachments[0].pixelFormat = colorPixelFormat

        do {
            self.backdropPipeline = try device.makeRenderPipelineState(descriptor: backdropDesc)
            self.litSpritePipeline = try device.makeRenderPipelineState(descriptor: litDesc)
            self.additivePipeline = try device.makeRenderPipelineState(descriptor: addDesc)
            self.uiPanelPipeline = try device.makeRenderPipelineState(descriptor: panelDesc)
            self.textPipeline = try device.makeRenderPipelineState(descriptor: textDesc)
            self.bloomExtractPipeline = try device.makeRenderPipelineState(descriptor: extractDesc)
            self.bloomBlurPipeline = try device.makeRenderPipelineState(descriptor: blurDesc)
            self.postPipeline = try device.makeRenderPipelineState(descriptor: postDesc)
        } catch {
            NSLog("KillerGorilla pipeline creation error: \(error)")
            return nil
        }

        super.init()
        litVertices.reserveCapacity(12_000)
        additiveVertices.reserveCapacity(4_000)
        panelVertices.reserveCapacity(512)
        lights.reserveCapacity(32)
        textCommands.reserveCapacity(128)
        seedAmbientMotes()
    }

    public static func playfieldRect(in bounds: CGRect) -> CGRect {
        guard bounds.width > 0 && bounds.height > 0 else { return .zero }
        let targetAspect: CGFloat = 15.0 / 16.0
        let viewAspect = bounds.width / bounds.height
        if viewAspect > targetAspect {
            let h = bounds.height
            let w = h * targetAspect
            return CGRect(x: bounds.midX - w * 0.5, y: bounds.minY, width: w, height: h)
        } else {
            let w = bounds.width
            let h = w / targetAspect
            return CGRect(x: bounds.minX, y: bounds.midY - h * 0.5, width: w, height: h)
        }
    }

    public func render(engine: GameEngine, in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let renderPassDesc = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let now = Float(CFAbsoluteTimeGetCurrent() - startTime)
        let dt = min(0.05, max(0.0, now - lastRenderTime))
        lastRenderTime = now

        encodePipeline(
            engine: engine,
            time: now,
            dt: dt,
            targetPass: renderPassDesc,
            drawableSize: view.drawableSize,
            commandBuffer: commandBuffer
        )
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    public func renderOffscreenImage(engine: GameEngine, time: Float, pixelSize: CGSize) -> CGImage? {
        let w = max(64, Int(pixelSize.width))
        let h = max(64, Int(pixelSize.height))
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: w,
            height: h,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        guard let outTex = device.makeTexture(descriptor: desc),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return nil
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = outTex
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.008, green: 0.012, blue: 0.022, alpha: 1.0)
        pass.colorAttachments[0].storeAction = .store

        encodePipeline(
            engine: engine,
            time: time,
            dt: 1.0 / 60.0,
            targetPass: pass,
            drawableSize: CGSize(width: w, height: h),
            commandBuffer: commandBuffer
        )
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let bytesPerRow = w * 4
        var bgra = [UInt8](repeating: 0, count: bytesPerRow * h)
        outTex.getBytes(&bgra, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let provider = CGDataProvider(data: Data(bgra) as CFData) else { return nil }
        return CGImage(
            width: w,
            height: h,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    // MARK: - GPU Pipeline

    private func encodePipeline(
        engine: GameEngine,
        time: Float,
        dt: Float,
        targetPass: MTLRenderPassDescriptor,
        drawableSize: CGSize,
        commandBuffer: MTLCommandBuffer
    ) {
        updateAmbientMotes(dt: dt, time: time)
        let frameUniforms = buildFrameGeometryAndLights(engine: engine, time: time)

        let pass1Desc = MTLRenderPassDescriptor()
        pass1Desc.colorAttachments[0].texture = sceneTexture
        pass1Desc.colorAttachments[0].loadAction = .dontCare
        pass1Desc.colorAttachments[0].storeAction = .store

        if let enc1 = commandBuffer.makeRenderCommandEncoder(descriptor: pass1Desc) {
            var fu = frameUniforms

            enc1.setRenderPipelineState(backdropPipeline)
            enc1.setFragmentBytes(&fu, length: MemoryLayout<SceneFrameUniforms>.stride, index: 0)
            enc1.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            if !litVertices.isEmpty {
                let vBytes = litVertices.count * MemoryLayout<LitSpriteVertex>.stride
                let lightList = lights.isEmpty ? [SceneLight(pos: .zero, radius: 1, color: .zero, intensity: 0)] : lights
                let lBytes = lightList.count * MemoryLayout<SceneLight>.stride
                if let vb = device.makeBuffer(bytes: litVertices, length: vBytes, options: .storageModeShared),
                   let lb = device.makeBuffer(bytes: lightList, length: lBytes, options: .storageModeShared) {
                    enc1.setRenderPipelineState(litSpritePipeline)
                    enc1.setVertexBuffer(vb, offset: 0, index: 0)
                    enc1.setVertexBytes(&fu, length: MemoryLayout<SceneFrameUniforms>.stride, index: 1)
                    enc1.setFragmentTexture(atlas.albedoTexture, index: 0)
                    enc1.setFragmentTexture(atlas.normalTexture, index: 1)
                    enc1.setFragmentTexture(atlas.emissiveTexture, index: 2)
                    enc1.setFragmentBytes(&fu, length: MemoryLayout<SceneFrameUniforms>.stride, index: 0)
                    enc1.setFragmentBuffer(lb, offset: 0, index: 1)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: litVertices.count)
                }
            }

            if !additiveVertices.isEmpty {
                let aBytes = additiveVertices.count * MemoryLayout<LitSpriteVertex>.stride
                if let ab = device.makeBuffer(bytes: additiveVertices, length: aBytes, options: .storageModeShared) {
                    enc1.setRenderPipelineState(additivePipeline)
                    enc1.setVertexBuffer(ab, offset: 0, index: 0)
                    enc1.setVertexBytes(&fu, length: MemoryLayout<SceneFrameUniforms>.stride, index: 1)
                    enc1.setFragmentTexture(atlas.albedoTexture, index: 0)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: additiveVertices.count)
                }
            }

            if !panelVertices.isEmpty {
                let pBytes = panelVertices.count * MemoryLayout<UIPanelVertex>.stride
                if let pb = device.makeBuffer(bytes: panelVertices, length: pBytes, options: .storageModeShared) {
                    enc1.setRenderPipelineState(uiPanelPipeline)
                    enc1.setVertexBuffer(pb, offset: 0, index: 0)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: panelVertices.count)
                }
            }

            if !textCommands.isEmpty {
                enc1.setRenderPipelineState(textPipeline)
                for cmd in textCommands {
                    let tBytes = cmd.vertices.count * MemoryLayout<TextVertex>.stride
                    if let tb = device.makeBuffer(bytes: cmd.vertices, length: tBytes, options: .storageModeShared) {
                        enc1.setVertexBuffer(tb, offset: 0, index: 0)
                        enc1.setFragmentTexture(cmd.texture, index: 0)
                        enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: cmd.vertices.count)
                    }
                }
            }

            enc1.endEncoding()
        }

        encodeFullscreenPass(
            commandBuffer: commandBuffer,
            target: bloomHalfTexture,
            pipeline: bloomExtractPipeline,
            tex0: sceneTexture,
            uniform: BlurUniforms(texelStep: SIMD2<Float>(1.0 / 1800.0, 1.0 / 1920.0), threshold: 0.86, knee: 0.46)
        )
        encodeFullscreenPass(
            commandBuffer: commandBuffer,
            target: bloomPingTexture,
            pipeline: bloomBlurPipeline,
            tex0: bloomHalfTexture,
            uniform: BlurUniforms(texelStep: SIMD2<Float>(2.4 / 900.0, 0.0))
        )
        encodeFullscreenPass(
            commandBuffer: commandBuffer,
            target: bloomPongTexture,
            pipeline: bloomBlurPipeline,
            tex0: bloomPingTexture,
            uniform: BlurUniforms(texelStep: SIMD2<Float>(0.0, 2.4 / 480.0))
        )

        if let enc5 = commandBuffer.makeRenderCommandEncoder(descriptor: targetPass) {
            let pf = Self.playfieldRect(in: CGRect(origin: .zero, size: drawableSize))
            let destRect = SIMD4<Float>(
                Float(pf.minX / max(1, drawableSize.width)),
                Float(pf.minY / max(1, drawableSize.height)),
                Float(pf.width / max(1, drawableSize.width)),
                Float(pf.height / max(1, drawableSize.height))
            )
            let isHit: Float
            if case .playerHit = engine.phase {
                isHit = 0.72
            } else if engine.bonusRemaining <= 1000 && engine.bonusRemaining > 0 && Int(time * 5.0) % 2 == 0 {
                isHit = 0.22
            } else {
                isHit = 0.0
            }

            let bloomStrength: Float
            switch displayMode {
            case .modernHD:     bloomStrength = 0.70
            case .neoArcadeCRT: bloomStrength = 0.84
            case .ultraCrisp:   bloomStrength = 0.28
            }

            let pal = engine.blueprint.palette
            var postU = PostUniforms(
                destRect: destRect,
                paletteTint: SIMD4<Float>(pal.girderHighlight.r, pal.girderHighlight.g, pal.girderHighlight.b, 1.0),
                displayMode: Int32(displayMode.rawValue),
                time: time,
                flash: isHit,
                bloomStrength: bloomStrength
            )
            enc5.setRenderPipelineState(postPipeline)
            enc5.setFragmentTexture(sceneTexture, index: 0)
            enc5.setFragmentTexture(bloomHalfTexture, index: 1)
            enc5.setFragmentTexture(bloomPongTexture, index: 2)
            enc5.setFragmentBytes(&postU, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc5.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc5.endEncoding()
        }
    }

    private func encodeFullscreenPass(
        commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        pipeline: MTLRenderPipelineState,
        tex0: MTLTexture,
        uniform: BlurUniforms
    ) {
        let desc = MTLRenderPassDescriptor()
        desc.colorAttachments[0].texture = target
        desc.colorAttachments[0].loadAction = .dontCare
        desc.colorAttachments[0].storeAction = .store
        guard let enc = commandBuffer.makeRenderCommandEncoder(descriptor: desc) else { return }
        var u = uniform
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(tex0, index: 0)
        enc.setFragmentBytes(&u, length: MemoryLayout<BlurUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
    }

    // MARK: - Ambient Motes

    private func seedAmbientMotes() {
        ambientMotes.removeAll()
        for i in 0..<56 {
            ambientMotes.append(AmbientMote(
                pos: SIMD2<Float>(Float((i * 79) % 660) + 30.0, Float((i * 127) % 620) + 92.0),
                vel: SIMD2<Float>(Float((i % 5) - 2) * 3.0, -4.5 - Float(i % 4) * 2.2),
                size: 3.5 + Float(i % 4) * 1.3,
                phase: Float(i) * 0.65
            ))
        }
    }

    private func updateAmbientMotes(dt: Float, time: Float) {
        for i in ambientMotes.indices {
            ambientMotes[i].pos += ambientMotes[i].vel * dt
            ambientMotes[i].pos.x += sinf(time * 0.9 + ambientMotes[i].phase) * 4.0 * dt
            if ambientMotes[i].pos.y < 90 { ambientMotes[i].pos.y = 708 }
            if ambientMotes[i].pos.x < 34 { ambientMotes[i].pos.x = 686 }
            if ambientMotes[i].pos.x > 686 { ambientMotes[i].pos.x = 34 }
        }
    }

    // MARK: - Frame Geometry & Lighting Builder

    private func buildFrameGeometryAndLights(engine: GameEngine, time: Float) -> SceneFrameUniforms {
        litVertices.removeAll(keepingCapacity: true)
        additiveVertices.removeAll(keepingCapacity: true)
        panelVertices.removeAll(keepingCapacity: true)
        textCommands.removeAll(keepingCapacity: true)
        lights.removeAll(keepingCapacity: true)

        let bp = engine.blueprint
        let palette = bp.palette
        let shakeMag = Float(engine.screenShake)
        let shakeX = shakeMag > 0.05 ? sinf(time * 95.0) * shakeMag : 0
        let shakeY = shakeMag > 0.05 ? cosf(time * 112.0) * shakeMag * 0.7 : 0
        let shake = SIMD2<Float>(shakeX, shakeY)

        buildDynamicLights(engine: engine, palette: palette, time: time, shake: shake)

        // 1. Structural Side Columns (stages 1, 2, 4 framing)
        if bp.stage != .elevators {
            drawSidePillars(palette: palette, shake: shake, time: time)
        } else {
            drawElevatorShafts(bp: bp, palette: palette, shake: shake)
        }

        // 2. Girders, Conveyors, Rivets, Ladders, Elevators
        drawStageGirders(engine: engine, bp: bp, palette: palette, shake: shake)
        drawLadders(engine: engine, bp: bp, palette: palette, shake: shake)
        drawElevators(engine: engine, palette: palette, shake: shake)
        drawRivets(engine: engine, shake: shake)
        drawItemsAndOilDrum(engine: engine, shake: shake, time: time)

        // 3. Decorative Barrel Stack + Giant Killer Gorilla + Pauline
        drawGorillaAndDamsel(engine: engine, palette: palette, shake: shake, time: time)

        // 4. Enemies: Barrels, Pie Tubs, Springs, Fireballs
        drawEnemies(engine: engine, shake: shake, time: time)

        // 5. Realistic Multi-Jointed Hero
        switch engine.phase {
        case .playing, .stageIntro, .stageClear, .rivetCollapse:
            let blink = engine.hero.invulnTimer > 0 && Int(time * 14.0) % 2 == 0
            if !blink {
                drawHero(engine.hero, shake: shake, time: time)
            }
        case .playerHit:
            drawHeroDead(engine.hero, shake: shake, time: time)
        default:
            break
        }

        // 6. Additive VFX (sparks, dust motes, fire glow, hammer aura, mouse reticle)
        drawAdditiveVFX(engine: engine, palette: palette, shake: shake, time: time)
        if case .playing = engine.phase, !engine.isPaused, let mt = mouseTargetLogical, activeGlyphStyle == .keyboardMouse {
            emitAdditiveSprite(
                .shockwaveRing,
                center: SIMD2<Float>(Float(mt.x), Float(mt.y)),
                size: SIMD2<Float>(16, 16),
                rotation: 0,
                color: SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 0.45)
            )
        }

        // 7. Floating Score Popups & HUD
        drawFloatingScores(engine: engine, shake: shake)
        drawHUD(engine: engine, bp: bp, palette: palette, time: time)

        // 8. Phase Overlays
        switch engine.phase {
        case .title:
            drawTitleOverlay(engine: engine, palette: palette, time: time)
        case .stageIntro:
            drawStageIntroBanner(bp: bp, palette: palette)
        case let .stageClear(_, awarded):
            drawStageClearOverlay(awarded: awarded, palette: palette)
        case let .highScoreEntry(state):
            drawHighScoreEntryOverlay(state: state, palette: palette, time: time)
        case .gameOver:
            drawGameOverOverlay(engine: engine, palette: palette, time: time)
        default:
            break
        }

        if engine.isPaused {
            drawPauseOverlay(engine: engine, palette: palette)
        }

        let pMain = SIMD3<Float>(palette.girderMain.r, palette.girderMain.g, palette.girderMain.b)
        let pSec = SIMD3<Float>(palette.girderHighlight.r, palette.girderHighlight.g, palette.girderHighlight.b)
        return SceneFrameUniforms(
            ambientSky: SIMD4<Float>(0.25, 0.28, 0.38, time),
            ambientGround: SIMD4<Float>(max(0.08, pMain.x * 0.24), max(0.08, pMain.y * 0.24), max(0.14, pMain.z * 0.30), shakeX),
            palettePrimary: SIMD4<Float>(pMain.x, pMain.y, pMain.z, Float(bp.stage.rawValue)),
            paletteSecondary: SIMD4<Float>(pSec.x, pSec.y, pSec.z, Float(engine.round)),
            keyLightDir: SIMD4<Float>(-0.24, -0.78, 0.58, engine.bonusRemaining <= 1000 ? 1.0 : 0.0),
            keyLightColor: SIMD4<Float>(0.85, 0.90, 0.98, Float(min(32, lights.count)))
        )
    }

    private func buildDynamicLights(engine: GameEngine, palette: StagePalette, time: Float, shake: SIMD2<Float>) {
        // 1. Hero flashlight beam slightly forward
        let hPos = SIMD2<Float>(Float(engine.hero.pos.x) + Float(engine.hero.facing) * 20.0, Float(engine.hero.pos.y) - 26.0) + shake
        lights.append(SceneLight(pos: hPos, z: 54, radius: 170, color: SIMD3<Float>(0.90, 0.94, 1.0), intensity: 0.56))

        // 2. Hammer golden shock light
        if engine.hero.isHoldingHammer {
            let pulse = 1.15 + 0.3 * sinf(time * 24.0)
            lights.append(SceneLight(pos: SIMD2<Float>(Float(engine.hero.pos.x), Float(engine.hero.pos.y) - 28.0) + shake, z: 46, radius: 185, color: SIMD3<Float>(1.0, 0.86, 0.25), intensity: pulse))
        }

        // 3. Oil Drum fire
        if let drum = engine.blueprint.oilDrumPos, engine.isOilDrumLit {
            let flicker = 1.45 + 0.35 * sinf(time * 19.0)
            lights.append(SceneLight(pos: SIMD2<Float>(Float(drum.x), Float(drum.y) - 22.0) + shake, z: 42, radius: 195, color: SIMD3<Float>(1.0, 0.48, 0.14), intensity: flicker))
        }

        // 4. Fireballs & Blue Barrels
        for fb in engine.fireballs {
            if lights.count >= 24 { break }
            lights.append(SceneLight(pos: SIMD2<Float>(Float(fb.pos.x), Float(fb.pos.y) - 10.0) + shake, z: 36, radius: 125, color: SIMD3<Float>(1.0, 0.45, 0.12), intensity: 1.05))
        }
        for b in engine.barrels where b.kind == .blueFlaming {
            if lights.count >= 28 { break }
            lights.append(SceneLight(pos: SIMD2<Float>(Float(b.pos.x), Float(b.pos.y) - 10.0) + shake, z: 36, radius: 135, color: SIMD3<Float>(0.32, 0.85, 1.0), intensity: 1.0))
        }

        // 5. Stage 4 Golden Rivets
        for r in engine.rivets where !r.isRemoved && lights.count < 31 {
            lights.append(SceneLight(pos: SIMD2<Float>(Float(r.x), Float(r.y)) + shake, z: 32, radius: 80, color: SIMD3<Float>(1.0, 0.88, 0.28), intensity: 0.72))
        }

        if lights.count < 32 {
            lights.append(SceneLight(pos: SIMD2<Float>(360, 160), z: 110, radius: 360, color: SIMD3<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b), intensity: 0.40))
        }
    }

    // MARK: - World Geometry Rendering

    private func drawSidePillars(palette: StagePalette, shake: SIMD2<Float>, time: Float) {
        let pUV = atlas.uvRect(for: .wallPillar, insetPixels: 0.5)
        let em = SIMD4<Float>(palette.girderHighlight.r * 0.75, palette.girderHighlight.g * 0.75, palette.girderHighlight.b * 0.75, 1.0)
        let params = SIMD4<Float>(1.0, 0.65 + 0.12 * sinf(time * 2.4), 1.0, 0.20)
        for ySeg in stride(from: Float(92), through: Float(660), by: Float(84)) {
            emitLitQuad(rect: CGRect(x: Double(2 + shake.x), y: Double(ySeg + shake.y), width: 32, height: 84), uv: pUV, color: SIMD4<Float>(0.85, 0.90, 0.98, 1.0), emissiveTint: em, params: params)
            emitLitQuad(rect: CGRect(x: Double(686 + shake.x), y: Double(ySeg + shake.y), width: 32, height: 84), uv: pUV, color: SIMD4<Float>(0.85, 0.90, 0.98, 1.0), emissiveTint: em, params: params)
        }
    }

    private func drawElevatorShafts(bp: StageBlueprint, palette: StagePalette, shake: SIMD2<Float>) {
        let cableCol = SIMD4<Float>(palette.girderHighlight.r, palette.girderHighlight.g, palette.girderHighlight.b, 0.45)
        for def in bp.elevators {
            let x = Float(def.x) + shake.x
            addPanel(x: x - 1.5, y: Float(def.minY - 8), w: 3.0, h: Float(def.maxY - def.minY + 18), cornerRadius: 1, border: 0, fill: cableCol, borderColor: .zero)
        }
    }

    private func drawStageGirders(engine: GameEngine, bp: StageBlueprint, palette: StagePalette, shake: SIMD2<Float>) {
        let gUV = atlas.uvRect(for: .girderSolid, insetPixels: 0.5)
        let cUV = atlas.uvRect(for: .conveyorBelt, insetPixels: 0.5)
        let stubUV = atlas.uvRect(for: .girderStub, insetPixels: 0.5)

        let gm = palette.girderMain
        let gh = palette.girderHighlight
        let girderTint = SIMD4<Float>(0.35 + gm.r * 0.70, 0.35 + gm.g * 0.70, 0.38 + gm.b * 0.70, 1.0)
        let convTint = SIMD4<Float>(0.90, 0.92, 0.96, 1.0)
        let convEm = SIMD4<Float>(1.0, 0.72, 0.24, 1.0)

        let dropY = Float(engine.collapseOffset)

        for seg in bp.girders {
            let segCollapse: Float = (bp.stage == .rivets && seg.id > 0) ? dropY * Float(seg.id) * 0.35 : 0
            // Split segment at any removed Golden Rivets in Stage 4
            var intervals: [(Double, Double)] = [(seg.minX, seg.maxX)]
            if bp.stage == .rivets {
                let removed = engine.rivets.filter { $0.girderId == seg.id && $0.isRemoved }.sorted { $0.x < $1.x }
                if !removed.isEmpty {
                    intervals.removeAll()
                    var cursor = seg.minX
                    for r in removed {
                        let gapL = max(cursor, r.x - RivetDef.gapHalfWidth)
                        if gapL > cursor + 2 { intervals.append((cursor, gapL)) }
                        cursor = min(seg.maxX, r.x + RivetDef.gapHalfWidth)
                    }
                    if seg.maxX > cursor + 2 { intervals.append((cursor, seg.maxX)) }
                }
            }

            let isConveyor: Bool
            if case .conveyor = seg.kind { isConveyor = true } else { isConveyor = false }

            for (ia, ib) in intervals {
                let span = ib - ia
                let tiles = max(1, Int(ceil(span / 44.0)))
                let tileW = span / Double(tiles)

                for t in 0..<tiles {
                    let ax = ia + Double(t) * tileW
                    let bx = ax + tileW
                    let ay = seg.y(atX: ax) + Double(segCollapse)
                    let by = seg.y(atX: bx) + Double(segCollapse)
                    let center = SIMD2<Float>(Float((ax + bx) * 0.5), Float((ay + by) * 0.5) + 8.5) + shake
                    let angle = atan2f(Float(by - ay), Float(bx - ax))
                    let segLen = hypotf(Float(bx - ax), Float(by - ay))

                    let isCutEdge = (bp.stage == .rivets) && ((ia > seg.minX + 1 && t == 0) || (ib < seg.maxX - 1 && t == tiles - 1))
                    let uvToUse = isConveyor ? cUV : (isCutEdge ? stubUV : gUV)

                    emitLitQuadRotated(
                        center: center,
                        size: SIMD2<Float>(segLen + 0.5, 19.0),
                        rotation: angle,
                        uv: uvToUse,
                        color: isConveyor ? convTint : girderTint,
                        emissiveTint: isConveyor ? convEm : SIMD4<Float>(gh.r, gh.g, gh.b, 1.0),
                        params: SIMD4<Float>(1.0, isConveyor ? 0.55 : 0.42, 1.2, 0.16)
                    )
                }
            }
        }
    }

    private func drawLadders(engine: GameEngine, bp: StageBlueprint, palette: StagePalette, shake: SIMD2<Float>) {
        let solidUV = atlas.uvRect(for: .ladderSolid, insetPixels: 0.5)
        let brokenTopUV = atlas.uvRect(for: .ladderBrokenTop, insetPixels: 0.5)
        let brokenBotUV = atlas.uvRect(for: .ladderBrokenBot, insetPixels: 0.5)

        let lc = palette.ladderColor
        let tint = SIMD4<Float>(0.50 + lc.r * 0.55, 0.50 + lc.g * 0.55, 0.50 + lc.b * 0.55, 1.0)
        let dropY = Float(engine.collapseOffset) * 0.6

        for lad in bp.ladders {
            let x = Float(lad.x) + shake.x
            let w: Float = 26.0
            let yTop = Float(lad.topY) + shake.y + dropY
            var yBot = Float(lad.botY) + shake.y + dropY

            switch lad.kind {
            case .solid:
                let mid = (yTop + yBot) * 0.5
                emitLitQuad(rect: CGRect(x: Double(x - w * 0.5), y: Double(yTop + 2), width: Double(w), height: Double(mid - yTop - 2)), uv: solidUV, color: tint, emissiveTint: SIMD4<Float>(0, 0, 0, 1), params: SIMD4<Float>(1, 0, 1.2, 0.18))
                emitLitQuad(rect: CGRect(x: Double(x - w * 0.5), y: Double(mid), width: Double(w), height: Double(yBot - mid)), uv: solidUV, color: tint, emissiveTint: SIMD4<Float>(0, 0, 0, 1), params: SIMD4<Float>(1, 0, 1.2, 0.18))

            case let .broken(gapTop, gapBot):
                emitLitQuad(rect: CGRect(x: Double(x - w * 0.5), y: Double(yTop + 2), width: Double(w), height: Double(Float(gapTop) + shake.y - yTop)), uv: brokenTopUV, color: tint, emissiveTint: SIMD4<Float>(0, 0, 0, 1), params: SIMD4<Float>(1, 0, 1.2, 0.18))
                emitLitQuad(rect: CGRect(x: Double(x - w * 0.5), y: Double(Float(gapBot) + shake.y), width: Double(w), height: Double(yBot - (Float(gapBot) + shake.y))), uv: brokenBotUV, color: tint, emissiveTint: SIMD4<Float>(0, 0, 0, 1), params: SIMD4<Float>(1, 0, 1.2, 0.18))

            case .retractable:
                let fullSpan = yBot - yTop
                yBot = yTop + fullSpan * Float(max(0.25, engine.retractExtension))
                emitLitQuad(rect: CGRect(x: Double(x - w * 0.5), y: Double(yTop + 2), width: Double(w), height: Double(yBot - yTop)), uv: solidUV, color: tint, emissiveTint: SIMD4<Float>(0, 0, 0, 1), params: SIMD4<Float>(1, 0, 1.2, 0.18))
            }
        }
    }

    private func drawElevators(engine: GameEngine, palette: StagePalette, shake: SIMD2<Float>) {
        let uv = atlas.uvRect(for: .elevatorCar)
        let em = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        for el in engine.elevators {
            let rect = CGRect(
                x: Double(Float(el.x - el.width * 0.5) + shake.x),
                y: Double(Float(el.y) + shake.y - 3),
                width: el.width,
                height: 22.0
            )
            emitLitQuad(rect: rect, uv: uv, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: em, params: SIMD4<Float>(1, 0.65, 1.2, 0.2))
        }
    }

    private func drawRivets(engine: GameEngine, shake: SIMD2<Float>) {
        let uv = atlas.uvRect(for: .rivetGold)
        for r in engine.rivets where !r.isRemoved {
            let rect = CGRect(x: Double(Float(r.x) + shake.x - 12), y: Double(Float(r.y) + shake.y - 9), width: 24, height: 22)
            emitLitQuad(rect: rect, uv: uv, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.15, 0.95, 0.25, 1.0), params: SIMD4<Float>(1, 0.72, 1.3, 0.25))
        }
    }

    private func drawItemsAndOilDrum(engine: GameEngine, shake: SIMD2<Float>, time: Float) {
        // Hammer Pickups
        let hUV = atlas.uvRect(for: .hammerPickup)
        for hm in engine.activeHammers {
            let bob = sinf(time * 4.2 + Float(hm.id)) * 2.5
            let rect = CGRect(x: Double(Float(hm.pos.x) + shake.x - 16), y: Double(Float(hm.pos.y) + shake.y - 16 + bob), width: 32, height: 32)
            emitLitQuad(rect: rect, uv: hUV, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.1, 0.9, 0.25, 1.0), params: SIMD4<Float>(1, 0.65, 1.2, 0.2))
        }

        // Bonus Items
        for item in engine.activeBonusItems {
            let sp: SpriteID
            switch item.kind {
            case .purse:   sp = .itemPurse
            case .parasol: sp = .itemParasol
            case .hat:     sp = .itemHat
            }
            let bob = sinf(time * 3.5 + Float(item.id)) * 1.5
            let rect = CGRect(x: Double(Float(item.pos.x) + shake.x - 15), y: Double(Float(item.pos.y) + shake.y - 26 + bob), width: 30, height: 30)
            emitLitQuad(rect: rect, uv: atlas.uvRect(for: sp), color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.0, 0.55, 0.85, 1.0), params: SIMD4<Float>(1, 0.55, 1.2, 0.2))
        }

        // Burning Oil Drum (Stage 1 & Stage 2)
        if let drum = engine.blueprint.oilDrumPos {
            let uv = atlas.uvRect(for: engine.isOilDrumLit ? .oilDrum1 : .oilDrum0)
            let rect = CGRect(x: Double(Float(drum.x) + shake.x - 19), y: Double(Float(drum.y) + shake.y - 40), width: 38, height: 44)
            emitLitQuad(rect: rect, uv: uv, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.3, 0.68, 0.18, 1.0), params: SIMD4<Float>(1, engine.isOilDrumLit ? 1.15 : 0.2, 1.2, 0.2))
        }
    }

    // MARK: - Giant Gorilla & Pauline

    private func drawGorillaAndDamsel(engine: GameEngine, palette: StagePalette, shake: SIMD2<Float>, time: Float) {
        let g = engine.gorilla

        // Decorative barrel stack beside Gorilla on Stage 1
        if engine.currentStage == .girders {
            let stackPos = SIMD2<Float>(Float(engine.blueprint.gorillaPos.x) - 52.0, Float(engine.blueprint.gorillaPos.y))
            let bUV = atlas.uvRect(for: .barrelSide0)
            for row in 0..<2 {
                for col in 0..<2 {
                    let rect = CGRect(x: Double(stackPos.x - 18 + Float(col) * 18 + shake.x), y: Double(stackPos.y - 18 - Float(row) * 18 + shake.y), width: 20, height: 20)
                    emitLitQuad(rect: rect, uv: bUV, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(0, 0, 0, 1), params: SIMD4<Float>(1, 0, 1, 0))
                }
            }
        }

        let sprite: SpriteID
        var flipX: Float = 1.0
        switch g.state {
        case .idle:
            sprite = .gorillaIdle
        case .beatingChest:
            sprite = .gorillaBeatChest
            flipX = Int(g.animPhase * 2.0) % 2 == 0 ? 1.0 : -1.0
        case .grabbingBarrel, .throwingBarrel:
            sprite = .gorillaThrow
        case let .pacing(dir):
            sprite = Int(g.animPhase * 2.0) % 2 == 0 ? .gorillaIdle : .gorillaBeatChest
            flipX = dir >= 0 ? 1.0 : -1.0
        case .falling, .knockedOut:
            sprite = .gorillaFalling
        }

        var gUV = atlas.uvRect(for: sprite)
        if flipX < 0 {
            gUV = SIMD4<Float>(gUV.z, gUV.y, gUV.x, gUV.w)
        }
        let gw: Float = 108.0
        let gh: Float = 94.0
        let gx = Float(g.pos.x) + shake.x
        let gy = Float(g.pos.y) + shake.y
        emitLitQuad(
            rect: CGRect(x: Double(gx - gw * 0.5), y: Double(gy - gh + 6.0), width: Double(gw), height: Double(gh)),
            uv: gUV,
            color: SIMD4<Float>(1, 1, 1, 1),
            emissiveTint: SIMD4<Float>(1.0, 0.9, 0.7, flipX),
            params: SIMD4<Float>(1.0, 0.45, 1.0, 0.1)
        )

        // Pauline / Damsel
        let dPos = SIMD2<Float>(Float(engine.blueprint.damselPos.x), Float(engine.blueprint.damselPos.y)) + shake
        let waving = Int(time * 4.5) % 2 == 0
        let dUV = atlas.uvRect(for: waving ? .damselWave : .damselIdle)
        emitLitQuad(
            rect: CGRect(x: Double(dPos.x - 28), y: Double(dPos.y - 58), width: 56, height: 62),
            uv: dUV,
            color: SIMD4<Float>(1, 1, 1, 1),
            emissiveTint: SIMD4<Float>(0, 0, 0, 1),
            params: SIMD4<Float>(1, 0, 1, 0.1)
        )

        // Floating "HELP!" badge or Rescue Heart
        switch engine.phase {
        case .stageClear, .rivetCollapse:
            let hUV = atlas.uvRect(for: .heartGlow)
            let hRect = CGRect(x: Double((dPos.x + Float(engine.hero.pos.x)) * 0.5 - 16), y: Double(dPos.y - 62), width: 32, height: 32)
            emitLitQuad(rect: hRect, uv: hUV, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.25, 0.35, 0.65, 1), params: SIMD4<Float>(1, 1.1, 1, 0.2))
        default:
            let pulse: Float = waving ? 1.0 : 0.72
            let bobY: Float = waving ? -3.0 : 0.0
            addPanel(
                x: dPos.x + 22,
                y: dPos.y - 62 + bobY,
                w: 56,
                h: 22,
                cornerRadius: 7,
                border: 1.0,
                fill: SIMD4<Float>(0.02, 0.04, 0.10, 0.80 * pulse),
                borderColor: SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 0.82 * pulse)
            )
            emitText("HELP!", x: dPos.x + 50, y: dPos.y - 59 + bobY, fontSize: 11.0, style: .heading, align: .center, color: SIMD4<Float>(1.15 * pulse, 0.95 * pulse, 0.35 * pulse, pulse))
        }
    }

    // MARK: - Enemies

    private func drawEnemies(engine: GameEngine, shake: SIMD2<Float>, time: Float) {
        // Barrels
        for b in engine.barrels {
            let bx = Float(b.pos.x) + shake.x
            let by = Float(b.pos.y) + shake.y
            let frameIdx = Int(abs(b.rollAngle)) % 2
            let sprite: SpriteID
            let size: SIMD2<Float>
            let rot: Float
            if case .climbingDownLadder = b.state {
                sprite = .barrelFront
                size = SIMD2<Float>(30, 28)
                rot = 0
            } else {
                sprite = b.kind == .blueFlaming
                    ? (frameIdx == 0 ? .barrelBlue0 : .barrelBlue1)
                    : (frameIdx == 0 ? .barrelSide0 : .barrelSide1)
                size = SIMD2<Float>(28, 28)
                rot = Float(b.rollAngle)
            }
            emitLitQuadRotated(
                center: SIMD2<Float>(bx, by - 11.0),
                size: size,
                rotation: rot,
                uv: atlas.uvRect(for: sprite),
                color: SIMD4<Float>(1, 1, 1, 1),
                emissiveTint: b.kind == .blueFlaming ? SIMD4<Float>(0.45, 1.15, 1.35, 1) : SIMD4<Float>(0, 0, 0, 1),
                params: SIMD4<Float>(1, b.kind == .blueFlaming ? 0.95 : 0.0, 1.2, 0.2)
            )
        }

        // Pie / Cement Tubs
        let pUV = atlas.uvRect(for: .pieTub)
        for pt in engine.pieTubs {
            let rect = CGRect(x: Double(Float(pt.pos.x) + shake.x - 16), y: Double(Float(pt.pos.y) + shake.y - 24), width: 32, height: 26)
            emitLitQuad(rect: rect, uv: pUV, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.15, 0.78, 0.22, 1), params: SIMD4<Float>(1, 0.55, 1.2, 0.2))
        }

        // Bouncing Springs
        for sp in engine.springs {
            let uv = atlas.uvRect(for: sp.compression > 0.35 ? .springComp : .springExt)
            let rect = CGRect(x: Double(Float(sp.pos.x) + shake.x - 14), y: Double(Float(sp.pos.y) + shake.y - 30), width: 28, height: 32)
            emitLitQuad(rect: rect, uv: uv, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.2, 0.85, 0.3, 1), params: SIMD4<Float>(1, 0.65, 1.3, 0.2))
        }

        // Living Flame Fireballs
        for fb in engine.fireballs {
            let fUV = atlas.uvRect(for: Int(fb.animPhase) % 2 == 0 ? .fireball0 : .fireball1)
            let flip: Float = fb.dirX >= 0 ? 1.0 : -1.0
            let uv = flip < 0 ? SIMD4<Float>(fUV.z, fUV.y, fUV.x, fUV.w) : fUV
            let rect = CGRect(x: Double(Float(fb.pos.x) + shake.x - 16), y: Double(Float(fb.pos.y) + shake.y - 30), width: 32, height: 32)
            emitLitQuad(rect: rect, uv: uv, color: SIMD4<Float>(1, 1, 1, 1), emissiveTint: SIMD4<Float>(1.25 + 0.15 * sinf(time * 22.0), 0.72, 0.18, flip), params: SIMD4<Float>(1, 1.05, 1.2, 0.2))
        }
    }

    // MARK: - Realistic Multi-Jointed Hero

    private func drawHero(_ hero: Hero, shake: SIMD2<Float>, time: Float) {
        let sprite: SpriteID
        var flipX: Float = hero.facing >= 0 ? 1.0 : -1.0

        if hero.isHoldingHammer {
            sprite = Int(hero.hammerSwingPhase) % 2 == 0 ? .heroHammerUp : .heroHammerDown
        } else if hero.onLadder {
            sprite = Int(hero.animPhase) % 2 == 0 ? .heroClimb0 : .heroClimb1
            flipX = 1.0
        } else if !hero.onGround {
            sprite = .heroJump
        } else if abs(hero.vel.x) > 8.0 {
            let runFrames: [SpriteID] = [.heroRun0, .heroRun1, .heroRun2, .heroRun3]
            sprite = runFrames[Int(floor(abs(hero.animPhase))) % runFrames.count]
        } else {
            sprite = .heroIdle
        }

        let px = Float(hero.pos.x) + shake.x
        let py = Float(hero.pos.y) + shake.y
        // Bay clearance is ~88px; 72x72 quad renders Hero at ~65px (~74% bay height)
        let size: Float = 72.0

        if hero.onGround && !hero.onLadder {
            emitLitQuad(
                rect: CGRect(x: Double(px - 20), y: Double(py - 5), width: 40, height: 11),
                uv: atlas.uvRect(for: .softGlow),
                color: SIMD4<Float>(0, 0, 0, 0.56),
                emissiveTint: SIMD4<Float>(0, 0, 0, 1),
                params: SIMD4<Float>(0, 0, 1, 0)
            )
        }

        var uv = atlas.uvRect(for: sprite)
        if flipX < 0 {
            uv = SIMD4<Float>(uv.z, uv.y, uv.x, uv.w)
        }
        let bob: Float = (!hero.onGround || hero.onLadder) ? 0.0 : sinf(Float(hero.animPhase) * 2.0) * 1.2
        emitLitQuad(
            rect: CGRect(x: Double(px - size * 0.5), y: Double(py - size + 5.0 + bob), width: Double(size), height: Double(size)),
            uv: uv,
            color: SIMD4<Float>(1, 1, 1, 1),
            emissiveTint: SIMD4<Float>(1.15, 0.95, 0.35, flipX),
            params: SIMD4<Float>(1.0, hero.isHoldingHammer ? (0.85 + 0.15 * sinf(time * 24.0)) : 0.0, 1.1, 0.14)
        )
    }

    private func drawHeroDead(_ hero: Hero, shake: SIMD2<Float>, time: Float) {
        let px = Float(hero.pos.x) + shake.x
        let py = Float(hero.pos.y) + shake.y - 30.0
        emitLitQuadRotated(
            center: SIMD2<Float>(px, py),
            size: SIMD2<Float>(66, 66),
            rotation: time * 11.0,
            uv: atlas.uvRect(for: .heroDead),
            color: SIMD4<Float>(1, 1, 1, 1),
            emissiveTint: SIMD4<Float>(0, 0, 0, 1),
            params: SIMD4<Float>(1, 0, 1, 0)
        )
    }

    // MARK: - Additive HDR VFX

    private func drawAdditiveVFX(engine: GameEngine, palette: StagePalette, shake: SIMD2<Float>, time: Float) {
        let pSec = SIMD3<Float>(palette.girderHighlight.r, palette.girderHighlight.g, palette.girderHighlight.b)
        for mote in ambientMotes {
            let pulse = 0.45 + 0.55 * sinf(time * 2.2 + mote.phase)
            emitAdditiveSprite(.softGlow, center: mote.pos, size: SIMD2<Float>(mote.size, mote.size), rotation: 0, color: SIMD4<Float>(pSec.x, pSec.y, pSec.z, 0.15 * pulse))
        }

        if let drum = engine.blueprint.oilDrumPos, engine.isOilDrumLit {
            let dp = SIMD2<Float>(Float(drum.x), Float(drum.y) - 28.0) + shake
            let p = 0.72 + 0.28 * sinf(time * 18.0)
            emitAdditiveSprite(.softGlow, center: dp, size: SIMD2<Float>(64, 64), rotation: 0, color: SIMD4<Float>(1.25, 0.52, 0.12, 0.36 * p))
        }

        for sp in engine.sparks {
            let life = Float(max(0.0, 1.0 - sp.age / sp.lifetime))
            let vel = SIMD2<Float>(Float(sp.vel.x), Float(sp.vel.y))
            let spd = simd_length(vel)
            let ang = spd > 1.0 ? atan2f(vel.y, vel.x) : 0
            let len = max(8.0, min(28.0, Float(sp.size) * 3.8 + spd * 0.08))
            emitAdditiveSprite(.sparkStreak, center: SIMD2<Float>(Float(sp.pos.x), Float(sp.pos.y)) + shake, size: SIMD2<Float>(len, max(4.0, Float(sp.size) * 2.1)), rotation: ang, color: SIMD4<Float>(sp.color.r * 1.4, sp.color.g * 1.4, sp.color.b * 1.4, life))
        }
    }

    // MARK: - HUD & Glass Overlays

    private func drawFloatingScores(engine: GameEngine, shake: SIMD2<Float>) {
        for fs in engine.floatingScores {
            let progress = Float(fs.age / fs.lifetime)
            let alpha = max(0.0, 1.0 - progress * progress)
            let pop: Float = progress < 0.14 ? (0.78 + (progress / 0.14) * 0.32) : 1.05
            emitText(fs.text, x: Float(fs.pos.x) + shake.x, y: Float(fs.pos.y) + shake.y, fontSize: 15.5 * pop, style: .display, align: .center, color: SIMD4<Float>(fs.color.r * 1.3, fs.color.g * 1.3, fs.color.b * 1.3, alpha))
        }
    }

    private func drawHUD(engine: GameEngine, bp: StageBlueprint, palette: StagePalette, time: Float) {
        let p1 = SIMD4<Float>(palette.hudPrimary.r, palette.hudPrimary.g, palette.hudPrimary.b, 1.0)
        let p2 = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        let glassFill = SIMD4<Float>(0.025, 0.036, 0.068, 0.78)
        let glassBorder = SIMD4<Float>(palette.girderHighlight.r * 0.75, palette.girderHighlight.g * 0.75, palette.girderHighlight.b * 0.75, 0.42)

        addPanel(x: 16, y: 10, w: 186, h: 46, cornerRadius: 9, border: 1.2, fill: glassFill, borderColor: glassBorder)
        emitText("1UP SCORE", x: 28, y: 13, fontSize: 9.5, style: .hudLabel, align: .left, color: p1)
        emitText("\(engine.score)", x: 28, y: 27, fontSize: 19.0, style: .hudNumber, align: .left, color: SIMD4<Float>(1, 1, 1, 1))

        addPanel(x: 214, y: 10, w: 292, h: 46, cornerRadius: 9, border: 1.2, fill: glassFill, borderColor: glassBorder)
        emitText("HIGH SCORE", x: 360, y: 13, fontSize: 9.5, style: .hudLabel, align: .center, color: p2)
        emitText("\(engine.highScore)", x: 360, y: 27, fontSize: 19.0, style: .hudNumber, align: .center, color: SIMD4<Float>(1.0, 0.94, 0.55, 1.0))

        addPanel(x: 518, y: 10, w: 186, h: 46, cornerRadius: 9, border: 1.2, fill: glassFill, borderColor: glassBorder)
        emitText("ROUND \(engine.round)", x: 692, y: 13, fontSize: 9.5, style: .hudLabel, align: .right, color: p1)
        emitText("L=\(String(format: "%02d", (engine.round - 1) * 4 + bp.stage.rawValue + 1))", x: 692, y: 27, fontSize: 17.5, style: .hudNumber, align: .right, color: SIMD4<Float>(1, 1, 1, 1))

        // Stage Meter Strip + Bonus Box
        let lowBonus = engine.bonusRemaining <= 1000 && engine.bonusRemaining > 0
        let bonusCol: SIMD4<Float> = lowBonus && (Int(time * 6.0) % 2 == 0)
            ? SIMD4<Float>(1.25, 0.24, 0.30, 1.0)
            : SIMD4<Float>(0.24, 0.96, 1.15, 1.0)
        addPanel(x: 16, y: 62, w: 688, h: 24, cornerRadius: 7, border: 1.1, fill: glassFill, borderColor: glassBorder)
        emitText(bp.stage.meterTitle, x: 28, y: 65.5, fontSize: 11.0, style: .hudLabel, align: .left, color: p2)
        if engine.hero.isHoldingHammer {
            let hFrac = Float(engine.hero.hammerTimer / ArenaSpec.hammerDuration)
            addPanel(x: 270, y: 68, w: 200 * hFrac, h: 12, cornerRadius: 4, border: 0, fill: SIMD4<Float>(1.25, 1.05, 0.25, 1.0), borderColor: .zero)
        }
        emitText("BONUS  \(engine.bonusRemaining)", x: 692, y: 64.5, fontSize: 12.5, style: .hudNumber, align: .right, color: bonusCol)

        if engine.extraLifeFlashTimer > 0 && Int(time * 8.0) % 2 == 0 {
            emitText("EXTRA LIFE AWARDED!", x: 360, y: 92, fontSize: 20.0, style: .display, align: .center, color: SIMD4<Float>(1.3, 1.15, 0.35, 1.0))
        }

        // Bottom Reserve Lives + Status Strip
        addPanel(x: 16, y: 716, w: 688, h: 42, cornerRadius: 10, border: 1.0, fill: SIMD4<Float>(0.018, 0.026, 0.048, 0.72), borderColor: glassBorder * SIMD4<Float>(1, 1, 1, 0.7))
        let reserve = max(0, engine.lives - 1)
        let pUV = atlas.uvRect(for: .heroPortrait)
        for i in 0..<min(5, reserve) {
            emitOverlaySprite(rect: CGRect(x: 28 + Double(i) * 30, y: 724, width: 26, height: 26), uv: pUV, color: SIMD4<Float>(1, 1, 1, 1))
        }
        if reserve == 0 {
            emitText("LAST LIFE", x: 30, y: 728, fontSize: 11.0, style: .hudLabel, align: .left, color: SIMD4<Float>(1.15, 0.32, 0.38, 0.92))
        }

        let padLabel = connectedControllerName.map { "PAD: \($0.uppercased())" } ?? "KEYBOARD + MOUSE"
        emitText(padLabel, x: 360, y: 729, fontSize: 10.5, style: .hudLabel, align: .center, color: SIMD4<Float>(0.72, 0.82, 0.96, 0.75))
        let rightBadge = (isMuted ? "MUTED  •  " : "") + displayMode.title.uppercased()
        emitText(rightBadge, x: 690, y: 729, fontSize: 10.5, style: .hudLabel, align: .right, color: p2 * SIMD4<Float>(1, 1, 1, 0.85))
    }

    private func drawStageIntroBanner(bp: StageBlueprint, palette: StagePalette) {
        let pAcc = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        addPanel(x: 130, y: 248, w: 460, h: 120, cornerRadius: 16, border: 1.8, fill: SIMD4<Float>(0.02, 0.03, 0.07, 0.86), borderColor: pAcc)
        emitText("ROUND \(bp.round)  •  \(palette.name.uppercased())", x: 360, y: 266, fontSize: 13.0, style: .hudLabel, align: .center, color: pAcc)
        emitText("HOW HIGH CAN YOU GET?", x: 360, y: 292, fontSize: 24.0, style: .titleLogo, align: .center, color: SIMD4<Float>(1.2, 1.12, 0.42, 1.0))
        emitText(bp.stage.meterTitle, x: 360, y: 334, fontSize: 13.5, style: .hudLabel, align: .center, color: SIMD4<Float>(0.88, 0.94, 1.0, 0.92))
    }

    private func drawStageClearOverlay(awarded: Int, palette: StagePalette) {
        let pAcc = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        addPanel(x: 130, y: 240, w: 460, h: 155, cornerRadius: 16, border: 2.0, fill: SIMD4<Float>(0.02, 0.035, 0.08, 0.90), borderColor: pAcc)
        emitText("STAGE CLEAR!", x: 360, y: 264, fontSize: 32.0, style: .titleLogo, align: .center, color: SIMD4<Float>(1.25, 1.12, 0.35, 1.0))
        emitText("TIME BONUS  +\(awarded)", x: 360, y: 324, fontSize: 20.0, style: .hudNumber, align: .center, color: pAcc)
    }

    private func drawTitleOverlay(engine: GameEngine, palette: StagePalette, time: Float) {
        let border = SIMD4<Float>(palette.girderHighlight.r, palette.girderHighlight.g, palette.girderHighlight.b, 0.72)
        let accent = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        addPanel(x: 64, y: 98, w: 592, h: 596, cornerRadius: 18, border: 1.8, fill: SIMD4<Float>(0.016, 0.024, 0.055, 0.84), borderColor: border)

        emitText("KILLER GORILLA", x: 360, y: 112, fontSize: 44.0, style: .titleLogo, align: .center, color: SIMD4<Float>(1.30, 0.32, 0.42, 1.0))
        emitText("ACORNSOFT  •  PS5 2027 REMASTER", x: 360, y: 170, fontSize: 12.5, style: .hudLabel, align: .center, color: accent)

        // Hero & Gorilla + Scoring Legend Card
        addPanel(x: 92, y: 198, w: 536, h: 80, cornerRadius: 12, border: 1.0, fill: SIMD4<Float>(0.03, 0.048, 0.095, 0.78), borderColor: SIMD4<Float>(1, 1, 1, 0.14))
        emitOverlaySprite(rect: CGRect(x: 112, y: 208, width: 64, height: 60), uv: atlas.uvRect(for: .gorillaBeatChest), color: SIMD4<Float>(1, 1, 1, 1))
        emitOverlaySprite(rect: CGRect(x: 184, y: 214, width: 52, height: 52), uv: atlas.uvRect(for: .heroHammerDown), color: SIMD4<Float>(1, 1, 1, 1))
        emitOverlaySprite(rect: CGRect(x: 254, y: 222, width: 32, height: 32), uv: atlas.uvRect(for: .barrelSide0), color: SIMD4<Float>(1, 1, 1, 1))
        emitText("JUMP  100", x: 292, y: 224, fontSize: 11.5, style: .hudLabel, align: .left, color: SIMD4<Float>(0.88, 0.94, 1.0, 0.95))
        emitText("SMASH 300", x: 292, y: 242, fontSize: 11.5, style: .hudNumber, align: .left, color: SIMD4<Float>(1.25, 1.05, 0.35, 1.0))

        emitOverlaySprite(rect: CGRect(x: 420, y: 222, width: 32, height: 32), uv: atlas.uvRect(for: .fireball0), color: SIMD4<Float>(1, 1, 1, 1))
        emitText("SMASH 500", x: 458, y: 224, fontSize: 11.5, style: .hudNumber, align: .left, color: SIMD4<Float>(1.2, 0.65, 0.25, 1.0))
        emitText("RIVET 100", x: 458, y: 242, fontSize: 11.5, style: .hudLabel, align: .left, color: accent)

        emitText("HALL OF FAME", x: 360, y: 294, fontSize: 15.0, style: .heading, align: .center, color: border)
        addPanel(x: 112, y: 318, w: 496, h: 222, cornerRadius: 12, border: 1.0, fill: SIMD4<Float>(0.015, 0.022, 0.048, 0.68), borderColor: SIMD4<Float>(1, 1, 1, 0.12))

        for (idx, entry) in engine.highScoreStore.entries.enumerated() {
            let rowY = 328 + Float(idx) * 25.2
            let col: SIMD4<Float> = idx == 0
                ? SIMD4<Float>(1.25, 1.05, 0.32, 1.0)
                : (idx == 1 ? SIMD4<Float>(0.90, 0.95, 1.05, 0.96) : SIMD4<Float>(0.78, 0.86, 0.96, 0.88))
            emitText("\(idx + 1).", x: 146, y: rowY, fontSize: 13.5, style: .hudNumber, align: .left, color: col)
            emitText(entry.initials, x: 204, y: rowY, fontSize: 13.5, style: .hudNumber, align: .left, color: col)
            emitText("\(entry.score)", x: 472, y: rowY, fontSize: 13.5, style: .hudNumber, align: .right, color: col)
            emitText("RD \(entry.round)", x: 576, y: rowY, fontSize: 12.5, style: .hudLabel, align: .right, color: SIMD4<Float>(palette.hudPrimary.r, palette.hudPrimary.g, palette.hudPrimary.b, 0.95))
        }

        let promptPulse: Float = 0.72 + 0.28 * sinf(time * 4.5)
        let prompt: String
        switch activeGlyphStyle {
        case .playStation:   prompt = "PRESS CROSS (✕) TO START"
        case .xbox:          prompt = "PRESS A TO START"
        case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO START"
        }
        addPanel(x: 162, y: 556, w: 396, h: 42, cornerRadius: 21, border: 1.5, fill: SIMD4<Float>(0.04, 0.14, 0.26, 0.82 * promptPulse), borderColor: accent * SIMD4<Float>(1, 1, 1, promptPulse))
        emitText(prompt, x: 360, y: 567, fontSize: 14.5, style: .heading, align: .center, color: SIMD4<Float>(1.2, 1.2, 1.2, promptPulse))

        emitText("CLIMB LADDERS, LEAP BARRELS, AND REACH PAULINE ACROSS 4 STAGES!", x: 360, y: 614, fontSize: 11.0, style: .body, align: .center, color: accent)
        emitText("P PAUSE   •   G DISPLAY MODE   •   M MUTE   •   F FULLSCREEN", x: 360, y: 642, fontSize: 10.5, style: .hudLabel, align: .center, color: SIMD4<Float>(0.68, 0.78, 0.92, 0.82))
    }

    private func drawHighScoreEntryOverlay(state: HighScoreEntryState, palette: StagePalette, time: Float) {
        let gold = SIMD4<Float>(1.25, 1.05, 0.30, 1.0)
        let acc = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        addPanel(x: 90, y: 185, w: 540, h: 336, cornerRadius: 16, border: 2.0, fill: SIMD4<Float>(0.02, 0.03, 0.07, 0.92), borderColor: gold)

        emitText("NEW HIGH SCORE!", x: 360, y: 208, fontSize: 30.0, style: .titleLogo, align: .center, color: gold)
        emitText("SCORE \(state.score)   •   ROUND \(state.round)", x: 360, y: 256, fontSize: 15.0, style: .hudNumber, align: .center, color: acc)
        emitText("ENTER YOUR INITIALS", x: 360, y: 294, fontSize: 13.0, style: .hudLabel, align: .center, color: SIMD4<Float>(1, 1, 1, 0.92))

        let blink = Int(time * 5.0) % 2 == 0
        for slot in 0..<3 {
            let cx = 278 + Float(slot) * 82
            let ch = String(HighScoreEntryState.alphabet[state.letters[slot]])
            let isActive = slot == state.activeSlot
            addPanel(x: cx - 30, y: 338, w: 60, h: 68, cornerRadius: 10, border: isActive ? 2.2 : 1.0, fill: SIMD4<Float>(0.04, 0.06, 0.14, 0.85), borderColor: isActive ? (blink ? acc : gold) : SIMD4<Float>(1, 1, 1, 0.25))
            emitText(ch, x: cx, y: 349, fontSize: 34.0, style: .titleLogo, align: .center, color: isActive ? gold : SIMD4<Float>(1, 1, 1, 1))
        }

        let hint: String
        switch activeGlyphStyle {
        case .playStation:   hint = "D-PAD LETTER / SLOT   •   CROSS NEXT   •   CIRCLE BACK"
        case .xbox:          hint = "D-PAD LETTER / SLOT   •   A NEXT   •   B BACK"
        case .keyboardMouse: hint = "TYPE INITIALS OR ARROWS + RETURN TO SAVE"
        }
        emitText(hint, x: 360, y: 458, fontSize: 11.0, style: .hudLabel, align: .center, color: SIMD4<Float>(0.72, 0.82, 0.96, 0.85))
    }

    private func drawGameOverOverlay(engine: GameEngine, palette: StagePalette, time: Float) {
        let pri = SIMD4<Float>(palette.hudPrimary.r, palette.hudPrimary.g, palette.hudPrimary.b, 1.0)
        let acc = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        addPanel(x: 80, y: 120, w: 560, h: 482, cornerRadius: 18, border: 2.0, fill: SIMD4<Float>(0.018, 0.024, 0.055, 0.90), borderColor: pri)

        emitText("GAME OVER", x: 360, y: 144, fontSize: 40.0, style: .titleLogo, align: .center, color: pri)
        emitText("FINAL SCORE \(engine.score)   •   ROUND \(engine.round)", x: 360, y: 198, fontSize: 15.0, style: .hudNumber, align: .center, color: SIMD4<Float>(1.2, 1.05, 0.35, 1.0))

        emitText("HIGH SCORES", x: 360, y: 236, fontSize: 14.0, style: .heading, align: .center, color: acc)
        addPanel(x: 120, y: 262, w: 480, h: 218, cornerRadius: 12, border: 1.0, fill: SIMD4<Float>(0.015, 0.020, 0.044, 0.72), borderColor: SIMD4<Float>(1, 1, 1, 0.12))

        for (idx, entry) in engine.highScoreStore.entries.enumerated() {
            let rowY = 272 + Float(idx) * 25.0
            let col = entry.score == engine.score ? SIMD4<Float>(1.25, 1.05, 0.35, 1.0) : SIMD4<Float>(0.85, 0.90, 0.98, 0.92)
            emitText("\(idx + 1).", x: 152, y: rowY, fontSize: 13.0, style: .hudNumber, align: .left, color: col)
            emitText(entry.initials, x: 208, y: rowY, fontSize: 13.0, style: .hudNumber, align: .left, color: col)
            emitText("\(entry.score)", x: 468, y: rowY, fontSize: 13.0, style: .hudNumber, align: .right, color: col)
            emitText("RD \(entry.round)", x: 568, y: rowY, fontSize: 12.0, style: .hudLabel, align: .right, color: pri)
        }

        let pulse: Float = 0.72 + 0.28 * sinf(time * 4.5)
        let prompt: String
        switch activeGlyphStyle {
        case .playStation:   prompt = "PRESS CROSS (✕) TO PLAY AGAIN"
        case .xbox:          prompt = "PRESS A TO PLAY AGAIN"
        case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO PLAY AGAIN"
        }
        addPanel(x: 162, y: 522, w: 396, h: 42, cornerRadius: 21, border: 1.5, fill: SIMD4<Float>(0.04, 0.14, 0.26, 0.80 * pulse), borderColor: acc * SIMD4<Float>(1, 1, 1, pulse))
        emitText(prompt, x: 360, y: 533, fontSize: 14.0, style: .heading, align: .center, color: SIMD4<Float>(1.2, 1.2, 1.2, pulse))
    }

    private func drawPauseOverlay(engine: GameEngine, palette: StagePalette) {
        let acc = SIMD4<Float>(palette.hudAccent.r, palette.hudAccent.g, palette.hudAccent.b, 1.0)
        addPanel(x: 0, y: 0, w: Float(ArenaSpec.width), h: Float(ArenaSpec.height), cornerRadius: 0, border: 0, fill: SIMD4<Float>(0, 0, 0, 0.56), borderColor: .zero)
        addPanel(x: 72, y: 196, w: 576, h: 356, cornerRadius: 18, border: 2.0, fill: SIMD4<Float>(0.02, 0.03, 0.07, 0.94), borderColor: acc)

        emitText("PAUSED", x: 360, y: 218, fontSize: 38.0, style: .titleLogo, align: .center, color: SIMD4<Float>(1.25, 1.05, 0.35, 1.0))

        let lines: [String]
        switch activeGlyphStyle {
        case .playStation:
            lines = [
                "STICKS / D-PAD  :  WALK & CLIMB",
                "CROSS (✕) / SQUARE / R1  :  JUMP",
                "OPTIONS  :  RESUME     •     G  :  DISPLAY MODE",
                "M  :  MUTE     •     F  :  FULLSCREEN"
            ]
        case .xbox:
            lines = [
                "STICKS / D-PAD  :  WALK & CLIMB",
                "A / X / RB  :  JUMP",
                "MENU  :  RESUME     •     G  :  DISPLAY MODE",
                "M  :  MUTE     •     F  :  FULLSCREEN"
            ]
        case .keyboardMouse:
            lines = [
                "ARROWS / WASD / MOUSE  :  WALK & CLIMB",
                "SPACE / Z / SHIFT / CLICK  :  JUMP",
                "G  :  DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "P / ESC  :  RESUME     •     M  :  MUTE"
            ]
        }

        for (idx, line) in lines.enumerated() {
            emitText(line, x: 360, y: 300 + Float(idx) * 38, fontSize: 13.5, style: .body, align: .center, color: SIMD4<Float>(0.88, 0.94, 1.0, 0.95))
        }

        emitText("ROUND \(engine.round)   •   SCORE \(engine.score)", x: 360, y: 496, fontSize: 15.0, style: .hudNumber, align: .center, color: SIMD4<Float>(palette.hudPrimary.r, palette.hudPrimary.g, palette.hudPrimary.b, 1.0))
    }

    // MARK: - Low-Level Batching

    private func emitLitQuad(rect: CGRect, uv: SIMD4<Float>, color: SIMD4<Float>, emissiveTint: SIMD4<Float>, params: SIMD4<Float>) {
        let x0 = Float(rect.minX), y0 = Float(rect.minY)
        let x1 = Float(rect.maxX), y1 = Float(rect.maxY)
        let v0 = LitSpriteVertex(pos: SIMD2<Float>(x0, y0), uv: SIMD2<Float>(uv.x, uv.y), color: color, emissiveTint: emissiveTint, params: params)
        let v1 = LitSpriteVertex(pos: SIMD2<Float>(x1, y0), uv: SIMD2<Float>(uv.z, uv.y), color: color, emissiveTint: emissiveTint, params: params)
        let v2 = LitSpriteVertex(pos: SIMD2<Float>(x1, y1), uv: SIMD2<Float>(uv.z, uv.w), color: color, emissiveTint: emissiveTint, params: params)
        let v3 = LitSpriteVertex(pos: SIMD2<Float>(x0, y1), uv: SIMD2<Float>(uv.x, uv.w), color: color, emissiveTint: emissiveTint, params: params)
        litVertices.append(contentsOf: [v0, v1, v2, v0, v2, v3])
    }

    private func emitLitQuadRotated(center: SIMD2<Float>, size: SIMD2<Float>, rotation: Float, uv: SIMD4<Float>, color: SIMD4<Float>, emissiveTint: SIMD4<Float>, params: SIMD4<Float>) {
        let hw = size.x * 0.5, hh = size.y * 0.5
        let c = cosf(rotation), s = sinf(rotation)
        func rot(_ dx: Float, _ dy: Float) -> SIMD2<Float> { center + SIMD2<Float>(dx * c - dy * s, dx * s + dy * c) }
        let v0 = LitSpriteVertex(pos: rot(-hw, -hh), uv: SIMD2<Float>(uv.x, uv.y), color: color, emissiveTint: emissiveTint, params: params)
        let v1 = LitSpriteVertex(pos: rot( hw, -hh), uv: SIMD2<Float>(uv.z, uv.y), color: color, emissiveTint: emissiveTint, params: params)
        let v2 = LitSpriteVertex(pos: rot( hw,  hh), uv: SIMD2<Float>(uv.z, uv.w), color: color, emissiveTint: emissiveTint, params: params)
        let v3 = LitSpriteVertex(pos: rot(-hw,  hh), uv: SIMD2<Float>(uv.x, uv.w), color: color, emissiveTint: emissiveTint, params: params)
        litVertices.append(contentsOf: [v0, v1, v2, v0, v2, v3])
    }

    private func emitAdditiveSprite(_ sprite: SpriteID, center: SIMD2<Float>, size: SIMD2<Float>, rotation: Float, color: SIMD4<Float>) {
        let uv = atlas.uvRect(for: sprite)
        let hw = size.x * 0.5, hh = size.y * 0.5
        let c = cosf(rotation), s = sinf(rotation)
        func rot(_ dx: Float, _ dy: Float) -> SIMD2<Float> { center + SIMD2<Float>(dx * c - dy * s, dx * s + dy * c) }
        let v0 = LitSpriteVertex(pos: rot(-hw, -hh), uv: SIMD2<Float>(uv.x, uv.y), color: color)
        let v1 = LitSpriteVertex(pos: rot( hw, -hh), uv: SIMD2<Float>(uv.z, uv.y), color: color)
        let v2 = LitSpriteVertex(pos: rot( hw,  hh), uv: SIMD2<Float>(uv.z, uv.w), color: color)
        let v3 = LitSpriteVertex(pos: rot(-hw,  hh), uv: SIMD2<Float>(uv.x, uv.w), color: color)
        additiveVertices.append(contentsOf: [v0, v1, v2, v0, v2, v3])
    }

    private func addPanel(x: Float, y: Float, w: Float, h: Float, cornerRadius: Float, border: Float, fill: SIMD4<Float>, borderColor: SIMD4<Float>) {
        let hw = w * 0.5, hh = h * 0.5, pad: Float = 6.0
        let sr = SIMD4<Float>(hw, hh, cornerRadius, border)
        let x0 = x - pad, y0 = y - pad, x1 = x + w + pad, y1 = y + h + pad
        let v0 = UIPanelVertex(pos: SIMD2<Float>(x0, y0), localPos: SIMD2<Float>(-hw - pad, -hh - pad), sizeRadius: sr, fillColor: fill, borderColor: borderColor)
        let v1 = UIPanelVertex(pos: SIMD2<Float>(x1, y0), localPos: SIMD2<Float>( hw + pad, -hh - pad), sizeRadius: sr, fillColor: fill, borderColor: borderColor)
        let v2 = UIPanelVertex(pos: SIMD2<Float>(x1, y1), localPos: SIMD2<Float>( hw + pad,  hh + pad), sizeRadius: sr, fillColor: fill, borderColor: borderColor)
        let v3 = UIPanelVertex(pos: SIMD2<Float>(x0, y1), localPos: SIMD2<Float>(-hw - pad,  hh + pad), sizeRadius: sr, fillColor: fill, borderColor: borderColor)
        panelVertices.append(contentsOf: [v0, v1, v2, v0, v2, v3])
    }

    private enum TextAlign { case left, center, right }

    private func emitText(_ string: String, x: Float, y: Float, fontSize: Float, style: TextAtlasRenderer.TextStyle, align: TextAlign, color: SIMD4<Float>) {
        guard let cached = textCache.entry(for: string, fontSize: fontSize, style: style) else { return }
        let w = cached.logicalSize.x, h = cached.logicalSize.y
        let pad: Float = ceil(fontSize * 0.35 + 4.0)
        let drawX: Float
        switch align {
        case .left:   drawX = x - pad
        case .center: drawX = x - w * 0.5
        case .right:  drawX = x - (w - pad)
        }
        let drawY = y - ceil(fontSize * 0.30 + 4.0)
        let v0 = TextVertex(pos: SIMD2<Float>(drawX, drawY), uv: SIMD2<Float>(0, 0), color: color)
        let v1 = TextVertex(pos: SIMD2<Float>(drawX + w, drawY), uv: SIMD2<Float>(1, 0), color: color)
        let v2 = TextVertex(pos: SIMD2<Float>(drawX + w, drawY + h), uv: SIMD2<Float>(1, 1), color: color)
        let v3 = TextVertex(pos: SIMD2<Float>(drawX, drawY + h), uv: SIMD2<Float>(0, 1), color: color)
        textCommands.append(TextDrawCmd(texture: cached.texture, vertices: [v0, v1, v2, v0, v2, v3]))
    }

    private func emitOverlaySprite(rect: CGRect, uv: SIMD4<Float>, color: SIMD4<Float>) {
        let x0 = Float(rect.minX), y0 = Float(rect.minY), x1 = Float(rect.maxX), y1 = Float(rect.maxY)
        let v0 = TextVertex(pos: SIMD2<Float>(x0, y0), uv: SIMD2<Float>(uv.x, uv.y), color: color)
        let v1 = TextVertex(pos: SIMD2<Float>(x1, y0), uv: SIMD2<Float>(uv.z, uv.y), color: color)
        let v2 = TextVertex(pos: SIMD2<Float>(x1, y1), uv: SIMD2<Float>(uv.z, uv.w), color: color)
        let v3 = TextVertex(pos: SIMD2<Float>(x0, y1), uv: SIMD2<Float>(uv.x, uv.w), color: color)
        textCommands.append(TextDrawCmd(texture: atlas.albedoTexture, vertices: [v0, v1, v2, v0, v2, v3]))
    }
}
