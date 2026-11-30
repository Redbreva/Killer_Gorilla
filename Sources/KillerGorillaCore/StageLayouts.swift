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

    public var isBroken: Bool {
        if case .broken = kind { return true }
        return false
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

    public static func blueprint(for stage: StageKind, round: Int) -> StageBlueprint {
        let pal = StagePalette.palette(for: stage)
        let bonus = min(8000, 5000 + (max(1, round) - 1) * 1000)

        switch stage {
        case .girders:
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36, y0: 684, x1: 684, y1: 664, kind: .steel),
                GirderSegment(id: 1, x0: 36, y0: 558, x1: 632, y1: 590, kind: .steel),
                GirderSegment(id: 2, x0: 88, y0: 492, x1: 684, y1: 460, kind: .steel),
                GirderSegment(id: 3, x0: 36, y0: 362, x1: 632, y1: 394, kind: .steel),
                GirderSegment(id: 4, x0: 88, y0: 296, x1: 684, y1: 264, kind: .steel),
                GirderSegment(id: 5, x0: 36, y0: 196, x1: 620, y1: 204, kind: .steel),
                GirderSegment(id: 6, x0: 274, y0: 132, x1: 428, y1: 132, kind: .steel) // Damsel Goal Perch
            ]
            func lad(_ id: Int, _ upperIdx: Int, _ lowerIdx: Int, _ x: Double, broken: Bool = false) -> LadderDef {
                let top = g[upperIdx].y(atX: x)
                let bot = g[lowerIdx].y(atX: x)
                if broken {
                    let mid = (top + bot) * 0.5
                    return LadderDef(id: id, x: x, topY: top, botY: bot, kind: .broken(gapTopY: mid - 14, gapBotY: mid + 14))
                }
                return LadderDef(id: id, x: x, topY: top, botY: bot, kind: .solid)
            }
            let l: [LadderDef] = [
                lad(0, 1, 0, 580),
                lad(1, 1, 0, 278, broken: true),
                lad(2, 2, 1, 316),
                lad(3, 2, 1, 134),
                lad(4, 2, 1, 512, broken: true),
                lad(5, 3, 2, 566),
                lad(6, 3, 2, 372),
                lad(7, 3, 2, 190, broken: true),
                lad(8, 4, 3, 132),
                lad(9, 4, 3, 306),
                lad(10, 4, 3, 524, broken: true),
                lad(11, 5, 4, 578),
                lad(12, 5, 4, 316, broken: true),
                lad(13, 6, 5, 404) // Goal ladder up to Pauline
            ]
            let h = [
                HammerDef(id: 0, pos: Vec2(106, g[1].y(atX: 106) - 44)),
                HammerDef(id: 1, pos: Vec2(548, g[3].y(atX: 548) - 44))
            ]
            return StageBlueprint(
                stage: .girders,
                round: round,
                palette: pal,
                girders: g,
                ladders: l,
                elevators: [],
                rivets: [],
                hammers: h,
                bonusItems: [BonusItemDef(id: 0, kind: .purse, pos: Vec2(210, g[2].y(atX: 210) - 14))],
                heroSpawn: Vec2(138, g[0].y(atX: 138)),
                gorillaPos: Vec2(114, g[5].y(atX: 114)),
                damselPos: Vec2(332, g[6].y(atX: 332)),
                oilDrumPos: Vec2(78, g[0].y(atX: 78)),
                goalMinY: 136,
                startingBonus: bonus
            )

        case .pieFactory:
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36, y0: 682, x1: 684, y1: 682, kind: .steel),
                GirderSegment(id: 1, x0: 36, y0: 576, x1: 326, y1: 576, kind: .conveyor(baseDir: 1)),
                GirderSegment(id: 2, x0: 394, y0: 576, x1: 684, y1: 576, kind: .conveyor(baseDir: -1)),
                GirderSegment(id: 3, x0: 326, y0: 576, x1: 394, y1: 576, kind: .steel), // Central Oil Furnace platform
                GirderSegment(id: 4, x0: 36, y0: 472, x1: 244, y1: 472, kind: .steel),
                GirderSegment(id: 5, x0: 292, y0: 472, x1: 428, y1: 472, kind: .steel),
                GirderSegment(id: 6, x0: 476, y0: 472, x1: 684, y1: 472, kind: .steel),
                GirderSegment(id: 7, x0: 36, y0: 368, x1: 684, y1: 368, kind: .conveyor(baseDir: 1)),
                GirderSegment(id: 8, x0: 36, y0: 254, x1: 684, y1: 254, kind: .conveyor(baseDir: -1)),
                GirderSegment(id: 9, x0: 274, y0: 146, x1: 446, y1: 146, kind: .steel) // Damsel Goal Perch
            ]
            let l: [LadderDef] = [
                LadderDef(id: 0, x: 108, topY: 576, botY: 682, kind: .solid),
                LadderDef(id: 1, x: 612, topY: 576, botY: 682, kind: .solid),
                LadderDef(id: 2, x: 204, topY: 472, botY: 576, kind: .solid),
                LadderDef(id: 3, x: 516, topY: 472, botY: 576, kind: .solid),
                LadderDef(id: 4, x: 96,  topY: 368, botY: 472, kind: .solid),
                LadderDef(id: 5, x: 360, topY: 368, botY: 472, kind: .solid),
                LadderDef(id: 6, x: 624, topY: 368, botY: 472, kind: .solid),
                LadderDef(id: 7, x: 84,  topY: 254, botY: 368, kind: .retractable),
                LadderDef(id: 8, x: 636, topY: 254, botY: 368, kind: .retractable),
                LadderDef(id: 9, x: 244, topY: 254, botY: 368, kind: .solid),
                LadderDef(id: 10, x: 476, topY: 254, botY: 368, kind: .solid),
                LadderDef(id: 11, x: 410, topY: 146, botY: 254, kind: .solid)
            ]
            let h = [
                HammerDef(id: 0, pos: Vec2(360, 428)),
                HammerDef(id: 1, pos: Vec2(160, 324))
            ]
            let items = [
                BonusItemDef(id: 0, kind: .purse, pos: Vec2(580, 458)),
                BonusItemDef(id: 1, kind: .hat, pos: Vec2(130, 458))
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
                heroSpawn: Vec2(360, 682),
                gorillaPos: Vec2(180, 254),
                damselPos: Vec2(332, 146),
                oilDrumPos: Vec2(360, 576),
                goalMinY: 150,
                startingBonus: bonus
            )

        case .elevators:
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36,  y0: 672, x1: 204, y1: 672, kind: .steel), // Bottom start deck
                GirderSegment(id: 1, x0: 36,  y0: 548, x1: 196, y1: 548, kind: .steel),
                GirderSegment(id: 2, x0: 36,  y0: 426, x1: 196, y1: 426, kind: .steel),
                GirderSegment(id: 3, x0: 300, y0: 618, x1: 404, y1: 618, kind: .steel), // Center step 1
                GirderSegment(id: 4, x0: 300, y0: 492, x1: 404, y1: 492, kind: .steel), // Center step 2
                GirderSegment(id: 5, x0: 300, y0: 372, x1: 404, y1: 372, kind: .steel), // Center step 3
                GirderSegment(id: 6, x0: 516, y0: 650, x1: 684, y1: 650, kind: .steel), // Right lower
                GirderSegment(id: 7, x0: 516, y0: 516, x1: 684, y1: 516, kind: .steel), // Right mid
                GirderSegment(id: 8, x0: 516, y0: 386, x1: 684, y1: 386, kind: .steel), // Right upper
                GirderSegment(id: 9, x0: 36,  y0: 256, x1: 604, y1: 256, kind: .steel), // Top Gorilla span (ends at right spring shaft!)
                GirderSegment(id: 10, x0: 420, y0: 146, x1: 590, y1: 146, kind: .steel) // Damsel Goal Perch
            ]
            let l: [LadderDef] = [
                LadderDef(id: 0, x: 86,  topY: 548, botY: 672, kind: .solid),
                LadderDef(id: 1, x: 148, topY: 426, botY: 548, kind: .solid),
                LadderDef(id: 2, x: 352, topY: 492, botY: 618, kind: .solid),
                LadderDef(id: 3, x: 352, topY: 372, botY: 492, kind: .solid),
                LadderDef(id: 4, x: 562, topY: 516, botY: 650, kind: .solid),
                LadderDef(id: 5, x: 640, topY: 386, botY: 516, kind: .solid),
                LadderDef(id: 6, x: 548, topY: 256, botY: 386, kind: .solid),
                LadderDef(id: 7, x: 548, topY: 146, botY: 256, kind: .solid)
            ]
            let elevs: [ElevatorDef] = [
                ElevatorDef(x: 252, width: 64, minY: 274, maxY: 676, speed: 68, dir: -1, initialPhases: [0.18, 0.68]),
                ElevatorDef(x: 458, width: 64, minY: 274, maxY: 676, speed: 68, dir: 1,  initialPhases: [0.28, 0.78])
            ]
            let items = [
                BonusItemDef(id: 0, kind: .purse, pos: Vec2(636, 636)),
                BonusItemDef(id: 1, kind: .parasol, pos: Vec2(114, 412)),
                BonusItemDef(id: 2, kind: .hat, pos: Vec2(352, 358))
            ]
            return StageBlueprint(
                stage: .elevators,
                round: round,
                palette: pal,
                girders: g,
                ladders: l,
                elevators: elevs,
                rivets: [],
                hammers: [],
                bonusItems: items,
                heroSpawn: Vec2(110, 672),
                gorillaPos: Vec2(106, 256),
                damselPos: Vec2(468, 146),
                oilDrumPos: nil,
                goalMinY: 150,
                startingBonus: bonus
            )

        case .rivets:
            let g: [GirderSegment] = [
                GirderSegment(id: 0, x0: 36,  y0: 682, x1: 684, y1: 682, kind: .steel),
                GirderSegment(id: 1, x0: 60,  y0: 572, x1: 660, y1: 572, kind: .steel),
                GirderSegment(id: 2, x0: 84,  y0: 462, x1: 636, y1: 462, kind: .steel),
                GirderSegment(id: 3, x0: 108, y0: 352, x1: 612, y1: 352, kind: .steel),
                GirderSegment(id: 4, x0: 132, y0: 242, x1: 588, y1: 242, kind: .steel),
                GirderSegment(id: 5, x0: 488, y0: 146, x1: 632, y1: 146, kind: .steel) // Pauline's overlook deck
            ]
            let l: [LadderDef] = [
                LadderDef(id: 0, x: 102, topY: 572, botY: 682, kind: .solid),
                LadderDef(id: 1, x: 360, topY: 572, botY: 682, kind: .solid),
                LadderDef(id: 2, x: 618, topY: 572, botY: 682, kind: .solid),
                LadderDef(id: 3, x: 140, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 4, x: 432, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 5, x: 580, topY: 462, botY: 572, kind: .solid),
                LadderDef(id: 6, x: 158, topY: 352, botY: 462, kind: .solid),
                LadderDef(id: 7, x: 320, topY: 352, botY: 462, kind: .solid),
                LadderDef(id: 8, x: 562, topY: 352, botY: 462, kind: .solid),
                LadderDef(id: 9, x: 176, topY: 242, botY: 352, kind: .solid),
                LadderDef(id: 10, x: 544, topY: 242, botY: 352, kind: .solid),
                LadderDef(id: 11, x: 516, topY: 146, botY: 242, kind: .solid)
            ]
            let rivets = [
                RivetDef(id: 0, girderId: 1, x: 224, y: 572),
                RivetDef(id: 1, girderId: 1, x: 496, y: 572),
                RivetDef(id: 2, girderId: 2, x: 224, y: 462),
                RivetDef(id: 3, girderId: 2, x: 496, y: 462),
                RivetDef(id: 4, girderId: 3, x: 224, y: 352),
                RivetDef(id: 5, girderId: 3, x: 496, y: 352),
                RivetDef(id: 6, girderId: 4, x: 224, y: 242),
                RivetDef(id: 7, girderId: 4, x: 496, y: 242)
            ]
            let h = [
                HammerDef(id: 0, pos: Vec2(360, 418)),
                HammerDef(id: 1, pos: Vec2(166, 308))
            ]
            let items = [
                BonusItemDef(id: 0, kind: .purse, pos: Vec2(460, 558)),
                BonusItemDef(id: 1, kind: .parasol, pos: Vec2(280, 338))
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
                heroSpawn: Vec2(140, 682),
                gorillaPos: Vec2(360, 242),
                damselPos: Vec2(572, 146), // Standing on top steel overlook deck
                oilDrumPos: nil,
                goalMinY: 0,
                startingBonus: bonus
            )
        }
    }
}
