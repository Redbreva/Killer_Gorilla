import Foundation

public enum GirderKind: Equatable, Sendable {
    case steel
    case conveyor(baseDir: Int) // +1 or -1 when conveyorPhase == +1
}

public struct GirderSegment: Equatable, Sendable {
    public let id: Int
    public let x0: Double
    public let y0: Double
    public let x1: Double
    public let y1: Double
    public let kind: GirderKind

    public var minX: Double { min(x0, x1) }
    public var maxX: Double { max(x0, x1) }
    public var slope: Double {
        let dx = x1 - x0
        return abs(dx) > 1e-6 ? (y1 - y0) / dx : 0.0
    }

    public func contains(x: Double, pad: Double = 6.0) -> Bool {
        x >= minX - pad && x <= maxX + pad
    }

    public func y(atX x: Double) -> Double {
        let dx = x1 - x0
        guard abs(dx) > 1e-6 else { return y0 }
        let t = min(1.0, max(0.0, (x - x0) / dx))
        return y0 + (y1 - y0) * t
    }
}

public enum LadderKind: Equatable, Sendable {
    case solid
    case broken(gapTopY: Double, gapBotY: Double)
    case retractable
}

public struct LadderDef: Equatable, Sendable {
    public let id: Int
    public let x: Double
    public let topY: Double
    public let botY: Double
    public let kind: LadderKind
    public let isGoal: Bool

    public init(id: Int, x: Double, topY: Double, botY: Double, kind: LadderKind, isGoal: Bool = false) {
        self.id = id
        self.x = x
        self.topY = topY
        self.botY = botY
        self.kind = kind
        self.isGoal = isGoal
    }

    public var isBroken: Bool {
        if case .broken = kind { return true }
        return false
    }
}

public struct DecorativeLadderDef: Equatable, Sendable {
    public let x: Double
    public let topY: Double
    public let botY: Double

    public init(x: Double, topY: Double, botY: Double) {
        self.x = x
        self.topY = topY
        self.botY = botY
    }
}

public struct ElevatorDef: Equatable, Sendable {
    public let x: Double
    public let width: Double
    public let minY: Double
    public let maxY: Double
    public let speed: Double
    public let dir: Int // -1 moving up (wraps minY -> maxY), +1 moving down (wraps maxY -> minY)
    public let initialPhases: [Double]
}

public struct RivetDef: Equatable, Sendable {
    public let id: Int
    public let girderId: Int
    public let x: Double
    public let y: Double
    public var isRemoved: Bool = false

    public static let gapHalfWidth: Double = 17.0
}

public struct HammerDef: Equatable, Sendable {
    public let id: Int
    public let pos: Vec2
}

public enum BonusKind: Int, CaseIterable, Sendable {
    case purse = 0
    case parasol = 1
    case hat = 2

    public var points: Int {
        switch self {
        case .purse:   return 300
        case .parasol: return 500
        case .hat:     return 800
        }
    }
}

public struct BonusItemDef: Equatable, Sendable {
    public let id: Int
    public let kind: BonusKind
    public let pos: Vec2
}

public struct StagePalette: Equatable, Sendable {
    public let name: String
    public let skyTop: ColorRGBA
    public let skyBottom: ColorRGBA
    public let girderMain: ColorRGBA
    public let girderHighlight: ColorRGBA
    public let ladderColor: ColorRGBA
    public let ladderRung: ColorRGBA
    public let hudPrimary: ColorRGBA
    public let hudAccent: ColorRGBA

    public static func palette(for stage: StageKind) -> StagePalette {
        switch stage {
        case .girders:
            return StagePalette(
                name: "Crimson Skyline",
                skyTop: ColorRGBA(hex: 0x06091A),
                skyBottom: ColorRGBA(hex: 0x180B20),
                girderMain: ColorRGBA(hex: 0xD92B4B),
                girderHighlight: ColorRGBA(hex: 0xFF6B85),
                ladderColor: ColorRGBA(hex: 0x35E6FF),
                ladderRung: ColorRGBA(hex: 0x99F6FF),
                hudPrimary: ColorRGBA(hex: 0xFF4764),
                hudAccent: ColorRGBA(hex: 0x38F6FF)
            )
        case .pieFactory:
            return StagePalette(
                name: "Molten Foundry",
                skyTop: ColorRGBA(hex: 0x090C1C),
                skyBottom: ColorRGBA(hex: 0x241008),
                girderMain: ColorRGBA(hex: 0xE67422),
                girderHighlight: ColorRGBA(hex: 0xFFB854),
                ladderColor: ColorRGBA(hex: 0x45FF8A),
                ladderRung: ColorRGBA(hex: 0xC4FFD9),
                hudPrimary: ColorRGBA(hex: 0xFFB854),
                hudAccent: ColorRGBA(hex: 0x45FF8A)
            )
        case .elevators:
            return StagePalette(
                name: "Sapphire High-Rise",
                skyTop: ColorRGBA(hex: 0x050B1F),
                skyBottom: ColorRGBA(hex: 0x0E1E3F),
                girderMain: ColorRGBA(hex: 0x1F8AFF),
                girderHighlight: ColorRGBA(hex: 0x62ECFF),
                ladderColor: ColorRGBA(hex: 0xFFE033),
                ladderRung: ColorRGBA(hex: 0xFFF3A6),
                hudPrimary: ColorRGBA(hex: 0x62ECFF),
                hudAccent: ColorRGBA(hex: 0xFFE033)
            )
        case .rivets:
            return StagePalette(
                name: "Summit Tower",
                skyTop: ColorRGBA(hex: 0x0A081E),
                skyBottom: ColorRGBA(hex: 0x1E0D36),
                girderMain: ColorRGBA(hex: 0x9F48FF),
                girderHighlight: ColorRGBA(hex: 0xD49EFF),
                ladderColor: ColorRGBA(hex: 0xFFE033),
                ladderRung: ColorRGBA(hex: 0xFFAA3B),
                hudPrimary: ColorRGBA(hex: 0xFFE033),
                hudAccent: ColorRGBA(hex: 0xD49EFF)
            )
        }
    }
}

public struct StageBlueprint: Sendable {
    public let stage: StageKind
    public let round: Int
    public let palette: StagePalette
    public let girders: [GirderSegment]
    public let ladders: [LadderDef]
    public let elevators: [ElevatorDef]
    public let rivets: [RivetDef]
    public let hammers: [HammerDef]
    public let bonusItems: [BonusItemDef]
    public let heroSpawn: Vec2
    public let gorillaPos: Vec2
    public let damselPos: Vec2
    public let oilDrumPos: Vec2?
    public let goalMinY: Double
    public let startingBonus: Int
    /// 75M: where the springs' top beam ends and they plunge down the shaft.
    public var springShaftX: Double = 0
    /// Non-playable structural ladders (e.g. the tall pair left of the damsel perch on 25M).
    public var decorativeLadders: [DecorativeLadderDef] = []

    public static func blueprint(for stage: StageKind, round: Int) -> StageBlueprint {
        let pal = StagePalette.palette(for: stage)
        let bonus = min(8000, 5000 + (max(1, round) - 1) * 1000)

        // The field is landscape: ArenaSpec.width (about 1123) x 768, y down. Every layout below is this game's own.
        let right = ArenaSpec.width - 36
        switch stage {
        case .girders:
            // Classic BBC Micro Killer Gorilla 25M layout:
            // Six zig-zag sloped girders with wide left/right overhangs, the damsel perch near the middle,
            // two tall decorative ladders left of the perch, and authentic broken/solid ladder positions.
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36,  y0: 690, x1: right, y1: 668, kind: .steel),
                GirderSegment(id: 1, x0: 36,  y0: 560, x1: 910,   y1: 592, kind: .steel),
                GirderSegment(id: 2, x0: 210, y0: 494, x1: right, y1: 462, kind: .steel),
                GirderSegment(id: 3, x0: 36,  y0: 364, x1: 910,   y1: 396, kind: .steel),
                GirderSegment(id: 4, x0: 210, y0: 298, x1: right, y1: 266, kind: .steel),
                GirderSegment(id: 5, x0: 36,  y0: 196, x1: 910,   y1: 206, kind: .steel),
                GirderSegment(id: 6, x0: 450, y0: 132, x1: 650,   y1: 132, kind: .steel) // Damsel Goal Perch
            ]
            func lad(_ id: Int, _ upperIdx: Int, _ lowerIdx: Int, _ x: Double, broken: Bool = false, isGoal: Bool = false) -> LadderDef {
                let top = g[upperIdx].y(atX: x)
                let bot = g[lowerIdx].y(atX: x)
                if broken {
                    let mid = (top + bot) * 0.5
                    return LadderDef(id: id, x: x, topY: top, botY: bot, kind: .broken(gapTopY: mid - 14, gapBotY: mid + 14), isGoal: isGoal)
                }
                return LadderDef(id: id, x: x, topY: top, botY: bot, kind: .solid, isGoal: isGoal)
            }
            let l: [LadderDef] = [
                // Deck 0 -> 1: broken center-left, solid far right
                lad(0, 1, 0, 410, broken: true),
                lad(1, 1, 0, 860),
                // Deck 1 -> 2: solid left edge, solid center
                lad(2, 2, 1, 250),
                lad(3, 2, 1, 520),
                // Deck 2 -> 3: broken left-center, solid center-right, solid far right
                lad(4, 3, 2, 360, broken: true),
                lad(5, 3, 2, 620),
                lad(6, 3, 2, 860),
                // Deck 3 -> 4: solid left edge, solid left-center, broken right-center
                lad(7, 4, 3, 250),
                lad(8, 4, 3, 410),
                lad(9, 4, 3, 750, broken: true),
                // Deck 4 -> 5: broken center, solid far right
                lad(10, 5, 4, 530, broken: true),
                lad(11, 5, 4, 860),
                // Deck 5 -> 6: goal ladder up to damsel perch
                lad(12, 6, 5, 620, isGoal: true)
            ]
            // Two tall unused ladders rising from Deck 5 to the top of the playfield, left of the damsel perch.
            let decorLadders: [DecorativeLadderDef] = [
                DecorativeLadderDef(x: 300, topY: 0, botY: g[5].y(atX: 300)),
                DecorativeLadderDef(x: 410, topY: 0, botY: g[5].y(atX: 410))
            ]
            // Hammers hang a jump above their deck: lower-right on Deck 1, upper-left on Deck 4.
            let h = [
                HammerDef(id: 0, pos: Vec2(700, g[1].y(atX: 700) - 62)),
                HammerDef(id: 1, pos: Vec2(245, g[4].y(atX: 245) - 62))
            ]
            var bp = StageBlueprint(
                stage: .girders,
                round: round,
                palette: pal,
                girders: g,
                ladders: l,
                elevators: [],
                rivets: [],
                hammers: h,
                bonusItems: [],
                heroSpawn: Vec2(160, g[0].y(atX: 160)),
                gorillaPos: Vec2(204, g[5].y(atX: 204)),
                damselPos: Vec2(520, g[6].y(atX: 520)),
                oilDrumPos: Vec2(86, g[0].y(atX: 86)),
                goalMinY: 136,
                startingBonus: bonus
            )
            bp.decorativeLadders = decorLadders
            return bp

        case .pieFactory:
            let mid = ArenaSpec.width / 2
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36, y0: 682, x1: right, y1: 682, kind: .steel),
                GirderSegment(id: 1, x0: 36, y0: 576, x1: mid - 42, y1: 576, kind: .conveyor(baseDir: 1)),
                GirderSegment(id: 2, x0: mid + 42, y0: 576, x1: right, y1: 576, kind: .conveyor(baseDir: -1)),
                GirderSegment(id: 3, x0: mid - 42, y0: 576, x1: mid + 42, y1: 576, kind: .steel), // Central furnace platform
                GirderSegment(id: 4, x0: 36, y0: 472, x1: 330, y1: 472, kind: .steel),
                GirderSegment(id: 5, x0: 394, y0: 472, x1: 730, y1: 472, kind: .steel),
                GirderSegment(id: 6, x0: 794, y0: 472, x1: right, y1: 472, kind: .steel),
                GirderSegment(id: 7, x0: 36, y0: 368, x1: right, y1: 368, kind: .conveyor(baseDir: 1)),
                GirderSegment(id: 8, x0: 36, y0: 254, x1: right, y1: 254, kind: .conveyor(baseDir: -1)),
                GirderSegment(id: 9, x0: 470, y0: 146, x1: 654, y1: 146, kind: .steel) // Damsel Goal Perch
            ]
            let l: [LadderDef] = [
                LadderDef(id: 0, x: 150, topY: 576, botY: 682, kind: .solid),
                LadderDef(id: 1, x: 970, topY: 576, botY: 682, kind: .solid),
                LadderDef(id: 2, x: 260, topY: 472, botY: 576, kind: .solid),
                LadderDef(id: 3, x: 860, topY: 472, botY: 576, kind: .solid),
                LadderDef(id: 4, x: 120, topY: 368, botY: 472, kind: .solid),
                LadderDef(id: 5, x: 560, topY: 368, botY: 472, kind: .solid),
                LadderDef(id: 6, x: 1000, topY: 368, botY: 472, kind: .solid),
                LadderDef(id: 7, x: 100, topY: 254, botY: 368, kind: .retractable),
                LadderDef(id: 8, x: 1020, topY: 254, botY: 368, kind: .retractable),
                LadderDef(id: 9, x: 600, topY: 146, botY: 254, kind: .solid, isGoal: true)
            ]
            let h = [
                HammerDef(id: 0, pos: Vec2(660, 472 - 62)),
                HammerDef(id: 1, pos: Vec2(250, 368 - 62))
            ]
            let items = [
                BonusItemDef(id: 0, kind: .purse, pos: Vec2(930, 458)),
                BonusItemDef(id: 1, kind: .parasol, pos: Vec2(480, 458)),
                BonusItemDef(id: 2, kind: .hat, pos: Vec2(200, 458))
            ]
            return StageBlueprint(
                stage: .pieFactory,
                round: round,
                palette: pal,
                girders: g,
                ladders: l,
                elevators: [],
                rivets: [],
                hammers: h,
                bonusItems: items,
                heroSpawn: Vec2(mid, 682),
                gorillaPos: Vec2(300, 254),
                damselPos: Vec2(520, 146),
                oilDrumPos: Vec2(mid, 576),
                goalMinY: 150,
                startingBonus: bonus
            )

        case .elevators:
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36,  y0: 672, x1: 290, y1: 672, kind: .steel), // Bottom start deck
                GirderSegment(id: 1, x0: 36,  y0: 548, x1: 280, y1: 548, kind: .steel),
                GirderSegment(id: 2, x0: 36,  y0: 426, x1: 280, y1: 426, kind: .steel),
                GirderSegment(id: 3, x0: 380, y0: 618, x1: 560, y1: 618, kind: .steel), // Centre step 1
                GirderSegment(id: 4, x0: 380, y0: 492, x1: 560, y1: 492, kind: .steel), // Centre step 2
                GirderSegment(id: 5, x0: 380, y0: 372, x1: 560, y1: 372, kind: .steel), // Centre step 3
                GirderSegment(id: 6, x0: 662, y0: 650, x1: right, y1: 650, kind: .steel), // Right lower
                GirderSegment(id: 7, x0: 662, y0: 516, x1: right, y1: 516, kind: .steel), // Right mid
                GirderSegment(id: 8, x0: 662, y0: 386, x1: right, y1: 386, kind: .steel), // Right upper
                GirderSegment(id: 9, x0: 36,  y0: 256, x1: 900, y1: 256, kind: .steel), // Top gorilla span, ends at the spring shaft
                GirderSegment(id: 10, x0: 700, y0: 146, x1: 880, y1: 146, kind: .steel) // Damsel Goal Perch
            ]
            let l: [LadderDef] = [
                LadderDef(id: 0, x: 100,  topY: 548, botY: 672, kind: .solid),
                LadderDef(id: 1, x: 230,  topY: 426, botY: 548, kind: .solid),
                LadderDef(id: 2, x: 470,  topY: 492, botY: 618, kind: .solid),
                LadderDef(id: 3, x: 470,  topY: 372, botY: 492, kind: .solid),
                LadderDef(id: 4, x: 720,  topY: 516, botY: 650, kind: .solid),
                LadderDef(id: 5, x: 1020, topY: 386, botY: 516, kind: .solid),
                LadderDef(id: 6, x: 840,  topY: 256, botY: 386, kind: .solid),
                LadderDef(id: 7, x: 840,  topY: 146, botY: 256, kind: .solid, isGoal: true)
            ]
            let elevs: [ElevatorDef] = [
                ElevatorDef(x: 330, width: 64, minY: 274, maxY: 676, speed: 68, dir: -1, initialPhases: [0.18, 0.68]),
                ElevatorDef(x: 612, width: 64, minY: 274, maxY: 676, speed: 68, dir: 1,  initialPhases: [0.28, 0.78])
            ]
            let items = [
                BonusItemDef(id: 0, kind: .purse, pos: Vec2(1040, 636)),
                BonusItemDef(id: 1, kind: .parasol, pos: Vec2(150, 412)),
                BonusItemDef(id: 2, kind: .hat, pos: Vec2(520, 358))
            ]
            var bp = StageBlueprint(
                stage: .elevators,
                round: round,
                palette: pal,
                girders: g,
                ladders: l,
                elevators: elevs,
                rivets: [],
                hammers: [],
                bonusItems: items,
                heroSpawn: Vec2(160, 672),
                gorillaPos: Vec2(120, 256),
                damselPos: Vec2(760, 146),
                oilDrumPos: nil,
                goalMinY: 150,
                startingBonus: bonus
            )
            bp.springShaftX = g[9].maxX - 2
            return bp

        case .rivets:
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36,  y0: 682, x1: right, y1: 682, kind: .steel),
                GirderSegment(id: 1, x0: 80,  y0: 572, x1: right - 44, y1: 572, kind: .steel),
                GirderSegment(id: 2, x0: 124, y0: 462, x1: right - 88, y1: 462, kind: .steel),
                GirderSegment(id: 3, x0: 168, y0: 352, x1: right - 132, y1: 352, kind: .steel),
                GirderSegment(id: 4, x0: 212, y0: 242, x1: right - 176, y1: 242, kind: .steel),
                GirderSegment(id: 5, x0: 780, y0: 146, x1: 960, y1: 146, kind: .steel) // The damsel's overlook deck
            ]
            let l: [LadderDef] = [
                LadderDef(id: 0, x: 150, topY: 572, botY: 682, kind: .solid),
                LadderDef(id: 1, x: 562, topY: 572, botY: 682, kind: .solid),
                LadderDef(id: 2, x: 974, topY: 572, botY: 682, kind: .solid),
                LadderDef(id: 3, x: 194, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 4, x: 450, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 5, x: 674, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 6, x: 930, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 7, x: 238, topY: 352, botY: 462, kind: .solid),
                LadderDef(id: 8, x: 562, topY: 352, botY: 462, kind: .solid),
                LadderDef(id: 9, x: 886, topY: 352, botY: 462, kind: .solid),
                LadderDef(id: 10, x: 274, topY: 242, botY: 352, kind: .solid),
                LadderDef(id: 11, x: 850, topY: 242, botY: 352, kind: .solid),
                LadderDef(id: 12, x: 840, topY: 146, botY: 242, kind: .solid, isGoal: true)
            ]
            let rx0 = 340.0, rx1 = 784.0
            let rivets = [
                RivetDef(id: 0, girderId: 1, x: rx0, y: 572),
                RivetDef(id: 1, girderId: 1, x: rx1, y: 572),
                RivetDef(id: 2, girderId: 2, x: rx0, y: 462),
                RivetDef(id: 3, girderId: 2, x: rx1, y: 462),
                RivetDef(id: 4, girderId: 3, x: rx0, y: 352),
                RivetDef(id: 5, girderId: 3, x: rx1, y: 352),
                RivetDef(id: 6, girderId: 4, x: rx0, y: 242),
                RivetDef(id: 7, girderId: 4, x: rx1, y: 242)
            ]
            let h = [
                HammerDef(id: 0, pos: Vec2(704, 462 - 62)),
                HammerDef(id: 1, pos: Vec2(420, 352 - 62))
            ]
            let items = [
                BonusItemDef(id: 0, kind: .purse, pos: Vec2(620, 558)),
                BonusItemDef(id: 1, kind: .hat, pos: Vec2(820, 668)),
                BonusItemDef(id: 2, kind: .parasol, pos: Vec2(640, 338))
            ]
            return StageBlueprint(
                stage: .rivets,
                round: round,
                palette: pal,
                girders: g,
                ladders: l,
                elevators: [],
                rivets: rivets,
                hammers: h,
                bonusItems: items,
                heroSpawn: Vec2(220, 682),
                gorillaPos: Vec2(ArenaSpec.width / 2, 242),
                damselPos: Vec2(880, 146), // Standing on the top overlook deck
                oilDrumPos: nil,
                goalMinY: 0,
                startingBonus: bonus
            )
        }
    }
}
