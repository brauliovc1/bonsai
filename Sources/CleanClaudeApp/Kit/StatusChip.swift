import CleanAppModel
import SwiftUI

/// A status with an optional SF Symbol: "Ready to remove", "3 unsaved changes", "Open in node" (PLAN §8.4). Sentence
/// case, never all caps. Exceptions get the soft capsule of their colour; "ready" (jade) is the common case, so it is
/// only words with a leaf (filled when auto clean will take it), and the rows that need you are the ones that stand out.
/// On a selected row the words without a capsule take the selection's text colour, and a capsule sits on an opaque
/// pill, so both read on the selection as they do on a card.
struct StatusChip: View {
    let words: StatusWords
    @Environment(\.isRowSelected) private var isRowSelected

    var body: some View {
        let quiet = words.tone == .green
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).imageScale(.small)
            }
            Text(words.text)
        }
        .font(.callout.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(quiet && isRowSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.color(words.tone)))
        .padding(.horizontal, quiet ? 0 : 9)
        .padding(.vertical, 3)
        .background {
            if !quiet {
                ZStack {
                    if isRowSelected { Capsule().fill(Palette.cardOpaque) }
                    Capsule().fill(Palette.tint(words.tone))
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    /// Ready wears a leaf; everything else keeps its own symbol.
    private var symbol: String? {
        guard words.tone == .green, let symbol = words.symbol else { return words.symbol }
        return symbol.hasSuffix(".fill") ? "leaf.fill" : "leaf"
    }
}

#Preview("Status chips") {
    VStack(alignment: .leading, spacing: 8) {
        StatusChip(words: StatusWords("Ready · auto clean", .green, symbol: "checkmark.circle.fill"))
        StatusChip(words: StatusWords("Ready to remove", .green, symbol: "checkmark.circle"))
        StatusChip(words: StatusWords("3 unsaved changes", .orange, symbol: "pencil.circle"))
        StatusChip(words: StatusWords("Open in node", .blue, symbol: "macwindow"))
        StatusChip(words: StatusWords("Locked", .grey, symbol: "lock"))
    }
    .padding()
}
