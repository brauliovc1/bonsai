import CleanAppModel
import SwiftUI

/// The Xcode DerivedData screen: what the orphaned folders add up to as the headline with "Delete orphaned…", then
/// every folder of the root with its state and size on a card. Only orphaned folders (their project is gone) can be
/// selected and deleted; the rest is read-only with a one-line reason. A refused root is an error banner with no
/// delete button.
struct DerivedDataView: View {
    @Bindable var model: DerivedDataModel

    var body: some View {
        VStack(spacing: 0) {
            if let refusal = model.refusal {
                ProblemBanner(text: "The DerivedData folder is refused: \(refusal) Nothing can be deleted.")
            }
            header
            table
                .scrollContentBackground(.hidden)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .cardSurface(cornerRadius: 16)
                .padding(.horizontal, 16)
            statusBar
        }
        .gardenBackground()
        .navigationTitle("Xcode DerivedData")
        .toolbar { toolbar }
        .sheet(isPresented: $model.isShowingDeleteSheet, onDismiss: { model.dismissDelete() }) {
            DerivedDataDeleteSheet(model: model)
        }
        .task { await model.loadIfNeeded() }
    }

    private var header: some View {
        let orphans = model.orphanRows.count
        return PageHeader(
            title: orphans > 0 ? "\(DisplayText.bytes(model.orphanBytes)) to delete" : "Nothing orphaned",
            subtitle: orphans > 0
                ? "Build data of \(orphans == 1 ? "a project" : "\(orphans) projects") that no longer exist. Xcode rebuilds what it needs."
                : "Every folder here belongs to a project that is still on this Mac."
        ) {
            let selected = model.selectedOrphans.count
            Button {
                // Nothing selected: the button means every orphaned folder.
                Task { await model.beginDelete(selected > 0 ? nil : model.selectableIDs) }
            } label: {
                Label(selected > 0 ? "Delete \(selected) selected…" : "Delete all orphaned…", systemImage: "scissors")
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
            }
            .prominentButton()
            .controlSize(.large)
            .help(selected > 0 ? "Delete the selected orphaned folders (you confirm first)"
                : "Delete every orphaned folder (you confirm first)")
            .disabled(selected > 0 ? !model.canDelete
                : model.refusal != nil || model.orphanRows.isEmpty || model.app.isCleaningUp)
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 14)
    }

    private var table: some View {
        Table(model.rows, selection: $model.selection, sortOrder: $model.sortOrder) {
            TableColumn("Folder", value: \.name) { row in
                Text(row.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(row.id)
            }
            .width(min: 120, ideal: 190)
            TableColumn("Project", value: \.projectPath) { row in
                Text(row.projectPath.hasPrefix("/") ? TildePathText.short(URL(fileURLWithPath: row.projectPath)) : row.projectPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(row.projectPath)
            }
            .width(min: 120, ideal: 210)
            TableColumn("State") { row in
                DerivedDataStateCell(row: row)
                    .rowSelected(model.selection.contains(row.id))
            }
            .width(min: 200, ideal: 360)
            TableColumn("Size", value: \.sizeSortKey) { row in
                Text(row.sizeText).font(BonsaiFont.listNumber).monospacedDigit().frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 64, ideal: 78)
        }
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: DerivedDataRow.ID.self) { ids in
            let rows = model.rows.filter { ids.contains($0.id) }
            if !rows.isEmpty {
                Button("Reveal in Finder") { FolderActions.reveal(rows.map { URL(fileURLWithPath: $0.id, isDirectory: true) }) }
                Button(rows.count == 1 ? "Copy Path" : "Copy Paths") { FolderActions.copy(rows.map(\.id)) }
            }
            if rows.contains(where: \.isSelectable) {
                Divider()
                Button("Delete orphaned…") { Task { await model.beginDelete(ids) } }
                    .disabled(model.refusal != nil || model.app.isCleaningUp)
            }
        }
        .overlay {
            if model.report == nil {
                ProgressView("Reading DerivedData…")
            } else if model.rootMissing {
                EmptyState(
                    picture: .tidyTree, headline: "No DerivedData folder",
                    line: "\(model.root ?? "The folder") doesn't exist: Xcode hasn't built anything yet."
                )
            } else if model.allRows.isEmpty, model.refusal == nil {
                EmptyState(picture: .tidyTree, headline: "DerivedData is empty", line: "Xcode has no build data here.")
            }
        }
    }

    private var statusBar: some View {
        FloatingBar {
            if model.isScanning {
                ProgressView().controlSize(.small)
            }
            if let date = model.lastScanAt {
                Text("Scanned \(date, format: .relative(presentation: .named))")
            }
            if let root = model.root {
                Text(TildePathText.short(URL(fileURLWithPath: root)))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(root)
            }
            if !model.warnings.isEmpty {
                Text("\(model.warnings.count) \(model.warnings.count == 1 ? "warning" : "warnings")")
                    .help(model.warnings.joined(separator: "\n"))
            }
            Spacer()
            Text("\(model.orphanRows.count) orphaned, \(DisplayText.bytes(model.orphanBytes))")
            Text("of \(DisplayText.bytes(model.totalBytes))")
                .monospacedDigit()
                .padding(.trailing, 8)
        }
        .foregroundStyle(Palette.secondaryText)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem {
            Button { Task { await model.refresh() } } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .help("Scan again")
            .disabled(model.isScanning)
        }
    }
}

/// The State cell: a badge and the one line that says why the row is read-only (or deletable).
private struct DerivedDataStateCell: View {
    let row: DerivedDataRow

    var body: some View {
        HStack(spacing: 6) {
            Badge(text: row.stateText, tone: tone)
            Text(row.shortReason)
                .rowSecondaryText()
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .help(row.reason)
    }

    /// Green is what can be freed, as on every other screen: an orphan. A live project's folder stays, so it is grey.
    private var tone: StatusTone {
        switch row.tone {
        case .orphaned: .green
        case .live, .internalOrCache: .grey
        case .warning: .orange
        }
    }
}
