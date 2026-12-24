import Foundation

/// Finds the old folders Codex's tasks left in `$CODEX_HOME/tmp` and moves the ones a person picked to the Trash.
///
/// Tasks write scratch files there, but also reports and notes, so this is not a cache: nothing is offered by default,
/// auto clean never touches it, and nothing is deleted for good. Only real folders directly inside `tmp` count, never a
/// link or Codex's own helper folders, and only those nothing has changed for `idleDays` and no process works in. Each
/// is looked at again right before it moves.
public struct CodexTempCleaner: Sendable {
    /// A folder is old once nothing in it has changed for this many days.
    public static let idleDays = 14

    public enum Outcome: Sendable, Equatable {
        /// In the Trash; `logError` says why the log has no line for it, when it hasn't.
        case moved(to: URL?, logError: String?)
        /// It isn't what it was when it was picked; not touched.
        case leftAlone(String)
        case failed(String)
    }

    /// `$CODEX_HOME/tmp`.
    public let folder: URL
    let log: RemovalLog
    let now: @Sendable () -> Date
    /// Which processes work in which folder (lsof by default).
    var captureCwdIndex: @Sendable () async -> ProcessCwdIndex
    /// Test seam: moves one folder to the Trash and says where it went.
    var moveToTrash: @Sendable (URL) throws -> URL? = { url in
        var moved: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &moved)
        return moved as URL?
    }

    public init(environment: CleanEnvironment) {
        folder = environment.codexHomeDirectory.appending(path: "tmp", directoryHint: .isDirectory)
        log = RemovalLog(environment: environment)
        now = environment.now
        captureCwdIndex = { await ProcessCwdIndex.capture(in: environment) }
    }

    /// Codex's own helpers (`arg0…`, `path`), which its running apps use, and hidden entries.
    static func isCodexsOwn(_ name: String) -> Bool {
        name.hasPrefix("arg0") || name == "path" || name.hasPrefix(".")
    }

    // MARK: - Looking

    public func scan() async -> CodexTempReport {
        switch FileIdentity.of(folder.path)?.kind {
        case nil: return CodexTempReport()
        case .directory: break
        default: return CodexTempReport(problem: "Codex's temporary folder is a link, so Bonsai leaves it alone.")
        }
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        } catch {
            return CodexTempReport(problem: "Codex's temporary folder can't be read: \(error.localizedDescription)")
        }
        let candidates = names.filter { !Self.isCodexsOwn($0) && FileIdentity.of(path(of: $0))?.kind == .directory }.sorted()
        guard !candidates.isEmpty else { return CodexTempReport() }
        let index = await captureCwdIndex()
        guard index.isAvailable else {
            return CodexTempReport(problem: "Bonsai couldn't check which apps use these folders, so it offers none of them.")
        }
        var report = CodexTempReport()
        for name in candidates {
            switch await look(at: name, index: index) {
            case .old(let folder): report.folders.append(folder)
            case .leftAlone(let reason): report.leftAlone.append(.init(name: name, reason: reason))
            case .gone: break
            }
        }
        report.folders.sort { ($0.bytes, $1.name) > ($1.bytes, $0.name) }
        return report
    }

    private enum Look {
        case old(CodexTempFolder)
        case leftAlone(CodexTempReport.Reason)
        case gone
    }

    private func path(of name: String) -> String { folder.appending(path: name).path }

    private func look(at name: String, index: ProcessCwdIndex) async -> Look {
        let path = path(of: name)
        guard let identity = FileIdentity.of(path), identity.kind == .directory else { return .gone }
        let inside = index.processes(inside: URL(fileURLWithPath: path, isDirectory: true))
        guard inside.isEmpty else { return .leftAlone(.inUse(inside.map(\.command).uniqued().sorted())) }
        let cutoff = now().addingTimeInterval(-TimeInterval(Self.idleDays) * 86_400)
        // Off the caller's actor: a big folder takes seconds to walk.
        let walk = await Task.detached(priority: .utility) { FolderAge.walk(path, stopAfter: cutoff) }.value
        switch walk {
        case .changedAfterCutoff: return .leftAlone(.recentlyChanged)
        case .unreadable: return .leftAlone(.unreadable)
        case .old(let age):
            return .old(CodexTempFolder(
                name: name, path: path, bytes: age.bytes, lastChange: age.newest, holdsGitRepo: age.holdsGitRepo,
                identity: identity
            ))
        }
    }

    // MARK: - Moving to the Trash

    /// Moves one picked folder to the Trash after looking at it again, and logs it. The caller holds the cleanup guard
    /// and `cleanup.lock`.
    public func moveToTrash(_ picked: CodexTempFolder) async -> Outcome {
        guard !Self.isCodexsOwn(picked.name), !picked.name.contains("/"), FileIdentity.of(folder.path)?.kind == .directory else {
            return .leftAlone("it isn't one of Codex's temporary folders")
        }
        let index = await captureCwdIndex()
        guard index.isAvailable else { return .leftAlone("Bonsai couldn't check which apps use it") }
        switch await look(at: picked.name, index: index) {
        case .gone: return .leftAlone("it is gone")
        case .leftAlone(let reason): return .leftAlone(reason.sentence)
        case .old(let fresh):
            guard fresh.identity == picked.identity else { return .leftAlone("another folder has its name now") }
            guard fresh.lastChange == picked.lastChange else { return .leftAlone("it changed since you picked it") }
        }
        let url = URL(fileURLWithPath: path(of: picked.name), isDirectory: true)
        let trashed: URL?
        do {
            trashed = try moveToTrash(url)
        } catch {
            return .failed(error.localizedDescription)
        }
        let entry = RemovalLogEntry(
            date: now(),
            mode: .manual,
            action: .codexTempTrash,
            repoPath: folder.path,
            path: url.path,
            estimatedBytes: picked.bytes,
            notes: ["moved to the Trash" + (trashed.map { " as \($0.lastPathComponent)" } ?? "")
                + "; its space comes back when the Trash is emptied"]
        )
        do {
            try log.append(entry)
            return .moved(to: trashed, logError: nil)
        } catch {
            return .moved(to: trashed, logError: "\(error)")
        }
    }
}
