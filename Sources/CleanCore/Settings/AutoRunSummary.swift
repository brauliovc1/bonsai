import Foundation

/// What the last auto clean run did, kept in `settings.json`: one entry per category whose auto clean was on.
///
/// Files from before 0.1.6 also hold what that run did to worktrees, which auto mode could remove then; those keys are
/// ignored.
public struct AutoRunSummary: Sendable, Codable, Equatable {
    public var date: Date
    /// What each category did, in `AutoCleanCategory` order; empty when none was on.
    public var categories: [AutoCleanRun]

    public init(date: Date, categories: [AutoCleanRun] = []) {
        self.date = date
        self.categories = categories
    }

    private enum CodingKeys: String, CodingKey {
        case date, categories
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? .distantPast
        // A category a newer version wrote can't be read here: the lines are dropped, the run still reads.
        categories = (try? container.decodeIfPresent([AutoCleanRun].self, forKey: .categories)) ?? []
    }

    /// Bytes freed in this run, measured.
    public var freedBytes: Int64 { categories.map(\.freedBytes).reduce(0, +) }
}
