import Foundation

/// The always-safe things auto clean can take care of besides worktrees: what each one deletes comes back by itself
/// (a reinstall, a download, a rebuild), and nothing in them is the user's work. Docker, simulators and worktrees are
/// never among them.
public enum AutoCleanCategory: String, CaseIterable, Codable, Sendable, Hashable, Identifiable {
    /// Dependency and build folders of projects idle at least the idle threshold, as the Project folders screen
    /// counts them.
    case projectFolders
    /// Package-manager caches that are ready to clean (no tool using them).
    case toolCaches
    /// Xcode DerivedData folders of projects that no longer exist.
    case derivedData

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .projectFolders: "Project folders"
        case .toolCaches: "Tool caches"
        case .derivedData: "Xcode DerivedData"
        }
    }

    /// The title inside a sentence: "project folders", "tool caches", "Xcode DerivedData".
    public var titleInSentence: String {
        switch self {
        case .projectFolders: "project folders"
        case .toolCaches: "tool caches"
        case .derivedData: "Xcode DerivedData"
        }
    }
}

/// When auto clean was turned on for each always-safe category; nil: off. Like worktree auto mode, each one only
/// reports for `Settings.reportOnlyDays` after it is turned on, and turning it off and on again starts that week again.
///
/// Every key is optional when decoding, and keys this version doesn't know are ignored.
public struct AutoCleanSwitches: Sendable, Codable, Equatable {
    public var projectFolders: Date?
    public var toolCaches: Date?
    public var derivedData: Date?

    public init(projectFolders: Date? = nil, toolCaches: Date? = nil, derivedData: Date? = nil) {
        self.projectFolders = projectFolders
        self.toolCaches = toolCaches
        self.derivedData = derivedData
    }

    public subscript(category: AutoCleanCategory) -> Date? {
        get {
            switch category {
            case .projectFolders: projectFolders
            case .toolCaches: toolCaches
            case .derivedData: derivedData
            }
        }
        set {
            switch category {
            case .projectFolders: projectFolders = newValue
            case .toolCaches: toolCaches = newValue
            case .derivedData: derivedData = newValue
            }
        }
    }

    /// The categories that are on, in `AutoCleanCategory` order.
    public var enabled: [AutoCleanCategory] {
        AutoCleanCategory.allCases.filter { self[$0] != nil }
    }
}

/// What one always-safe category did in an auto-mode run, kept in `AutoRunSummary`.
public struct AutoCleanRun: Sendable, Codable, Equatable {
    public var category: AutoCleanCategory
    /// Inside the category's report-only week: nothing was deleted.
    public var reportOnly: Bool
    /// Items the run found ready (projects, caches, folders); in a report-only run, what it would have cleaned.
    public var plannedCount: Int
    /// The estimate of `plannedCount`.
    public var estimatedBytes: Int64
    public var cleanedCount: Int
    /// Measured from the volume around each delete, summed.
    public var freedBytes: Int64
    /// One line per item the check right before its delete left alone, with why.
    public var leftAlone: [String]
    /// One line per item whose delete started and failed.
    public var failures: [String]

    public init(
        category: AutoCleanCategory,
        reportOnly: Bool,
        plannedCount: Int = 0,
        estimatedBytes: Int64 = 0,
        cleanedCount: Int = 0,
        freedBytes: Int64 = 0,
        leftAlone: [String] = [],
        failures: [String] = []
    ) {
        self.category = category
        self.reportOnly = reportOnly
        self.plannedCount = plannedCount
        self.estimatedBytes = estimatedBytes
        self.cleanedCount = cleanedCount
        self.freedBytes = freedBytes
        self.leftAlone = leftAlone
        self.failures = failures
    }

    private enum CodingKeys: String, CodingKey {
        case category, reportOnly, plannedCount, estimatedBytes, cleanedCount, freedBytes, leftAlone, failures
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        category = try container.decode(AutoCleanCategory.self, forKey: .category)
        reportOnly = try container.decodeIfPresent(Bool.self, forKey: .reportOnly) ?? true
        plannedCount = try container.decodeIfPresent(Int.self, forKey: .plannedCount) ?? 0
        estimatedBytes = try container.decodeIfPresent(Int64.self, forKey: .estimatedBytes) ?? 0
        cleanedCount = try container.decodeIfPresent(Int.self, forKey: .cleanedCount) ?? 0
        freedBytes = try container.decodeIfPresent(Int64.self, forKey: .freedBytes) ?? 0
        leftAlone = try container.decodeIfPresent([String].self, forKey: .leftAlone) ?? []
        failures = try container.decodeIfPresent([String].self, forKey: .failures) ?? []
    }
}
