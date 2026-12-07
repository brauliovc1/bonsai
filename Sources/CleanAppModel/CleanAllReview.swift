import CleanCore
import Foundation

/// The one review (the Overview's "Review and clean", the menu window's "Prune…", the low-space notification's
/// "Review"): a group for each part of the one total with something to free, largest first, each holding what a fresh
/// look at the items the total counted still finds, with every item that can go ticked. So the picks it opens with are
/// what the Overview counts, less what changed since. Items the fresh look leaves alone are listed with why and are
/// never ticked.
///
/// Each group carries what its own screen's sheet would confirm (`Payload`), so running it goes through that screen's
/// path and its check right before each delete; unticking only leaves items out of it.
public struct CleanAllReview: Sendable {
    /// What a group's screen confirms, exactly as its own sheet would.
    enum Payload: Sendable {
        case worktrees(RemovalConfirmation)
        case projectFolders(ProjectsConfirmation)
        case toolCaches(CachesConfirmation)
        case derivedData(DerivedDataConfirmation)
        case docker(DockerPruneConfirmation)
        case simulators(SimulatorsConfirmation)
    }

    /// One thing in a group: a worktree, a project's folders, a cache, a DerivedData folder, the Docker prune, the
    /// simulators delete.
    public struct Item: Identifiable, Sendable, Hashable {
        /// Unique in its group: a path, a cache's id, or the command.
        public let id: String
        public let title: String
        /// Where it is or what it is, in a few words.
        public let detail: String?
        public let bytes: Int64?
        /// What to know before it goes (a Claude session's folder goes with it, ignored files that are deleted…).
        public let notes: [String]
        /// Why it is left alone; nil when it can go.
        public let leftAlone: String?

        public var canGo: Bool { leftAlone == nil }
    }

    public struct Group: Identifiable, Sendable {
        public let part: ReclaimSummary.Part
        /// The items that can go, then the ones left alone.
        public let items: [Item]
        let payload: Payload

        public var id: ReclaimSummary.Part { part }
        public var title: String { part.title }
        public var cleanable: [Item] { items.filter(\.canGo) }
        public var leftAlone: [Item] { items.filter { !$0.canGo } }
        /// Why this kind of item is safe to let go, as the Overview's tag says it.
        public var safetyTag: String { part.safetyTag }
    }

    /// Whether a group's items are ticked.
    public enum Ticks: Sendable, Equatable {
        case all, some, none
    }

    public let groups: [Group]
    /// Items unticked by the person, as "<part>/<item id>".
    public private(set) var unticked: Set<String> = []

    init(groups: [Group]) {
        self.groups = groups
    }

    // MARK: - Picks

    public func isIncluded(_ item: Item, in part: ReclaimSummary.Part) -> Bool {
        item.canGo && !unticked.contains(Self.key(part, item.id))
    }

    public mutating func setIncluded(_ included: Bool, item: Item, in part: ReclaimSummary.Part) {
        guard item.canGo else { return }
        if included { unticked.remove(Self.key(part, item.id)) } else { unticked.insert(Self.key(part, item.id)) }
    }

    /// Ticks or unticks every item of a group that can go.
    public mutating func setIncluded(_ included: Bool, group part: ReclaimSummary.Part) {
        guard let group = group(part) else { return }
        for item in group.cleanable { setIncluded(included, item: item, in: part) }
    }

    public func ticks(_ part: ReclaimSummary.Part) -> Ticks {
        guard let group = group(part), !group.cleanable.isEmpty else { return .none }
        let included = self.included(in: part).count
        if included == group.cleanable.count { return .all }
        return included == 0 ? .none : .some
    }

    public func group(_ part: ReclaimSummary.Part) -> Group? { groups.first { $0.part == part } }

    /// The ticked items of a group, in its order.
    public func included(in part: ReclaimSummary.Part) -> [Item] {
        group(part)?.cleanable.filter { isIncluded($0, in: part) } ?? []
    }

    public func includedBytes(in part: ReclaimSummary.Part) -> Int64 {
        included(in: part).compactMap(\.bytes).reduce(0, +)
    }

    /// What the ticked items add up to: the estimate the confirm button shows.
    public var includedBytes: Int64 { groups.map { includedBytes(in: $0.part) }.reduce(0, +) }
    public var includedCount: Int { groups.map { included(in: $0.part).count }.reduce(0, +) }
    /// Every item that could go, ticked or not, added up: the total the review opened with.
    public var cleanableBytes: Int64 { groups.flatMap(\.cleanable).compactMap(\.bytes).reduce(0, +) }
    public var hasUnknownSizes: Bool {
        groups.contains { group in included(in: group.part).contains { $0.bytes == nil } }
    }
    /// The groups with something ticked, in order: the ones a confirm runs.
    public var groupsToRun: [Group] { groups.filter { !included(in: $0.part).isEmpty } }

    /// "Prune 23.2 GB".
    public var confirmTitle: String { "Prune \(DisplayText.bytes(includedBytes))" }

    /// The group's confirmation with only its ticked items: what its screen's path is given. nil when none is ticked.
    func runnable(_ part: ReclaimSummary.Part) -> Payload? {
        guard let group = group(part) else { return nil }
        let ids = Set(included(in: part).map(\.id))
        guard !ids.isEmpty else { return nil }
        switch group.payload {
        case .worktrees(let confirmation):
            return .worktrees(RemovalConfirmation(items: confirmation.allowed.filter { ids.contains($0.worktree.path) }))
        case .projectFolders(let confirmation):
            return .projectFolders(ProjectsConfirmation(items: confirmation.ready.filter { ids.contains($0.worktree.path) }))
        case .toolCaches(let confirmation):
            return .toolCaches(CachesConfirmation(items: confirmation.allowed.filter { ids.contains($0.id) }))
        case .derivedData(let confirmation):
            return .derivedData(DerivedDataConfirmation(
                root: confirmation.root, refusal: confirmation.refusal,
                items: confirmation.allowed.filter { ids.contains($0.folder) }
            ))
        case .docker, .simulators:
            return group.payload
        }
    }

    private static func key(_ part: ReclaimSummary.Part, _ id: String) -> String { "\(part.rawValue)/\(id)" }
}

// MARK: - Groups from the screens' confirmations

extension CleanAllReview.Group {
    init(_ payload: CleanAllReview.Payload) {
        self.payload = payload
        switch payload {
        case .worktrees(let confirmation):
            part = .worktrees
            items = confirmation.allowed.map(Self.item) + confirmation.blocked.map(Self.item)
        case .projectFolders(let confirmation):
            part = .projectFolders
            items = confirmation.ready.map(Self.item) + (confirmation.changed + confirmation.others).map(Self.item)
        case .toolCaches(let confirmation):
            part = .toolCaches
            items = confirmation.allowed.map(Self.item) + confirmation.blocked.map(Self.item)
        case .derivedData(let confirmation):
            part = .derivedData
            items = confirmation.allowed.map { Self.item($0) } + confirmation.blocked.map { Self.item($0, refusal: confirmation.refusal) }
        case .docker(let confirmation):
            part = .docker
            items = [CleanAllReview.Item(
                id: DockerPruneConfirmation.command, title: DockerPruneConfirmation.command,
                detail: "Removes " + DockerPruneConfirmation.removes.map { $0.lowercasedFirst }.joined(separator: ", ")
                    + ". Keeps volumes and tagged images.",
                bytes: confirmation.isAllowed ? confirmation.estimatedBytes : nil,
                notes: confirmation.isAllowed ? [DockerPruneConfirmation.slowLine] : [],
                leftAlone: confirmation.blocker
            )]
        case .simulators(let confirmation):
            part = .simulators
            let names = confirmation.devices.map(\.name)
            items = [CleanAllReview.Item(
                id: SimulatorsConfirmation.command, title: SimulatorsConfirmation.command,
                detail: names.isEmpty ? nil : "Deletes " + names.joined(separator: ", ") + ". "
                    + SimulatorsConfirmation.keepsLine,
                bytes: confirmation.isAllowed ? confirmation.estimatedBytes : nil,
                notes: [],
                leftAlone: confirmation.blocker
            )]
        }
    }

    private static func item(_ item: RemovalConfirmation.Item) -> CleanAllReview.Item {
        // What only auto mode waits for (idle long enough) says nothing about a removal you pick yourself.
        var notes = item.notes.filter { note in
            switch note {
            case .recentlyActive, .idleUnknown: false
            default: true
            }
        }.map(WorktreeStatusText.sentence(for:))
        if let claude = item.claudeWarning { notes.append(claude) }
        if !item.ignoredUserFiles.isEmpty {
            let files = item.ignoredUserFiles
            notes.append("Deleted with it, not in git: " + files.prefix(3).joined(separator: ", ")
                + (files.count > 3 ? " and \(files.count - 3) more" : "") + ".")
        }
        return CleanAllReview.Item(
            id: item.worktree.path,
            title: item.worktree.url.lastPathComponent,
            detail: "\(item.repoName) · \(item.branchText)",
            bytes: item.estimatedBytes,
            notes: notes,
            leftAlone: item.isAllowed ? nil : item.blockers.map(WorktreeStatusText.sentence(for:)).joined(separator: " ")
        )
    }

    private static func item(_ item: ProjectsConfirmation.Item) -> CleanAllReview.Item {
        let folders = item.candidates.map(\.relativePath)
        let leftAlone: String? = if item.changedSincePick {
            (item.idleNote ?? "It is no longer idle long enough.") + " Clean it from Project folders if you want."
        } else if !item.hasFolders {
            item.lightClean.leftAloneReason ?? "Nothing to delete now."
        } else {
            nil
        }
        return CleanAllReview.Item(
            id: item.worktree.path,
            title: item.name,
            detail: folders.isEmpty ? item.repoName : folders.prefix(4).joined(separator: ", ")
                + (folders.count > 4 ? " and \(folders.count - 4) more" : ""),
            bytes: item.hasFolders ? item.estimatedBytes : nil,
            notes: item.changedSincePick || !item.hasFolders ? [] : item.rebuildLines,
            leftAlone: leftAlone
        )
    }

    private static func item(_ item: CachesConfirmation.Item) -> CleanAllReview.Item {
        CleanAllReview.Item(
            id: item.id, title: item.name, detail: item.folderText, bytes: item.bytes,
            notes: item.isAllowed ? [item.note] : [], leftAlone: item.leftAloneReason
        )
    }

    private static func item(_ item: DerivedDataConfirmation.Item, refusal: String? = nil) -> CleanAllReview.Item {
        CleanAllReview.Item(
            id: item.folder, title: item.name, detail: item.workspacePath, bytes: item.bytes, notes: [],
            leftAlone: item.isAllowed ? nil : (item.leftAloneReason ?? refusal ?? "It isn't orphaned any more.")
        )
    }
}

extension ReclaimSummary.Part {
    /// Why this part is safe to let go, as a tag (the Overview's rows and the one review's groups).
    public var safetyTag: String {
        switch self {
        case .worktrees: "Branches kept"
        case .projectFolders: "Reinstall anytime"
        case .toolCaches: "Re-download on demand"
        case .docker: "Volumes untouched"
        case .derivedData: "Rebuilt if needed"
        case .simulators: "Bootable devices kept"
        }
    }
}

extension String {
    /// "Stopped containers" → "stopped containers".
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
