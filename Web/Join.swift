import AppleShims
import KillerGorillaCore

/// What the page and the tests ask of this game (see BBCGameKit/Web/Sources/Game/WebMain.swift).
extension WebGame {
    /// True while initials are being typed, when the number keys are letters of a name and not function keys.
    var isTyping: Bool { if case .highScoreEntry = scene.engine.phase { return true }; return false }

    func testState(_ which: Int32) -> Double {
        let e = scene.engine
        switch which {
        case 0: return Double(e.score)
        case 1: return Double(e.lives)
        case 2: return Double((e.round - 1) * 4 + e.stageIndex + 1)
        case 3: return Double(e.barrels.count + e.fireballs.count + e.springs.count + e.pieTubs.count)
        case 4:
            switch e.phase {
            case .title: return 0
            case .highScoreEntry: return 2
            case .gameOver: return 3
            default: return 1
            }
        case 6: return e.isPaused ? 1 : 0
        default: return e.hero.pos.x
        }
    }

    /// 0 adds points, 1 runs the bonus out on the last life, 2 rolls a barrel at the hero from the left, 3 goes to that stage, 4 sends a fireball.
    func testSet(_ which: Int32, _ value: Int) {
        let e = scene.engine, at = e.hero.pos
        switch which {
        case 0: e.addPointsForTesting(value)
        case 1: e.setLivesForTesting(1); e.setBonusForTesting(100)
        case 2: e.spawnTestBarrel(pos: Vec2(at.x - Double(value), e.blueprint.girders[0].y(atX: at.x - Double(value)) - 10))
        case 3: if let stage = StageKind(rawValue: value % 4) { e.loadStageForTesting(stage, round: value / 4 + 1) }
        default: e.spawnTestFireball(pos: Vec2(at.x + 150, at.y), dirX: -1)
        }
    }
}
