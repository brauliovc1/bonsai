import CleanCore
import Foundation

/// The screens' own cleanup paths, one per part of the total, for the cleanups that span several screens: the one
/// review, auto clean of the always-safe categories, and the low-space notification's Clean. Each part is looked at
/// afresh the way its screen's sheet does, and runs through that screen's path, which checks every item again right
/// before deleting it. Nothing here deletes anything itself.
@MainActor
struct CleanupParts {
    let app: AppModel
    let worktrees: WorktreesModel
    let projects: ProjectsModel
    let caches: CachesModel
    let derivedData: DerivedDataModel
    let dockerSimulators: DockerSimulatorsModel

    // MARK: - Fresh looks

    /// The items the total counts for `part`, looked at again as its sheet would (the one review).
    func lookAtCounted(_ part: ReclaimSummary.Part) async -> CleanAllReview.Group {
        switch part {
        case .worktrees:
            return .init(.worktrees(await worktrees.prepareRemoval(rows: worktrees.linkedRows.filter(\.canRemove))))
        case .projectFolders:
            let rows = projects.reclaimableRows
            return .init(.projectFolders(await projects.prepareClean(rows: rows, autoPicked: Set(rows.map(\.id)))))
        case .toolCaches:
            return .init(.toolCaches(await caches.prepareClean(Set(caches.readyRows.map(\.id)))))
        case .derivedData:
            return .init(.derivedData(await derivedData.prepareDelete(Set(derivedData.orphanRows.map(\.id)))))
        case .docker:
            return .init(.docker(await dockerSimulators.prepareDockerPrune()))
        case .simulators:
            return .init(.simulators(await dockerSimulators.prepareSimulatorsDelete()))
        }
    }

    /// Everything one always-safe category holds now, from a scan made now (auto clean and the notification's Clean,
    /// which may run when no screen has looked yet). Project folders need the worktree scan, which the caller makes.
    func lookAtEverything(_ category: AutoCleanCategory) async -> CleanAllReview.Group {
        switch category {
        case .projectFolders:
            await projects.refresh()
            let rows = projects.reclaimableRows
            return .init(.projectFolders(await projects.prepareClean(rows: rows, autoPicked: Set(rows.map(\.id)))))
        case .toolCaches:
            return .init(.toolCaches(await caches.prepareCleanOfEverythingReady()))
        case .derivedData:
            return .init(.derivedData(await derivedData.prepareDeleteOfEveryOrphan()))
        }
    }

    // MARK: - Running

    /// Runs one group's confirmation through its screen's path. The caller holds the cleanup guard and
    /// `cleanup.lock`. `stop` is asked before each item (a reason leaves it and the rest alone); `onEach` runs after
    /// each item, or as each one's turn comes for the cleaners that only ask before.
    func run(
        _ payload: CleanAllReview.Payload,
        stop: @escaping @MainActor () -> String?,
        onEach: @escaping @MainActor () -> Void = {}
    ) async -> CleanAllReport.Result {
        let keepGoing: @Sendable () async -> Bool = {
            let stopped = await stop() != nil
            if !stopped { await onEach() }
            return !stopped
        }
        switch payload {
        case .worktrees(let confirmation):
            return .worktrees(await worktrees.runRemoval(confirmation.allowed, stop: stop, onEach: onEach))
        case .projectFolders(let confirmation):
            let outcomes = await LightCleanFlow(app: app).clean(confirmation.cleanable.map(\.lightClean), stop: stop, onEach: onEach)
            return .projectFolders(LightCleanReport(outcomes: outcomes))
        case .toolCaches(let confirmation):
            let result = await caches.runClean(confirmation.allowed, keepGoing: keepGoing)
            return .toolCaches(CachesCleanReport(items: confirmation.allowed, result: result, busy: ""))
        case .derivedData(let confirmation):
            let deletion = await derivedData.runDelete(confirmation.allowed, keepGoing: keepGoing)
            return .derivedData(DerivedDataModel.report(for: confirmation.allowed, deletion: deletion, busy: ""))
        case .docker(let confirmation):
            if let why = stop() { return .notStarted(why) }
            guard confirmation.isAllowed else {
                return .command(DockerSimulatorsModel.dockerReport(error: confirmation.blocker ?? "The prune is not allowed.", result: nil))
            }
            let report = await dockerSimulators.runPrune()
            onEach()
            return .command(report)
        case .simulators(let confirmation):
            if let why = stop() { return .notStarted(why) }
            guard confirmation.isAllowed else {
                return .command(DockerSimulatorsModel.simulatorsReport(error: confirmation.blocker ?? "The delete is not allowed.", result: nil))
            }
            let report = await dockerSimulators.runDelete(confirmed: confirmation.devices, estimatedBytes: confirmation.estimatedBytes)
            onEach()
            return .command(report)
        }
    }

    // MARK: - After a run

    /// After the guard is released: the log and the free space are read again, the checkouts whose folders went are
    /// measured again, removed worktrees leave the rows (and the worktrees are scanned again when their part ran), and
    /// every screen whose part ran looks again. `rescanWorktrees`: a worktree part ran, here or in the same auto run.
    func finish(_ groups: [CleanAllReport.Group], rescanWorktrees: Bool) async {
        let ran = Set(groups.filter { !$0.notStarted }.map(\.part))
        guard !ran.isEmpty || rescanWorktrees else { return }
        let removed = groups.flatMap(\.removedWorktrees)
        let removedIDs = Set(removed.map(WorktreeRow.ID.init))
        worktrees.selection.subtract(removedIDs)
        let touched = groups.flatMap(\.cleanedCheckouts)
        let rescan = rescanWorktrees || ran.contains(.worktrees)
        if ran.contains(.projectFolders) {
            await projects.finishClean(of: touched) {
                await app.cleanupFinished(rescanWorktrees: rescan, touched: touched, removed: removed)
            }
        } else {
            await app.cleanupFinished(rescanWorktrees: rescan, touched: touched, removed: removed)
        }
        async let cachesLook: Void = ran.contains(.toolCaches) ? caches.refresh() : ()
        async let derivedDataLook: Void = ran.contains(.derivedData) ? derivedData.refresh() : ()
        async let dockerLook: Void = ran.contains(.docker) || ran.contains(.simulators) ? dockerSimulators.refresh() : ()
        _ = await (cachesLook, derivedDataLook, dockerLook)
    }
}
