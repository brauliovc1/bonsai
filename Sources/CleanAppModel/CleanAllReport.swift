import CleanCore
import Foundation

/// What a run of the one review (or of the always-safe set) did: each group's own report, as its screen's sheet would
/// show it, the space freed in total, and the disk's free space before and after.
public struct CleanAllReport: Sendable {
    /// What one group's run did.
    public enum Result: Sendable {
        case worktrees(RemovalReport)
        case projectFolders(LightCleanReport)
        case toolCaches(CachesCleanReport)
        case derivedData(DerivedDataCleanupReport)
        /// The Docker prune or the simulators delete.
        case command(CleanupCommandReport)
        /// Its turn never came: why (stopped, the app quitting, another cleanup holding the lock).
        case notStarted(String)
    }

    public struct Group: Identifiable, Sendable {
        public let part: ReclaimSummary.Part
        public let result: Result

        public var id: ReclaimSummary.Part { part }
        public var title: String { part.title }

        /// "Removed 8 worktrees, freed 8.1 GB.", "Deleted 6 folders in 3 projects. The disk shows no change yet.",
        /// "Cleaned 5 caches, freed 6.2 GB. 1 was left alone."; the Docker and simulators commands say it their way.
        public var summary: String {
            let verb: String
            let nothing: String
            switch result {
            case .command(let report):
                return report.summary
            case .notStarted(let why):
                return "Not started: \(why)."
            case .worktrees:
                verb = "Removed \(DisplayText.worktrees(cleanedCount))"
                nothing = "Nothing was removed."
            case .projectFolders:
                verb = "Deleted \(DisplayText.folders(cleanedCount)) in \(DisplayText.projects(cleanedItems))"
                nothing = "Nothing was deleted."
            case .toolCaches:
                verb = "Cleaned \(cleanedCount == 1 ? "1 cache" : "\(cleanedCount) caches")"
                nothing = "Nothing was cleaned."
            case .derivedData:
                verb = "Deleted \(DisplayText.folders(cleanedCount))"
                nothing = "Nothing was deleted."
            }
            var text = nothing
            if cleanedCount > 0 {
                switch freedBytes {
                case let freed? where freed > 0: text = "\(verb), freed \(DisplayText.bytes(freed))."
                // Files shared with other folders (clones, hard links) stay until their last copy goes.
                case 0: text = "\(verb). The disk shows no change yet."
                default: text = "\(verb)."
                }
            }
            let left = notCleanedCount
            if left > 0 { text += " \(left == 1 ? "1 was" : "\(left) were") left alone." }
            return text
        }

        /// Items that went: worktrees, folders, caches, DerivedData folders, one per command that ran.
        public var cleanedCount: Int {
            switch result {
            case .worktrees(let report): report.removedCount
            case .projectFolders(let report): report.deletedCount
            case .toolCaches(let report): report.cleanedCount
            case .derivedData(let report): report.deletedCount
            case .command(let report): report.succeeded ? 1 : 0
            case .notStarted: 0
            }
        }

        /// Measured from the disk around each delete, summed; nil when nothing went or it couldn't be read.
        public var freedBytes: Int64? {
            switch result {
            case .worktrees(let report): report.measuredFreedBytes
            case .projectFolders(let report): report.measuredFreedBytes
            case .toolCaches(let report): report.measuredFreedBytes
            case .derivedData(let report): report.measuredFreedBytes
            case .command(let report): report.succeeded ? report.freedBytes : nil
            case .notStarted: nil
            }
        }

        /// One line per item left alone or failed, with why, and what went wrong after a delete (a log entry not
        /// written).
        public var problems: [String] { leftAloneLines + failureLines + warningLines }

        /// One line per item the check right before its delete left alone (or that a stop left alone), with why.
        public var leftAloneLines: [String] {
            switch result {
            case .worktrees(let report):
                return report.outcomes.compactMap { outcome in
                    outcome.error.map { "\(outcome.item.worktree.url.lastPathComponent): \($0)" }
                }
            case .projectFolders(let report):
                return report.outcomes.flatMap { outcome -> [String] in
                    let name = outcome.item.worktree.url.lastPathComponent
                    if let error = outcome.error { return ["\(name): \(error)"] }
                    return outcome.folders.compactMap { folder in
                        if case .refused(let why) = folder.status { "\(name)/\(folder.relativePath): \(why)" } else { nil }
                    }
                }
            case .toolCaches(let report):
                return report.outcomes.compactMap { outcome in
                    if case .refused(let why) = outcome.status { "\(outcome.item.name): \(why)" } else { nil }
                }
            case .derivedData(let report):
                return report.outcomes.compactMap { outcome in
                    if case .refused(let why) = outcome.status { "\(outcome.item.name): \(why)" } else { nil }
                }
            case .command(let report):
                return report.didRun ? [] : [report.summary]
            case .notStarted:
                return []
            }
        }

        /// One line per item whose delete started and failed (part of it may be gone).
        public var failureLines: [String] {
            switch result {
            case .worktrees:
                return []
            case .projectFolders(let report):
                return report.outcomes.flatMap { outcome -> [String] in
                    let name = outcome.item.worktree.url.lastPathComponent
                    return outcome.folders.compactMap { folder in
                        if case .failed(let why) = folder.status { "\(name)/\(folder.relativePath): \(why)" } else { nil }
                    }
                }
            case .toolCaches(let report):
                return report.outcomes.compactMap { outcome -> String? in
                    switch outcome.status {
                    case .cleaned(_, _, let failures):
                        failures.isEmpty ? nil : "\(outcome.item.name): \(failures.count) couldn't be removed"
                    case .refused: nil
                    case .failed(let failures): "\(outcome.item.name): " + failures.prefix(2).joined(separator: "; ")
                    }
                }
            case .derivedData(let report):
                return report.outcomes.compactMap { outcome in
                    if case .failed(let why) = outcome.status { "\(outcome.item.name): \(why)" } else { nil }
                }
            case .command(let report):
                return report.didRun && !report.succeeded ? [report.summary] : []
            case .notStarted:
                return []
            }
        }

        /// What went wrong after a delete that worked (a log entry not written, a folder still there).
        public var warningLines: [String] {
            switch result {
            case .worktrees(let report):
                return report.outcomes.flatMap { outcome in
                    outcome.warnings.map { "\(outcome.item.worktree.url.lastPathComponent): \($0)" }
                }
            case .projectFolders(let report):
                return report.outcomes.flatMap { outcome in
                    outcome.warnings.map { "\(outcome.item.worktree.url.lastPathComponent): \($0)" }
                }
            case .toolCaches(let report): return report.warnings
            case .derivedData(let report): return report.warnings
            case .command(let report): return report.logError.map { [$0] } ?? []
            case .notStarted: return []
            }
        }

        /// Items that went, counted the way the review lists them: for project folders, the projects (not their folders).
        var cleanedItems: Int {
            if case .projectFolders(let report) = result { return report.outcomes.filter { $0.deletedCount > 0 }.count }
            return cleanedCount
        }

        /// Items that didn't go (left alone, failed, never started).
        public var notCleanedCount: Int {
            switch result {
            case .worktrees(let report): report.failedCount
            case .projectFolders(let report): report.notDeletedCount
            case .toolCaches(let report): report.notCleanedCount
            case .derivedData(let report): report.notDeletedCount
            case .command(let report): report.succeeded ? 0 : 1
            case .notStarted: 0
            }
        }

        public var notStarted: Bool {
            if case .notStarted = result { return true }
            return false
        }

        /// The checkouts whose dependency folders went (their sizes are measured again after the run).
        var cleanedCheckouts: [Worktree] {
            guard case .projectFolders(let report) = result else { return [] }
            return report.outcomes.filter { $0.deletedCount > 0 }.map(\.item.worktree)
        }

        /// The worktrees that were removed.
        var removedWorktrees: [Worktree] {
            guard case .worktrees(let report) = result else { return [] }
            return report.outcomes.filter(\.removed).map(\.item.worktree)
        }
    }

    public let groups: [Group]
    /// Free space of the disk the Overview shows, right before the run and right after it.
    public let freeBefore: Int64?
    public let freeAfter: Int64?
    public let volumeName: String?
    /// Why nothing ran at all (another cleanup held the guard or `cleanup.lock`); nil when the run started.
    public let busy: String?
    /// The person stopped the run before its end.
    public let stopped: Bool

    public var cleanedCount: Int { groups.map(\.cleanedCount).reduce(0, +) }
    public var notCleanedCount: Int { groups.map(\.notCleanedCount).reduce(0, +) }
    public var notStartedGroups: [Group] { groups.filter(\.notStarted) }

    /// Every group's measured space added up; nil when nothing was measured.
    public var freedBytes: Int64? {
        let measured = groups.compactMap(\.freedBytes)
        return measured.isEmpty ? nil : measured.reduce(0, +)
    }

    /// "Pruned everything you picked, freed 21.9 GB.", "Pruned part of what you picked, freed 3.2 GB. 2 items were left
    /// alone.", "Stopped. …", "Nothing was pruned. Another Bonsai cleanup is running."
    public var summary: String {
        if let busy { return "Nothing was pruned. \(busy.prefix(1).uppercased() + busy.dropFirst()); nothing was deleted." }
        guard cleanedCount > 0 else {
            if stopped { return "Stopped. Nothing was pruned." }
            return "Nothing was pruned." + (notCleanedCount > 0 ? " \(Self.items(notCleanedCount)) left alone; see below." : "")
        }
        let freed = freedBytes.flatMap { $0 > 0 ? ", freed \(DisplayText.bytes($0))" : nil } ?? ""
        var text: String
        if stopped {
            text = "Stopped. Pruned part of what you picked\(freed)."
        } else if notCleanedCount == 0 {
            text = "Pruned everything you picked\(freed)."
        } else {
            text = "Pruned most of what you picked\(freed)."
        }
        if notCleanedCount > 0 { text += " \(Self.items(notCleanedCount)) left alone; see below." }
        let waiting = notStartedGroups.map(\.title)
        if !waiting.isEmpty { text += " Not started: \(Self.list(waiting))." }
        return text
    }

    /// "Macintosh HD went from 62.4 GB to 84.3 GB free.", or "Macintosh HD has 62.4 GB free now." when the change doesn't
    /// show at that precision; nil when either reading is missing or nothing ran.
    public var diskLine: String? {
        guard busy == nil, cleanedCount > 0, let freeBefore, let freeAfter else { return nil }
        let disk = volumeName ?? "The disk"
        let before = DisplayText.bytes(freeBefore)
        let after = DisplayText.bytes(freeAfter)
        return before == after ? "\(disk) has \(after) free now." : "\(disk) went from \(before) to \(after) free."
    }

    private static func items(_ count: Int) -> String {
        count == 1 ? "1 item was" : "\(count) items were"
    }

    /// "Worktrees", "Worktrees and Docker", "Worktrees, Docker and Simulators".
    static func list(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
    }
}
