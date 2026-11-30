import Foundation

public struct HighScoreEntry: Codable, Equatable, Sendable {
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
    public private(set) var entries: [HighScoreEntry]

    public var topScore: Int {
        entries.first?.score ?? 0
    }

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = appSupport
                .appendingPathComponent("KillerGorilla", isDirectory: true)
                .appendingPathComponent("highscores.json")
        }
        self.entries = Self.load(from: self.fileURL)
    }

    public func qualifies(score: Int) -> Bool {
        guard score > 0 else { return false }
        if entries.count < Self.maxEntries { return true }
        return score > (entries.last?.score ?? 0)
    }

    public func record(initials: String, score: Int, round: Int) {
        let trimmed = initials
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
        let padded = String((trimmed + "   ").prefix(3))
        var updated = entries
        updated.append(HighScoreEntry(initials: padded, score: score, round: round))
        updated.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.round > $1.round
        }
        if updated.count > Self.maxEntries {
            updated = Array(updated.prefix(Self.maxEntries))
        }
        entries = updated
        save()
    }

    private static func load(from url: URL) -> [HighScoreEntry] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([HighScoreEntry].self, from: data),
              !decoded.isEmpty else {
            return defaultEntries
        }
        return Array(decoded.prefix(maxEntries))
    }

    private func save() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: fileURL, options: [.atomic])
        }
    }
}
