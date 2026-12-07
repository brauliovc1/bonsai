import CleanAppModel
import SwiftUI

/// The top of the Worktrees screen: what the shown worktrees add up to as the headline ("8 can go", with the size and
/// that branches are kept under it) and the one primary action, remove every shown worktree that can go (you confirm
/// first; the selection keeps its own Remove… in the bar below). Under it the "Can remove · Needs attention · All"
/// filter, in the content so a narrow window never drops it into the toolbar's overflow menu, and sort and grouping.
struct WorktreesSortBar: View {
    @Bindable var model: WorktreesModel

    var body: some View {
        let removable = model.rows.filter(\.canRemove)
        let bytes = removable.compactMap(\.sizeBytes).reduce(0, +)
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: title(removable: removable.count), subtitle: subtitle(removable: removable.count, bytes: bytes)) {
                if !removable.isEmpty {
                    Button {
                        Task { await model.beginRemoval(Set(removable.map(\.id))) }
                    } label: {
                        Label(removable.count == 1 ? "Remove 1…" : "Remove \(removable.count)…", systemImage: "scissors")
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                    }
                    .prominentButton()
                    .controlSize(.large)
                    .disabled(model.app.isCleaningUp)
                    .help("Remove the \(DisplayText.worktrees(removable.count)) shown that can go "
                        + "(\(DisplayText.bytes(bytes))); you confirm first. Branches are kept.")
                }
            }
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
                Spacer(minLength: 8)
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
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    /// "8 can go", or what the filter shows when nothing in it can go.
    private func title(removable: Int) -> String {
        if removable > 0 { return "\(removable) can go" }
        guard !model.rows.isEmpty else { return "Worktrees" }
        switch model.filter {
        case .canRemove: return "Nothing to remove"
        case .needsAttention: return model.rows.count == 1 ? "1 needs you" : "\(model.rows.count) need you"
        case .all: return DisplayText.worktrees(model.rows.count).capitalizedFirst
        }
    }

    private func subtitle(removable: Int, bytes: Int64) -> String? {
        if removable > 0 {
            return "\(DisplayText.bytes(bytes)) in worktrees you're done with. Their branches are kept."
        }
        guard !model.rows.isEmpty else { return nil }
        switch model.filter {
        case .canRemove: return "Every worktree has work in it or is in use."
        case .needsAttention: return "Local work keeps these. Each one says what it needs."
        case .all: return "None of the worktrees shown can be removed right now."
        }
    }
}

extension String {
    /// "12 worktrees" → "12 worktrees"; "worktrees" → "Worktrees".
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
