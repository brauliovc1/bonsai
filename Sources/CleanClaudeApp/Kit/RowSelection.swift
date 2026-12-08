import SwiftUI

/// Whether the row a view sits in is selected. Lists and tables set it on their selected rows' content with
/// `rowSelected(_:)`; the views below read it so their words stay readable on the selection. The system draws the
/// selection in its own colours: its accent fill with white text while the list has keyboard focus, a grey fill with
/// the label colour while it doesn't. The system turns the hierarchical styles (`.primary`, `.secondary`) white on the
/// accent; palette colours stay as they are, so a selected row draws its words in `.primary` instead and keeps its
/// chips and badges on an opaque pill.
private struct RowSelectedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isRowSelected: Bool {
        get { self[RowSelectedKey.self] }
        set { self[RowSelectedKey.self] = newValue }
    }
}

extension View {
    /// Marks this row content as selected, or not.
    func rowSelected(_ selected: Bool) -> some View {
        environment(\.isRowSelected, selected)
    }

    /// Quieter words in a row: the palette's secondary text, which clears 4.5:1 on a card, or the selection's own
    /// text colour on a selected row (the system's secondary text on the focused selection is under 4.5:1).
    func rowSecondaryText() -> some View {
        modifier(RowSecondaryText())
    }
}

private struct RowSecondaryText: ViewModifier {
    @Environment(\.isRowSelected) private var isRowSelected

    func body(content: Content) -> some View {
        content.foregroundStyle(isRowSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.secondaryText))
    }
}
