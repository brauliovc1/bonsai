import Foundation

/// One folder a Codex task left in `$CODEX_HOME/tmp` that nothing has changed for `CodexTempCleaner.idleDays`.
public struct CodexTempFolder: Identifiable, Sendable, Equatable {
    public let name: String
    public let path: String
    /// What it takes on disk, hard links counted once, as `du` counts.
    public let bytes: Int64
    /// The newest change of anything in it.
    public let lastChange: Date
    /// A git repo is somewhere inside, so it may hold work worth keeping.
    public let holdsGitRepo: Bool
    /// The very folder that was looked at: another one under the same name is never moved.
    let identity: FileIdentity

    public var id: String { name }
}

/// What a look at `$CODEX_HOME/tmp` found.
public struct CodexTempReport: Sendable, Equatable {
    public struct LeftAlone: Sendable, Equatable {
        public let name: String
        public let reason: Reason
    }

    public enum Reason: Sendable, Equatable {
        /// Something in it changed in the last `CodexTempCleaner.idleDays`.
        case recentlyChanged
        /// These processes work inside it.
        case inUse([String])
        /// Part of it can't be read, so how old it is can't be told.
        case unreadable

        public var sentence: String {
            switch self {
            case .recentlyChanged: "something in it changed in the last \(CodexTempCleaner.idleDays) days"
            case .inUse(let names): "\(names.joined(separator: ", ")) works inside it"
            case .unreadable: "part of it can't be read"
            }
        }
    }

    /// The folders that may go, largest first.
    public var folders: [CodexTempFolder]
    /// The others, by name. Codex's own helper folders are not listed at all.
    public var leftAlone: [LeftAlone]
    /// Why nothing could be offered, when that isn't because there is nothing.
    public var problem: String?

    public init(folders: [CodexTempFolder] = [], leftAlone: [LeftAlone] = [], problem: String? = nil) {
        self.folders = folders
        self.leftAlone = leftAlone
        self.problem = problem
    }
}
