import SwiftUI

/// The bar that floats over the bottom of a list: what is selected ("3 selected · 1.2 GB") or the scan's state on the
/// left, the action on the right, on glass so the list shows through as it scrolls.
struct SelectionBar<Actions: View>: View {
    let text: String
    @ViewBuilder var actions: Actions

    var body: some View {
        FloatingBar {
            Text(text)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            actions
        }
    }
}

/// A glass capsule pinned to the bottom of a screen, a little in from its edges.
struct FloatingBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 10) {
            content
        }
        .font(.callout)
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 40)
        .bonsaiGlass(in: Capsule())
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .padding(.top, 4)
    }
}

#Preview("Selection bar") {
    SelectionBar(text: "3 selected · 1.2 GB") {
        Button("Remove…") {}.prominentButton(tint: Palette.emberFill)
    }
    .frame(width: 600)
}
