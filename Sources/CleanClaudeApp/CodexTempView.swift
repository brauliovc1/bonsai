import AppKit
import CleanAppModel
import CleanCore
import SwiftUI

/// The Codex usage screen's card for old temporary folders: how many, how big, and the button to pick from them.
struct CodexTempCard: View {
    @Bindable var model: CodexTempModel

    var body: some View {
        SectionCard(systemImage: "clock.arrow.circlepath", title: "Old temporary folders",
                    tone: model.folders.isEmpty ? .grey : .green) {
            if let title = model.title {
                Text(title).font(BonsaiFont.rowNumber).monospacedDigit()
            }
            Text(model.detail).foregroundStyle(Palette.secondaryText).fixedSize(horizontal: false, vertical: true)
            if let text = model.leftAloneText {
                Text(text).font(.callout).foregroundStyle(Palette.secondaryText)
            }
            if !model.folders.isEmpty {
                Button("Choose folders…") { model.begin() }.glassButton().padding(.top, 4)
            }
        }
        .task { await model.loadIfNeeded() }
        .sheet(isPresented: $model.isShowingSheet, onDismiss: { model.dismiss() }) { CodexTempSheet(model: model) }
    }
}

/// Picks which old temporary folders go to the Trash. Nothing starts ticked.
private struct CodexTempSheet: View {
    let model: CodexTempModel

    var body: some View {
        Group {
            if let report = model.report { result(report) } else { pick }
        }
        .padding(20)
        .frame(width: 600)
        .frame(minHeight: 340, idealHeight: 520, maxHeight: 700)
        .interactiveDismissDisabled(model.isMoving)
    }

    private var pick: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetTitle(
                systemImage: "clock.arrow.circlepath", title: "Which folders can go?",
                subtitle: "Codex's tasks made these and nothing in them has changed for \(CodexTempCleaner.idleDays) days. "
                    + "Look inside first if you might want a report or a note."
            )
            PickList(
                rows: model.folders.map { folder in
                    .init(
                        id: folder.id, title: folder.name, detail: model.ageText(folder),
                        note: folder.holdsGitRepo ? "Has a git repo inside, so it may hold work you want." : nil,
                        sizeText: DisplayText.bytes(folder.bytes), help: folder.path
                    )
                },
                picked: model.picked,
                pickedText: model.picked.isEmpty
                    ? "None ticked" : "\(model.picked.count) ticked, \(DisplayText.bytes(model.pickedBytes))",
                isLocked: model.isMoving, toggle: model.toggle, pickAll: model.pickAll, pickNone: model.pickNone
            )
            HStack {
                Button("Show in Finder") { reveal(model.folders.filter { model.picked.contains($0.id) }.map(\.path)) }
                    .disabled(model.picked.isEmpty)
                    .help("Look at the ticked folders in Finder")
                if model.isMoving {
                    ProgressView().controlSize(.small)
                    Text("Moving \(min(model.done + 1, model.picked.count)) of \(model.picked.count)…")
                        .foregroundStyle(Palette.secondaryText)
                }
                Spacer()
                Button("Cancel", role: .cancel) { model.dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.isMoving)
                // Deliberately not the default button: Return never moves anything.
                Button(model.confirmTitle) { Task { await model.movePicked() } }
                    .prominentButton()
                    .disabled(!model.canMove)
                    .help("You can put them back from the Trash until you empty it")
            }
        }
    }

    private func result(_ report: CodexTempModel.Report) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ResultHeader(summary: report.summary, freedBytes: nil, succeeded: report.succeeded)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.problems, id: \.self) { Text($0).foregroundStyle(Palette.orange) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                if !report.trashed.isEmpty {
                    Button("Show in Trash") { reveal(report.trashed.map(\.path)) }
                }
                Spacer()
                Button("Done") { model.dismiss() }.prominentButton().keyboardShortcut(.defaultAction)
            }
        }
    }

    private func reveal(_ paths: [String]) {
        NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
    }
}
