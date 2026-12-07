import SwiftUI

/// One category on the Overview as a row: its icon on a pad, its name, what the space is with the reason it is safe,
/// the size in the display type, and a chevron. The whole row opens the screen; hovering lifts it a little.
struct CategoryRow: View {
    let systemImage: String
    let title: String
    let detail: String
    let safety: String
    let sizeText: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                IconTile(systemImage: systemImage, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    HStack(spacing: 10) {
                        Text(detail)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Label(safety, systemImage: "leaf.fill")
                            .labelStyle(SafetyLabelStyle())
                    }
                    .font(.callout)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(sizeText)
                    .font(BonsaiFont.rowNumber)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .offset(x: hovering ? 2 : 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
            .background(hovering ? Palette.surface : .clear)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.15)) { hovering = inside }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(sizeText). \(detail). \(safety).")
        .accessibilityAddTraits(.isButton)
    }
}

/// "🍃 Branches kept": the reason a category is safe, in jade and small.
private struct SafetyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Palette.jadeText)
        .lineLimit(1)
        .fixedSize()
    }
}

#Preview("Category row") {
    CategoryRow(
        systemImage: "arrow.triangle.branch", title: "Worktrees", detail: "8 worktrees you can remove",
        safety: "Branches kept", sizeText: "8.6 GB"
    ) {}
    .frame(width: 760)
}
