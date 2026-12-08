import CleanAppModel
import CleanCore
import SwiftUI

/// One worktree in the list (PLAN §8.4): its kind icon, two lines (branch or name; the folder inside the repo or
/// with "~", cut in the middle), last activity, size and status chip with its notes. The activity column is the
/// first to go in a narrow window. In the flat list (no repo headers) the second line starts with the repo's name.
struct WorktreeListRow: View {
    let row: WorktreeRow
    let showsActivity: Bool
    var showsRepo = false
    /// The largest size in the list: each row draws its size as a share of it, so the biggest wins stand out.
    var maxBytes: Int64?

    var body: some View {
        HStack(spacing: 10) {
            KindIcon(kind: row.kind)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.branchText)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                (showsRepo ? Text("\(Text(row.repoName).fontWeight(.semibold)) · \(row.locationText)") : Text(row.locationText))
                    .font(.caption)
                    .rowSecondaryText()
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(row.path)
            if showsActivity {
                Text(row.activityText)
                    .rowSecondaryText()
                    .lineLimit(1)
                    .frame(width: WorktreeColumns.activity, alignment: .trailing)
            }
            VStack(alignment: .trailing, spacing: 5) {
                SizeText(bytes: row.sizeBytes, isMeasuring: row.isMeasuringSize)
                    .font(BonsaiFont.listNumber)
                if let share {
                    SizeShareBar(share: share, tone: row.canRemove ? .green : .grey)
                        .frame(width: 56, height: 4)
                }
            }
            .frame(width: WorktreeColumns.size, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                StatusChip(words: row.chip)
                if let notes = row.notesText {
                    Text(notes)
                        .font(.caption)
                        .rowSecondaryText()
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: WorktreeColumns.status, alignment: .leading)
            .help(row.reasonsHelp)
        }
        .padding(.leading, showsRepo ? 8 : WorktreeColumns.indent)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
    }

    private var share: Double? {
        guard let bytes = row.sizeBytes, let maxBytes, maxBytes > 0, !row.isMeasuringSize else { return nil }
        return Double(bytes) / Double(maxBytes)
    }
}

/// A size as a thin bar of the largest one: green when the worktree can go, grey when it stays. On a selected row it
/// takes the selection's text colour, so it stays visible on the accent.
struct SizeShareBar: View {
    let share: Double
    let tone: StatusTone
    @Environment(\.isRowSelected) private var isRowSelected

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .trailing) {
                Capsule().fill(isRowSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Palette.track))
                Capsule().fill(isRowSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(tone == .green ? Palette.leaf : Palette.slate))
                    .frame(width: max(proxy.size.width * min(max(share, 0), 1), 3))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The widths the rows and their headers share, and the narrowest list that still shows the activity column.
enum WorktreeColumns {
    static let indent: CGFloat = 22
    static let activity: CGFloat = 96
    static let size: CGFloat = 86
    static let status: CGFloat = 200
    static let activityMinimumListWidth: CGFloat = 700
}

/// The worktree's kind as an icon: Claude's sparkle, Cursor's pointer, a plain branch; its name on hover. On a selected
/// row it takes the selection's text colour.
struct KindIcon: View {
    let kind: WorktreeKind
    @Environment(\.isRowSelected) private var isRowSelected

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 20)
            .help(name)
            .accessibilityLabel(name)
    }

    private var color: AnyShapeStyle {
        if isRowSelected { return AnyShapeStyle(.primary) }
        return AnyShapeStyle(kind == .claude ? Palette.orange : Palette.secondaryText)
    }

    private var symbol: String {
        switch kind {
        case .main: "folder.fill"
        case .claude: "sparkle"
        case .cursor: "cursorarrow.rays"
        case .sibling, .other: "arrow.triangle.branch"
        }
    }

    private var name: String {
        switch kind {
        case .main: "The repo folder"
        case .claude: "Claude worktree"
        case .cursor: "Cursor worktree"
        case .sibling: "Worktree next to the repo"
        case .other: "Worktree"
        }
    }
}
