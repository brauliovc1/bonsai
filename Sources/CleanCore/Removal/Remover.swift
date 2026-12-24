import Foundation

/// Removes one worktree the safe way (PLAN §4.1): re-reads its state, re-runs `SafetyCheck`, then runs
/// `git -C <repo> worktree remove <path>`, without `--force`. The branch is never deleted. The one exception is
/// Remove anyway (PLAN §4.8, `Remover+Anyway`): by hand, one worktree, exactly one `--force`.
///
/// This is the only code that removes a worktree folder.
public struct Remover: Sendable {
    public var git: Git
    public var assessor: WorktreeAssessor
    public var log: RemovalLog
    public var cursorWorktreesDirectory: URL
    public var now: @Sendable () -> Date
    /// A fresh process index for the re-check (lsof by default).
    public var captureCwdIndex: @Sendable () async -> ProcessCwdIndex
    /// Test seam: the free space of the worktree's volume (default: read from the volume).
    var freeSpace: FreeSpaceProbe?
    /// Test seam: runs after the git and disk checks, before the process index is taken.
    var afterInspection: @Sendable () async -> Void = {}
    /// Test seam: runs after the re-check, right before `git worktree remove`.
    var beforeGitRemove: @Sendable () async -> Void = {}
    /// Test seam: the timeout of `git worktree remove` alone (nil: `git.timeout`, as for every other git call).
    var removeTimeout: Duration?

    public init(git: Git, settings: Settings, environment: CleanEnvironment) {
        self.git = git
        self.assessor = WorktreeAssessor(git: git, settings: settings, environment: environment)
        self.log = RemovalLog(environment: environment)
        self.cursorWorktreesDirectory = environment.cursorWorktreesDirectory
        self.now = environment.now
        self.captureCwdIndex = { await ProcessCwdIndex.capture(in: environment) }
    }

    /// `knownWorktrees`: every registered worktree of every scanned repo (the caller's scan). They are
    /// checked for nesting together with a fresh listing of this worktree's own repo.
    ///
    /// `expectation`: what the person confirmed. When given, the removal is refused with
    /// `RemovalExpectation.Mismatch` if the fresh state differs from it in any way that matters.
    ///
    /// Only ever for a removal a person asked for: nothing automatic removes a worktree.
    public func remove(
        _ worktree: Worktree,
        estimatedBytes: Int64?,
        knownWorktrees: [Worktree] = [],
        expectation: RemovalExpectation? = nil
    ) async throws -> RemovalResult {
        let (fresh, siblings) = try await reread(worktree)
        // The slow checks first; the process index last, right before git runs, so a process that moved
        // into the folder during the walks is still caught.
        let idle = fresh.isMain || fresh.isBare ? IdleReport.unknown : await assessor.idleClock.report(for: fresh)
        let state = await assessor.safetyCheck.state(of: fresh, knownWorktrees: knownWorktrees + siblings)
        await afterInspection()
        let safety = SafetyCheck.evaluate(
            worktree: fresh,
            state: state,
            idle: idle,
            settings: assessor.settings,
            cwdIndex: await captureCwdIndex()
        )
        if let expectation {
            let changes = expectation.changes(fresh: fresh, safety: safety, idle: idle)
            guard changes.isEmpty else { throw RemovalExpectation.Mismatch(path: fresh.path, changes: changes) }
        }
        guard safety.manualAllowed else { throw RemovalError.refused(safety) }

        return try await removeAndLog(
            fresh,
            action: .worktreeRemove,
            safety: safety,
            notes: Self.logNotes(safety),
            estimatedBytes: estimatedBytes
        )
    }

    /// Runs `git worktree remove` (with one `--force` for Remove anyway), checks what it did and logs one entry.
    /// Called only after a fresh re-check said yes.
    func removeAndLog(
        _ fresh: Worktree,
        action: RemovalAction,
        safety: SafetyReport,
        notes: [String],
        estimatedBytes: Int64?
    ) async throws -> RemovalResult {
        // The folder the worktree is in: the worktree itself is gone when the space is read again.
        let probe = freeSpace ?? .volume(containing: fresh.url.deletingLastPathComponent())
        let freeBefore = probe.availableBytes()

        await beforeGitRemove()
        let (arguments, directory) = Self.removeCommand(for: fresh, force: action == .worktreeRemoveAnyway)
        var removing = git
        if let removeTimeout { removing.timeout = removeTimeout }
        do {
            try await removing.git(arguments, in: directory)
        } catch let error as GitError {
            // A stopped git may have deleted part of the folder already; there is no complete removal to log.
            if error.timedOut { throw RemovalError.interrupted(path: fresh.path) }
            throw RemovalError.gitFailed(stderr: error.stderr)
        }

        var warnings: [String] = []
        if Self.itemExists(at: fresh.path) {
            warnings.append("git reported success but \(fresh.path) still exists")
        }
        if let still = try? await WorktreeScanner(git: git, cursorWorktreesDirectory: cursorWorktreesDirectory)
            .worktrees(in: fresh.repoURL), still.contains(where: { CanonicalPath.same($0.url, fresh.url) }) {
            warnings.append("git reported success but \(fresh.path) is still registered")
        }
        if let branch = fresh.branch, !(await branchExists(branch, in: fresh.repoURL)) {
            warnings.append("branch \(branch) no longer exists")
        }
        let freeAfter = probe.availableBytes()
        let freed = freeBefore.flatMap { before in freeAfter.map { max(0, $0 - before) } }

        var entry = RemovalLogEntry(
            date: now(),
            mode: .manual,
            action: action,
            repoPath: fresh.repoPath,
            path: fresh.path,
            branch: fresh.branch,
            headSha: fresh.head,
            kind: fresh.kind,
            estimatedBytes: estimatedBytes,
            freedBytes: freed,
            notes: notes + warnings
        )
        var logged = true
        do {
            try log.append(entry)
        } catch {
            logged = false
            warnings.append("the removal was not logged: \(error)")
            entry.notes.append("not logged")
        }
        return RemovalResult(entry: entry, safety: safety, warnings: warnings, logged: logged)
    }

    /// `git -C <repo> worktree remove <path>` (PLAN §4.1). For a path with non-ASCII characters git runs
    /// inside the worktree instead and removes `.`: Foundation's `Process` hands arguments to git
    /// decomposed ("é" as "e" + U+0301), and git can't always turn them back (it gives up on paths with an
    /// emoji), so it would not find a worktree registered composed. From inside, git takes the path from
    /// `getcwd`, which returns the folder's name exactly as it is stored. git's own checks (dirty, locked,
    /// main checkout) are the same either way.
    ///
    /// `force` (Remove anyway, PLAN §4.8 only) adds exactly one `--force`: it removes a worktree with changes,
    /// untracked files or submodules. A second one would also override a lock, so there is never a second.
    static func removeCommand(for worktree: Worktree, force: Bool = false) -> (arguments: [String], directory: URL) {
        let command = force ? ["worktree", "remove", "--force"] : ["worktree", "remove"]
        if worktree.path.utf8.allSatisfy({ $0 < 0x80 }) {
            return (command + [worktree.path], worktree.repoURL)
        }
        return (command + ["."], worktree.url)
    }

    /// The worktree's porcelain record as git lists it now, plus the repo's other worktrees.
    func reread(_ worktree: Worktree) async throws -> (Worktree, [Worktree]) {
        let listing: [Worktree]
        do {
            listing = try await WorktreeScanner(git: git, cursorWorktreesDirectory: cursorWorktreesDirectory)
                .worktrees(in: worktree.repoURL)
        } catch {
            let report = SafetyReport(blockers: [.gitError("\(error)")], notes: [], autoBlockers: [.gitError("\(error)")])
            throw RemovalError.refused(report)
        }
        guard let fresh = listing.first(where: { CanonicalPath.same($0.url, worktree.url) }) else {
            throw RemovalError.notRegistered(path: worktree.path)
        }
        return (fresh, listing)
    }

    private func branchExists(_ branch: String, in repo: URL) async -> Bool {
        let result = try? await git.result(["rev-parse", "--verify", "--quiet", "refs/heads/\(branch)"], in: repo)
        return result?.succeeded == true
    }

    /// The notes that were accepted with this removal, in full (every ignored file, not just five).
    static func logNotes(_ safety: SafetyReport) -> [String] {
        safety.notes.map { note in
            if case .ignoredUserFiles(let paths) = note {
                return "Deleted ignored files: " + paths.joined(separator: ", ")
            }
            return note.sentence
        }
    }

    /// True when anything is at `path`, including a dangling symlink.
    static func itemExists(at path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)) != nil
    }
}
