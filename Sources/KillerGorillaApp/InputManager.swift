import AppKit
import CoreHaptics
import Foundation
import GameController
import KillerGorillaCore

@MainActor
public protocol InputManagerDelegate: AnyObject {
    func inputManagerDidRequestCycleDisplayMode()
    func inputManagerDidRequestToggleMute()
    func inputManagerDidRequestToggleFullscreen()
}

private struct ControllerPrevState {
    var btnA = false
    var btnB = false
    var btnX = false
    var r1 = false
    var menu = false
    var dpadUp = false
    var dpadDown = false
    var dpadLeft = false
    var dpadRight = false
}

@MainActor
public final class InputManager {
    public weak var delegate: InputManagerDelegate?

    public private(set) var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public private(set) var connectedControllerName: String?
    public private(set) var mouseTargetLogical: Vec2?

    private var heldKeys: Set<UInt16> = []
    private var queuedJump = false
    private var mouseSteeringActive = false

    private weak var activeController: GCController?
    private var prevControllerState = ControllerPrevState()
    private var hapticEngine: CHHapticEngine?
    private var lastLightBarColor: (Float, Float, Float) = (-1, -1, -1)

    private var connectObserver: NSObjectProtocol?
    private var disconnectObserver: NSObjectProtocol?

    public init() {
        setupControllerObservers()
        refreshConnectedController()
    }

    deinit {
        if let connectObserver { NotificationCenter.default.removeObserver(connectObserver) }
        if let disconnectObserver { NotificationCenter.default.removeObserver(disconnectObserver) }
    }

    private func setupControllerObservers() {
        GCController.startWirelessControllerDiscovery {}
        connectObserver = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshConnectedController() }
        }
        disconnectObserver = NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshConnectedController() }
        }
    }

    public func refreshConnectedController() {
        let extended = GCController.controllers().first(where: { $0.extendedGamepad != nil })
        if activeController === extended && extended != nil { return }

        activeController = extended
        prevControllerState = ControllerPrevState()
        hapticEngine?.stop(completionHandler: nil)
        hapticEngine = nil
        lastLightBarColor = (-1, -1, -1)

        guard let controller = extended else {
            connectedControllerName = nil
            activeGlyphStyle = .keyboardMouse
            return
        }

        let vendor = (controller.vendorName ?? "").lowercased()
        if controller.extendedGamepad is GCDualSenseGamepad || vendor.contains("dualsense") {
            connectedControllerName = "PS5 DualSense"
            activeGlyphStyle = .playStation
        } else if controller.extendedGamepad is GCDualShockGamepad || vendor.contains("dualshock") || vendor.contains("sony") || vendor.contains("playstation") {
            connectedControllerName = "DualShock 4"
            activeGlyphStyle = .playStation
        } else if vendor.contains("xbox") || vendor.contains("microsoft") {
            connectedControllerName = "Xbox Wireless"
            activeGlyphStyle = .xbox
        } else {
            connectedControllerName = controller.vendorName ?? "Gamepad"
            activeGlyphStyle = .xbox
        }
        setupHaptics(for: controller)
    }

    private func setupHaptics(for controller: GCController) {
        guard let haptics = controller.haptics,
              let engine = haptics.createEngine(withLocality: .default) else { return }
        engine.isAutoShutdownEnabled = true
        do {
            try engine.start()
            hapticEngine = engine
        } catch {
            hapticEngine = nil
        }
    }

    public func playHaptics(_ events: [HapticEvent]) {
        guard let engine = hapticEngine, !events.isEmpty else { return }
        for event in events {
            let intensity: Float
            let sharpness: Float
            let duration: TimeInterval
            switch event {
            case .jump:        intensity = 0.25; sharpness = 0.70; duration = 0.05
            case .smash:       intensity = 0.85; sharpness = 0.55; duration = 0.16
            case .rivetPop:    intensity = 0.55; sharpness = 0.85; duration = 0.08
            case .pickup:      intensity = 0.45; sharpness = 0.80; duration = 0.09
            case .playerDeath: intensity = 1.00; sharpness = 0.25; duration = 0.42
            case .extraLife:   intensity = 0.85; sharpness = 0.85; duration = 0.22
            }
            do {
                try engine.start()
                let params = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ]
                let ev = CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: 0, duration: duration)
                let pat = try CHHapticPattern(events: [ev], parameters: [])
                let player = try engine.makePlayer(with: pat)
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {}
        }
    }

    public func updateDualSenseLightBar(isPlayerHit: Bool, isHammerActive: Bool, lowBonus: Bool) {
        guard let light = activeController?.light else { return }
        let target: (Float, Float, Float)
        if isPlayerHit || lowBonus {
            target = (1.0, 0.12, 0.12)
        } else if isHammerActive {
            target = (1.0, 0.82, 0.10)
        } else {
            target = (0.14, 0.80, 1.0)
        }
        if abs(target.0 - lastLightBarColor.0) > 0.03 || abs(target.1 - lastLightBarColor.1) > 0.03 || abs(target.2 - lastLightBarColor.2) > 0.03 {
            lastLightBarColor = target
            light.color = GCColor(red: target.0, green: target.1, blue: target.2)
        }
    }

    // MARK: - Keyboard

    public func handleKeyDown(_ event: NSEvent, engine: GameEngine) {
        let code = event.keyCode
        let isRepeat = event.isARepeat
        heldKeys.insert(code)

        if !isRepeat {
            if code == 46 { if case .highScoreEntry = engine.phase {} else { delegate?.inputManagerDidRequestToggleMute(); return } }
            if code == 5  { if case .highScoreEntry = engine.phase {} else { delegate?.inputManagerDidRequestCycleDisplayMode(); return } }
            if code == 3  { if case .highScoreEntry = engine.phase {} else { delegate?.inputManagerDidRequestToggleFullscreen(); return } }
        }

        switch engine.phase {
        case .title, .gameOver:
            if !isRepeat && (code == 49 || code == 36 || code == 76) {
                engine.startNewGame()
                activeGlyphStyle = connectedControllerName != nil ? activeGlyphStyle : .keyboardMouse
            }
            return
        case .highScoreEntry:
            handleHighScoreKeyDown(event, engine: engine)
            return
        default:
            break
        }

        guard !isRepeat else { return }
        if code == 35 || code == 53 {
            engine.togglePause()
            return
        }
        if code == 49 || code == 6 || code == 56 || code == 60 || code == 38 {
            queuedJump = true
            activeGlyphStyle = .keyboardMouse
        }
    }

    public func handleKeyUp(_ event: NSEvent) {
        heldKeys.remove(event.keyCode)
    }

    public func clearAllInputs() {
        heldKeys.removeAll()
        queuedJump = false
        mouseSteeringActive = false
    }

    private func handleHighScoreKeyDown(_ event: NSEvent, engine: GameEngine) {
        switch event.keyCode {
        case 126: engine.highScoreMoveChar(delta: 1)
        case 125: engine.highScoreMoveChar(delta: -1)
        case 124: engine.highScoreNextSlot()
        case 123: engine.highScorePrevSlot()
        case 51:  engine.highScoreBackspace()
        case 36, 76: engine.highScoreNextSlot()
        default:
            if let chars = event.charactersIgnoringModifiers, let first = chars.first {
                if first.isLetter || first.isNumber || first == " " {
                    engine.highScoreTypeChar(first)
                }
            }
        }
    }

    // MARK: - Mouse / Trackpad

    public func convertViewPointToLogical(viewPoint: NSPoint, playfieldRect: CGRect) -> Vec2 {
        guard playfieldRect.width > 1 && playfieldRect.height > 1 else {
            return Vec2(ArenaSpec.width * 0.5, ArenaSpec.height * 0.5)
        }
        let nx = (viewPoint.x - playfieldRect.minX) / playfieldRect.width
        let ny = 1.0 - ((viewPoint.y - playfieldRect.minY) / playfieldRect.height)
        return Vec2(
            min(ArenaSpec.width, max(0, Double(nx) * ArenaSpec.width)),
            min(ArenaSpec.height, max(0, Double(ny) * ArenaSpec.height))
        )
    }

    public func handleMouseMoved(viewPoint: NSPoint, playfieldRect: CGRect, engine: GameEngine) {
        mouseTargetLogical = convertViewPointToLogical(viewPoint: viewPoint, playfieldRect: playfieldRect)
        if case .playing = engine.phase, !engine.isPaused {
            mouseSteeringActive = true
        }
    }

    public func handleMouseDown(button: Int, viewPoint: NSPoint, playfieldRect: CGRect, engine: GameEngine) {
        mouseTargetLogical = convertViewPointToLogical(viewPoint: viewPoint, playfieldRect: playfieldRect)
        switch engine.phase {
        case .title, .gameOver:
            if button == 0 {
                engine.startNewGame()
                activeGlyphStyle = .keyboardMouse
            }
        case .playing:
            guard !engine.isPaused else { return }
            mouseSteeringActive = true
            activeGlyphStyle = .keyboardMouse
            queuedJump = true
        default:
            break
        }
    }

    public func handleMouseUp(button: Int) {}

    // MARK: - Poll Input

    public func pollInput(engine: GameEngine) -> PlayerInput {
        var moveX = 0.0
        var moveY = 0.0
        var jump = queuedJump
        queuedJump = false

        var kbX = 0.0
        var kbY = 0.0
        if heldKeys.contains(123) || heldKeys.contains(0)  { kbX -= 1 }
        if heldKeys.contains(124) || heldKeys.contains(2)  { kbX += 1 }
        if heldKeys.contains(126) || heldKeys.contains(13) { kbY -= 1 }
        if heldKeys.contains(125) || heldKeys.contains(1)  { kbY += 1 }

        if kbX != 0 || kbY != 0 {
            mouseSteeringActive = false
            moveX = kbX
            moveY = kbY
            activeGlyphStyle = .keyboardMouse
        }

        if mouseSteeringActive, kbX == 0 && kbY == 0, let target = mouseTargetLogical {
            let dx = target.x - engine.hero.pos.x
            let dy = target.y - engine.hero.pos.y
            if abs(dx) > 6.0 { moveX = max(-1.0, min(1.0, dx / 20.0)) }
            if dy < -28.0 { moveY = -1.0 }
            else if dy > 28.0 { moveY = 1.0 }
        }

        guard let gp = activeController?.extendedGamepad else {
            return PlayerInput(moveX: moveX, moveY: moveY, jumpPressed: jump)
        }

        let lx = Double(gp.leftThumbstick.xAxis.value)
        let ly = Double(gp.leftThumbstick.yAxis.value)
        let rx = Double(gp.rightThumbstick.xAxis.value)
        let ry = Double(gp.rightThumbstick.yAxis.value)
        let sx = abs(rx) > abs(lx) ? rx : lx
        let sy = abs(ry) > abs(ly) ? ry : ly

        if abs(sx) > 0.22 || abs(sy) > 0.22 {
            mouseSteeringActive = false
            updateGamepadGlyphStyle()
            if abs(sx) > abs(sy) { moveX = sx > 0 ? 1.0 : -1.0 }
            else { moveY = sy > 0 ? -1.0 : 1.0 }
        }

        if gp.dpad.left.isPressed  { moveX = -1.0; mouseSteeringActive = false; updateGamepadGlyphStyle() }
        if gp.dpad.right.isPressed { moveX = 1.0;  mouseSteeringActive = false; updateGamepadGlyphStyle() }
        if gp.dpad.up.isPressed    { moveY = -1.0; mouseSteeringActive = false; updateGamepadGlyphStyle() }
        if gp.dpad.down.isPressed  { moveY = 1.0;  mouseSteeringActive = false; updateGamepadGlyphStyle() }

        let btnA = gp.buttonA.isPressed
        let btnB = gp.buttonB.isPressed
        let btnX = gp.buttonX.isPressed
        let r1 = gp.rightShoulder.isPressed
        let menu = gp.buttonMenu.isPressed
        let dUp = gp.dpad.up.isPressed
        let dDown = gp.dpad.down.isPressed
        let dLeft = gp.dpad.left.isPressed
        let dRight = gp.dpad.right.isPressed

        if btnA || btnB || btnX || r1 || menu { updateGamepadGlyphStyle() }
        if menu && !prevControllerState.menu { engine.togglePause() }

        switch engine.phase {
        case .title, .gameOver:
            if (btnA && !prevControllerState.btnA) || (menu && !prevControllerState.menu) {
                engine.startNewGame()
            }
        case .highScoreEntry:
            if dUp && !prevControllerState.dpadUp { engine.highScoreMoveChar(delta: 1) }
            if dDown && !prevControllerState.dpadDown { engine.highScoreMoveChar(delta: -1) }
            if dRight && !prevControllerState.dpadRight { engine.highScoreNextSlot() }
            if dLeft && !prevControllerState.dpadLeft { engine.highScorePrevSlot() }
            if btnA && !prevControllerState.btnA { engine.highScoreNextSlot() }
            if btnB && !prevControllerState.btnB { engine.highScorePrevSlot() }
        case .playing:
            if !engine.isPaused {
                if (btnA && !prevControllerState.btnA) || (btnX && !prevControllerState.btnX) || (r1 && !prevControllerState.r1) {
                    jump = true
                }
            }
        default:
            break
        }

        prevControllerState = ControllerPrevState(btnA: btnA, btnB: btnB, btnX: btnX, r1: r1, menu: menu, dpadUp: dUp, dpadDown: dDown, dpadLeft: dLeft, dpadRight: dRight)
        return PlayerInput(moveX: moveX, moveY: moveY, jumpPressed: jump)
    }

    private func updateGamepadGlyphStyle() {
        guard let name = connectedControllerName else { return }
        activeGlyphStyle = name.contains("Xbox") ? .xbox : .playStation
    }
}
