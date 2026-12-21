import BBCHighScores
import Foundation

public struct HighScoreEntry: BBCHighScoreRecord {
    public let initials: String
    public let score: Int
    public let round: Int

    public init(initials: String, score: Int, round: Int) {
        self.initials = initials
        self.score = score
        self.round = round
    }
}

public final class HighScoreStore {
    public static let maxEntries = 8

    public static let defaultEntries: [HighScoreEntry] = [
        HighScoreEntry(initials: "ADR", score: 24_800, round: 5),
        HighScoreEntry(initials: "MIC", score: 19_400, round: 4),
        HighScoreEntry(initials: "KON", score: 15_200, round: 3),
        HighScoreEntry(initials: "BBC", score: 12_100, round: 3),
        HighScoreEntry(initials: "GOR", score: 9_600, round: 2),
        HighScoreEntry(initials: "JMP", score: 7_200, round: 2),
        HighScoreEntry(initials: "HAM", score: 4_800, round: 1),
        HighScoreEntry(initials: "RIV", score: 2_600, round: 1)
    ]

    public let fileURL: URL
    private let store: BBCHighScoreStore<HighScoreEntry>

    public var entries: [HighScoreEntry] { store.entries }
    public var topScore: Int { store.highest }

    public init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? BBCHighScoreStore<HighScoreEntry>.defaultURL(appFolder: "KillerGorilla")
        self.fileURL = resolvedURL
        self.store = BBCHighScoreStore(
            fileURL: resolvedURL,
            maxEntries: Self.maxEntries,
            defaultHighest: 0,
            seed: Self.defaultEntries,
            sort: { $0.score != $1.score ? $0.score > $1.score : $0.round > $1.round }
        )
    }

    public func qualifies(score: Int) -> Bool {
        store.qualifies(score)
    }

    public func record(initials: String, score: Int, round: Int) {
        let trimmed = initials
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
        let padded = String((trimmed + "   ").prefix(3))
        store.insert(HighScoreEntry(initials: padded, score: score, round: round))
    }
}
