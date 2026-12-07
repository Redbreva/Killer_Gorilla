import AppKit
import simd
import KillerGorillaCore

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

struct Banner {
    var title: String
    var subtitle: String
    var time: Double
    var duration: Double
    var tint: RGBA
}

extension ColorRGBA {
    var tint: RGBA { color(r, g, b, a) }
    func glowTint(_ k: Float) -> RGBA { glow(color(r, g, b), k) }
}

/// Drives KillerGorillaCore.GameEngine, particle effects, audio and HUD, and builds each rendered frame.
final class GameScene {
    enum Overlay { case none, paused }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let engine: GameEngine
    weak var host: GameSceneHost?

    var displayMode: RenderDisplayMode = .modern
    private var overlay: Overlay = .none
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // 720 x 768 playfield centered inside an 844-unit tall world with side HUD panels & clean top/bottom margins.
    private let viewWorldHeight: Float = 844
    private let cam = SIMD2<Float>(Float(ArenaSpec.width / 2), Float(ArenaSpec.height / 2))
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800

    private var menuIndex = 0
    private var menuRects: [CGRect] = []
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var lastMouse: CGPoint?
    private var muted = false
    private var lastPhaseKey = ""
    private var prevHammer = false

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.engine = GameEngine()
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(ArenaSpec.width) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(cam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(ArenaSpec.width) * s, height: CGFloat(ArenaSpec.height) * s)
    }

    /// Converts engine Y-down logical coordinate to Y-up renderer world coordinate.
    @inline(__always) private func w(_ p: Vec2) -> SIMD2<Float> {
        SIMD2(Float(p.x), Float(ArenaSpec.height - p.y))
    }

    private func viewPointToLogical(_ p: CGPoint) -> Vec2? {
        let s = CGFloat(scale)
        guard s > 0.01 else { return nil }
        let x = Double(cam.x) + (Double(p.x) - Double(viewPoints.width) / 2) / Double(s)
        let yUp = Double(cam.y) + (Double(p.y) - Double(viewPoints.height) / 2) / Double(s)
        return Vec2(min(ArenaSpec.width, max(0, x)), min(ArenaSpec.height, max(0, ArenaSpec.height - yUp)))
    }

    private var palette: StagePalette { engine.blueprint.palette }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }

    // MARK: - Commands

    func startGame() {
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        input.clearAll()
        audio.startSong(nil, loop: false)
        audio.hammerOn = false
        banner = Banner(title: engine.currentStage.meterTitle,
                        subtitle: "ROUND \(engine.round)  ·  \(palette.name.uppercased())",
                        time: 0, duration: 2.0, tint: palette.hudAccent.tint)
        menuIndex = 0
        lastPhaseKey = ""
    }

    private func returnToTitle() {
        engine.returnToTitle()
        overlay = .none
        input.clearAll()
        effects.reset()
        audio.hammerOn = false
        audio.startSong(Song.title, loop: true)
        menuIndex = 0
        fade = 0
    }

    func pauseIfPlaying() {
        if !isTitle && !isEntry, overlay == .none, !engine.isPaused {
            engine.togglePause()
            overlay = .paused
            menuIndex = 0
            audio.hammerOn = false
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func cycleDisplayMode() {
        displayMode = RenderDisplayMode(rawValue: (displayMode.rawValue + 1) % RenderDisplayMode.allCases.count) ?? .modern
        banner = Banner(title: displayMode.title, subtitle: "DISPLAY MODE", time: 0, duration: 1.5, tint: color(0.75, 0.92, 1))
    }

    // MARK: - Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.8)

        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

        input.isInGameplay = (!isTitle && !isEntry && overlay == .none)
        if overlay == .paused {
            updatePaused()
        } else {
            switch engine.phase {
            case .title:
                updateTitle(dt)
            case .highScoreEntry:
                updateEntry()
            case .gameOver:
                stepEngine(dt, KillerGorillaCore.PlayerInput())
                gameOverTime += dt
                if gameOverTime > 3.5 || input.wasPressed(InputManager.K.space) || input.wasPressed(InputManager.K.enter) {
                    gameOverTime = 0
                    returnToTitle()
                }
            default:
                updatePlaying(dt)
            }
        }

        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        effects.update(dt: Float(dt))

        let isHit: Bool
        if case .playerHit = engine.phase { isHit = true } else { isHit = false }
        input.updateLightBar(
            isPlayerHit: isHit,
            isHammerActive: engine.hero.isHoldingHammer,
            lowBonus: engine.bonusRemaining <= 1000 && engine.bonusRemaining > 0,
            active: !isTitle && overlay == .none
        )
        input.endFrame()
    }

    private func hoverMenu() {
        if let m = input.mousePoint, m != lastMouse {
            lastMouse = m
            if let i = menuRects.firstIndex(where: { $0.contains(m) }), i != menuIndex {
                menuIndex = i
                audio.menuMove()
            }
        }
    }

    private func titleItems() -> [String] {
        ["PLAY", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT"]
    }

    private func pauseItems() -> [String] {
        ["RESUME", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "ABANDON GAME"]
    }

    private func updateTitle(_ dt: Double) {
        stepEngine(dt, KillerGorillaCore.PlayerInput())
        hoverMenu()
        let m = input.menu()
        let items = titleItems()
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            if input.lastDevice == .mouse, let mp = input.mousePoint, !menuRects.isEmpty,
               !menuRects.contains(where: { $0.contains(mp) }) {
                audio.menuSelect()
                startGame()
                return
            }
            audio.menuSelect()
            switch menuIndex {
            case 0: startGame()
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default: host?.quitApp()
            }
        }
    }

    private func updatePaused() {
        audio.hammerOn = false
        hoverMenu()
        let m = input.menu()
        let items = pauseItems()
        if m.pause || m.back || input.consumeControllerPauseEdge() {
            engine.togglePause()
            overlay = .none
            input.clearAll()
            return
        }
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            audio.menuSelect()
            switch menuIndex {
            case 0: engine.togglePause(); overlay = .none; input.clearAll()
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default:
                engine.togglePause()
                returnToTitle()
            }
        }
    }

    private func updateEntry() {
        for ch in input.typedCharacters where ch.isLetter || ch.isNumber || ch == " " {
            engine.highScoreTypeChar(ch)
            audio.menuMove()
        }
        if input.wasPressed(InputManager.K.delete) { engine.highScoreBackspace(); audio.menuMove() }
        let m = input.menu()
        if m.up { engine.highScoreMoveChar(delta: 1); audio.menuMove() }
        if m.down { engine.highScoreMoveChar(delta: -1); audio.menuMove() }
        if m.left { engine.highScorePrevSlot(); audio.menuMove() }
        if m.right { engine.highScoreNextSlot(); audio.menuMove() }
        if input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.keypadEnter) {
            engine.highScoreNextSlot()
            audio.menuSelect()
        } else if m.confirm && !input.wasPressed(InputManager.K.space) {
            engine.highScoreNextSlot()
            audio.menuSelect()
        }
    }

    private func updatePlaying(_ dt: Double) {
        let m = input.menu()
        if m.pause || input.consumeControllerPauseEdge() {
            pauseIfPlaying()
            return
        }
        let pi = input.gameplay(heroLogicalPos: engine.hero.pos, viewToLogical: viewPointToLogical)
        stepEngine(dt, pi)
        if engine.isPaused { return }

        audio.hammerOn = engine.hero.isHoldingHammer && engine.phase == .playing
        if engine.hero.isHoldingHammer && !prevHammer {
            effects.flash(at: w(engine.hero.pos) + SIMD2(0, 22), color: color(1, 0.85, 0.2), intensity: 2.2, radius: 220, life: 0.35)
        }
        prevHammer = engine.hero.isHoldingHammer
        if case .gameOver = engine.phase { gameOverTime = 0 }
    }

    private func stepEngine(_ dt: Double, _ pi: KillerGorillaCore.PlayerInput) {
        accumulator += dt
        var steps = 0
        while accumulator >= fixedStep && steps < 12 {
            engine.update(dt: fixedStep, input: pi)
            harvestSparks()
            accumulator -= fixedStep
            steps += 1
        }
        if steps == 12 { accumulator = 0 }

        if let oilPos = engine.blueprint.oilDrumPos {
            let p = w(oilPos) + SIMD2(0, 22)
            let flameTint = engine.currentStage == .pieFactory ? color(1, 0.55, 0.12) : color(0.45, 0.88, 1.0)
            if engine.isOilDrumLit || engine.currentStage == .pieFactory {
                effects.emberRise(at: p, tint: engine.isOilDrumLit ? flameTint : color(1, 0.55, 0.12), dt: Float(dt))
            }
        }

        handleSounds(engine.drainSoundEvents())
        handleHaptics(engine.drainHapticEvents())
        watchPhase()
    }

    private func harvestSparks() {
        var clusters: [String: (SIMD2<Float>, RGBA, Int)] = [:]
        for s in engine.sparks where s.age <= fixedStep + 1e-6 {
            let key = "\(Int(s.pos.x / 8)),\(Int(s.pos.y / 8))"
            let wp = w(s.pos)
            let tc = s.color.tint
            if var c = clusters[key] { c.2 += 1; clusters[key] = c } else { clusters[key] = (wp, tc, 1) }
        }
        for (_, c) in clusters {
            if c.2 >= 18 {
                effects.explosion(at: c.0, size: 1.0, tint: c.1, debris: 8, gravity: 320)
                effects.screenFlash = glow(c.1, 0.35)
            } else if c.2 >= 8 {
                effects.explosion(at: c.0, size: 0.55, tint: c.1, debris: 4, gravity: 280)
            } else {
                effects.sparks(at: c.0, normal: SIMD2(0, 1), count: max(4, c.2), tint: c.1, speed: 180)
            }
        }
    }

    private func watchPhase() {
        let key: String
        switch engine.phase {
        case .title: key = "title"
        case .stageIntro: key = "intro-\(engine.stageIndex)-\(engine.round)"
        case .playing: key = "playing-\(engine.stageIndex)-\(engine.round)"
        case .playerHit: key = "hit"
        case let .stageClear(_, bonus): key = "clear-\(bonus)"
        case .rivetCollapse: key = "collapse"
        case .highScoreEntry: key = "entry"
        case .gameOver: key = "over"
        }
        guard key != lastPhaseKey else { return }

        switch engine.phase {
        case .stageIntro:
            banner = Banner(title: engine.currentStage.meterTitle,
                            subtitle: "ROUND \(engine.round)  ·  \(palette.name.uppercased())",
                            time: 0, duration: 1.9, tint: palette.hudAccent.tint)
        case let .stageClear(_, bonusAwarded):
            banner = Banner(title: "STAGE CLEAR",
                            subtitle: "TIME BONUS +\(bonusAwarded)",
                            time: 0, duration: 2.4, tint: color(1, 0.9, 0.35))
        case .rivetCollapse:
            banner = Banner(title: "TOWER COLLAPSE!",
                            subtitle: "ALL GOLDEN RIVETS POPPED",
                            time: 0, duration: 2.4, tint: color(1, 0.78, 0.25))
            effects.shake = 14
        case .highScoreEntry, .gameOver:
            if !lastPhaseKey.hasPrefix("over") && !lastPhaseKey.hasPrefix("entry") {
                audio.startSong(Song.gameOver, loop: false)
                audio.hammerOn = false
            }
        default:
            break
        }
        lastPhaseKey = key
    }

    private func handleSounds(_ events: [GameSoundEvent]) {
        for e in events {
            switch e {
            case .footstep: audio.footstep()
            case .ladderStep: audio.ladderStep()
            case let .jump(x):
                audio.jump(pan: Double(x))
                effects.dustPuff(at: w(engine.hero.pos), count: 5)
            case let .jumpOverScore(pts, x): audio.jumpOverScore(points: pts, pan: Double(x))
            case let .hammerPickup(x): audio.hammerPickup(pan: Double(x))
            case let .smashEnemy(_, x):
                audio.smashEnemy(pan: Double(x))
                effects.shake = max(effects.shake, 7)
            case let .barrelThrow(isBlue, x): audio.barrelThrow(isBlue: isBlue, pan: Double(x))
            case let .fireballSpawn(x): audio.fireballSpawn(pan: Double(x))
            case let .springBounce(x): audio.springBounce(pan: Double(x))
            case let .rivetPop(x):
                audio.rivetPop(pan: Double(x))
                effects.shake = max(effects.shake, 5)
            case let .bonusPickup(_, x): audio.bonusPickup(pan: Double(x))
            case .lowBonusTick: audio.lowBonusTick()
            case let .playerDeath(x):
                audio.playerDeath(pan: Double(x))
                effects.explosion(at: w(engine.hero.pos) + SIMD2(0, 18), size: 1.15, tint: color(1, 0.3, 0.15), debris: 10, gravity: 320)
                effects.screenFlash = color(1, 0.2, 0.1) * 0.45
            case .stageStart: audio.stageStart()
            case .stageClear:
                audio.stageClear()
                effects.screenFlash = palette.hudAccent.tint * 0.35
            case .gorillaFall:
                audio.gorillaFall()
                effects.shake = 16
            case .extraLife:
                audio.extraLife()
                banner = Banner(title: "1UP  EXTRA HERO", subtitle: "", time: 0, duration: 2.0, tint: color(1, 0.92, 0.4))
            }
        }
    }

    private func handleHaptics(_ events: [HapticEvent]) {
        for e in events {
            switch e {
            case .jump: input.rumble(intensity: 0.25, sharpness: 0.7)
            case .smash: input.rumble(intensity: 0.85, sharpness: 0.55, duration: 0.15)
            case .rivetPop: input.rumble(intensity: 0.55, sharpness: 0.85, duration: 0.08)
            case .pickup: input.rumble(intensity: 0.45, sharpness: 0.8, duration: 0.08)
            case .playerDeath: input.rumble(intensity: 1.0, sharpness: 0.25, duration: 0.45)
            case .extraLife: input.rumble(intensity: 0.8, sharpness: 0.85, duration: 0.2)
            }
        }
    }

    // MARK: - Frame Building

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let aspect = Float(viewPoints.width / max(1, viewPoints.height))
        let viewH = viewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.6)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.6 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        effects.draw(into: &world)
        drawFloatingScores(into: &world)

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isEntry {
            drawHUD(into: &hud, W: W, H: H)
            drawInitials(into: &hud, W: W, H: H)
        } else {
            drawHUD(into: &hud, W: W, H: H)
            if overlay == .paused { drawMenuPanel(title: "PAUSED", items: pauseItems(), into: &hud, W: W, H: H) }
        }
        if input.lastDevice == .mouse, let m = input.mousePoint, isTitle || overlay == .paused {
            hud.sprite("reticle", x: Float(m.x), y: Float(m.y), w: 22, h: 22, color: glow(color(1, 0.85, 0.35), 0.9))
        }
        frame.world = world.items
        frame.hud = hud.items
        frame.composite.a = SIMD4(Float(displayMode.rawValue), displayMode == .crt ? 0.58 : (displayMode == .micro ? 0.06 : 0.48), Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), Float(displayMode.rawValue), viewH / max(1, pixelHeight), Float(engine.round) * 1.3)
        let danger: Float = (engine.bonusRemaining <= 1000 && engine.bonusRemaining > 0 && !isTitle) ? 1 : 0
        u.level = SIMD4(Float(ArenaSpec.width), Float(ArenaSpec.height), Float(engine.currentStage.rawValue), danger)

        u.skyTop = pal.skyTop.tint
        u.skyBottom = pal.skyBottom.tint
        u.rockA = lerp(color(0.10, 0.12, 0.22), pal.girderMain.tint, 0.18)
        u.rockB = lerp(color(0.18, 0.20, 0.30), pal.girderHighlight.tint, 0.25)
        u.rockC = engine.currentStage == .pieFactory ? color(1.0, 0.46, 0.12) : color(1.0, 0.76, 0.32)
        u.edge = pal.hudPrimary.tint
        u.cave = color(0.025, 0.028, 0.042)

        var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
        if let oilPos = engine.blueprint.oilDrumPos {
            let p = w(oilPos) + SIMD2(0, 22)
            let flicker = 1.0 + 0.18 * sinf(Float(time) * 13)
            let col = engine.isOilDrumLit ? color(0.45, 0.9, 1.0) : color(1.0, 0.58, 0.18)
            lights.append((SIMD4(p.x, p.y, 240, 1.35 * flicker), col))
        }
        if !isTitle {
            let hp = w(engine.hero.pos) + SIMD2(0, 20)
            if engine.hero.isHoldingHammer {
                lights.append((SIMD4(hp.x, hp.y, 210, 1.45), color(1.0, 0.85, 0.22)))
            } else {
                lights.append((SIMD4(hp.x, hp.y, 150, 0.75), color(0.95, 0.88, 0.75)))
            }
        }
        let dp = w(engine.blueprint.damselPos) + SIMD2(0, 24)
        lights.append((SIMD4(dp.x, dp.y, 175, 0.85), color(1.0, 0.55, 0.82)))

        for fb in engine.fireballs.prefix(2) {
            let p = w(fb.pos) + SIMD2(0, 12)
            lights.append((SIMD4(p.x, p.y, 125, 0.95), color(1.0, 0.48, 0.12)))
        }
        for b in engine.barrels where b.kind == .blueFlaming {
            let p = w(b.pos)
            lights.append((SIMD4(p.x, p.y, 120, 0.9), color(0.32, 0.82, 1.0)))
        }
        for l in effects.lights {
            let k = l.life / l.maxLife
            lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        for (i, l) in lights.prefix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: - Field Rendering

    private func drawField(into b: inout SpriteBatch) {
        let pal = palette
        let t = Float(time)
        let bp = engine.blueprint
        let collapseY = Float(engine.collapseOffset)
        let isRetro = displayMode != .modern
        let pfx = isRetro ? "bbc_" : ""

        // 1. Girders & Conveyors
        for seg in bp.girders {
            let isConveyor: Bool
            let convBaseDir: Int
            if case let .conveyor(bd) = seg.kind { isConveyor = true; convBaseDir = bd } else { isConveyor = false; convBaseDir = 0 }

            let drop: Double = (engine.currentStage == .rivets && seg.id >= 1 && seg.id <= 4) ? 0 : 0
            _ = drop

            // Split around popped golden rivets on 100M
            var spans: [(Double, Double)] = [(seg.minX, seg.maxX)]
            if engine.currentStage == .rivets {
                let removed = engine.rivets.filter { $0.girderId == seg.id && $0.isRemoved }.sorted { $0.x < $1.x }
                for r in removed {
                    var next: [(Double, Double)] = []
                    let g0 = r.x - RivetDef.gapHalfWidth, g1 = r.x + RivetDef.gapHalfWidth
                    for (a, z) in spans {
                        if g1 <= a || g0 >= z {
                            next.append((a, z))
                        } else {
                            if g0 > a { next.append((a, g0)) }
                            if g1 < z { next.append((g1, z)) }
                        }
                    }
                    spans = next
                }
            }

            let girderTint = lerp(pal.girderMain.tint, pal.girderHighlight.tint, 0.25)
            for (ax, bx) in spans {
                guard bx - ax > 4 else { continue }
                // Apply central collapse offset during rivet collapse cinematic
                let subSpans: [(Double, Double, Float)]
                if collapseY > 0 && engine.currentStage == .rivets && seg.id >= 1 && seg.id <= 4 {
                    var tmp: [(Double, Double, Float)] = []
                    if ax < 224 { tmp.append((ax, min(bx, 224), 0)) }
                    let mid0 = max(ax, 224.0), mid1 = min(bx, 496.0)
                    if mid1 > mid0 { tmp.append((mid0, mid1, collapseY)) }
                    if bx > 496 { tmp.append((max(ax, 496), bx, 0)) }
                    subSpans = tmp
                } else {
                    subSpans = [(ax, bx, 0)]
                }

                for (sx0, sx1, cOff) in subSpans {
                    let sy0 = seg.y(atX: sx0), sy1 = seg.y(atX: sx1)
                    let p0 = w(Vec2(sx0, sy0)) - SIMD2(0, cOff + 7)
                    let p1 = w(Vec2(sx1, sy1)) - SIMD2(0, cOff + 7)
                    if isConveyor {
                        let d = p1 - p0
                        let len = simd_length(d)
                        let dir = d / max(1, len)
                        let tileLen: Float = 56
                        let shift = Float(engine.conveyorOffset.truncatingRemainder(dividingBy: Double(tileLen))) * Float(convBaseDir)
                        var sPos: Float = 0
                        let col = lerp(pal.girderMain.tint, pal.girderHighlight.tint, 0.45)
                        while sPos < len {
                            let step = min(tileLen, len - sPos)
                            let mid = p0 + dir * (sPos + step * 0.5)
                            b.sprite(pfx + "conveyorTile", x: mid.x, y: mid.y, w: step, h: 14, rotation: atan2f(d.y, d.x), color: col)
                            sPos += step
                        }
                        _ = shift
                        let rot = Float(engine.conveyorOffset) * 0.08 * Float(convBaseDir)
                        b.sprite(pfx + "conveyorRoller", x: p0.x + 4, y: p0.y, w: 16, h: 16, rotation: rot, color: color(1, 1, 1))
                        b.sprite(pfx + "conveyorRoller", x: p1.x - 4, y: p1.y, w: 16, h: 16, rotation: rot, color: color(1, 1, 1))
                    } else {
                        let d = p1 - p0
                        let len = simd_length(d)
                        let dir = d / max(1, len)
                        let ang = atan2f(d.y, d.x)
                        let tileW: Float = 56
                        var cursor: Float = 0
                        while cursor < len {
                            let step = min(tileW, len - cursor)
                            let mid = p0 + dir * (cursor + step * 0.5)
                            b.sprite(pfx + "girderTile", x: mid.x, y: mid.y, w: step, h: 15, rotation: ang, color: girderTint)
                            cursor += step
                        }
                    }
                }
            }
        }

        // 2. Elevators (cables, pulleys & decks)
        if engine.currentStage == .elevators {
            for def in bp.elevators {
                let x = Float(def.x)
                let topY = Float(ArenaSpec.height - def.minY) + 18
                let botY = Float(ArenaSpec.height - def.maxY) - 18
                b.segment("white", from: SIMD2(x - 16, botY), to: SIMD2(x - 16, topY), thickness: 2.2, color: color(0.45, 0.55, 0.68, 0.7))
                b.segment("white", from: SIMD2(x + 16, botY), to: SIMD2(x + 16, topY), thickness: 2.2, color: color(0.45, 0.55, 0.68, 0.7))
                b.sprite(pfx + "pulleyWheel", x: x, y: topY, w: 24, h: 24, rotation: t * Float(def.dir) * 2.5)
                b.sprite(pfx + "pulleyWheel", x: x, y: botY, w: 24, h: 24, rotation: t * Float(def.dir) * 2.5)
            }
            for el in engine.elevators {
                let p = w(Vec2(el.x, el.y)) - SIMD2(0, 7)
                b.sprite(pfx + "elevatorDeck", x: p.x, y: p.y, w: Float(el.width) + 4, h: 15)
            }
        }

        // 3. Ladders (solid, broken, retractable)
        let ladTint = lerp(pal.ladderColor.tint, pal.ladderRung.tint, 0.3)
        for lad in bp.ladders {
            let x = Float(lad.x)
            let topY = Float(ArenaSpec.height - lad.topY)
            var botY = Float(ArenaSpec.height - lad.botY)
            switch lad.kind {
            case .solid:
                drawLadderSpan(into: &b, x: x, botY: botY, topY: topY, tint: ladTint, pfx: pfx)
            case let .broken(gapTopY, gapBotY):
                let gTop = Float(ArenaSpec.height - gapTopY)
                let gBot = Float(ArenaSpec.height - gapBotY)
                if topY > gTop + 6 {
                    drawLadderSpan(into: &b, x: x, botY: gTop + 12, topY: topY, tint: ladTint, pfx: pfx)
                    b.sprite(pfx + "ladderBrokenTop", x: x, y: gTop + 6, w: 28, h: 14, color: ladTint)
                }
                if gBot > botY + 6 {
                    drawLadderSpan(into: &b, x: x, botY: botY, topY: gBot - 12, tint: ladTint, pfx: pfx)
                    b.sprite(pfx + "ladderBrokenBot", x: x, y: gBot - 6, w: 28, h: 14, color: ladTint)
                }
            case .retractable:
                let fullLen = topY - botY
                let curBot = topY - fullLen * Float(max(0.25, engine.retractExtension))
                botY = curBot
                drawLadderSpan(into: &b, x: x, botY: botY, topY: topY, tint: ladTint, pfx: pfx)
            }
        }

        // 4. Golden Rivets
        for r in engine.rivets where !r.isRemoved {
            let p = w(Vec2(r.x, r.y))
            let pulse = 0.75 + 0.25 * sinf(t * 5 + Float(r.id))
            if !isRetro {
                b.sprite("rivetGlow", x: p.x, y: p.y + 4, w: 30, h: 30, color: glow(color(1, 0.85, 0.25), 0.75 * pulse))
            }
            b.sprite(pfx + "rivet", x: p.x, y: p.y + 4, w: 22, h: 22)
        }

        // 5. Oil Drum / Foundry Furnace + Barrel Stack
        if let oilPos = bp.oilDrumPos {
            let p = w(oilPos)
            if engine.currentStage == .pieFactory {
                if !isRetro {
                    b.sprite("furnaceGlow", x: p.x, y: p.y + 18, w: 72, h: 72, color: glow(color(1, 0.5, 0.1), 0.9 + 0.2 * sinf(t * 9)))
                }
                b.sprite(pfx + "furnace", x: p.x, y: p.y + 20, w: 54, h: 54)
                let frame = Int(t * 10) % 2
                b.sprite(pfx + "oilFlame\(frame)", x: p.x, y: p.y + 48, w: 34, h: 34, color: isRetro ? color(1, 1, 1) : glow(color(1, 0.72, 0.22), 1.4))
            } else {
                b.sprite(pfx + "oilDrum", x: p.x, y: p.y + 20, w: 42, h: 48)
                let frame = Int(t * 11) % 2
                let flameCol = engine.isOilDrumLit ? color(0.35, 0.92, 1.0) : color(1, 0.65, 0.15)
                if !isRetro {
                    b.sprite("dot", x: p.x, y: p.y + 52, w: 58, h: 58, color: glow(flameCol, engine.isOilDrumLit ? 0.85 : 0.45))
                }
                b.sprite(pfx + "oilFlame\(frame)", x: p.x, y: p.y + 52, w: 32, h: 32, color: isRetro ? (engine.isOilDrumLit ? color(0.45, 0.95, 1) : color(1, 1, 1)) : glow(flameCol, 1.6))
            }
        }

        if engine.currentStage == .girders {
            let stackPos = w(bp.gorillaPos - Vec2(62, 0))
            b.sprite(pfx + "barrelStack", x: stackPos.x, y: stackPos.y + 22, w: 46, h: 46)
        }

        // 6. Hammers & Bonus Pickups
        for h in engine.activeHammers {
            let p = w(h.pos)
            let bob = sinf(t * 4 + Float(h.id)) * 2.5
            if !isRetro {
                b.sprite("hammerGlow", x: p.x, y: p.y + bob, w: 42, h: 42, color: glow(color(1, 0.82, 0.2), 0.85))
            }
            b.sprite(pfx + "hammer", x: p.x, y: p.y + bob, w: 32, h: 32)
        }
        for item in engine.activeBonusItems {
            let p = w(item.pos) + SIMD2(0, 12 + sinf(t * 3.5 + Float(item.id)) * 2)
            let spriteName: String
            let tint: RGBA
            switch item.kind {
            case .purse: spriteName = "purse"; tint = color(1, 0.4, 0.75)
            case .parasol: spriteName = "parasol"; tint = color(0.4, 0.92, 1)
            case .hat: spriteName = "hat"; tint = color(1, 0.35, 0.4)
            }
            if !isRetro {
                b.sprite("dot", x: p.x, y: p.y, w: 36, h: 36, color: glow(tint, 0.4))
            }
            b.sprite(pfx + spriteName, x: p.x, y: p.y, w: 28, h: 28)
        }

        // 7. Damsel / Pauline & HELP! callout
        let dp = w(bp.damselPos)
        let damselFrame = Int(t * 4) % 2
        if !isRetro {
            b.sprite("dot", x: dp.x, y: dp.y + 25, w: 58, h: 58, color: glow(color(1, 0.45, 0.78), 0.25))
        }
        b.sprite(pfx + "damsel\(damselFrame)", x: dp.x, y: dp.y + (isRetro ? 21 : 25), w: isRetro ? 38 : 44, h: isRetro ? 46 : 54)
        if Int(t / 2.4) % 2 == 0 {
            b.sprite(pfx + "helpCallout", x: dp.x + 28, y: dp.y + 54, w: 54, h: 24)
        }

        // 8. Killer Gorilla
        let gp = w(engine.gorilla.pos)
        let gorillaSprite: String
        var gorillaFacing: Float = 1
        switch engine.gorilla.state {
        case .idle:
            gorillaSprite = "gorillaIdle"
        case .beatingChest:
            gorillaSprite = (Int(t * 9) % 2 == 0) ? "gorillaChest0" : "gorillaChest1"
        case .grabbingBarrel:
            gorillaSprite = "gorillaGrab"
        case .throwingBarrel:
            gorillaSprite = "gorillaThrow"
        case let .pacing(dir):
            gorillaSprite = (Int(engine.gorilla.animPhase * 1.0) % 2 == 0) ? "gorillaChest0" : "gorillaIdle"
            gorillaFacing = dir < 0 ? -1 : 1
        case .falling:
            gorillaSprite = "gorillaFall"
        case .knockedOut:
            gorillaSprite = "gorillaKO"
        }
        b.sprite(pfx + gorillaSprite, x: gp.x, y: gp.y + (isRetro ? 34 : 42), w: (isRetro ? 86 : 100) * gorillaFacing, h: isRetro ? 78 : 90)

        // 9. Rolling / Ladder Barrels
        for barrel in engine.barrels {
            let bpPos = w(barrel.pos)
            let isBlue = barrel.kind == .blueFlaming
            let dropping: Bool
            if case .climbingDownLadder = barrel.state { dropping = true } else { dropping = false }
            let by = bpPos.y + (dropping ? 10 : 12)
            if isBlue && !isRetro {
                b.sprite("barrelBlueGlow", x: bpPos.x, y: by, w: 34, h: 34, color: glow(color(0.3, 0.85, 1.0), 1.0))
            }
            if dropping {
                b.sprite(pfx + (isBlue ? "barrelBlueDrop" : "barrelDrop"), x: bpPos.x, y: by, w: 28, h: 24)
            } else {
                b.sprite(pfx + (isBlue ? "barrelBlueRoll" : "barrelRoll"), x: bpPos.x, y: by, w: 26, h: 26,
                         rotation: -Float(barrel.rollAngle))
            }
        }

        // 10. Pie Tubs
        for pie in engine.pieTubs {
            let pp = w(pie.pos)
            if !isRetro {
                b.sprite("dot", x: pp.x, y: pp.y + 14, w: 42, h: 32, color: glow(color(1, 0.68, 0.28), 0.35))
            }
            b.sprite(pfx + "pieTub", x: pp.x, y: pp.y + 11, w: 36, h: 25)
        }

        // 11. Springs
        for spr in engine.springs {
            let sp = w(spr.pos)
            let comp = spr.compression > 0.45
            b.sprite(pfx + (comp ? "springComp" : "springOpen"), x: sp.x, y: sp.y + (comp ? 11 : 15), w: 28, h: comp ? 22 : 32)
        }

        // 12. Fireballs
        for fb in engine.fireballs {
            let fp = w(fb.pos)
            let frame = Int(fb.animPhase * 4 + Double(t) * 6) % 2
            let flip: Float = fb.dirX < 0 ? -1 : 1
            if !isRetro {
                b.sprite("fireballGlow", x: fp.x, y: fp.y + 14, w: 42, h: 44, color: glow(color(1, 0.52, 0.12), 1.15))
            }
            b.sprite(pfx + "fireball\(frame)", x: fp.x, y: fp.y + 14, w: 30 * flip, h: 33)
        }

        // 13. Hero (Ironworker)
        if !isTitle {
            let hp = w(engine.hero.pos)
            let blinkHidden = engine.hero.invulnTimer > 0 && Int(engine.hero.invulnTimer * 18) % 2 == 1
            if !blinkHidden {
                let facing: Float = engine.hero.facing < 0 ? -1 : 1
                let hw: Float = isRetro ? 40 : 48
                let hh: Float = isRetro ? 46 : 54
                let hy: Float = isRetro ? 20 : 25
                if case .playerHit = engine.phase {
                    b.sprite(pfx + "heroHit", x: hp.x, y: hp.y + hy, w: hw * facing, h: hh)
                } else if engine.hero.isHoldingHammer {
                    let down = sin(engine.hero.hammerSwingPhase) < 0
                    if !isRetro {
                        b.sprite("dot", x: hp.x, y: hp.y + 25, w: 66, h: 66, color: glow(color(1, 0.82, 0.22), 0.4))
                    }
                    b.sprite(pfx + (down ? "heroHammerDown" : "heroHammerUp"), x: hp.x + facing * 7, y: hp.y + (isRetro ? 24 : 27),
                             w: (isRetro ? 60 : 68) * facing, h: isRetro ? 52 : 60)
                    if down && !isRetro {
                        b.sprite("heroHammerArcGlow", x: hp.x + facing * 7, y: hp.y + 27, w: 68 * facing, h: 60,
                                 color: glow(color(1, 0.85, 0.25), 1.3))
                    }
                } else if engine.hero.onLadder {
                    let climbF = abs(Int(engine.hero.animPhase * 0.45)) % 2
                    b.sprite(pfx + "heroClimb\(climbF)", x: hp.x, y: hp.y + hy, w: hw, h: hh)
                } else if !engine.hero.onGround {
                    b.sprite(pfx + "heroJump", x: hp.x, y: hp.y + hy, w: (hw + 1) * facing, h: hh)
                } else if abs(engine.hero.vel.x) > 8 {
                    let walkF = abs(Int(engine.hero.animPhase * 0.45)) % 2
                    b.sprite(pfx + "heroWalk\(walkF)", x: hp.x, y: hp.y + hy, w: hw * facing, h: hh)
                } else {
                    b.sprite(pfx + "heroIdle", x: hp.x, y: hp.y + hy, w: hw * facing, h: hh)
                }
            }
        }
    }

    private func drawLadderSpan(into b: inout SpriteBatch, x: Float, botY: Float, topY: Float, tint: RGBA, pfx: String = "") {
        let segH: Float = 26
        var y = botY
        while y < topY - 1 {
            let h = min(segH, topY - y)
            b.sprite(pfx + "ladderSeg", x: x, y: y + h * 0.5, w: 26, h: h, color: tint)
            y += h
        }
    }

    private func drawFloatingScores(into b: inout SpriteBatch) {
        for f in engine.floatingScores {
            let p = w(f.pos)
            let a = Float(max(0, 1 - f.age / f.lifetime))
            b.text(f.text, x: p.x, y: p.y + 18, size: 15, style: .display, align: .center, color: f.color.tint * a)
        }
    }

    // MARK: - HUD & Overlays

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let label = color(0.78, 0.82, 0.90)
        let bright = color(0.98, 0.98, 0.95)

        h.text("SCORE", x: leftX, y: H - 76 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        h.glowText(String(format: "%06d", engine.score), x: leftX, y: H - 114 * s, size: 34 * s, style: .mono, color: bright, glowStrength: 0.35)
        h.text("HIGH SCORE", x: leftX, y: H - 176 * s, size: 15 * s, style: .body, align: .center, color: pal.hudPrimary.tint, tracking: 3 * s)
        h.glowText(String(format: "%06d", engine.highScore), x: leftX, y: H - 212 * s, size: 28 * s, style: .mono, color: bright * 0.88, glowStrength: 0.2)

        // Bonus countdown gauge
        let lowBonus = engine.bonusRemaining <= 1000 && engine.bonusRemaining > 0
        let bonusCol = lowBonus ? color(1, 0.25, 0.22) : color(1, 0.86, 0.26)
        h.text("BONUS", x: leftX, y: H - 282 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        h.glowText("\(engine.bonusRemaining)", x: leftX, y: H - 322 * s, size: 36 * s, style: .display, color: bonusCol, glowStrength: lowBonus ? 0.85 : 0.45)
        let barW: Float = 170 * s
        let frac = Float(min(1.0, max(0.0, Double(engine.bonusRemaining) / 5000.0)))
        h.rect(x: leftX - barW / 2, y: H - 344 * s, w: barW, h: 6 * s, color: color(0.16, 0.18, 0.24))
        h.rect(x: leftX - barW / 2, y: H - 344 * s, w: barW * frac, h: 6 * s, color: bonusCol)

        if engine.hero.isHoldingHammer {
            let pulse = 0.75 + 0.25 * sinf(Float(time) * 14)
            let hFrac = Float(min(1.0, max(0.0, engine.hero.hammerTimer / ArenaSpec.hammerDuration)))
            h.text("HAMMER", x: leftX, y: H - 396 * s, size: 14 * s, style: .body, align: .center, color: color(1, 0.86, 0.28), tracking: 3 * s)
            h.rect(x: leftX - barW / 2, y: H - 416 * s, w: barW, h: 7 * s, color: color(0.2, 0.16, 0.08))
            h.rect(x: leftX - barW / 2, y: H - 416 * s, w: barW * hFrac, h: 7 * s, color: glow(color(1, 0.82, 0.18), 1.3 * pulse))
        }

        // Right panel: Stage meter badge, Palette name, Round & Heroes
        let meterLabel: String
        switch engine.currentStage {
        case .girders: meterLabel = "25M"
        case .pieFactory: meterLabel = "50M"
        case .elevators: meterLabel = "75M"
        case .rivets: meterLabel = "100M"
        }
        h.text("HEIGHT", x: rightX, y: H - 76 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        h.glowText(meterLabel, x: rightX, y: H - 122 * s, size: 42 * s, style: .display, color: pal.hudAccent.tint, glowStrength: 0.55)
        h.text(pal.name.uppercased(), x: rightX, y: H - 152 * s, size: 13 * s, style: .body, align: .center, color: pal.girderHighlight.tint, tracking: 2 * s)
        h.text("ROUND  \(engine.round)", x: rightX, y: H - 186 * s, size: 16 * s, style: .mono, align: .center, color: bright * 0.9)

        let pfx = displayMode == .modern ? "" : "bbc_"
        h.text("HEROES", x: rightX, y: H - 242 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        let n = min(engine.lives, 6)
        for i in 0..<n {
            h.sprite(pfx + "heroIdle", x: rightX + (Float(i) - Float(n - 1) / 2) * 32 * s, y: H - 278 * s, w: 28 * s, h: 32 * s)
        }

        if engine.currentStage == .rivets {
            h.text("RIVETS LEFT", x: rightX, y: H - 344 * s, size: 14 * s, style: .body, align: .center, color: label, tracking: 2 * s)
            h.glowText("\(engine.intactRivetCount) / 8", x: rightX, y: H - 380 * s, size: 28 * s, style: .mono,
                       color: color(1, 0.85, 0.25), glowStrength: 0.4)
        }

        drawControls(into: &h, x: rightX, y: 200 * s, s: s)
        h.text("M mute   G \(displayMode.title.lowercased())   Esc pause", x: W / 2, y: 14 * s, size: 12 * s, style: .body,
               align: .center, color: color(0.55, 0.60, 0.68), tracking: 1 * s)

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: pal.hudPrimary.tint, glowStrength: 0.85, tracking: 8 * s)
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.54
        h.glowText(bn.title, x: W / 2, y: y, size: 36 * s, style: .display, color: bn.tint * a, glowStrength: 0.55, tracking: 5 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 36 * s, size: 17 * s, style: .body, align: .center,
                   color: color(0.92, 0.94, 0.98) * a, tracking: 2.5 * s)
        }
    }

    // MARK: - Title & Menus

    private func drawMenuPanel(title: String, items: [String], into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.58))
        h.glowText(title, x: W / 2, y: H * 0.63, size: 56 * s, style: .display, color: color(1, 0.85, 0.35), glowStrength: 0.55, tracking: 10 * s)
        drawMenuItems(items, into: &h, W: W, topY: H * 0.50, s: s)
    }

    private func drawMenuItems(_ items: [String], into h: inout SpriteBatch, W: Float, topY: Float, s: Float) {
        menuRects = []
        for (i, item) in items.enumerated() {
            let y = topY - Float(i) * 44 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: 23 * s, style: .display, tracking: 3 * s)
            menuRects.append(CGRect(x: CGFloat(W / 2 - tw / 2 - 30 * s), y: CGFloat(y - 12 * s),
                                    width: CGFloat(tw + 60 * s), height: CGFloat(38 * s)))
            if sel {
                let pulse = 0.75 + 0.25 * sinf(Float(time) * 6)
                h.segment("vignetteBar", from: SIMD2(W / 2 - tw / 2 - 60 * s, y + 9 * s), to: SIMD2(W / 2 + tw / 2 + 60 * s, y + 9 * s),
                          thickness: 32 * s, color: glow(color(1.0, 0.35, 0.16), 0.42 * pulse))
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: 23 * s, style: .display, align: .center, color: color(1, 0.85, 0.35))
            }
            h.text(item, x: W / 2, y: y, size: 23 * s, style: .display, align: .center,
                   color: sel ? color(1, 1, 1) : color(0.65, 0.68, 0.74), tracking: 3 * s)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let isRetro = displayMode != .modern
        let pfx = isRetro ? "bbc_" : ""
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, isRetro ? 0.55 : 0.42))

        let logoW = min(Float(a.width) * 0.88, 720 * s), logoH = logoW * (isRetro ? 200.0 / 960.0 : 280.0 / 1200.0)
        let ly = H * 0.79
        if !isRetro {
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.35, h: logoH * 1.5, color: glow(color(1.0, 0.36, 0.12), 0.24))
        }
        h.sprite(pfx + "logo", x: W / 2, y: ly, w: logoW, h: logoH)
        h.text("CLIMB THE STEEL.  SAVE THE TOWER.", x: W / 2, y: ly - logoH * 0.56, size: 16 * s, style: .body, align: .center,
               color: color(1, 0.86, 0.62), tracking: 5.5 * s)
        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.50, s: s)

        // Left side panel: Cast & Scoring Legend
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        h.text("HAZARDS & POINTS", x: leftX, y: H * 0.73, size: 17 * s, style: .display, align: .center, color: color(1, 0.82, 0.35), tracking: 4 * s)
        let rows: [(String, Float, String)] = [
            (pfx + "hammer", 32, "Smash Barrel   \(KillerGorillaScoring.barrelSmash)"),
            (pfx + "fireball0", 30, "Smash Fireball   \(KillerGorillaScoring.fireballSmash)"),
            (pfx + "barrelRoll", 28, "Leap Over   \(KillerGorillaScoring.jumpOver)"),
            (pfx + "rivet", 26, "Pop Rivet   \(KillerGorillaScoring.rivetPop)"),
            (pfx + "purse", 28, "Collectibles   300–800")
        ]
        for (i, r) in rows.enumerated() {
            let y = H * 0.73 - 54 * s - Float(i) * 52 * s
            h.sprite(r.0, x: leftX - 96 * s, y: y + 7 * s, w: r.1 * s, h: r.1 * s)
            h.text(r.2, x: leftX - 66 * s, y: y, size: 15.5 * s, style: .body, color: color(0.90, 0.93, 0.96))
        }
        h.text("Clear 25m, 50m, 75m and 100m.", x: leftX, y: H * 0.73 - 332 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.72, 0.78, 0.86))
        h.text("Extra Hero at \(KillerGorillaScoring.firstExtraLifeScore) pts.", x: leftX, y: H * 0.73 - 352 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.72, 0.78, 0.86))

        // Right side panel: Alternates Controls <-> High Scores every 8s
        if Int(time / 8) % 2 == 1 {
            h.text("HIGH SCORES", x: rightX, y: H * 0.73, size: 17 * s, style: .display, align: .center,
                   color: color(1, 0.82, 0.35), tracking: 4 * s)
            for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
                let y = H * 0.73 - 38 * s - Float(i) * 27 * s
                h.text("\(i + 1). \(e.initials)", x: rightX - 98 * s, y: y, size: 16 * s, style: .mono, color: color(0.88, 0.92, 0.96))
                h.text("\(e.score)", x: rightX + 98 * s, y: y, size: 16 * s, style: .mono, align: .right, color: color(1, 0.86, 0.45))
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.73, s: s)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 22 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.55, 0.60, 0.68), tracking: 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float) {
        let rows: [(String, String)]
        let heading: String
        switch input.lastDevice {
        case .playstation:
            heading = "DUALSENSE"
            rows = [("Walk / Climb", "Stick / D-pad"), ("Jump", "✕  □  R1"), ("Pause", "Options")]
        case .xbox:
            heading = "XBOX"
            rows = [("Walk / Climb", "Stick / D-pad"), ("Jump", "A  X  RB"), ("Pause", "Menu")]
        case .gamepad:
            heading = "CONTROLLER"
            rows = [("Walk / Climb", "Left stick / D-pad"), ("Jump", "A / X / R1"), ("Pause", "Menu")]
        case .mouse:
            heading = "MOUSE / TRACKPAD"
            rows = [("Walk / Climb", "Follows cursor"), ("Jump", "Click"), ("Pause", "Esc / P")]
        case .keyboard:
            heading = "KEYBOARD"
            rows = [("Walk / Climb", "Arrows or WASD"), ("Jump", "Space / Z / Shift"), ("Pause", "Esc / P")]
        }
        h.text(heading, x: x, y: y, size: 17 * s, style: .display, align: .center, color: color(0.45, 0.92, 1.0), tracking: 4 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 46 * s
            h.text(r.0.uppercased(), x: x, y: yy, size: 13 * s, style: .body, align: .center, color: color(0.64, 0.70, 0.78), tracking: 2 * s)
            h.text(r.1, x: x, y: yy - 20 * s, size: 15.5 * s, style: .body, align: .center, color: color(0.94, 0.96, 0.98))
        }
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = max(0.65, min(1.6, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.55))
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: 50 * s, style: .display, color: color(1, 0.85, 0.35),
                   glowStrength: 0.65, tracking: 8 * s)
        h.text("\(state.score)", x: W / 2, y: H * 0.60, size: 34 * s, style: .mono, align: .center, color: color(1, 1, 1))
        let letters = Array(state.initialsString)
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == state.activeSlot
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s, color: glow(color(1, 0.78, 0.25), 1.5 * pulse))
            h.glowText(String(letters[i]), x: x, y: H * 0.42, size: 64 * s, style: .display,
                       color: sel ? color(1, 1, 1) : color(0.75, 0.78, 0.85), glowStrength: sel ? 0.5 : 0.1)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to advance.", x: W / 2, y: H * 0.30, size: 18 * s, style: .body,
               align: .center, color: color(0.82, 0.88, 0.94))
    }

    // MARK: - Screenshot / Debug Harness

    func debugPump(input pi: KillerGorillaCore.PlayerInput, seconds: Double) {
        var t = 0.0
        while t < seconds {
            stepEngine(fixedStep, pi)
            effects.update(dt: Float(fixedStep))
            time += fixedStep
            t += fixedStep
        }
        fade = 1
    }

    func debugSetView(_ size: CGSize, pixelHeight: CGFloat) {
        viewPoints = size
        self.pixelHeight = Float(pixelHeight)
    }

    func debugAdvanceTitle(_ seconds: Double) {
        var t = 0.0
        while t < seconds {
            update(dt: 1.0 / 60, viewPoints: viewPoints, pixelHeight: CGFloat(pixelHeight))
            t += 1.0 / 60
        }
    }

    func debugPause() { pauseIfPlaying() }
}
