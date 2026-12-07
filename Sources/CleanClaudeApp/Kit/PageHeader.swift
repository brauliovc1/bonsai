import SwiftUI

/// The top of a screen: what the screen can free (or what it is) as a headline in the display type, one line under it,
/// and the screen's primary action on the right.
struct PageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(BonsaiFont.pageTitle)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let subtitle {
                    // Shown whole or not at all: cut short, it would say something else.
                    ViewThatFits(in: .horizontal) {
                        Text(subtitle)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(-1)
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

#Preview("Page header") {
    PageHeader(title: "8 can go", subtitle: "8.6 GB in finished worktrees. Their branches are kept.") {
        Button("Remove 8…") {}.prominentButton()
    }
    .padding()
    .frame(width: 760)
}
