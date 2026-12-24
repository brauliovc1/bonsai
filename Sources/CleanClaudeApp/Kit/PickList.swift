import CleanAppModel
import SwiftUI

/// A list to pick from where nothing starts ticked, for things only their owner can judge (Docker's unnamed volumes,
/// Codex's old temporary folders): Select all or none, then a row each with its size.
struct PickList: View {
    struct Row: Identifiable {
        let id: String
        let title: String
        let detail: String
        /// Something to know before it goes, in orange.
        var note: String?
        let sizeText: String
        /// The tooltip: the full path or name.
        let help: String
    }

    let rows: [Row]
    let picked: Set<String>
    /// "3 ticked, 1.2 GB".
    let pickedText: String
    let isLocked: Bool
    let toggle: (String) -> Void
    let pickAll: () -> Void
    let pickNone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button("Select all", action: pickAll).disabled(isLocked || picked.count == rows.count)
                Button("Select none", action: pickNone).disabled(isLocked || picked.isEmpty)
                Spacer()
                Text(pickedText).foregroundStyle(Palette.secondaryText).monospacedDigit()
            }
            .font(.callout)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        line(row)
                    }
                }
                .padding(.horizontal, 12)
            }
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func line(_ row: Row) -> some View {
        Toggle(isOn: Binding(get: { picked.contains(row.id) }, set: { _ in toggle(row.id) })) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title).lineLimit(1).truncationMode(.middle)
                    Text(row.detail).font(.callout).foregroundStyle(Palette.secondaryText)
                    if let note = row.note {
                        Label(note, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(Palette.orange)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(row.sizeText).font(BonsaiFont.listNumber).monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
        .disabled(isLocked)
        .help(row.help)
        .padding(.vertical, 8)
    }
}
