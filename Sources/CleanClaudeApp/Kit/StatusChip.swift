import CleanAppModel
import SwiftUI

/// A status with an optional SF Symbol: "Ready to remove", "3 unsaved changes", "Open in node" (PLAN §8.4). Sentence
/// case, never all caps. Exceptions get the soft capsule of their colour; "ready" (green) is the common case, so it
/// is only coloured words with their check, and the rows that need you are the ones that stand out.
struct StatusChip: View {
    let words: StatusWords

    var body: some View {
        let quiet = words.tone == .green
        HStack(spacing: 4) {
            if let symbol = words.symbol {
                Image(systemName: symbol).imageScale(.small)
            }
            Text(words.text)
        }
        .font(.callout.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(Palette.color(words.tone))
        .padding(.horizontal, quiet ? 0 : 8)
        .padding(.vertical, 3)
        .background(quiet ? Color.clear : Palette.tint(words.tone), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .combine)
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
