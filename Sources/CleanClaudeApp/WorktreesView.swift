import AppKit
import CleanAppModel
import CleanCore
import SwiftUI

/// The Worktrees screen (PLAN §8.4): the header with what the shown worktrees add up to and "Remove N…", the
/// "Can remove · Needs attention · All" filter with sort and grouping; search and More in the toolbar; the worktrees
/// grouped under their repo folder (each repo a card) or in one flat list; the details panel; a glass bar floating over
/// the bottom of the list with the selection's Remove… or the scan's state.
/// Keyboard: Delete opens the removal confirmation, Space shows or hides the details, ⌘R scans again.
struct WorktreesView: View {
    @Bindable var model: WorktreesModel
    let navigation: NavigationModel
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
            list
        }
        .gardenBackground()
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
        let selection = model.selection
        return List(selection: $model.selection) {
            if model.groupsByRepo {
                ForEach(model.groups) { group in
                    let expanded = model.isExpanded(group.repoPath)
                    let headerID = group.main?.id ?? WorktreeRow.ID(repoPath: group.repoPath, path: group.repoPath)
                    let headerSelected = selection.contains(headerID)
                    RepoGroupHeader(model: model, group: group)
                        .rowSelected(headerSelected)
                        .tag(headerID)
                        .listRowBackground(CardRowBackground(
                            top: true, bottom: !expanded || group.rows.isEmpty, selected: headerSelected
                        ))
                        .listRowSeparator(.hidden)
                    if expanded {
                        ForEach(group.rows) { row in
                            let selected = selection.contains(row.id)
                            WorktreeListRow(row: row, showsActivity: showsActivity, maxBytes: maxBytes)
                                .rowSelected(selected)
                                .tag(row.id)
                                .listRowBackground(CardRowBackground(
                                    top: false, bottom: row.id == group.rows.last?.id, selected: selected
                                ))
                                .listRowSeparator(.hidden)
                        }
                    }
                    // Air between the repos' cards.
                    Color.clear
                        .frame(height: 2)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityHidden(true)
                }
            } else {
                // One list across repos, each row with its repo's name.
                ForEach(model.flatRows) { row in
                    let selected = selection.contains(row.id)
                    WorktreeListRow(row: row, showsActivity: showsActivity, showsRepo: true, maxBytes: maxBytes)
                        .rowSelected(selected)
                        .tag(row.id)
                        .listRowBackground(CardRowBackground(
                            top: row.id == model.flatRows.first?.id, bottom: row.id == model.flatRows.last?.id,
                            selected: selected
                        ))
                        .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        // Lets the spacer rows between the cards be short.
        .environment(\.defaultMinListRowHeight, 2)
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
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if let text = model.selectionText {
            SelectionBar(text: text) {
                Button("Remove…") { Task { await model.removeSelection() } }
                    .prominentButton(tint: Palette.emberFill)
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
                EmptyState(
                    picture: .tidyTree, headline: "No worktrees", line: noWorktreesLine,
                    actionTitle: model.allRows.isEmpty ? "Find your code folders" : nil,
                    action: model.allRows.isEmpty ? { navigation.show(.overview) } : nil
                )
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
                picture: .tidyTree, headline: "Nothing to remove",
                line: "Every worktree has work in it or is in use. Needs attention lists the ones with local work.",
                actionTitle: "Show all"
            ) { model.filter = .all }
        case .needsAttention:
            EmptyState(
                picture: .tidyTree, headline: "Nothing needs your attention",
                line: "No worktree has local work that keeps it.", actionTitle: "Show all"
            ) { model.filter = .all }
        case .all:
            EmptyState(picture: .tidyTree, headline: "No worktrees", line: noWorktreesLine)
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

/// A list row's share of a card: the card's colour, rounded at the top of its first row and the bottom of its last,
/// inset from the list's edges. A selected row's share is the selection's colour, opaque and in the card's shape.
///
/// The list draws its own selection under this background, and the row's words turn white while the list has keyboard
/// focus. The translucent card over that selection read as a pale jade under white words (1.4:1), so a selected row
/// fills its share with the selection colour itself: the accent selection while the list has focus (the system marks
/// that row's background with increased prominence), the grey one while it doesn't. These are the system's own colours,
/// so where its selection shows past the card's rounded corners, it matches.
struct CardRowBackground: View {
    let top: Bool
    let bottom: Bool
    var selected = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: top ? 16 : 0, bottomLeadingRadius: bottom ? 16 : 0,
            bottomTrailingRadius: bottom ? 16 : 0, topTrailingRadius: top ? 16 : 0
        )
        .fill(fill)
        .padding(.horizontal, 10)
        .padding(.top, top ? 2 : 0)
        .padding(.bottom, bottom ? 2 : 0)
    }

    private var fill: Color {
        if prominence == .increased { return Color(nsColor: .selectedContentBackgroundColor) }
        if selected { return Color(nsColor: .unemphasizedSelectedContentBackgroundColor) }
        return reduceTransparency ? Palette.cardOpaque : Palette.card
    }
}
