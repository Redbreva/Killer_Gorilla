import Foundation

public struct Hero: Equatable, Sendable {
    public var pos: Vec2
    public var vel: Vec2
    public var facing: Int // -1 left, +1 right
    public var onGround: Bool
    public var onLadder: Bool
    public var ladderId: Int
    public var animPhase: Double
    public var hammerTimer: Double
    public var hammerSwingPhase: Double
    public var invulnTimer: Double
    public var highestAirY: Double // tracks fall distance for fatal-drop detection
    public var scoredOverIds: Set<Int>

    public var isHoldingHammer: Bool { hammerTimer > 0 }

    public init(pos: Vec2) {
        self.pos = pos
        self.vel = .zero
        self.facing = 1
        self.onGround = true
        self.onLadder = false
        self.ladderId = -1
        self.animPhase = 0
        self.hammerTimer = 0
        self.hammerSwingPhase = 0
        self.invulnTimer = 0
        self.highestAirY = pos.y
        self.scoredOverIds = []
    }
}

public enum GorillaState: Equatable, Sendable {
    case idle
    case beatingChest(timer: Double)
    case grabbingBarrel(timer: Double)
    case throwingBarrel(timer: Double, isBlue: Bool)
    case pacing(dir: Int)
    case falling(vy: Double)
    case knockedOut
}

public struct Gorilla: Equatable, Sendable {
    public var pos: Vec2
    public var state: GorillaState
    public var animPhase: Double

    public init(pos: Vec2) {
        self.pos = pos
        self.state = .idle
        self.animPhase = 0
    }
}

public enum BarrelKind: Equatable, Sendable {
    case normal
    case blueFlaming
}

public enum BarrelState: Equatable, Sendable {
    case rolling(dir: Int)
    case climbingDownLadder(ladderId: Int, targetY: Double)
    case bouncing(vx: Double)
    case falling
}

public struct Barrel: Equatable, Sendable {
    public let id: Int
    public let kind: BarrelKind
    public var state: BarrelState
    public var pos: Vec2
    public var vel: Vec2
    public var rollAngle: Double

    public init(id: Int, kind: BarrelKind, state: BarrelState, pos: Vec2, vel: Vec2) {
        self.id = id
        self.kind = kind
        self.state = state
        self.pos = pos
        self.vel = vel
        self.rollAngle = 0
    }
}

public struct Fireball: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var dirX: Int
    public var speed: Double
    public var onLadder: Bool
    public var ladderId: Int
    public var climbDir: Int
    public var animPhase: Double
    public var decisionCooldown: Double

    public init(id: Int, pos: Vec2, dirX: Int = 1, speed: Double = 78.0) {
        self.id = id
        self.pos = pos
        self.dirX = dirX >= 0 ? 1 : -1
        self.speed = speed
        self.onLadder = false
        self.ladderId = -1
        self.climbDir = -1
        self.animPhase = Double(id) * 0.8
        self.decisionCooldown = 0.6
    }
}

public struct SpringEnemy: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var vel: Vec2
    public var compression: Double // 0 extended .. 1 compressed
    public var fallingDownShaft: Bool

    public init(id: Int, pos: Vec2, vel: Vec2) {
        self.id = id
        self.pos = pos
        self.vel = vel
        self.compression = 0
        self.fallingDownShaft = false
    }
}

public struct PieTub: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var girderId: Int
    public var dir: Int

    public init(id: Int, pos: Vec2, girderId: Int, dir: Int) {
        self.id = id
        self.pos = pos
        self.girderId = girderId
        self.dir = dir >= 0 ? 1 : -1
    }
}

public struct ElevatorPlatform: Equatable, Sendable {
    public let x: Double
    public var y: Double
    public let width: Double
    public let minY: Double
    public let maxY: Double
    public let speed: Double
    public let dir: Int

    public init(x: Double, y: Double, width: Double, minY: Double, maxY: Double, speed: Double, dir: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.minY = minY
        self.maxY = maxY
        self.speed = speed
        self.dir = dir
    }
}

public struct FloatingScore: Equatable, Sendable {
    public var pos: Vec2
    public let text: String
    public let color: ColorRGBA
    public var age: Double
    public let lifetime: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, text: String, color: ColorRGBA, lifetime: Double = 1.05) {
        self.pos = pos
        self.text = text
        self.color = color
        self.age = 0
        self.lifetime = lifetime
    }
}

public struct SparkParticle: Equatable, Sendable {
    public var pos: Vec2
    public var vel: Vec2
    public var age: Double
    public let lifetime: Double
    public let color: ColorRGBA
    public let size: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, vel: Vec2, lifetime: Double, color: ColorRGBA, size: Double = 3.0) {
        self.pos = pos
        self.vel = vel
        self.age = 0
        self.lifetime = lifetime
        self.color = color
        self.size = size
    }
}
