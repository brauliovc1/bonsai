import AppKit
import CleanAppModel
import CleanCore
import SwiftUI

/// The Worktrees screen (PLAN §8.4): the strip above the list with the "Can remove · Needs attention · All" filter,
/// what the shown worktrees add up to, sort and grouping, and "Remove N…"; search and More in the toolbar; the
/// worktrees grouped under their repo folder or in one flat list; the details panel; the selection bar.
/// Keyboard: Delete opens the removal confirmation, Space shows or hides the details, ⌘R scans again.
struct WorktreesView: View {
    @Bindable var model: WorktreesModel
    @Environment(\.openSettings) private var openSettings
    /// False in a narrow window: the activity column goes first.
    @State private var showsActivity = true

    var body: some View {
        VStack(spacing: 0) {
            TestModeBanner(app: model.app)
            if let problem = model.app.problem {
                ProblemBanner(text: problem)
            }
            WorktreesSortBar(model: model)
            Divider()
            list
            Divider()
            bottomBar
        }
        // Measured outside the list and only when it crosses the line, so the list isn't reloaded from inside
        // its own layout.
        .onGeometryChange(for: Bool.self) { $0.size.width >= WorktreeColumns.activityMinimumListWidth } action: {
            showsActivity = $0
        }
        // Every screen keeps the same toolbar structure, title included: removing the title here alone moved the
        // sidebar when switching to this screen (11-09). At narrow widths the search field collapses and what
        // doesn't fit goes to the toolbar's overflow menu.
        .navigationTitle("Worktrees")
        .background {
            // ⌘R from anywhere on the screen, also when More sits in the overflow menu.
            Button("Refresh") { model.app.requestRefresh() }
                .keyboardShortcut("r")
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Repo, branch, folder or commit")
        .toolbar { WorktreesToolbar(model: model) }
        .inspector(isPresented: $model.isShowingDetails) {
            WorktreeDetailsView(model: model)
                .inspectorColumnWidth(min: 280, ideal: 320, max: 460)
        }
        .sheet(isPresented: $model.isShowingRemovalSheet, onDismiss: { model.dismissRemoval() }) {
            RemovalConfirmationSheet(model: model)
        }
        .sheet(isPresented: $model.isShowingRemoveAnywaySheet, onDismiss: { model.dismissRemoveAnyway() }) {
            RemoveAnywaySheet(model: model)
        }
        .sheet(isPresented: $model.isShowingLightCleanSheet, onDismiss: { model.dismissLightClean() }) {
            LightCleanSheet(model: model)
        }
        .sheet(isPresented: $model.isShowingPruneSheet, onDismiss: { model.dismissPrune() }) {
            PruneSheet(model: model)
        }
        .task(id: model.app.scanCount) { await model.computeDependenciesIfNeeded() }
    }

    private var list: some View {
        let maxBytes = model.rows.compactMap(\.sizeBytes).max()
        return List(selection: $model.selection) {
            if model.groupsByRepo {
                ForEach(model.groups) { group in
                    RepoGroupHeader(model: model, group: group)
                        .tag(group.main?.id ?? WorktreeRow.ID(repoPath: group.repoPath, path: group.repoPath))
                    if model.isExpanded(group.repoPath) {
                        ForEach(group.rows) { row in
                            WorktreeListRow(row: row, showsActivity: showsActivity, maxBytes: maxBytes)
                                .tag(row.id)
                        }
                    }
                }
            } else {
                // One list across repos, each row with its repo's name.
                ForEach(model.flatRows) { row in
                    WorktreeListRow(row: row, showsActivity: showsActivity, showsRepo: true, maxBytes: maxBytes)
                        .tag(row.id)
                }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand { Task { await model.removeSelection() } }
        .onKeyPress(.space) {
            model.isShowingDetails.toggle()
            return .handled
        }
        .contextMenu(forSelectionType: WorktreeRow.ID.self) { ids in
            WorktreeContextMenu(model: model, ids: ids)
        } primaryAction: { ids in
            // A double-click on a repo header opens or closes it; on worktrees, shows them in Finder.
            let repos = model.groups.filter { group in group.main.map { ids.contains($0.id) } ?? false }
            if !repos.isEmpty, ids.count == repos.count {
                for group in repos { model.toggleExpanded(group.repoPath) }
            } else {
                FolderActions.reveal(model.rows.filter { ids.contains($0.id) && $0.isOpenableFolder }.map(\.url))
            }
        }
        .overlay { emptyState }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if let text = model.selectionText {
            SelectionBar(text: text) {
                Button("Remove…") { Task { await model.removeSelection() } }
                    .disabled(!model.canRemoveSelection)
                    .help(model.removeDisabledReason ?? "Remove the selected worktrees (you confirm first)")
            }
        } else {
            ScanStatusBar(app: model.app, shown: model.rows.count, total: model.linkedRows.count)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.groups.isEmpty, !model.app.isScanning {
            if model.app.problem != nil {
                // The banner says why; "no folders to scan" here would contradict it.
                EmptyState(
                    systemImage: "exclamationmark.triangle", headline: "Bonsai can't scan right now",
                    line: "The banner above says why. Bonsai scans again once it's fixed, or press ⌘R."
                )
            } else if model.app.roots.isEmpty, model.app.lastScanAt != nil {
                EmptyState(
                    systemImage: "folder.badge.plus", headline: "Choose where your code lives",
                    line: "Bonsai looks for worktrees inside the folders you add in Settings.",
                    actionTitle: "Add a folder…"
                ) {
                    openSettings()
                    NSApp.activate()
                }
            } else if model.linkedRows.isEmpty {
                EmptyState(systemImage: "arrow.triangle.branch", headline: "No worktrees", line: noWorktreesLine)
            } else if !model.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: model.searchText)
            } else {
                filterEmptyState
            }
        }
    }

    @ViewBuilder
    private var filterEmptyState: some View {
        switch model.filter {
        case .canRemove:
            EmptyState(
                systemImage: "checkmark.circle", headline: "Nothing to remove",
                line: "Every worktree has work in it or is in use. Needs attention lists the ones with local work.",
                actionTitle: "Show all"
            ) { model.filter = .all }
        case .needsAttention:
            EmptyState(
                systemImage: "checkmark.circle", headline: "Nothing needs your attention",
                line: "No worktree has local work that keeps it.", actionTitle: "Show all"
            ) { model.filter = .all }
        case .all:
            EmptyState(systemImage: "arrow.triangle.branch", headline: "No worktrees", line: noWorktreesLine)
        }
    }

    private var noWorktreesLine: String {
        let roots = model.app.roots.map(\.path).joined(separator: ", ")
        if model.allRows.isEmpty {
            return roots.isEmpty ? "There are no folders to scan. Add one in Settings." : "No git repos under \(roots)."
        }
        return "These repos have no worktrees besides their repo folders."
    }
}
