import AppKit
import BBCController
import BBCFrame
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
    /// The title page's extra pages, on F5, F6 and F7.
    enum Page { case none, scores, controls, scoring }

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

    // The 720 x 768 play field fills the 4:3 picture's height between the score line along the top (44 of the
    // picture's 768 points) and a 24-point band along the bottom (spare heroes, round, bonus); black either side.
    // The picture's centre sits 10 points (in field units) above the field's, as the top band is 20 points deeper.
    private let viewWorldHeight = Float(ArenaSpec.height) * 768 / 700
    private let cam = SIMD2<Float>(Float(ArenaSpec.width / 2), Float(ArenaSpec.height / 2) + Float(ArenaSpec.height) * 10 / 700)
    private var viewPoints = CGSize(width: 1024, height: 768)
    private var pixelHeight: Float = 1536

    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var muted = false
    private var lastPhaseKey = ""
    private var prevHammer = false
    /// The score being entered in the table, and where it went (to highlight it on the title page).
    private var pendingEntryScore: Int?
    private var lastPlacedRank: Int?
    /// F8: keyboard only (the default), or a joystick as well; kept between runs. No mouse: the game needs too many keys.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }
    private var musicOn = true
    private let musicVolumeOn: Double
    private var page: Page = .none
    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .joystick])
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        self.engine = GameEngine()
        musicVolumeOn = audio.musicVolume
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }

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
    private var isGameOver: Bool { engine.phase == .gameOver }
    private var isRetro: Bool { displayMode != .modern }

    // MARK: - Commands

    func startGame() {
        controllerSession.clearPauseBanner()
        input.dropStartKeys()
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        page = .none
        input.clearAll()
        audio.startSong(nil, loop: false)
        audio.hammerOn = false
        banner = Banner(title: engine.currentStage.meterTitle,
                        subtitle: "ROUND \(engine.round)  ·  \(palette.name.uppercased())",
                        time: 0, duration: 2.0, tint: palette.hudAccent.tint)
        lastPhaseKey = ""
    }

    private func returnToTitle() {
        controllerSession.clearPauseBanner()
        engine.returnToTitle()
        overlay = .none
        page = .none
        banner = nil
        input.clearAll()
        effects.reset()
        audio.hammerOn = false
        audio.startSong(Song.title, loop: true)
        fade = 0
    }

    func pauseIfPlaying() {
        if !isTitle && !isEntry && !isGameOver, overlay == .none, !engine.isPaused {
            engine.togglePause()
            overlay = .paused
            audio.hammerOn = false
            input.clearAll()
        }
    }

    private func resume() {
        guard overlay == .paused else { return }
        controllerSession.clearPauseBanner()
        if engine.isPaused { engine.togglePause() }
        overlay = .none
        input.clearAll()
    }

    /// Leaves the game for the title page, by way of the initials if the score makes the table.
    private func abandonGame() {
        overlay = .none
        if engine.abandonToHighScoreEntry() {
            input.clearAll()
            audio.hammerOn = false
            watchPhase()
        } else {
            returnToTitle()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func toggleMusic() {
        musicOn.toggle()
        audio.musicVolume = musicOn ? musicVolumeOn : 0
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(RenderDisplayMode.init(rawValue:)) ?? .micro
    }

    // MARK: - Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let paused = overlay == .paused
        let playing = !isTitle && !isEntry
        let f8Active = (isTitle || paused) && controllerSession.canToggleF8
        let f8State: StripKey.State = f8Active ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (paused ? "RESUME" : "PLAYING"),
                     state: isTitle || paused ? .normal : (isEntry ? .dim : .on)),
            StripKey(label: "F2", title: "PAUSE", status: paused ? "ON" : "",
                     state: playing && !isGameOver ? (paused ? .on : .normal) : .dim),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "HI-SCORES", state: isTitle ? (page == .scores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS", state: isTitle ? (page == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "SCORING", state: isTitle ? (page == .scoring ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title, state: f8State),
            .unused(9),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: playing, state: playing ? .normal : .dim),
            StripKey(label: "F12", title: "HI-RES", status: isRetro ? "OFF" : "ON", state: isRetro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle { audio.menuSelect(); startGame() } else if overlay == .paused { resume() }
        case 2: if overlay == .paused { resume() } else { pauseIfPlaying() }
        case 3: toggleMute()
        case 4: toggleMusic()
        case 5: page = page == .scores ? .none : .scores; audio.menuMove()
        case 6: page = page == .controls ? .none : .controls; audio.menuMove()
        case 7: page = page == .scoring ? .none : .scoring; audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 10: host?.toggleFullscreen()
        case 11: abandonGame()
        case 12: cycleDisplayMode()
        default: break
        }
    }

    // MARK: - Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.8)

        let isPausedState = (overlay == .paused)
        let isActivePlaying = (!isTitle && !isEntry && !isGameOver && !isPausedState)
        let ctrlTick = controllerSession.tick(
            dt: dt,
            isPlaying: isActivePlaying,
            isPaused: isPausedState,
            allowBatteryPopup: !isTitle && !isEntry
        )
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }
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

    private func updateTitle(_ dt: Double) {
        stepEngine(dt, KillerGorillaCore.PlayerInput())
        let m = input.menu()
        if page != .none, m.back { page = .none; audio.menuMove(); return }
        if m.confirm {
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused() {
        audio.hammerOn = false
        let m = input.menu()
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || input.consumeControllerPauseEdge() || (controllerSession.pauseBanner == .disconnected && m.confirm) { resume() }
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
            if case let .highScoreEntry(state) = engine.phase { pendingEntryScore = state.score }
            if case .gameOver = engine.phase, lastPhaseKey == "entry", let sc = pendingEntryScore {
                lastPlacedRank = engine.highScoreStore.entries.firstIndex { $0.score == sc }
                pendingEntryScore = nil
            }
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
        frame.soft = isTitle && !isRetro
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
            if overlay == .paused { drawPaused(into: &hud, W: W, H: H) }
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(
                percent: controllerSession.lowBatteryToastPercent,
                time: time,
                viewWidth: W,
                viewHeight: H,
                into: &hud
            )
        }
        frame.world = world.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        frame.composite.a = SIMD4(Float(displayMode.rawValue), displayMode == .micro ? 0.06 : 0.48, Float(time), fade)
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
                    // The middle drops: between the two columns of rivets.
                    let c0 = bp.rivets.map(\.x).min() ?? 0, c1 = bp.rivets.map(\.x).max() ?? 0
                    if ax < c0 { tmp.append((ax, min(bx, c0), 0)) }
                    let mid0 = max(ax, c0), mid1 = min(bx, c1)
                    if mid1 > mid0 { tmp.append((mid0, mid1, collapseY)) }
                    if bx > c1 { tmp.append((max(ax, c1), bx, 0)) }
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
        for lad in bp.decorativeLadders {
            let x = Float(lad.x)
            let topY = Float(ArenaSpec.height - lad.topY)
            let botY = Float(ArenaSpec.height - lad.botY)
            drawLadderSpan(into: &b, x: x, botY: botY, topY: topY, tint: ladTint, pfx: pfx)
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
            let s0x = 68.0
            let s1x = 114.0
            let s0 = w(Vec2(s0x, bp.girders[5].y(atX: s0x)))
            let s1 = w(Vec2(s1x, bp.girders[5].y(atX: s1x)))
            b.sprite(pfx + "barrelStack", x: s0.x, y: s0.y + 22, w: 46, h: 46)
            b.sprite(pfx + "barrelStack", x: s1.x, y: s1.y + 22, w: 46, h: 46)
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

    // MARK: - HUD

    private let black = RGBA(0, 0, 0, 1)
    private let labelBlue = color(0.37, 0.82, 1.0)
    private let gold = color(1, 0.85, 0.45)
    private let grey = color(0.56, 0.64, 0.75)
    private let ink = color(0.88, 0.94, 1)

    private var meterLabel: String {
        switch engine.currentStage {
        case .girders: return "25M"
        case .pieFactory: return "50M"
        case .elevators: return "75M"
        case .rivets: return "100M"
        }
    }

    /// The score line along the top of the picture, as on the BBC: SCORE, HIGH and HEIGHT, on its own black band.
    private func drawScoreLine(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let style: FontStyle = isRetro ? .mono : .display
        let size = (isRetro ? 19 : 24) * s, track = (isRetro ? 1 : 3) * s
        let y = H - 32 * s
        let value = color(0.97, 0.98, 1.0)
        h.rect(x: 0, y: H - 44 * s, w: W, h: 44 * s, color: black)
        func pair(_ label: String, _ v: String, _ x: Float, _ align: TextAlign, _ lc: RGBA) {
            let lw = h.textWidth(label + "  ", size: size, style: style, tracking: track)
            let total = lw + h.textWidth(v, size: size, style: style, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: size, style: style, color: lc, tracking: track)
            h.text(v, x: x0 + lw, y: y, size: size, style: style, color: value, tracking: track)
        }
        pair("SCORE", String(format: "%06d", engine.score), 32 * s, .left, labelBlue)
        pair("HIGH", String(format: "%06d", max(engine.score, engine.highScore)), W / 2, .center, color(1.0, 0.85, 0.43))
        pair("HEIGHT", meterLabel, W - 32 * s, .right, labelBlue)
    }

    /// The band along the bottom of the picture, under the play field.
    private func drawBottomBand(into h: inout SpriteBatch, W: Float, H: Float) {
        h.rect(x: 0, y: 0, w: W, h: 24 * H / 768, color: black)
    }

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let pal = palette
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)

        // Spare heroes along the bottom left.
        let pfx = isRetro ? "bbc_" : ""
        for i in 0..<min(max(0, engine.lives - 1), 8) {
            h.sprite(pfx + "heroIdle", x: (40 + Float(i) * 22) * s, y: 12 * s, w: 17 * s, h: 20 * s)
        }

        // The round, the rivets left on 100M and the hammer's time in the middle.
        let cx = W / 2 - 60 * s
        var info = "ROUND \(engine.round)"
        if engine.currentStage == .rivets { info += "   RIVETS \(engine.intactRivetCount)/8" }
        h.text(info, x: cx, y: 6 * s, size: 13 * s, style: .mono, align: .center, color: ink)
        if engine.hero.isHoldingHammer {
            let pulse = 0.75 + 0.25 * sinf(Float(time) * 14)
            let hFrac = Float(min(1.0, max(0.0, engine.hero.hammerTimer / ArenaSpec.hammerDuration)))
            let hx = W / 2 + 130 * s, hw = 70 * s
            h.text("HAMMER", x: hx - 8 * s, y: 6 * s, size: 13 * s, style: .body, align: .right, color: color(1, 0.86, 0.28), tracking: 2 * s)
            h.rect(x: hx, y: 8 * s, w: hw, h: 8 * s, color: color(0.2, 0.16, 0.08))
            h.rect(x: hx, y: 8 * s, w: hw * hFrac, h: 8 * s, color: isRetro ? color(1, 0.82, 0.18) : glow(color(1, 0.82, 0.18), 1.3 * pulse))
        }

        // The bonus countdown along the bottom right.
        let lowBonus = engine.bonusRemaining <= 1000 && engine.bonusRemaining > 0
        let bonusCol = lowBonus ? color(1, 0.25, 0.22) : color(1, 0.86, 0.26)
        let blink: Float = lowBonus ? (Int(time * 4) % 2 == 0 ? 1 : 0.4) : 1
        let frac = Float(min(1.0, max(0.0, Double(engine.bonusRemaining) / 5000.0)))
        let gw = 150 * s, gh = 8 * s
        let gx = W - 32 * s - gw
        h.rect(x: gx, y: 8 * s, w: gw, h: gh, color: color(0.16, 0.18, 0.24))
        h.rect(x: gx, y: 8 * s, w: gw * frac, h: gh, color: isRetro ? bonusCol * blink : glow(bonusCol, 1.2 * blink))
        h.text("BONUS", x: gx - 62 * s, y: 6 * s, size: 13 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        h.text("\(engine.bonusRemaining)", x: gx - 8 * s, y: 6 * s, size: 13 * s, style: .mono, align: .right, color: bonusCol * blink)

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: pal.hudPrimary.tint,
                       glowStrength: isRetro ? 0 : 0.85, tracking: 8 * s)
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

    /// The pause screen: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, 0.6))
        h.glowText("PAUSED", x: W / 2, y: H * 0.56, size: 56 * s, style: .display, color: color(1, 0.92, 0.8), glowStrength: 0.5,
                   tracking: 10 * s)
        switch controllerSession.pauseBanner {
        case .disconnected:
            h.text("CONTROLLER DISCONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(1.0, 0.38, 0.24))
            h.text("RECONNECT OR PRESS SPACE / F1 FOR KEYS", x: W / 2, y: H * 0.44, size: 14 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        case .reconnected:
            h.text("CONTROLLER RECONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(0.45, 0.96, 0.44))
            h.text("F1, F2, ESC OR OPTIONS TO RESUME", x: W / 2, y: H * 0.44, size: 14 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        case .none:
            h.text("F2 OR ESC TO CARRY ON", x: W / 2, y: H * 0.46, size: 15 * s, style: .body, align: .center,
                   color: color(0.84, 0.84, 0.92), tracking: 1.5 * s)
        }
        h.text("F11 TO END GAME (RETURN TO TITLE)", x: W / 2, y: H * 0.39, size: 14 * s, style: .mono, align: .center, color: color(1, 0.85, 0.45))
        h.text("F8: \(controllerSession.statusText(showNoController: false))", x: W / 2, y: H * 0.34, size: 14 * s, style: .mono, align: .center, color: labelBlue)
    }

    // MARK: - Title page

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        // The F5-F7 pages have a solid background of their own, so the field doesn't show through.
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s,
               color: page == .none ? RGBA(0, 0, 0, isRetro ? 0.55 : TitleBackdrop.linearFade) : color(0.02, 0.016, 0.03))
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)
        switch page {
        case .scores: drawScoresPage(into: &h, W: W, H: H); return
        case .controls: drawControlsPage(into: &h, W: W, H: H); return
        case .scoring: drawScoringPage(into: &h, W: W, H: H); return
        case .none: break
        }

        var ly = H * 0.68
        let tagY: Float
        if isRetro {
            let r = BBCTitle.red, y = BBCTitle.yellow, m = BBCTitle.magenta
            // In the open sky between the score line and the damsel's head, clear of the girders, the gorilla
            // and the damsel, on its own black so nothing shows between the letters.
            let width = min(Float(ArenaSpec.width) * scale * 0.9, 600 * s), p = min(13 * s, width / 111)
            ly = H - 44 * s - 6 * s - 5 * p
            TitlePanel.bbcTitle("KILLER GORILLA", into: &h, cx: W / 2, cy: ly, width: width, maxPixel: 13 * s, scale: s)
            BBCTitle.draw("KILLER GORILLA", into: &h, cx: W / 2, cy: ly, width: width, maxPixel: 13 * s, rows: [y, y, y, r, r, r, m, m])
            // The tagline goes in the gap between the second and third girders.
            tagY = H * 0.55
        } else {
            let logoW = min(W * 0.66, 680 * s), logoH = logoW * 280 / 1200
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.35, h: logoH * 1.5, color: glow(color(1.0, 0.36, 0.12), 0.24))
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
            tagY = ly - logoH * 0.6
        }
        // Each line of text on its own translucent black, so girders and ladders don't run through it.
        let tagStyle: FontStyle = isRetro ? .mono : .body
        let tag = "CLIMB THE STEEL.  SAVE THE TOWER."
        TitlePanel.line(into: &h, cx: W / 2, y: tagY, width: h.textWidth(tag, size: 16 * s, style: tagStyle, tracking: 5 * s), size: 16 * s, scale: s, style: panel)
        h.text(tag, x: W / 2, y: tagY, size: 16 * s, style: tagStyle, align: .center, color: color(1, 0.86, 0.62), tracking: 5 * s)

        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        let press = "PRESS SPACE OR F1 TO PLAY", pressStyle: FontStyle = isRetro ? .mono : .display
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.31, width: h.textWidth(press, size: 25 * s, style: pressStyle, tracking: 3 * s), size: 25 * s, scale: s, style: panel)
        h.glowText(press, x: W / 2, y: H * 0.31, size: 25 * s, style: pressStyle, color: gold * blink,
                   glowStrength: isRetro ? 0 : 0.3, tracking: 3 * s)
        let top3 = engine.highScoreStore.entries.prefix(3)
        if !top3.isEmpty {
            let y0 = H * 0.23, y1 = H * 0.23 - Float(top3.count - 1) * 26 * s
            TitlePanel.rows(into: &h, cx: W / 2, first: y0, last: y1, width: 268 * s, scale: s, style: panel)
        }
        for (i, e) in top3.enumerated() {
            let y = H * 0.23 - Float(i) * 26 * s
            let c = lastPlacedRank == i ? gold : ink
            h.text("\(i + 1).", x: W / 2 - 110 * s, y: y, size: 18 * s, style: .mono, color: labelBlue)
            h.text(e.initials, x: W / 2 - 70 * s, y: y, size: 18 * s, style: .mono, color: c)
            h.text("\(e.score)", x: W / 2 + 110 * s, y: y, size: 18 * s, style: .mono, align: .right, color: c)
        }
        let hint = "F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 SCORING"
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.07, width: h.textWidth(hint, size: 14 * s, style: tagStyle, tracking: 1 * s), size: 14 * s, scale: s, style: panel)
        h.text(hint, x: W / 2, y: H * 0.07, size: 14 * s, style: tagStyle, align: .center, color: grey, tracking: 1 * s)
    }

    /// Behind title text: 70% black in Hi-Res; solid black in the BBC Micro picture, whose field is already
    /// black, so girders and ladders stop cleanly at the panel's edge.
    private var panel: TitlePanel.Style { .standard(bbc: isRetro) }

    private func pageHeading(_ title: String, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.glowText(title, x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: gold, glowStrength: isRetro ? 0 : 0.4,
                   tracking: 6 * s)
    }

    private func pageFooter(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.text("ESC TO CLOSE   ·   SPACE TO PLAY", x: W / 2, y: H * 0.07, size: 14 * s, style: .body, align: .center,
               color: grey, tracking: 1 * s)
    }

    /// F5: the whole high-score table.
    private func drawScoresPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("HIGH SCORES", into: &h, W: W, H: H)
        let top = H * 0.70
        h.text("NAME", x: W / 2 - 150 * s, y: top, size: 14 * s, style: .body, color: grey, tracking: 2 * s)
        h.text("SCORE", x: W / 2 + 70 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        h.text("ROUND", x: W / 2 + 190 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
            let y = top - 44 * s - Float(i) * 40 * s
            let c = lastPlacedRank == i ? gold : ink
            h.text("\(i + 1).", x: W / 2 - 200 * s, y: y, size: 22 * s, style: .mono, color: labelBlue)
            h.text(e.initials, x: W / 2 - 150 * s, y: y, size: 22 * s, style: .mono, color: c)
            h.text("\(e.score)", x: W / 2 + 70 * s, y: y, size: 22 * s, style: .mono, align: .right, color: c)
            h.text("\(e.round)", x: W / 2 + 190 * s, y: y, size: 22 * s, style: .mono, align: .right, color: grey)
        }
        pageFooter(into: &h, W: W, H: H)
    }

    /// F6: the keyboard and the controller.
    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("CONTROLS", into: &h, W: W, H: H)
        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [("Walk / Climb", "← → ↑ ↓  or  W A S D"), ("Jump", "Space  Z  J  Shift"), ("Pause", "F2  Esc  P")]),
            ("CONTROLLER", [("Walk / Climb", "Left stick or D-pad"), ("Jump", "A / ✕, X / □ or RB / R1"), ("Pause", "Menu / Options")]),
        ]
        var y = H * 0.68
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 16 * s, style: .display, align: .center, color: labelBlue, tracking: 3 * s)
            y -= 30 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 20 * s, y: y, size: 14 * s, style: .body, align: .right, color: color(0.62, 0.72, 0.82),
                       tracking: 2 * s)
                h.text(r.1, x: W / 2, y: y, size: 16 * s, style: .body, color: color(0.92, 0.96, 1))
                y -= 26 * s
            }
            y -= 22 * s
        }
        h.text("F8 CHOOSES KEYS OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.105, size: 15 * s, style: .body,
               align: .center, color: color(1, 0.85, 0.45), tracking: 1.5 * s)
        pageFooter(into: &h, W: W, H: H)
    }

    /// F7: what each feat is worth.
    private func drawScoringPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("SCORING", into: &h, W: W, H: H)
        h.text("Climb 25M, 50M, 75M and 100M to reach the gorilla. The bonus counts down: what is left is yours.", x: W / 2,
               y: H * 0.71, size: 16 * s, style: .body, align: .center, color: color(0.86, 0.88, 0.95))
        let pfx = isRetro ? "bbc_" : ""
        let rows: [(String, Float, String, String)] = [
            ("barrelRoll", 30, "Leap over a barrel", "\(KillerGorillaScoring.jumpOver)"),
            ("hammer", 32, "Smash a barrel", "\(KillerGorillaScoring.barrelSmash)"),
            ("fireball0", 30, "Smash a fireball", "\(KillerGorillaScoring.fireballSmash)"),
            ("pieTub", 32, "Smash a pie tub", "\(KillerGorillaScoring.pieSmash)"),
            ("rivet", 26, "Pop a rivet", "\(KillerGorillaScoring.rivetPop)"),
            ("purse", 30, "Purse, parasol or hat", "300 - 800"),
        ]
        for (i, r) in rows.enumerated() {
            let y = H * 0.60 - Float(i) * 50 * s
            h.sprite(pfx + r.0, x: W / 2 - 190 * s, y: y + 7 * s, w: r.1 * s, h: r.1 * s)
            h.text(r.2, x: W / 2 - 140 * s, y: y, size: 20 * s, style: .body, color: color(0.90, 0.95, 1))
            h.text(r.3, x: W / 2 + 210 * s, y: y, size: 20 * s, style: .mono, align: .right, color: gold)
        }
        h.text("An extra hero at \(KillerGorillaScoring.firstExtraLifeScore.formatted()) points, then every \(KillerGorillaScoring.extraLifeInterval.formatted()).",
               x: W / 2, y: H * 0.14, size: 16 * s, style: .body, align: .center, color: color(0.72, 0.82, 0.90))
        pageFooter(into: &h, W: W, H: H)
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = H / 768
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, 0.55))
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)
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
