import CleanAppModel
import CleanCore
import SwiftUI

/// The Project folders screen: what the idle projects' folders add up to as the headline, with "Select all idle" and
/// "Clean selected…"; the filter (idle at least the threshold, or all); every checkout's light-clean folders
/// (node_modules, .next, build…) grouped by repo in a table on a card. Claude and Cursor worktrees are only counted in
/// the bar at the bottom.
struct ProjectsView: View {
    @Bindable var model: ProjectsModel
    let navigation: NavigationModel

    var body: some View {
        VStack(spacing: 0) {
            TestModeBanner(app: model.app)
            if let problem = model.app.problem {
                ProblemBanner(text: problem)
            }
            header
            table
                .scrollContentBackground(.hidden)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .cardSurface(cornerRadius: 16)
                .padding(.horizontal, 16)
            ProjectsFooter(model: model) { navigation.show(.worktrees) }
        }
        .gardenBackground()
        .navigationTitle("Project folders")
        .toolbar { toolbar }
        .sheet(isPresented: $model.isShowingCleanSheet, onDismiss: { model.dismissClean() }) {
            ProjectsCleanSheet(model: model)
        }
        .task { await model.loadIfNeeded() }
    }

    private var header: some View {
        let idle = model.idleTotal
        return VStack(alignment: .leading, spacing: 14) {
            PageHeader(
                title: idle.count > 0 ? "\(DisplayText.bytes(idle.bytes)) to clean" : "Nothing idle to clean",
                subtitle: idle.count > 0
                    ? "Dependency and build folders of \(DisplayText.projects(idle.count)) idle \(model.threshold)+ days. Reinstall anytime."
                    : "No project with folders to delete has been idle \(model.threshold) days or more."
            ) {
                HStack(spacing: 10) {
                    Button("Select all idle") { model.selectAllIdle() }
                        .glassButton()
                        .help("Select every project ready to clean: idle \(model.threshold)+ days, nothing running inside, "
                            + "not a worktree that can be removed whole")
                        .disabled(idle.count == 0)
                    let selected = model.selectedRows.count
                    Button {
                        // Nothing selected: the button means every project ready to clean, as "Select all idle" picks.
                        if selected == 0 { model.selectAllIdle() }
                        Task { await model.beginClean() }
                    } label: {
                        Label(selected > 0 ? "Clean \(selected) selected…" : "Clean all idle…", systemImage: "scissors")
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                    }
                    .prominentButton()
                    .help(selected > 0
                        ? "Delete the selected projects' dependency and build folders (you confirm first)"
                        : "Delete the dependency and build folders of every project ready to clean (you confirm first)")
                    .disabled(selected > 0 ? !model.canClean : idle.count == 0 || model.app.isCleaningUp)
                }
                .controlSize(.large)
            }
            Picker("Show", selection: $model.filter) {
                ForEach(ProjectsModel.Filter.allCases) { filter in
                    Text(model.filterTitle(filter)).tag(filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            .help("Projects idle at least the threshold in Settings, or all of them")
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var table: some View {
        Table(of: ProjectTableItem.self, selection: tableSelection, sortOrder: $model.sortOrder) {
            TableColumn("Project", value: \ProjectTableItem.nameSortKey) { item in
                ProjectNameCell(item: item, isExpanded: isExpanded(item)) { toggle(item) }
                    .rowSelected(isSelected(item))
            }
            .width(min: 140, ideal: 220)
            TableColumn("Idle", value: \ProjectTableItem.idleSortKey) { item in
                if let row = item.row {
                    Text(row.idleText).monospacedDigit().frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .width(min: 44, ideal: 56)
            TableColumn("Folders", value: \ProjectTableItem.foldersText) { item in
                if let row = item.row {
                    Text(row.foldersText).lineLimit(1).truncationMode(.tail).help(row.foldersHelp)
                }
            }
            .width(min: 100, ideal: 180)
            TableColumn("Size", value: \ProjectTableItem.sizeSortKey) { item in
                ProjectSizeCell(item: item)
            }
            .width(min: 60, ideal: 78)
            TableColumn("Status", value: \ProjectTableItem.statusSortKey) { item in
                if let row = item.row { ProjectStatusCell(row: row).rowSelected(isSelected(item)) }
            }
            .width(min: 120, ideal: 300)
        } rows: {
            ForEach(model.tableItems) { item in
                TableRow(item)
            }
        }
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: ProjectTableItem.ID.self) { ids in
            contextMenu(for: rowIDs(ids))
        } primaryAction: { ids in
            let rows = rows(rowIDs(ids))
            if rows.isEmpty {
                for case .group(let repoPath) in ids { model.toggleExpanded(repoPath) }
            } else {
                FolderActions.reveal(rows.map(\.url))
            }
        }
        .overlay { emptyState }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.report == nil {
            if model.isScanning || model.app.isScanning {
                ProgressView(ProjectsFooter.progressText(model))
            }
        } else if model.allRows.isEmpty {
            // No repo at all under the scan roots: the Overview offers the folders on this Mac that hold some.
            let noRepos = model.app.scan?.repos.isEmpty ?? false
            EmptyState(
                picture: .tidyTree, headline: "No project folders",
                line: noRepos
                    ? "There are no git repos in the folders Bonsai scans."
                    : "No checkout under the scan roots has node_modules, build output or other folders that light "
                        + "clean can delete.",
                actionTitle: noRepos ? "Find your code folders" : nil,
                action: noRepos ? { navigation.show(.overview) } : nil
            )
        } else if model.rows.isEmpty {
            EmptyState(
                picture: .tidyTree, headline: "Nothing idle",
                line: "No project with folders to delete has been idle \(model.threshold) days or more. "
                    + "All shows the other \(DisplayText.projects(model.allRows.count)).",
                actionTitle: "Show all"
            ) { model.filter = .all }
        }
    }

    /// The table selects rows and group headers; the model keeps only the rows.
    private var tableSelection: Binding<Set<ProjectTableItem.ID>> {
        Binding(
            get: { Set(model.selection.map { ProjectTableItem.ID.project($0) }) },
            set: { model.selection = rowIDs($0) }
        )
    }

    private func isExpanded(_ item: ProjectTableItem) -> Bool {
        if case .group(let group) = item { return model.isExpanded(group.repoPath) }
        return true
    }

    /// A project row the table shows selected; its cells' words and badges then read on the selection.
    private func isSelected(_ item: ProjectTableItem) -> Bool {
        if case .project(let row) = item { return model.selection.contains(row.id) }
        return false
    }

    private func toggle(_ item: ProjectTableItem) {
        if case .group(let group) = item { model.toggleExpanded(group.repoPath) }
    }

    private func rowIDs(_ ids: Set<ProjectTableItem.ID>) -> Set<ProjectRow.ID> {
        Set(ids.compactMap { id in
            if case .project(let rowID) = id { return rowID }
            return nil
        })
    }

    private func rows(_ ids: Set<ProjectRow.ID>) -> [ProjectRow] {
        model.rows.filter { ids.contains($0.id) }
    }

    @ViewBuilder
    private func contextMenu(for ids: Set<ProjectRow.ID>) -> some View {
        let rows = rows(ids)
        if !rows.isEmpty {
            Button("Reveal in Finder") { FolderActions.reveal(rows.map(\.url)) }
            Button("Open in Terminal") { FolderActions.openInTerminal(rows.map(\.url)) }
            Button(rows.count == 1 ? "Copy Path" : "Copy Paths") { FolderActions.copy(rows.map(\.path)) }
            Divider()
            Button("Clean…") { Task { await model.beginClean(ids) } }
                .disabled(model.app.isCleaningUp || model.isCleaning)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem {
            Button { Task { await model.refreshAll() } } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .help("Scan the worktrees and measure the project folders again")
            .disabled(model.isScanning || model.app.isScanning)
        }
    }
}
