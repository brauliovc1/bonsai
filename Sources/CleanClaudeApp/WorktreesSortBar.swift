import CleanAppModel
import SwiftUI

/// The strip at the top of the Worktrees list: the filter (in the content, so it never drops into the toolbar's
/// overflow menu in a narrow window), what the shown worktrees add up to, sort and grouping, and the one primary
/// action: remove every shown worktree that can go (you confirm first; the selection keeps its own Remove… below).
struct WorktreesSortBar: View {
    @Bindable var model: WorktreesModel

    var body: some View {
        let removable = model.rows.filter(\.canRemove)
        let bytes = removable.compactMap(\.sizeBytes).reduce(0, +)
        HStack(spacing: 12) {
            Picker("Show", selection: $model.filter) {
                ForEach(WorktreesModel.Filter.allCases) { filter in
                    Text(model.title(filter)).tag(filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            .help("Worktrees that can be removed, those with local work that needs you, or all of them")
            // Shown whole or not at all: squeezed, it would be a lone "…".
            ViewThatFits(in: .horizontal) {
                summary(removable: removable.count, bytes: bytes)
                Color.clear.frame(width: 0, height: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(-1)
            Menu {
                Picker("Sort by", selection: $model.sortKey) {
                    ForEach(WorktreesModel.SortKey.allCases) { key in
                        Text(key.title).tag(key)
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Toggle("Group by repo", isOn: $model.groupsByRepo)
            } label: {
                Label(model.sortKey.title, systemImage: "arrow.up.arrow.down")
                    .labelStyle(.titleAndIcon)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Sort: size is largest first, last activity oldest first. Group by repo or one flat list.")
            if !removable.isEmpty {
                Button {
                    Task { await model.beginRemoval(Set(removable.map(\.id))) }
                } label: {
                    Text(removable.count == 1 ? "Remove 1…" : "Remove \(removable.count)…")
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.green)
                .disabled(model.app.isCleaningUp)
                .help("Remove the \(DisplayText.worktrees(removable.count)) shown that can go "
                    + "(\(DisplayText.bytes(bytes))); you confirm first. Branches are kept.")
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    /// "8 can go · 8.6 GB", or what the filter shows when nothing in it can go.
    @ViewBuilder
    private func summary(removable: Int, bytes: Int64) -> some View {
        if removable > 0 {
            (Text("\(removable) can go").fontWeight(.semibold) + Text(" · \(DisplayText.bytes(bytes))"))
                .monospacedDigit()
                .lineLimit(1)
        } else {
            Text(model.rows.isEmpty ? "" : "Nothing shown can be removed")
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
    }
}
