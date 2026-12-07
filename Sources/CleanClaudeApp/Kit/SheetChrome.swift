import CleanAppModel
import SwiftUI

/// A sheet's title: the category's icon on a pad, the question in the display type, and one line under it.
struct SheetTitle: View {
    let systemImage: String
    var tone: StatusTone = .green
    let title: String
    var subtitle: String?

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            IconTile(systemImage: systemImage, tone: tone, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(BonsaiFont.sheetTitle)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The top of a cleanup's result. When something went: the neatly pruned tree with a few leaves falling from it, what
/// was done ("Removed 3 worktrees") and the space it freed, measured from the disk, counting up. When nothing went:
/// a warning and the summary. Under Reduce Motion nothing falls and the number is simply there.
struct ResultHeader: View {
    /// The report's summary: "Removed 2 worktrees, freed 20.0 MB. 1 was left alone."
    let summary: String
    let freedBytes: Int64?
    /// Something was removed, cleaned or deleted.
    let succeeded: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0
    @State private var fall: Date?

    var body: some View {
        let parts = Self.split(summary)
        HStack(alignment: .center, spacing: 18) {
            if succeeded {
                BonsaiTree(pads: OverviewCategory.allCases.map { .init(category: $0, bytes: 0) }, height: 92,
                           showsTags: false)
                    .overlay(alignment: .top) {
                        if let fall {
                            LeafFall(origin: CGPoint(x: 48, y: 22), spread: 30, start: fall)
                                .frame(width: 97, height: 150)
                        }
                    }
            } else {
                IconTile(systemImage: "exclamationmark.triangle.fill", tone: .orange, size: 46)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(parts.headline)
                    .font(BonsaiFont.sheetTitle)
                    .fixedSize(horizontal: false, vertical: true)
                if succeeded, let freedBytes, freedBytes > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        AnimatedBytes(bytes: shown)
                            .font(BonsaiFont.display(30))
                            .foregroundStyle(Palette.jadeText)
                        Text("freed, measured from the disk")
                            .foregroundStyle(Palette.secondaryText)
                    }
                } else if succeeded, freedBytes == 0 {
                    Text("The disk shows no change yet: files shared with other folders stay until their last copy goes.")
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let rest = parts.rest {
                    Text(rest)
                        .foregroundStyle(succeeded ? Palette.secondaryText : Palette.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(summary)
        .onAppear {
            let target = Double(freedBytes ?? 0)
            guard succeeded, !reduceMotion else {
                shown = target
                return
            }
            fall = Date()
            withAnimation(.easeOut(duration: 1.2).delay(0.15)) { shown = target }
        }
    }

    /// "Removed 2 worktrees, freed 20.0 MB. 1 was left alone." → ("Removed 2 worktrees", "1 was left alone.").
    static func split(_ summary: String) -> (headline: String, rest: String?) {
        let end = summary.range(of: ". ")
        var first = end.map { String(summary[..<$0.lowerBound]) } ?? summary
        let rest = end.map { String(summary[$0.upperBound...]).trimmingCharacters(in: .whitespaces) }
        if let freed = first.range(of: ", freed ") { first = String(first[..<freed.lowerBound]) }
        if first.hasSuffix(".") { first.removeLast() }
        return (first, rest?.isEmpty == false ? rest : nil)
    }
}

/// One item's result line: "Removed. Freed 1.2 GB (estimate 1.3 GB)." When the disk shows no change (files shared
/// with other folders stay until their last copy goes), it says so instead of "Freed 0 KB".
enum FreedText {
    static func line(_ verb: String, freed: Int64?, estimate: Int64?) -> String {
        let estimated = "estimate \(DisplayText.bytes(estimate))"
        guard let freed else { return "\(verb) (\(estimated))." }
        if freed == 0 { return "\(verb). The disk shows no change yet (\(estimated))." }
        return "\(verb). Freed \(DisplayText.bytes(freed)) (\(estimated))."
    }
}

/// A sheet's list item on a quiet surface, so a long list reads as separate things.
struct SheetItem<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}
