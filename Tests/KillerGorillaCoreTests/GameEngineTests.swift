import XCTest
@testable import KillerGorillaCore

final class GameEngineTests: XCTestCase {

    private func makeTempStore() -> (HighScoreStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KillerGorillaTests-\(UUID().uuidString)", isDirectory: true)
        return (HighScoreStore(fileURL: dir.appendingPathComponent("highscores.json")), dir)
    }

    func testHeroFollowsSlopedGirderAndClimbsSolidLadderWhileBlockedOnBrokenLadder() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)

        // Start on bottom sloped girder near x = 278 (broken ladder) -> cannot climb past gap
        let yBroken = engine.blueprint.girders[0].y(atX: 278)
        engine.setHeroForTesting(pos: Vec2(278, yBroken))
        for _ in 0..<80 {
            engine.update(dt: 1.0 / 60.0, input: PlayerInput(moveY: -1.0))
        }
        XCTAssertGreaterThan(engine.hero.pos.y, engine.blueprint.girders[1].y(atX: 278) + 20.0)

        // Move to solid ladder at x = 580 -> climbs cleanly all the way up to Deck 1
        let ySolid = engine.blueprint.girders[0].y(atX: 580)
        engine.setHeroForTesting(pos: Vec2(580, ySolid))
        for _ in 0..<90 {
            engine.update(dt: 1.0 / 60.0, input: PlayerInput(moveY: -1.0))
        }
        XCTAssertFalse(engine.hero.onLadder)
        XCTAssertTrue(engine.hero.onGround)
        XCTAssertEqual(engine.hero.pos.y, engine.blueprint.girders[1].y(atX: 580), accuracy: 1.5)
    }

    func testJumpingOverRollingBarrelAwards100Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)
        let gx: Double = 320
        let gy = engine.blueprint.girders[0].y(atX: gx)
        engine.setHeroForTesting(pos: Vec2(gx, gy))
        // Barrel starts 44px ahead rolling toward hero so hero jumps cleanly over it at jump apex
        engine.spawnTestBarrel(pos: Vec2(gx + 44, engine.blueprint.girders[0].y(atX: gx + 44)), kind: .normal, dir: -1)

        engine.update(dt: 1.0 / 60.0, input: PlayerInput(jumpPressed: true))
        for _ in 0..<44 {
            engine.update(dt: 1.0 / 60.0)
        }

        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.score, KillerGorillaScoring.jumpOver)
    }

    func testHammerSmashDestroysBarrelFor300Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)

        // Hero jumps to grab Hammer 0 on Deck 1 and lands back on Deck 1
        let hPos = engine.activeHammers[0].pos
        let deck1Y = engine.blueprint.girders[1].y(atX: hPos.x)
        engine.setHeroForTesting(pos: Vec2(hPos.x, deck1Y))
        engine.update(dt: 1.0 / 60.0, input: PlayerInput(jumpPressed: true))
        for _ in 0..<60 {
            engine.update(dt: 1.0 / 60.0)
            if engine.hero.isHoldingHammer && engine.hero.onGround { break }
        }
        XCTAssertTrue(engine.hero.isHoldingHammer)
        XCTAssertTrue(engine.hero.onGround)

        // Spawn barrel rolling into the swinging hammer zone in front of hero
        let barrelId = engine.spawnTestBarrel(pos: Vec2(engine.hero.pos.x + 22, deck1Y), kind: .normal, dir: -1)
        for _ in 0..<10 {
            engine.update(dt: 1.0 / 60.0)
        }
        XCTAssertFalse(engine.barrels.contains(where: { $0.id == barrelId }))
        XCTAssertEqual(engine.score, KillerGorillaScoring.barrelSmash)
    }

    func testBlueBarrelIgnitesOilDrumAndSpawnsFireball() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)
        XCTAssertFalse(engine.isOilDrumLit)

        let drumPos = engine.blueprint.oilDrumPos!
        engine.spawnTestBarrel(pos: Vec2(drumPos.x + 32, engine.blueprint.girders[0].y(atX: drumPos.x + 32)), kind: .blueFlaming, dir: -1)

        for _ in 0..<45 {
            engine.update(dt: 1.0 / 60.0)
            if engine.isOilDrumLit { break }
        }

        XCTAssertTrue(engine.isOilDrumLit)
        XCTAssertGreaterThanOrEqual(engine.fireballs.count, 1)
    }

    func testStage2ConveyorBeltPushesHeroAndReversesDirection() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.pieFactory, round: 1)
        // Deck 7 is conveyor(baseDir: +1) at y = 368
        engine.setHeroForTesting(pos: Vec2(360, 368))
        let startX = engine.hero.pos.x
        let initialDir = engine.conveyorDirection

        for _ in 0..<30 {
            engine.update(dt: 1.0 / 60.0)
        }
        XCTAssertGreaterThan(engine.hero.pos.x, startX)

        // Advance past 6.5s reversal
        for _ in 0..<400 {
            engine.update(dt: 1.0 / 60.0)
        }
        XCTAssertEqual(engine.conveyorDirection, -initialDir)
    }

    func testStage3HeroRidesElevatorPlatformVertically() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.elevators, round: 1)
        let elev = engine.elevators[0]
        engine.setHeroForTesting(pos: Vec2(elev.x, elev.y))
        let startY = engine.hero.pos.y

        for _ in 0..<40 {
            engine.update(dt: 1.0 / 60.0)
        }
        XCTAssertTrue(engine.hero.onGround)
        XCTAssertNotEqual(engine.hero.pos.y, startY)
    }

    func testStage4PoppingAllEightRivetsCollapsesTowerAndAdvancesToRound2() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.rivets, round: 1)
        engine.setBonusForTesting(4000)
        XCTAssertEqual(engine.intactRivetCount, 8)

        let coords = engine.rivets.map { Vec2($0.x, $0.y) }
        for pt in coords {
            engine.setHeroForTesting(pos: pt)
            engine.update(dt: 1.0 / 60.0)
        }

        XCTAssertEqual(engine.intactRivetCount, 0)
        if case .rivetCollapse = engine.phase {} else {
            XCTFail("Expected .rivetCollapse after removing all 8 rivets, got \(engine.phase)")
        }

        for _ in 0..<180 {
            engine.update(dt: 1.0 / 60.0)
            if engine.round == 2 { break }
        }
        XCTAssertEqual(engine.round, 2)
        XCTAssertEqual(engine.currentStage, .girders)
        // 8 * 100 rivet pops + 4000 bonus = 4800
        XCTAssertEqual(engine.score, 4800)
    }

    func testBonusZeroKillsHeroAndEndsGameOnLastLife() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)
        engine.setLivesForTesting(1)
        engine.setBonusForTesting(100)

        for _ in 0..<240 {
            engine.update(dt: 1.0 / 60.0)
            if case .gameOver = engine.phase { break }
        }
        XCTAssertEqual(engine.phase, .gameOver)
    }

    func testExtraLifeAwardedAt7000Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)
        XCTAssertEqual(engine.lives, 3)

        engine.addPointsForTesting(7_050)
        XCTAssertEqual(engine.lives, 4)
        XCTAssertTrue(engine.drainSoundEvents().contains(.extraLife))
    }

    func testHighScoreStorePersistsSortsAndCapsAtEight() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.record(initials: "ZZZ", score: 31_000, round: 6)
        store.record(initials: "LOW", score: 400, round: 1)

        XCTAssertEqual(store.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(store.entries[0].initials, "ZZZ")
        XCTAssertEqual(store.entries[0].score, 31_000)

        let reloaded = HighScoreStore(fileURL: store.fileURL)
        XCTAssertEqual(reloaded.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(reloaded.entries[0].initials, "ZZZ")
    }

    func testBrokenLadderStopsAnimAtGapAndAllowsHorizontalDismount() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.loadStageForTesting(.girders, round: 1)

        let yBroken = engine.blueprint.girders[0].y(atX: 278)
        engine.setHeroForTesting(pos: Vec2(278, yBroken))

        for _ in 0..<45 {
            engine.update(dt: 1.0 / 60.0, input: PlayerInput(moveY: -1.0))
        }
        XCTAssertTrue(engine.hero.onLadder)

        _ = engine.drainSoundEvents()
        let animAtGap = engine.hero.animPhase
        let yAtGap = engine.hero.pos.y

        for _ in 0..<25 {
            engine.update(dt: 1.0 / 60.0, input: PlayerInput(moveY: -1.0))
        }
        XCTAssertEqual(engine.hero.pos.y, yAtGap, accuracy: 0.01)
        XCTAssertEqual(engine.hero.animPhase, animAtGap, accuracy: 0.001)
        XCTAssertFalse(engine.drainSoundEvents().contains(.ladderStep))

        for _ in 0..<45 {
            engine.update(dt: 1.0 / 60.0, input: PlayerInput(moveX: 1.0))
        }
        XCTAssertFalse(engine.hero.onLadder)
        XCTAssertTrue(engine.hero.onGround)
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertGreaterThan(engine.hero.pos.x, 290.0)
    }
}
