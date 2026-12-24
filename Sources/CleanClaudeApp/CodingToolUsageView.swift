import CleanAppModel
import SwiftUI

/// The Codex usage and Cursor usage screens. Read-only, like Claude usage: they show where the tool's own data takes
/// space and where each part can be cleaned (in the tool, or in Bonsai's Tool caches and Worktrees screens). The total is
/// the headline; the parts are tiles, the largest items a card (each with its part and its share as a bar), and where to
/// clean each part another card. Codex's screen also has the card for its old temporary folders (`CodexTempCard`).
struct CodingToolUsageView: View {
    let model: CodingToolUsageModel
    var tempFolders: CodexTempModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: model.title, subtitle: model.subtitle)
                if !model.hasNoData {
                    Label(model.note, systemImage: "info.circle")
                        .foregroundStyle(Palette.secondaryText)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.tint(.blue), in: RoundedRectangle(cornerRadius: 14))
                }
                if model.report == nil {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Measuring \(model.name)'s folders…").foregroundStyle(Palette.secondaryText)
                    }
                } else if model.hasNoData {
                    EmptyState(
                        systemImage: model.section.systemImage,
                        headline: "No \(model.name) data on this Mac",
                        line: "Bonsai looked in \(model.foldersText)."
                    )
                    .frame(maxWidth: .infinity)
                } else {
                    tiles
                    if let tempFolders { CodexTempCard(model: tempFolders) }
                    largest
                    whereToClean
                }
                ForEach(model.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(Palette.orange)
                }
                HStack(spacing: 10) {
                    if model.isScanning {
                        ProgressView().controlSize(.small)
                    }
                    if let date = model.lastScanAt {
                        Text("Scanned \(date, format: .relative(presentation: .named))").foregroundStyle(Palette.secondaryText)
                    }
                }
                .font(.callout)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .gardenBackground()
        .navigationTitle(model.section.title)
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await model.refresh() }
                    if let tempFolders { Task { await tempFolders.refresh() } }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Measure again")
                .disabled(model.isScanning)
            }
        }
        .task(id: model.tool) { if model.report == nil { await model.refresh() } }
    }

    /// The parts in one card, at most three to a row when there are more than four, so their words keep their room.
    private var tiles: some View {
        let tiles = model.tiles
        let perRow = tiles.count > 4 ? 3 : max(tiles.count, 1)
        let rows = stride(from: 0, to: tiles.count, by: perRow).map { Array(tiles[$0..<min($0 + perRow, tiles.count)]) }
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 {
                    Divider().padding(.horizontal, 16)
                }
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { column, tile in
                        if column > 0 {
                            Divider().padding(.vertical, 6)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tile.sizeText).font(BonsaiFont.rowNumber).monospacedDigit()
                            Text(tile.title).font(.callout.weight(.medium))
                            Text(tile.detail ?? " ").font(.caption).foregroundStyle(Palette.secondaryText)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                    }
                    // A short last row keeps its tiles under the columns above.
                    ForEach(row.count..<perRow, id: \.self) { _ in
                        Divider().padding(.vertical, 6).hidden()
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                .padding(.vertical, 14)
            }
        }
        .cardSurface()
    }

    private var largest: some View {
        let largest = Double(model.itemRows.map(\.bytes).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Largest items").font(BonsaiFont.section)
            if model.itemRows.isEmpty {
                Text("Nothing measured in \(model.name)'s folders.").foregroundStyle(Palette.secondaryText)
            }
            ForEach(model.itemRows) { row in
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(row.title)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(row.item.path)
                            Badge(text: row.partTitle, tone: .grey)
                        }
                        Text(row.folderText)
                            .font(.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        GeometryReader { proxy in
                            Capsule().fill(Palette.moss(1))
                                .frame(width: max(proxy.size.width * Double(row.bytes) / max(largest, 1), 4))
                        }
                        .frame(height: 4)
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(row.sizeText).font(BonsaiFont.listNumber).monospacedDigit()
                        .frame(width: 80, alignment: .trailing)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(18)
        .cardSurface()
    }

    private var whereToClean: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where to clean each part").font(BonsaiFont.section)
            ForEach(model.tiles) { tile in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tile.title).font(.callout.weight(.medium))
                    Text(tile.whereToClean)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}
