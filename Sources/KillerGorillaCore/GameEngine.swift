import Foundation

public struct PlayerInput: Equatable, Sendable {
    public var moveX: Double
    public var moveY: Double
    public var jumpPressed: Bool

    public init(moveX: Double = 0, moveY: Double = 0, jumpPressed: Bool = false) {
        self.moveX = moveX
        self.moveY = moveY
        self.jumpPressed = jumpPressed
    }
}

public enum KillerGorillaScoring {
    public static let barrelSmash = 300
    public static let fireballSmash = 500
    public static let pieSmash = 500
    public static let jumpOver = 100
    public static let rivetPop = 100
    public static let firstExtraLifeScore = 7_000
    public static let extraLifeInterval = 20_000
    public static let maxReserveLives = 5
}

public final class GameEngine {
    public private(set) var phase: GamePhase = .title
    public private(set) var round: Int = 1
    public private(set) var stageIndex: Int = 0
    public private(set) var blueprint: StageBlueprint

    public private(set) var score: Int = 0
    public private(set) var highScore: Int = 0
    public private(set) var lives: Int = 3
    public private(set) var bonusRemaining: Int = 5000
    public private(set) var nextExtraLifeScore: Int = KillerGorillaScoring.firstExtraLifeScore

    public private(set) var hero: Hero
    public private(set) var gorilla: Gorilla
    public private(set) var barrels: [Barrel] = []
    public private(set) var fireballs: [Fireball] = []
    public private(set) var springs: [SpringEnemy] = []
    public private(set) var pieTubs: [PieTub] = []
    public private(set) var elevators: [ElevatorPlatform] = []
    public private(set) var rivets: [RivetDef] = []
    public private(set) var activeHammers: [HammerDef] = []
    public private(set) var activeBonusItems: [BonusItemDef] = []
    public private(set) var floatingScores: [FloatingScore] = []
    public private(set) var sparks: [SparkParticle] = []

    public private(set) var conveyorDirection: Int = 1 // flips +-1 on Stage 2
    public private(set) var conveyorFlipTimer: Double = 6.5
    public private(set) var conveyorOffset: Double = 0
    public private(set) var retractCycleTimer: Double = 0
    public private(set) var retractExtension: Double = 1.0 // 1 = extended down, 0 = retracted up
    public private(set) var isOilDrumLit: Bool = false
    public private(set) var screenShake: Double = 0
    public private(set) var extraLifeFlashTimer: Double = 0
    public private(set) var collapseOffset: Double = 0
    public var isPaused: Bool = false

    public let highScoreStore: HighScoreStore

    private var nextEntityId: Int = 1
    private var bonusDrainTimer: Double = 0
    private var barrelSpawnTimer: Double = 1.2
    private var barrelsThrownCount: Int = 0
    private var pieSpawnTimer: Double = 1.6
    private var springSpawnTimer: Double = 1.4
    private var fireballSpawnTimer: Double = 3.5
    private var stepSoundTimer: Double = 0
    private var pendingSoundEvents: [GameSoundEvent] = []
    private var pendingHapticEvents: [HapticEvent] = []

    public var currentStage: StageKind { blueprint.stage }

    public var intactRivetCount: Int {
        rivets.reduce(0) { $0 + ($1.isRemoved ? 0 : 1) }
    }

    public init(highScoreStore: HighScoreStore = HighScoreStore()) {
        self.highScoreStore = highScoreStore
        self.highScore = highScoreStore.topScore
        let bp = StageBlueprint.blueprint(for: .girders, round: 1)
        self.blueprint = bp
        self.hero = Hero(pos: bp.heroSpawn)
        self.gorilla = Gorilla(pos: bp.gorillaPos)
        setupStage(.girders, round: 1, isTitleAttract: true)
    }

    public func drainSoundEvents() -> [GameSoundEvent] {
        let events = pendingSoundEvents
        pendingSoundEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func drainHapticEvents() -> [HapticEvent] {
        let events = pendingHapticEvents
        pendingHapticEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func startNewGame() {
        round = 1
        stageIndex = 0
        score = 0
        lives = 3
        nextExtraLifeScore = KillerGorillaScoring.firstExtraLifeScore
        isPaused = false
        screenShake = 0
        extraLifeFlashTimer = 0
        setupStage(.girders, round: 1, isTitleAttract: false)
        phase = .stageIntro(timer: 1.6)
        pendingSoundEvents.append(.stageStart)
    }

    public func returnToTitle() {
        isPaused = false
        round = 1
        stageIndex = 0
        setupStage(.girders, round: 1, isTitleAttract: true)
        phase = .title
    }

    /// Ends the game early (F11): to the high-score entry if the score makes the table. Returns whether it did;
    /// otherwise the caller goes straight back to the title.
    public func abandonToHighScoreEntry() -> Bool {
        switch phase {
        case .title, .highScoreEntry, .gameOver: return false
        default: break
        }
        isPaused = false
        guard highScoreStore.qualifies(score: score) else { return false }
        phase = .highScoreEntry(HighScoreEntryState(score: score, round: round))
        return true
    }

    public func togglePause() {
        switch phase {
        case .playing, .stageIntro, .playerHit, .stageClear, .rivetCollapse:
            isPaused.toggle()
        default:
            break
        }
    }

    // MARK: - High Score Entry Navigation

    public func highScoreMoveChar(delta: Int) {
        guard case .highScoreEntry(var state) = phase else { return }
        let count = HighScoreEntryState.alphabet.count
        let cur = state.letters[state.activeSlot]
        state.letters[state.activeSlot] = ((cur + delta) % count + count) % count
        phase = .highScoreEntry(state)
    }

    public func highScoreNextSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot < 2 {
            state.activeSlot += 1
            phase = .highScoreEntry(state)
        } else {
            highScoreCommit()
        }
    }

    public func highScorePrevSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreTypeChar(_ char: Character) {
        guard case .highScoreEntry(var state) = phase else { return }
        let upper = Character(String(char).uppercased())
        if let idx = HighScoreEntryState.alphabet.firstIndex(of: upper) {
            state.letters[state.activeSlot] = idx
            if state.activeSlot < 2 {
                state.activeSlot += 1
            }
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreBackspace() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
        }
        state.letters[state.activeSlot] = 0
        phase = .highScoreEntry(state)
    }

    public func highScoreCommit() {
        guard case .highScoreEntry(let state) = phase else { return }
        highScoreStore.record(initials: state.initialsString, score: state.score, round: state.round)
        highScore = max(highScore, highScoreStore.topScore)
        phase = .gameOver
    }

    // MARK: - Main Simulation Tick

    public func update(dt rawDt: Double, input: PlayerInput = PlayerInput()) {
        let dt = min(0.05, max(0.0, rawDt))
        if isPaused { return }

        screenShake = max(0, screenShake - dt * 28.0)
        extraLifeFlashTimer = max(0, extraLifeFlashTimer - dt)
        updateFloatingScores(dt: dt)
        updateSparks(dt: dt)

        switch phase {
        case .title:
            updateGorilla(dt: dt, isAttract: true)
            updateBarrels(dt: dt, isAttract: true)
            updateFireballs(dt: dt)
            updateElevators(dt: dt)

        case .stageIntro(var timer):
            timer -= dt
            if timer <= 0 {
                phase = .playing
            } else {
                phase = .stageIntro(timer: timer)
            }

        case .playing:
            if hero.invulnTimer > 0 {
                hero.invulnTimer = max(0, hero.invulnTimer - dt)
            }
            updateBonusTimer(dt: dt)
            updateStageMechanics(dt: dt)
            updateElevators(dt: dt)
            updateHero(dt: dt, input: input)
            updateGorilla(dt: dt, isAttract: false)
            updateBarrels(dt: dt, isAttract: false)
            updatePieTubs(dt: dt)
            updateSprings(dt: dt)
            updateFireballs(dt: dt)
            checkCollectiblesAndRivets()
            checkCombatAndCollisions()

        case .playerHit(var timer):
            timer -= dt
            if timer <= 0 {
                lives -= 1
                if lives > 0 {
                    respawnCurrentStage()
                } else {
                    if highScoreStore.qualifies(score: score) {
                        phase = .highScoreEntry(HighScoreEntryState(score: score, round: round))
                    } else {
                        phase = .gameOver
                    }
                }
            } else {
                phase = .playerHit(timer: timer)
            }

        case .stageClear(var timer, _):
            timer -= dt
            if timer <= 0 {
                advanceToNextStage()
            } else {
                phase = .stageClear(timer: timer, bonusAwarded: bonusRemaining)
            }

        case .rivetCollapse(var timer):
            timer -= dt
            collapseOffset = min(40.0, collapseOffset + dt * 28.0)
            if case let .falling(vy) = gorilla.state {
                let nextVy = min(560.0, vy + ArenaSpec.gravity * dt)
                gorilla.pos.y += nextVy * dt
                if gorilla.pos.y >= 648.0 {
                    gorilla.pos.y = 648.0
                    gorilla.state = .knockedOut
                    screenShake = 12.0
                    emitSparks(at: gorilla.pos, count: 28, color: ColorRGBA(hex: 0xFFE63B))
                } else {
                    gorilla.state = .falling(vy: nextVy)
                }
            }
            if timer <= 0 {
                advanceToNextStage()
            } else {
                phase = .rivetCollapse(timer: timer)
            }

        case .highScoreEntry, .gameOver:
            break
        }
    }

    // MARK: - Testing Helpers

    public func loadStageForTesting(_ stage: StageKind, round: Int = 1) {
        self.round = max(1, round)
        self.stageIndex = stage.rawValue
        setupStage(stage, round: self.round, isTitleAttract: false)
        self.phase = .playing
        self.hero.invulnTimer = 0
        self.barrels.removeAll()
        self.fireballs.removeAll()
        self.springs.removeAll()
        self.pieTubs.removeAll()
    }

    public func setHeroForTesting(pos: Vec2, onGround: Bool = true) {
        hero.pos = pos
        hero.vel = .zero
        hero.onGround = onGround
        hero.onLadder = false
        hero.highestAirY = pos.y
    }

    @discardableResult
    public func spawnTestBarrel(pos: Vec2, kind: BarrelKind = .normal, dir: Int = 1) -> Int {
        let id = allocateEntityId()
        barrels.append(Barrel(id: id, kind: kind, state: .rolling(dir: dir), pos: pos, vel: Vec2(Double(dir) * 115.0, 0)))
        return id
    }

    @discardableResult
    public func spawnTestFireball(pos: Vec2, dirX: Int = 1) -> Int {
        let id = allocateEntityId()
        fireballs.append(Fireball(id: id, pos: pos, dirX: dirX, speed: 78.0))
        return id
    }

    public func setBonusForTesting(_ value: Int) {
        bonusRemaining = max(0, value)
    }

    public func setLivesForTesting(_ count: Int) {
        lives = max(0, count)
    }

    public func addPointsForTesting(_ pts: Int) {
        addPoints(pts)
    }

    // MARK: - Stage Setup

    private func allocateEntityId() -> Int {
        defer { nextEntityId += 1 }
        return nextEntityId
    }

    private func setupStage(_ stage: StageKind, round: Int, isTitleAttract: Bool) {
        let bp = StageBlueprint.blueprint(for: stage, round: round)
        blueprint = bp
        hero = Hero(pos: bp.heroSpawn)
        hero.invulnTimer = isTitleAttract ? 0 : 0.9
        gorilla = Gorilla(pos: bp.gorillaPos)
        barrels.removeAll()
        fireballs.removeAll()
        springs.removeAll()
        pieTubs.removeAll()
        floatingScores.removeAll()
        sparks.removeAll()

        rivets = bp.rivets
        activeHammers = bp.hammers
        activeBonusItems = bp.bonusItems
        bonusRemaining = bp.startingBonus
        bonusDrainTimer = 0

        conveyorDirection = 1
        conveyorFlipTimer = 6.5
        conveyorOffset = 0
        retractCycleTimer = 0
        retractExtension = 1.0
        collapseOffset = 0

        isOilDrumLit = (stage == .pieFactory)
        barrelSpawnTimer = 0.85
        barrelsThrownCount = 0
        pieSpawnTimer = 1.1
        springSpawnTimer = 1.0
        fireballSpawnTimer = stage == .girders ? 4.5 : 2.2

        elevators = bp.elevators.flatMap { def in
            let span = def.maxY - def.minY
            return def.initialPhases.map { phaseFrac in
                ElevatorPlatform(
                    x: def.x,
                    y: def.minY + span * phaseFrac,
                    width: def.width,
                    minY: def.minY,
                    maxY: def.maxY,
                    speed: def.speed,
                    dir: def.dir
                )
            }
        }

        if stage == .girders {
            // Immediate opening barrel + optional fireball in attract mode
            let id = allocateEntityId()
            barrels.append(Barrel(id: id, kind: isTitleAttract ? .normal : .blueFlaming, state: .rolling(dir: 1), pos: Vec2(bp.gorillaPos.x + 28, bp.gorillaPos.y - 12), vel: Vec2(125, 0)))
            if isTitleAttract {
                isOilDrumLit = true
                let fx = bp.girders[2].minX + 60
                fireballs.append(Fireball(id: allocateEntityId(), pos: Vec2(fx, bp.girders[2].y(atX: fx)), dirX: 1))
            }
        } else if stage == .rivets {
            gorilla.state = .beatingChest(timer: 1.5)
            fireballs.append(Fireball(id: allocateEntityId(), pos: Vec2(ArenaSpec.width - 240, bp.girders[0].y0), dirX: -1))
            fireballs.append(Fireball(id: allocateEntityId(), pos: Vec2(bp.girders[2].minX + 76, bp.girders[2].y0), dirX: 1))
        }
    }

    private func respawnCurrentStage() {
        setupStage(currentStage, round: round, isTitleAttract: false)
        phase = .stageIntro(timer: 1.35)
        pendingSoundEvents.append(.stageStart)
    }

    private func advanceToNextStage() {
        stageIndex += 1
        if stageIndex >= StageKind.allCases.count {
            stageIndex = 0
            round += 1
        }
        let nextStage = StageKind(rawValue: stageIndex) ?? .girders
        setupStage(nextStage, round: round, isTitleAttract: false)
        phase = .stageIntro(timer: 1.6)
        pendingSoundEvents.append(.stageStart)
    }

    // MARK: - Bonus Timer & Stage 2/3 Mechanics

    private func updateBonusTimer(dt: Double) {
        bonusDrainTimer += dt
        if bonusDrainTimer >= 1.5 {
            bonusDrainTimer -= 1.5
            bonusRemaining = max(0, bonusRemaining - 100)
            if bonusRemaining > 0 && bonusRemaining <= 1000 {
                pendingSoundEvents.append(.lowBonusTick)
            }
            if bonusRemaining == 0 {
                triggerHeroDeath()
            }
        }
    }

    private func updateStageMechanics(dt: Double) {
        if currentStage == .pieFactory {
            conveyorFlipTimer -= dt
            if conveyorFlipTimer <= 0 {
                conveyorDirection *= -1
                conveyorFlipTimer = 6.5
            }
            conveyorOffset += Double(conveyorDirection) * 48.0 * dt

            retractCycleTimer += dt
            // Smooth cycle between extended (1.0) and retracted (0.0)
            let wave = sin(retractCycleTimer * 1.15)
            retractExtension = min(1.0, max(0.0, wave * 0.75 + 0.5))

            pieSpawnTimer -= dt
            if pieSpawnTimer <= 0 && pieTubs.count < min(8, 5 + round) {
                pieSpawnTimer = max(1.6, 2.8 - Double(round - 1) * 0.2)
                pieTubs.append(PieTub(id: allocateEntityId(), pos: Vec2(56, 368), girderId: 7, dir: 1))
                pieTubs.append(PieTub(id: allocateEntityId(), pos: Vec2(ArenaSpec.width - 56, 576), girderId: 2, dir: -1))
            }

            // Spawn Fireball from central oil furnace up to cap
            fireballSpawnTimer -= dt
            if fireballSpawnTimer <= 0 && fireballs.count < min(5, 2 + round) {
                fireballSpawnTimer = max(2.8, 5.5 - Double(round - 1) * 0.5)
                let dir = Bool.random() ? 1 : -1
                let furnace = blueprint.oilDrumPos ?? Vec2(ArenaSpec.width / 2, 576)
                fireballs.append(Fireball(id: allocateEntityId(), pos: furnace, dirX: dir, speed: 76.0 + Double(round) * 4.0))
                pendingSoundEvents.append(.fireballSpawn(x: 0))
            }
        } else if currentStage == .elevators {
            fireballSpawnTimer -= dt
            if fireballSpawnTimer <= 0 && fireballs.count < min(4, 2 + (round / 2)) {
                fireballSpawnTimer = 4.2
                fireballs.append(Fireball(id: allocateEntityId(), pos: Vec2(ArenaSpec.width - 120, 650), dirX: -1, speed: 74.0))
                pendingSoundEvents.append(.fireballSpawn(x: 0.6))
            }
        } else if currentStage == .rivets {
            fireballSpawnTimer -= dt
            if fireballSpawnTimer <= 0 && fireballs.count < min(6, 3 + round) {
                fireballSpawnTimer = max(2.5, 4.5 - Double(round - 1) * 0.35)
                let floorChoice = Int.random(in: 0..<3)
                let seg = blueprint.girders[floorChoice]
                let dir = Bool.random() ? 1 : -1
                let sx = dir > 0 ? seg.minX + 24 : seg.maxX - 24
                fireballs.append(Fireball(id: allocateEntityId(), pos: Vec2(sx, seg.y(atX: sx)), dirX: dir, speed: 78.0 + Double(round) * 5.0))
                pendingSoundEvents.append(.fireballSpawn(x: Float((sx / ArenaSpec.width) * 2.0 - 1.0)))
            }
        }
    }

    private func updateElevators(dt: Double) {
        for idx in elevators.indices {
            elevators[idx].y += Double(elevators[idx].dir) * elevators[idx].speed * dt
            if elevators[idx].dir < 0 && elevators[idx].y < elevators[idx].minY {
                elevators[idx].y = elevators[idx].maxY
            } else if elevators[idx].dir > 0 && elevators[idx].y > elevators[idx].maxY {
                elevators[idx].y = elevators[idx].minY
            }
        }
    }

    // MARK: - Surface & Gap Queries

    private func isInsideRivetGap(girderId: Int, x: Double) -> Bool {
        for r in rivets where r.girderId == girderId && r.isRemoved {
            if abs(x - r.x) < RivetDef.gapHalfWidth {
                return true
            }
        }
        return false
    }

    private func supportAt(x: Double, prevY: Double, newY: Double) -> (y: Double, segmentId: Int, conveyorVelX: Double, elevatorYDelta: Double)? {
        // 1. Check active Elevators
        for idx in elevators.indices {
            let el = elevators[idx]
            if x >= el.x - el.width * 0.5 && x <= el.x + el.width * 0.5 {
                if prevY <= el.y + 12.0 && newY >= el.y - 8.0 {
                    return (el.y, -100 - idx, 0, 0)
                }
            }
        }

        // 2. Check Girders
        var best: (y: Double, segmentId: Int, conveyorVelX: Double, elevatorYDelta: Double)?
        for seg in blueprint.girders {
            guard seg.contains(x: x, pad: 4.0) else { continue }
            guard !isInsideRivetGap(girderId: seg.id, x: x) else { continue }
            let sy = seg.y(atX: x)
            if prevY <= sy + 12.0 && newY >= sy - 5.0 {
                let cVel: Double
                if case let .conveyor(baseDir) = seg.kind {
                    cVel = Double(baseDir * conveyorDirection) * 44.0
                } else {
                    cVel = 0
                }
                if best == nil || sy < best!.y {
                    best = (sy, seg.id, cVel, 0)
                }
            }
        }
        return best
    }

    // MARK: - Hero Movement, Jumping, Climbing & Hammer

    private func updateHero(dt: Double, input: PlayerInput) {
        if hero.hammerTimer > 0 {
            hero.hammerTimer = max(0, hero.hammerTimer - dt)
            hero.hammerSwingPhase += dt * 16.0
        }

        // Handle Climbing
        if hero.onLadder {
            if let lad = blueprint.ladders.first(where: { $0.id == hero.ladderId }) {
                hero.pos.x = lad.x
                hero.vel = .zero

                if abs(input.moveX) > 0.25 {
                    let distTop = abs(hero.pos.y - lad.topY)
                    let distBot = abs(hero.pos.y - lad.botY)
                    if min(distTop, distBot) <= 14.0 && abs(input.moveY) < 0.5 {
                        hero.pos.y = distTop <= distBot ? lad.topY : lad.botY
                        hero.onLadder = false
                        hero.onGround = true
                        hero.ladderId = -1
                        hero.highestAirY = hero.pos.y
                        checkGoalReached()
                        return
                    }
                    if case let .broken(_, gapBot) = lad.kind, hero.pos.y >= gapBot - 4.0 {
                        hero.facing = input.moveX >= 0 ? 1 : -1
                        hero.onLadder = false
                        hero.onGround = false
                        hero.ladderId = -1
                        hero.vel = Vec2(input.moveX * ArenaSpec.walkSpeed, 0)
                        hero.highestAirY = hero.pos.y
                        checkGoalReached()
                        return
                    }
                }
                if case let .broken(_, gapBot) = lad.kind, hero.pos.y >= gapBot - 4.0, input.jumpPressed {
                    hero.onLadder = false
                    hero.onGround = false
                    hero.ladderId = -1
                    hero.vel = Vec2(Double(hero.facing) * ArenaSpec.walkSpeed * 0.65, 0)
                    hero.highestAirY = hero.pos.y
                    checkGoalReached()
                    return
                }

                if abs(input.moveY) > 0.15 {
                    let dirY = input.moveY < 0 ? -1.0 : 1.0
                    var nextY = hero.pos.y + dirY * ArenaSpec.climbSpeed * dt

                    if case let .broken(gapTop, gapBot) = lad.kind {
                        if hero.pos.y >= gapBot - 4 && nextY < gapBot {
                            nextY = gapBot
                        } else if hero.pos.y <= gapTop + 4 && nextY > gapTop {
                            nextY = gapTop
                        }
                    }

                    let moved = abs(nextY - hero.pos.y) > 0.05
                    hero.pos.y = nextY
                    if moved {
                        hero.animPhase += dt * 12.0
                        stepSoundTimer -= dt
                        if stepSoundTimer <= 0 {
                            stepSoundTimer = 0.15
                            pendingSoundEvents.append(.ladderStep)
                        }
                    }

                    if hero.pos.y <= lad.topY + 2.0 {
                        hero.pos.y = lad.topY
                        hero.onLadder = false
                        hero.onGround = true
                        hero.ladderId = -1
                        hero.highestAirY = hero.pos.y
                    } else if hero.pos.y >= lad.botY - 2.0 {
                        hero.pos.y = lad.botY
                        hero.onLadder = false
                        hero.onGround = true
                        hero.ladderId = -1
                        hero.highestAirY = hero.pos.y
                    }
                }
            } else {
                hero.onLadder = false
            }
            checkGoalReached()
            return
        }

        // Check entering a ladder when grounded & not holding hammer
        if hero.onGround && !hero.isHoldingHammer && abs(input.moveY) > 0.28 {
            let wantUp = input.moveY < 0
            if let lad = findJoinableLadder(at: hero.pos, up: wantUp) {
                hero.onLadder = true
                hero.onGround = false
                hero.ladderId = lad.id
                hero.pos.x = lad.x
                hero.pos.y += (wantUp ? -4.0 : 4.0)
                hero.vel = .zero
                hero.highestAirY = hero.pos.y
                return
            }
        }

        // Horizontal movement
        var conveyorPush = 0.0
        if hero.onGround {
            if let surf = supportAt(x: hero.pos.x, prevY: hero.pos.y, newY: hero.pos.y + 4.0) {
                conveyorPush = surf.conveyorVelX
            }
        }

        if abs(input.moveX) > 0.08 {
            hero.facing = input.moveX >= 0 ? 1 : -1
            if hero.onGround {
                hero.vel.x = input.moveX * ArenaSpec.walkSpeed
                hero.animPhase += dt * 14.0 * abs(input.moveX)
                stepSoundTimer -= dt
                if stepSoundTimer <= 0 {
                    stepSoundTimer = 0.16
                    pendingSoundEvents.append(.footstep)
                }
            } else {
                // Keep classic Donkey Kong arcade jump arc momentum while giving subtle air steering control
                hero.vel.x += input.moveX * 260.0 * dt
                hero.vel.x = min(ArenaSpec.walkSpeed, max(-ArenaSpec.walkSpeed, hero.vel.x))
            }
        } else if hero.onGround {
            hero.vel.x = 0
        }

        // Jump trigger (cannot jump while swinging heavy hammer)
        if hero.onGround && !hero.isHoldingHammer && input.jumpPressed {
            hero.onGround = false
            hero.vel.y = ArenaSpec.jumpVelocity
            hero.highestAirY = hero.pos.y
            hero.scoredOverIds.removeAll()
            let pan = Float((hero.pos.x / ArenaSpec.width) * 2.0 - 1.0)
            pendingSoundEvents.append(.jump(x: pan))
            pendingHapticEvents.append(.jump)
        }

        let prevY = hero.pos.y
        hero.pos.x = min(ArenaSpec.maxX, max(ArenaSpec.minX, hero.pos.x + (hero.vel.x + conveyorPush) * dt))

        if hero.onGround {
            // Re-evaluate slope surface or elevator beneath hero
            if let surf = supportAt(x: hero.pos.x, prevY: prevY - 2.0, newY: hero.pos.y + 12.0) {
                hero.pos.y = surf.y
                hero.highestAirY = surf.y
            } else {
                hero.onGround = false
                hero.vel.y = 0
                hero.highestAirY = hero.pos.y
            }
        } else {
            hero.vel.y = min(560.0, hero.vel.y + ArenaSpec.gravity * dt)
            let nextY = prevY + hero.vel.y * dt
            if hero.vel.y < 0 {
                hero.highestAirY = min(hero.highestAirY, nextY)
            }
            if hero.vel.y >= 0, let surf = supportAt(x: hero.pos.x, prevY: prevY, newY: nextY) {
                let fallDist = surf.y - hero.highestAirY
                hero.pos.y = surf.y
                hero.vel.y = 0
                hero.onGround = true
                hero.scoredOverIds.removeAll()
                if fallDist > ArenaSpec.maxSafeFallHeight {
                    triggerHeroDeath()
                    return
                }
            } else {
                hero.pos.y = nextY
                if hero.pos.y > ArenaSpec.height + 24.0 {
                    triggerHeroDeath()
                    return
                }
            }
        }

        checkGoalReached()
    }

    private func findJoinableLadder(at pos: Vec2, up: Bool) -> LadderDef? {
        for lad in blueprint.ladders {
            guard abs(pos.x - lad.x) <= 14.0 else { continue }
            if case .retractable = lad.kind, retractExtension < 0.72 { continue }
            if up {
                if pos.y <= lad.botY + 12.0 && pos.y >= lad.topY + 14.0 {
                    if case let .broken(_, gapBot) = lad.kind, pos.y < gapBot - 2.0 { continue }
                    return lad
                }
            } else {
                if pos.y >= lad.topY - 12.0 && pos.y <= lad.botY - 14.0 {
                    if case let .broken(gapTop, _) = lad.kind, pos.y > gapTop + 2.0 { continue }
                    return lad
                }
            }
        }
        return nil
    }

    private func checkGoalReached() {
        guard blueprint.goalMinY > 0 else { return }
        if hero.pos.y <= blueprint.goalMinY && abs(hero.pos.x - blueprint.damselPos.x) < 110.0 {
            addPoints(bonusRemaining)
            phase = .stageClear(timer: 2.2, bonusAwarded: bonusRemaining)
            pendingSoundEvents.append(.stageClear)
        }
    }

    // MARK: - Gorilla, Barrels, Pie Tubs, Springs, Fireballs

    private func updateGorilla(dt: Double, isAttract: Bool) {
        gorilla.animPhase += dt * 4.5
        switch currentStage {
        case .girders:
            switch gorilla.state {
            case .idle:
                barrelSpawnTimer -= dt
                if barrelSpawnTimer <= 0 {
                    gorilla.state = .grabbingBarrel(timer: 0.42)
                }
            case .grabbingBarrel(var timer):
                timer -= dt
                if timer <= 0 {
                    barrelsThrownCount += 1
                    let isBlue = (barrelsThrownCount == 1) || (barrelsThrownCount % 5 == 0)
                    gorilla.state = .throwingBarrel(timer: 0.35, isBlue: isBlue)
                    spawnGorillaBarrel(isBlue: isBlue)
                } else {
                    gorilla.state = .grabbingBarrel(timer: timer)
                }
            case .throwingBarrel(var timer, let isBlue):
                timer -= dt
                if timer <= 0 {
                    gorilla.state = Bool.random() ? .beatingChest(timer: 0.75) : .idle
                    let baseCd = max(1.15, 2.45 - Double(round - 1) * 0.25)
                    barrelSpawnTimer = isBlue ? baseCd * 1.1 : baseCd
                } else {
                    gorilla.state = .throwingBarrel(timer: timer, isBlue: isBlue)
                }
            case .beatingChest(var timer):
                timer -= dt
                if timer <= 0 {
                    gorilla.state = .idle
                } else {
                    gorilla.state = .beatingChest(timer: timer)
                }
            default:
                break
            }

        case .pieFactory:
            // Gorilla paces across top conveyor girder
            if case let .pacing(dir) = gorilla.state {
                gorilla.pos.x += Double(dir) * 58.0 * dt
                if gorilla.pos.x < 100 { gorilla.state = .pacing(dir: 1) }
                else if gorilla.pos.x > ArenaSpec.width - 100 { gorilla.state = .pacing(dir: -1) }
            } else {
                gorilla.state = .pacing(dir: 1)
            }

        case .elevators:
            gorilla.state = .beatingChest(timer: 1.0)
            if !isAttract {
                springSpawnTimer -= dt
                if springSpawnTimer <= 0 && springs.count < 4 {
                    springSpawnTimer = max(1.5, 2.75 - Double(round - 1) * 0.22)
                    springs.append(SpringEnemy(id: allocateEntityId(), pos: Vec2(gorilla.pos.x + 42, 256), vel: Vec2(182.0 + Double(round) * 8.0, -245.0)))
                    pendingSoundEvents.append(.springBounce(x: -0.6))
                }
            }

        case .rivets:
            gorilla.state = .beatingChest(timer: 1.0)
        }
    }

    private func spawnGorillaBarrel(isBlue: Bool) {
        let bx = gorilla.pos.x + 36.0
        let by = gorilla.pos.y - 12.0
        let id = allocateEntityId()
        let pan = Float((bx / ArenaSpec.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.barrelThrow(isBlue: isBlue, x: pan))
        if isBlue {
            // Wild blue barrel rolls/bounces straight toward oil drum
            barrels.append(Barrel(id: id, kind: .blueFlaming, state: .rolling(dir: 1), pos: Vec2(bx, by), vel: Vec2(165.0, 0)))
        } else {
            barrels.append(Barrel(id: id, kind: .normal, state: .rolling(dir: 1), pos: Vec2(bx, by), vel: Vec2(118.0 + Double(round - 1) * 14.0, 0)))
        }
    }

    private func updateBarrels(dt: Double, isAttract: Bool) {
        let rollSpeed = 120.0 + min(64.0, Double(round - 1) * 14.0)
        for idx in barrels.indices.reversed() {
            switch barrels[idx].state {
            case let .rolling(dir):
                let speed = barrels[idx].kind == .blueFlaming ? rollSpeed * 1.25 : rollSpeed
                let prevX = barrels[idx].pos.x
                let nextX = prevX + Double(dir) * speed * dt
                barrels[idx].rollAngle += Double(dir) * speed * dt * 0.085

                // Check ladder drop opportunity
                var dropped = false
                for lad in blueprint.ladders where !lad.isGoal { // don't drop from Pauline ladder
                    if abs(nextX - lad.x) < 3.6 && abs(barrels[idx].pos.y - lad.topY) < 9.0 {
                        let threshold = barrels[idx].kind == .blueFlaming ? 0.42 : 0.25
                        if Double.random(in: 0...1) < threshold {
                            barrels[idx].state = .climbingDownLadder(ladderId: lad.id, targetY: lad.botY)
                            barrels[idx].pos.x = lad.x
                            dropped = true
                            break
                        }
                    }
                }
                if dropped { continue }

                if let surf = supportAt(x: nextX, prevY: barrels[idx].pos.y - 2, newY: barrels[idx].pos.y + 10) {
                    barrels[idx].pos.x = nextX
                    barrels[idx].pos.y = surf.y
                } else {
                    barrels[idx].pos.x = nextX
                    barrels[idx].vel = Vec2(Double(dir) * 42.0, 10.0)
                    barrels[idx].state = .falling
                }

                // Check hitting bottom Oil Drum
                if let drum = blueprint.oilDrumPos,
                   barrels[idx].pos.distance(to: drum) < 26.0 {
                    handleBarrelHitOilDrum(at: idx, isAttract: isAttract)
                } else if barrels[idx].pos.x < 10 || barrels[idx].pos.x > ArenaSpec.width - 10 {
                    barrels.remove(at: idx)
                }

            case let .climbingDownLadder(_, targetY):
                barrels[idx].pos.y += 145.0 * dt
                if barrels[idx].pos.y >= targetY {
                    barrels[idx].pos.y = targetY
                    let newDir = barrels[idx].pos.x > ArenaSpec.width / 2 ? -1 : 1
                    barrels[idx].state = .rolling(dir: newDir)
                }

            case .falling, .bouncing:
                barrels[idx].vel.y = min(520.0, barrels[idx].vel.y + ArenaSpec.gravity * dt)
                let prevY = barrels[idx].pos.y
                let nextY = prevY + barrels[idx].vel.y * dt
                barrels[idx].pos.x += barrels[idx].vel.x * dt

                if let surf = supportAt(x: barrels[idx].pos.x, prevY: prevY, newY: nextY) {
                    barrels[idx].pos.y = surf.y
                    barrels[idx].vel.y = 0
                    // Roll downhill along slope!
                    let seg = blueprint.girders.first(where: { $0.id == surf.segmentId })
                    let nextDir = (seg?.slope ?? 0) >= 0 ? 1 : -1
                    barrels[idx].state = .rolling(dir: nextDir)
                } else {
                    barrels[idx].pos.y = nextY
                    if barrels[idx].pos.y > ArenaSpec.height + 24.0 {
                        barrels.remove(at: idx)
                    }
                }
            }
        }
    }

    private func handleBarrelHitOilDrum(at idx: Int, isAttract: Bool) {
        let b = barrels.remove(at: idx)
        let shouldSpawn = !isAttract && (b.kind == .blueFlaming || !isOilDrumLit) && fireballs.count < min(6, 2 + round)
        isOilDrumLit = true
        if shouldSpawn, let drum = blueprint.oilDrumPos {
            emitSparks(at: Vec2(drum.x, drum.y - 20), count: 16, color: ColorRGBA(hex: 0xFF9624))
            fireballs.append(Fireball(id: allocateEntityId(), pos: Vec2(drum.x + 18, drum.y), dirX: 1, speed: 78.0 + Double(round) * 4.5))
            pendingSoundEvents.append(.fireballSpawn(x: -0.75))
        }
    }

    private func updatePieTubs(dt: Double) {
        for idx in pieTubs.indices.reversed() {
            guard let seg = blueprint.girders.first(where: { $0.id == pieTubs[idx].girderId }) else {
                pieTubs.remove(at: idx)
                continue
            }
            let dir: Int
            if case let .conveyor(baseDir) = seg.kind {
                dir = baseDir * conveyorDirection
            } else {
                dir = pieTubs[idx].dir
            }
            pieTubs[idx].dir = dir
            pieTubs[idx].pos.x += Double(dir) * 48.0 * dt
            pieTubs[idx].pos.y = seg.y(atX: pieTubs[idx].pos.x)

            // Disappear into central Oil Furnace on girder 1/2 or arena edges
            if let furnace = blueprint.oilDrumPos, pieTubs[idx].pos.distance(to: furnace) < 18.0 {
                pieTubs.remove(at: idx)
            } else if pieTubs[idx].pos.x < 16 || pieTubs[idx].pos.x > ArenaSpec.width - 16 {
                pieTubs.remove(at: idx)
            }
        }
    }

    private func updateSprings(dt: Double) {
        for idx in springs.indices.reversed() {
            springs[idx].vel.y = min(560.0, springs[idx].vel.y + 720.0 * dt)
            let prevY = springs[idx].pos.y
            let nextY = prevY + springs[idx].vel.y * dt
            springs[idx].pos.x += springs[idx].vel.x * dt

            if !springs[idx].fallingDownShaft && springs[idx].pos.x > blueprint.springShaftX {
                // Reached end of top beam -> plunge straight down the shaft!
                springs[idx].fallingDownShaft = true
                springs[idx].vel.x = 6.0
            }

            if !springs[idx].fallingDownShaft && springs[idx].vel.y > 0 && prevY <= 256.0 && nextY >= 256.0 {
                springs[idx].pos.y = 256.0
                springs[idx].vel.y = -245.0
                springs[idx].compression = 1.0
                let pan = Float((springs[idx].pos.x / ArenaSpec.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.springBounce(x: pan))
            } else {
                springs[idx].pos.y = nextY
                springs[idx].compression = max(0, springs[idx].compression - dt * 5.0)
            }

            if springs[idx].pos.y > ArenaSpec.height + 24.0 {
                springs.remove(at: idx)
            }
        }
    }

    private func updateFireballs(dt: Double) {
        for idx in fireballs.indices {
            fireballs[idx].animPhase += dt * 14.0
            fireballs[idx].decisionCooldown -= dt

            if fireballs[idx].onLadder {
                if let lad = blueprint.ladders.first(where: { $0.id == fireballs[idx].ladderId }) {
                    fireballs[idx].pos.x = lad.x
                    fireballs[idx].pos.y += Double(fireballs[idx].climbDir) * 70.0 * dt
                    if fireballs[idx].climbDir < 0 && fireballs[idx].pos.y <= lad.topY {
                        fireballs[idx].pos.y = lad.topY
                        fireballs[idx].onLadder = false
                        fireballs[idx].dirX = hero.pos.x >= fireballs[idx].pos.x ? 1 : -1
                    } else if fireballs[idx].climbDir > 0 && fireballs[idx].pos.y >= lad.botY {
                        fireballs[idx].pos.y = lad.botY
                        fireballs[idx].onLadder = false
                        fireballs[idx].dirX = hero.pos.x >= fireballs[idx].pos.x ? 1 : -1
                    }
                } else {
                    fireballs[idx].onLadder = false
                }
                continue
            }

            // Decide whether to climb an adjacent solid ladder toward Hero
            if fireballs[idx].decisionCooldown <= 0 {
                fireballs[idx].decisionCooldown = Double.random(in: 0.45...1.1)
                for lad in blueprint.ladders where !lad.isBroken && !lad.isGoal {
                    if case .retractable = lad.kind, retractExtension < 0.72 { continue }
                    if abs(fireballs[idx].pos.x - lad.x) < 10.0 {
                        if abs(fireballs[idx].pos.y - lad.botY) < 8.0 && hero.pos.y < fireballs[idx].pos.y - 24 {
                            fireballs[idx].onLadder = true
                            fireballs[idx].ladderId = lad.id
                            fireballs[idx].climbDir = -1
                            break
                        } else if abs(fireballs[idx].pos.y - lad.topY) < 8.0 && hero.pos.y > fireballs[idx].pos.y + 24 {
                            fireballs[idx].onLadder = true
                            fireballs[idx].ladderId = lad.id
                            fireballs[idx].climbDir = 1
                            break
                        }
                    }
                }
                if fireballs[idx].onLadder { continue }
            }

            let step = Double(fireballs[idx].dirX) * fireballs[idx].speed * dt
            let nextX = fireballs[idx].pos.x + step
            if let surf = supportAt(x: nextX, prevY: fireballs[idx].pos.y - 2, newY: fireballs[idx].pos.y + 8) {
                fireballs[idx].pos.x = nextX
                fireballs[idx].pos.y = surf.y
            } else {
                fireballs[idx].dirX *= -1
            }

            if fireballs[idx].pos.x <= ArenaSpec.minX {
                fireballs[idx].pos.x = ArenaSpec.minX
                fireballs[idx].dirX = 1
            } else if fireballs[idx].pos.x >= ArenaSpec.maxX {
                fireballs[idx].pos.x = ArenaSpec.maxX
                fireballs[idx].dirX = -1
            }
        }
    }

    // MARK: - Collectibles, Rivets & Combat

    private func checkCollectiblesAndRivets() {
        let heroCenter = hero.pos - Vec2(0, 22)
        // Hammer pickups
        for idx in activeHammers.indices.reversed() {
            let hp = activeHammers[idx].pos
            if abs(heroCenter.x - hp.x) < 24.0 && abs(heroCenter.y - hp.y) < 30.0 {
                hero.hammerTimer = ArenaSpec.hammerDuration
                hero.hammerSwingPhase = 0
                activeHammers.remove(at: idx)
                let pan = Float((hp.x / ArenaSpec.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.hammerPickup(x: pan))
                pendingHapticEvents.append(.pickup)
                emitSparks(at: hp, count: 14, color: ColorRGBA(hex: 0xFFE63B))
            }
        }

        // Bonus collectibles (Purse, Parasol, Hat)
        for idx in activeBonusItems.indices.reversed() {
            let item = activeBonusItems[idx]
            if abs(hero.pos.x - item.pos.x) < 22.0 && abs(hero.pos.y - item.pos.y) < 32.0 {
                let pts = item.kind.points
                addPoints(pts)
                floatingScores.append(FloatingScore(pos: item.pos - Vec2(0, 18), text: "\(pts)", color: ColorRGBA(hex: 0xFFE63B)))
                let pan = Float((item.pos.x / ArenaSpec.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.bonusPickup(points: pts, x: pan))
                pendingHapticEvents.append(.pickup)
                emitSparks(at: item.pos, count: 16, color: ColorRGBA(hex: 0xFF6BE8))
                activeBonusItems.remove(at: idx)
            }
        }

        // Stage 4 Golden Rivets
        if currentStage == .rivets {
            var poppedAny = false
            for idx in rivets.indices where !rivets[idx].isRemoved {
                if abs(hero.pos.x - rivets[idx].x) < 16.0 && abs(hero.pos.y - rivets[idx].y) < 14.0 {
                    rivets[idx].isRemoved = true
                    poppedAny = true
                    addPoints(KillerGorillaScoring.rivetPop)
                    floatingScores.append(FloatingScore(pos: Vec2(rivets[idx].x, rivets[idx].y - 16), text: "100", color: ColorRGBA(hex: 0xFFE63B)))
                    let pan = Float((rivets[idx].x / ArenaSpec.width) * 2.0 - 1.0)
                    pendingSoundEvents.append(.rivetPop(x: pan))
                    pendingHapticEvents.append(.rivetPop)
                    emitSparks(at: Vec2(rivets[idx].x, rivets[idx].y), count: 14, color: ColorRGBA(hex: 0xFFE63B))
                }
            }
            if poppedAny && intactRivetCount == 0 {
                addPoints(bonusRemaining)
                gorilla.state = .falling(vy: 30.0)
                phase = .rivetCollapse(timer: 2.5)
                pendingSoundEvents.append(.gorillaFall)
                pendingSoundEvents.append(.stageClear)
            }
        }
    }

    private func checkCombatAndCollisions() {
        let heroCenter = hero.pos - Vec2(0, 22)

        // 1. Hammer Smash Check
        if hero.isHoldingHammer {
            let reachPos = hero.pos + Vec2(Double(hero.facing) * 22.0, -14.0)
            let highPos = hero.pos + Vec2(0, -38.0)

            for idx in barrels.indices.reversed() {
                let bp = barrels[idx].pos - Vec2(0, 8)
                if bp.distance(to: reachPos) < 34.0 || bp.distance(to: highPos) < 32.0 {
                    let pts = KillerGorillaScoring.barrelSmash
                    smashEnemy(at: bp, points: pts, color: ColorRGBA(hex: 0xFFE63B))
                    barrels.remove(at: idx)
                }
            }
            for idx in fireballs.indices.reversed() {
                let fp = fireballs[idx].pos - Vec2(0, 8)
                if fp.distance(to: reachPos) < 34.0 || fp.distance(to: highPos) < 32.0 {
                    let pts = KillerGorillaScoring.fireballSmash
                    smashEnemy(at: fp, points: pts, color: ColorRGBA(hex: 0xFF7033))
                    fireballs.remove(at: idx)
                }
            }
            for idx in pieTubs.indices.reversed() {
                let pp = pieTubs[idx].pos - Vec2(0, 8)
                if pp.distance(to: reachPos) < 34.0 || pp.distance(to: highPos) < 32.0 {
                    let pts = KillerGorillaScoring.pieSmash
                    smashEnemy(at: pp, points: pts, color: ColorRGBA(hex: 0x38F6FF))
                    pieTubs.remove(at: idx)
                }
            }
        }

        // 2. Airborne Jump-Over Scoring Check
        if !hero.onGround && !hero.onLadder && !hero.isHoldingHammer {
            for b in barrels where !hero.scoredOverIds.contains(b.id) {
                if abs(hero.pos.x - b.pos.x) < 18.0 && hero.pos.y < b.pos.y - 4.0 && hero.pos.y > b.pos.y - 76.0 {
                    hero.scoredOverIds.insert(b.id)
                    awardJumpOver(at: b.pos)
                }
            }
            for f in fireballs where !hero.scoredOverIds.contains(f.id) {
                if abs(hero.pos.x - f.pos.x) < 18.0 && hero.pos.y < f.pos.y - 4.0 && hero.pos.y > f.pos.y - 76.0 {
                    hero.scoredOverIds.insert(f.id)
                    awardJumpOver(at: f.pos)
                }
            }
            for p in pieTubs where !hero.scoredOverIds.contains(p.id) {
                if abs(hero.pos.x - p.pos.x) < 18.0 && hero.pos.y < p.pos.y - 4.0 && hero.pos.y > p.pos.y - 76.0 {
                    hero.scoredOverIds.insert(p.id)
                    awardJumpOver(at: p.pos)
                }
            }
        }

        // 3. Fatal Hazards Collision
        guard hero.invulnTimer <= 0 else { return }

        if heroCenter.distance(to: gorilla.pos - Vec2(0, 32)) < 40.0 {
            triggerHeroDeath()
            return
        }
        for b in barrels {
            if abs(hero.pos.x - b.pos.x) < 13.5 && abs((hero.pos.y - 18.0) - (b.pos.y - 9.0)) < 14.0 {
                triggerHeroDeath()
                return
            }
        }
        for f in fireballs {
            if abs(hero.pos.x - f.pos.x) < 13.5 && abs((hero.pos.y - 18.0) - (f.pos.y - 9.0)) < 14.0 {
                triggerHeroDeath()
                return
            }
        }
        for s in springs {
            if abs(hero.pos.x - s.pos.x) < 14.0 && abs((hero.pos.y - 18.0) - (s.pos.y - 12.0)) < 15.0 {
                triggerHeroDeath()
                return
            }
        }
        for p in pieTubs {
            if abs(hero.pos.x - p.pos.x) < 13.5 && abs((hero.pos.y - 18.0) - (p.pos.y - 9.0)) < 14.0 {
                triggerHeroDeath()
                return
            }
        }
    }

    private func smashEnemy(at pos: Vec2, points: Int, color: ColorRGBA) {
        addPoints(points)
        floatingScores.append(FloatingScore(pos: pos - Vec2(0, 14), text: "\(points)", color: color))
        let pan = Float((pos.x / ArenaSpec.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.smashEnemy(points: points, x: pan))
        pendingHapticEvents.append(.smash)
        emitSparks(at: pos, count: 18, color: color)
        screenShake = max(screenShake, 4.5)
    }

    private func awardJumpOver(at pos: Vec2) {
        let pts = KillerGorillaScoring.jumpOver
        addPoints(pts)
        floatingScores.append(FloatingScore(pos: pos - Vec2(0, 20), text: "\(pts)", color: ColorRGBA(hex: 0x38F6FF)))
        let pan = Float((pos.x / ArenaSpec.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.jumpOverScore(points: pts, x: pan))
    }

    private func triggerHeroDeath() {
        let pan = Float((hero.pos.x / ArenaSpec.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.playerDeath(x: pan))
        pendingHapticEvents.append(.playerDeath)
        emitSparks(at: hero.pos - Vec2(0, 20), count: 32, color: ColorRGBA.white)
        screenShake = 11.0
        hero.hammerTimer = 0
        phase = .playerHit(timer: 1.35)
    }

    // MARK: - Scoring & Particles

    private func addPoints(_ pts: Int) {
        guard pts > 0 else { return }
        score += pts
        if score > highScore {
            highScore = score
        }
        while score >= nextExtraLifeScore {
            if lives <= KillerGorillaScoring.maxReserveLives {
                lives += 1
            }
            nextExtraLifeScore += KillerGorillaScoring.extraLifeInterval
            extraLifeFlashTimer = 2.4
            pendingSoundEvents.append(.extraLife)
            pendingHapticEvents.append(.extraLife)
        }
    }

    private func emitSparks(at pos: Vec2, count: Int, color: ColorRGBA) {
        for _ in 0..<count {
            let ang = Double.random(in: 0...(2.0 * .pi))
            let spd = Double.random(in: 50...220)
            sparks.append(SparkParticle(
                pos: pos,
                vel: Vec2(cos(ang) * spd, sin(ang) * spd - 30.0),
                lifetime: Double.random(in: 0.24...0.52),
                color: color,
                size: Double.random(in: 2.2...3.8)
            ))
        }
    }

    private func updateFloatingScores(dt: Double) {
        for idx in floatingScores.indices.reversed() {
            floatingScores[idx].age += dt
            floatingScores[idx].pos.y -= 24.0 * dt
            if floatingScores[idx].isFinished {
                floatingScores.remove(at: idx)
            }
        }
    }

    private func updateSparks(dt: Double) {
        for idx in sparks.indices.reversed() {
            sparks[idx].age += dt
            if sparks[idx].isFinished {
                sparks.remove(at: idx)
                continue
            }
            sparks[idx].vel.y += 210.0 * dt
            sparks[idx].pos = sparks[idx].pos + sparks[idx].vel * dt
        }
    }
}
