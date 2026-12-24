import CleanCore
import Foundation
import Observation

/// The Codex usage screen's card and sheet for the old folders Codex's tasks left in its temporary folder
/// (`CodexTempCleaner`). They can hold reports and notes, so nothing starts ticked and what is picked goes to the Trash.
@MainActor
@Observable
public final class CodexTempModel {
    /// What the sheet shows once it ran.
    public struct Report: Sendable, Equatable {
        public var movedCount = 0
        public var movedBytes: Int64 = 0
        /// Where the moved folders are now, for "Show in Trash".
        public var trashed: [URL] = []
        /// "name: why" for each one left alone or not moved.
        public var problems: [String] = []
        /// Nothing ran: another cleanup held the lock.
        public var busy: String?

        public var succeeded: Bool { movedCount > 0 }

        /// "Moved 3 folders (17.8 GB) to the Trash. Their space comes back when you empty it."
        public var summary: String {
            if let busy { return "Nothing was moved. \(busy)" }
            guard movedCount > 0 else { return "Nothing was moved." }
            return "Moved \(DisplayText.folders(movedCount)) (\(DisplayText.bytes(movedBytes))) to the Trash. "
                + "\(movedCount == 1 ? "Its" : "Their") space comes back when you empty it."
        }
    }

    public let app: AppModel
    /// How the folders are looked at and moved (tests change its Trash and its process list).
    @ObservationIgnored var cleaner: CodexTempCleaner
    @ObservationIgnored private let loop = ScanLoop()
    /// After folders moved: the usage screen measures again.
    @ObservationIgnored var onMoved: (@MainActor () async -> Void)?

    /// nil until the first look.
    public private(set) var found: CodexTempReport?
    public private(set) var isScanning = false
    public var isShowingSheet = false
    /// The ticked folders, by id. Empty each time the sheet opens.
    public private(set) var picked: Set<CodexTempFolder.ID> = []
    public private(set) var isMoving = false
    public private(set) var done = 0
    public private(set) var report: Report?

    public init(app: AppModel) {
        self.app = app
        cleaner = CodexTempCleaner(environment: app.environment)
    }

    // MARK: - What the card says

    public var folders: [CodexTempFolder] { found?.folders ?? [] }

    /// "3 folders, 17.8 GB"; nil until looked at, and when there is none.
    public var title: String? {
        folders.isEmpty ? nil : "\(DisplayText.folders(folders.count)), \(DisplayText.bytes(folders.map(\.bytes).reduce(0, +)))"
    }

    public var detail: String {
        guard let found else { return "Looking for old temporary folders…" }
        if let problem = found.problem { return problem }
        guard !folders.isEmpty else {
            return "No old ones. Bonsai offers a folder here once nothing in it has changed for \(CodexTempCleaner.idleDays) days."
        }
        return "Left behind by Codex's tasks and not changed for \(CodexTempCleaner.idleDays) days or more. They can hold "
            + "reports and notes a task wrote for you, so nothing is ticked, and what you pick goes to the Trash."
    }

    /// "2 more are left alone: changed in the last 14 days, or in use."; nil when none is.
    public var leftAloneText: String? {
        guard let count = found?.leftAlone.count, count > 0 else { return nil }
        return "\(count) more \(count == 1 ? "is" : "are") left alone: changed in the last \(CodexTempCleaner.idleDays) days, "
            + "in use, or not readable."
    }

    /// "Last changed 6 weeks ago".
    public func ageText(_ folder: CodexTempFolder) -> String {
        "Last changed \(DisplayText.timeAgo(folder.lastChange, now: app.environment.now()))"
    }

    // MARK: - Looking

    /// Looks at the folders now, or once more after the running look; returns when that look is done.
    public func refresh() async {
        await loop.run { [self] in
            isScanning = true
            let fresh = await cleaner.scan()
            found = fresh
            picked.formIntersection(fresh.folders.map(\.id))
            isScanning = false
        }
    }

    public func loadIfNeeded() async {
        if found == nil { await refresh() }
    }

    // MARK: - Picking

    /// Opens the sheet with nothing ticked.
    public func begin() {
        guard !isMoving else { return }
        report = nil
        picked = []
        isShowingSheet = true
    }

    public func dismiss() {
        guard !isMoving else { return }
        isShowingSheet = false
        report = nil
        picked = []
    }

    public func toggle(_ id: CodexTempFolder.ID) {
        guard !isMoving else { return }
        if picked.remove(id) == nil, folders.contains(where: { $0.id == id }) { picked.insert(id) }
    }

    public func pickAll() { if !isMoving { picked = Set(folders.map(\.id)) } }
    public func pickNone() { if !isMoving { picked = [] } }

    public var pickedBytes: Int64 { folders.filter { picked.contains($0.id) }.map(\.bytes).reduce(0, +) }

    /// "Move 2 folders to the Trash".
    public var confirmTitle: String {
        picked.isEmpty ? "Move to the Trash" : "Move \(DisplayText.folders(picked.count)) to the Trash"
    }

    public var canMove: Bool { !picked.isEmpty && !isMoving && !app.isCleaningUp && !app.isQuitting }

    // MARK: - Moving

    /// Moves the ticked folders to the Trash, one after another, each looked at again right before. Quitting lets the
    /// one in progress finish and leaves the rest.
    @discardableResult
    public func movePicked() async -> Report? {
        guard canMove else { return nil }
        let chosen = folders.filter { picked.contains($0.id) }
        isMoving = true
        done = 0
        let finished = await app.cleaningUp { () -> Report in
            var report = Report()
            for folder in chosen {
                guard !app.isQuitting else {
                    report.problems.append("\(folder.name): not moved, the app is quitting")
                    continue
                }
                switch await cleaner.moveToTrash(folder) {
                case .moved(let url, let logError):
                    report.movedCount += 1
                    report.movedBytes += folder.bytes
                    if let url { report.trashed.append(url) }
                    if let logError { report.problems.append("\(folder.name): moved, but not logged (\(logError))") }
                case .leftAlone(let why):
                    report.problems.append("\(folder.name): left alone, \(why)")
                case .failed(let why):
                    report.problems.append("\(folder.name): \(why)")
                }
                done += 1
            }
            return report
        }
        let result = finished ?? Report(busy: app.busySentence)
        isMoving = false
        report = result
        if finished != nil {
            app.reloadLog()
            app.disk.refresh()
            await refresh()
            if result.movedCount > 0 { await onMoved?() }
        }
        return result
    }
}
