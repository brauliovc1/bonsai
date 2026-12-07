import SwiftUI

/// One category on the Overview as a row: its green swatch (its segment in the bar), icon, name, what the space is
/// with the reason it is safe, the size with its share of the total, and a chevron. The whole row opens the screen.
struct CategoryRow: View {
    let systemImage: String
    let title: String
    let detail: String
    let safety: String
    let sizeText: String
    let share: Double
    let swatch: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(alignment: .bottomTrailing) {
                        Circle().fill(swatch).frame(width: 9, height: 9)
                            .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                            .offset(x: 3, y: 3)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    HStack(spacing: 8) {
                        Text(detail)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Label(safety, systemImage: "checkmark.shield")
                            .labelStyle(SafetyLabelStyle())
                    }
                    .font(.callout)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(sizeText)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    ShareBar(share: share, color: swatch)
                        .frame(width: 84, height: 4)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
            .background(hovering ? Color.primary.opacity(0.04) : .clear)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(sizeText). \(detail). \(safety).")
        .accessibilityAddTraits(.isButton)
    }
}

/// The share of the total as a thin bar, so the biggest wins stand out at a glance.
private struct ShareBar: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                Capsule().fill(color).frame(width: max(proxy.size.width * min(max(share, 0), 1), 3))
            }
        }
    }
}

/// "✓ Branches kept": the reason a category is safe, quiet and small.
private struct SafetyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(Palette.color(.green))
        .padding(.horizontal, 6)
        .padding(.vertical, 1.5)
        .background(Palette.tint(.green), in: Capsule())
        .lineLimit(1)
        .fixedSize()
    }
}

#Preview("Category row") {
    CategoryRow(
        systemImage: "arrow.triangle.branch", title: "Worktrees", detail: "8 worktrees you can remove",
        safety: "Branches kept", sizeText: "8.6 GB", share: 0.32, swatch: Palette.moss(1)
    ) {}
    .frame(width: 760)
}
