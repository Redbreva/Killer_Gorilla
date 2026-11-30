import Foundation

public enum ArenaSpec {
    public static let width: Double = 720.0
    public static let height: Double = 768.0
    public static let marginX: Double = 36.0
    public static let minX: Double = 52.0
    public static let maxX: Double = 668.0
    public static let girderThickness: Double = 14.0

    public static let gravity: Double = 760.0
    public static let jumpVelocity: Double = -286.0
    public static let walkSpeed: Double = 162.0
    public static let climbSpeed: Double = 128.0
    public static let maxSafeFallHeight: Double = 88.0
    public static let hammerDuration: Double = 9.0
}

public struct Vec2: Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double = 0, _ y: Double = 0) {
        self.x = x
        self.y = y
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public var lengthSquared: Double { x * x + y * y }
    public var length: Double { sqrt(lengthSquared) }

    public func distance(to other: Vec2) -> Double {
        (other - self).length
    }

    public func normalized() -> Vec2 {
        let len = length
        guard len > 1e-9 else { return .zero }
        return Vec2(x / len, y / len)
    }

    public static func + (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x + rhs.x, lhs.y + rhs.y)
    }

    public static func - (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    public static func * (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x * rhs, lhs.y * rhs)
    }

    public static func * (lhs: Double, rhs: Vec2) -> Vec2 {
        Vec2(lhs * rhs.x, lhs * rhs.y)
    }

    public static func / (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x / rhs, lhs.y / rhs)
    }
}

public struct ColorRGBA: Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float
    public var a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Float = 1.0) {
        self.r = Float((hex >> 16) & 0xFF) / 255.0
        self.g = Float((hex >> 8) & 0xFF) / 255.0
        self.b = Float(hex & 0xFF) / 255.0
        self.a = alpha
    }

    public func scaled(_ factor: Float, alpha: Float? = nil) -> ColorRGBA {
        ColorRGBA(r: r * factor, g: g * factor, b: b * factor, a: alpha ?? a)
    }

    public func withAlpha(_ alpha: Float) -> ColorRGBA {
        ColorRGBA(r: r, g: g, b: b, a: alpha)
    }

    public static let black = ColorRGBA(r: 0, g: 0, b: 0, a: 1)
    public static let white = ColorRGBA(r: 1, g: 1, b: 1, a: 1)
}

public enum DisplayMode: Int, CaseIterable, Codable, Sendable {
    case modernHD = 0
    case neoArcadeCRT = 1
    case ultraCrisp = 2

    public var title: String {
        switch self {
        case .modernHD: return "Modern HD"
        case .neoArcadeCRT: return "Neo-Arcade CRT"
        case .ultraCrisp: return "Ultra Crisp"
        }
    }

    public func next() -> DisplayMode {
        let all = DisplayMode.allCases
        return all[(rawValue + 1) % all.count]
    }
}

public enum InputGlyphStyle: Int, Equatable, Sendable {
    case keyboardMouse = 0
    case playStation = 1
    case xbox = 2
}

public enum StageKind: Int, CaseIterable, Codable, Sendable {
    case girders = 0     // 25m Barrels
    case pieFactory = 1  // 50m Conveyors
    case elevators = 2   // 75m Springs & Elevators
    case rivets = 3      // 100m Rivet Tower

    public var meterTitle: String {
        switch self {
        case .girders:    return "25M  GIRDER SITE"
        case .pieFactory: return "50M  CONVEYOR FOUNDRY"
        case .elevators:  return "75M  ELEVATOR TOWER"
        case .rivets:     return "100M RIVET SUMMIT"
        }
    }

    public func next() -> StageKind {
        StageKind(rawValue: (rawValue + 1) % StageKind.allCases.count) ?? .girders
    }
}

public struct HighScoreEntryState: Equatable, Sendable {
    public static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ")
    public var letters: [Int] = [0, 0, 0]
    public var activeSlot: Int = 0
    public var score: Int
    public var round: Int

    public init(score: Int, round: Int) {
        self.score = score
        self.round = round
    }

    public var initialsString: String {
        String(letters.map { Self.alphabet[$0] })
    }
}

public enum GamePhase: Equatable, Sendable {
    case title
    case stageIntro(timer: Double)
    case playing
    case playerHit(timer: Double)
    case stageClear(timer: Double, bonusAwarded: Int)
    case rivetCollapse(timer: Double)
    case highScoreEntry(HighScoreEntryState)
    case gameOver
}

public enum GameSoundEvent: Equatable, Sendable {
    case footstep
    case ladderStep
    case jump(x: Float)
    case jumpOverScore(points: Int, x: Float)
    case hammerPickup(x: Float)
    case smashEnemy(points: Int, x: Float)
    case barrelThrow(isBlue: Bool, x: Float)
    case fireballSpawn(x: Float)
    case springBounce(x: Float)
    case rivetPop(x: Float)
    case bonusPickup(points: Int, x: Float)
    case lowBonusTick
    case playerDeath(x: Float)
    case stageStart
    case stageClear
    case gorillaFall
    case extraLife
}

public enum HapticEvent: Equatable, Sendable {
    case jump
    case smash
    case rivetPop
    case pickup
    case playerDeath
    case extraLife
}
