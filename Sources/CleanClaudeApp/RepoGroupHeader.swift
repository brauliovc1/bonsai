import CleanAppModel
import SwiftUI

/// A repo's header in the Worktrees list: the repo folder itself, never a row and never removable (PLAN §8.4).
/// "atlas  3 of 4 can go · 5.9 GB   repo folder 896 MB · last commit 8 weeks ago", with "Clean dependencies…" as a
/// quiet link when the folder has dependency or build folders, and "Remove 3" when the group has worktrees that can
/// go. The chevron collapses the group. What can go comes first; the repo folder's facts are quieter after it.
struct RepoGroupHeader: View {
    let model: WorktreesModel
    let group: WorktreeGroup
    /// Selected, the header's words take the selection's text colour (see `rowSelected(_:)`).
    @Environment(\.isRowSelected) private var isRowSelected

    var body: some View {
        let expanded = model.isExpanded(group.repoPath)
        let removable = group.removableRows
        HStack(spacing: 8) {
            Button { model.toggleExpanded(group.repoPath) } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .frame(width: 14, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .rowSecondaryText()
            .help(expanded ? "Hide this repo's worktrees" : "Show this repo's worktrees")
            .accessibilityLabel(expanded ? "Collapse \(group.name)" : "Expand \(group.name)")
            Image(systemName: "folder.fill")
                .rowSecondaryText()
            Text(group.name)
                .font(BonsaiFont.section)
                .lineLimit(1)
                .layoutPriority(2)
            canGoText(removable)
                .lineLimit(1)
                .layoutPriority(1)
            Text(folderFacts)
                .rowSecondaryText()
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            if let bytes = group.dependencyBytes {
                cleanDependenciesLink
                    .help("Delete the repo folder's dependency and build folders (\(DisplayText.bytes(bytes))); you confirm first.")
                    .disabled(model.app.isCleaningUp)
            }
            if !removable.isEmpty {
                Button("Remove \(removable.count)") { Task { await model.removeAll(in: group) } }
                    .glassButton()
                    .help(removeAllHelp(removable))
                    .disabled(model.app.isCleaningUp)
            }
        }
        .monospacedDigit()
        .controlSize(.small)
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .help("\(group.folderText)\n\(group.headerDetail)\n\(WorktreeStatusText.repoFolderSentence)")
    }

    /// "3 of 4 can go · 5.9 GB" (or "4 worktrees" when none can).
    private func canGoText(_ removable: [WorktreeRow]) -> Text {
        let shown = group.rows.count
        guard !removable.isEmpty else {
            return Text(DisplayText.worktrees(shown))
                .foregroundStyle(isRowSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.secondaryText))
        }
        let bytes = removable.compactMap(\.sizeBytes).reduce(0, +)
        let count = removable.count == shown ? "\(removable.count) can go" : "\(removable.count) of \(shown) can go"
        return Text("\(count) · \(DisplayText.bytes(bytes))").fontWeight(.medium)
            .foregroundStyle(isRowSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.jadeText))
    }

    /// A quiet link; on a selected header, underlined words in the selection's text colour (the link colour doesn't
    /// read on the accent).
    @ViewBuilder
    private var cleanDependenciesLink: some View {
        if isRowSelected {
            Button { Task { await model.cleanDependencies(of: group) } } label: {
                Text("Clean dependencies…").underline().lineLimit(1).fixedSize()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
        } else {
            Button("Clean dependencies…") { Task { await model.cleanDependencies(of: group) } }
                .buttonStyle(.link)
        }
    }

    /// "repo folder 896 MB · last commit 8 weeks ago".
    private var folderFacts: String {
        var parts: [String] = []
        if let main = group.main {
            parts.append(main.isMeasuringSize ? "repo folder measuring…" : "repo folder \(DisplayText.bytes(main.sizeBytes))")
            if let commit = main.lastCommit {
                parts.append("last commit \(DisplayText.timeAgo(commit.date, now: main.now))")
            }
        }
        return parts.joined(separator: " · ")
    }

    private func removeAllHelp(_ rows: [WorktreeRow]) -> String {
        let bytes = rows.compactMap(\.sizeBytes).reduce(0, +)
        let what = rows.count == 1 ? "the worktree" : "the \(rows.count) worktrees"
        return "Remove \(what) shown here that can be removed (\(DisplayText.bytes(bytes))); you confirm first. "
            + "The repo folder stays."
    }
}
