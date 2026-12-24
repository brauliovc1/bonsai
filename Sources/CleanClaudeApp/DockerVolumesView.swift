import CleanAppModel
import CleanCore
import SwiftUI

/// The Docker screen's card for unnamed volumes no container uses. `blocker`: why Bonsai doesn't change this Docker.
struct DockerVolumesCard: View {
    @Bindable var model: DockerVolumesModel
    let blocker: String?

    var body: some View {
        SectionCard(systemImage: "cylinder.split.1x2", title: "Unnamed volumes",
                    tone: model.volumes?.isEmpty == false ? .orange : .grey) {
            if let title = model.title {
                Text(title).font(BonsaiFont.rowNumber).monospacedDigit()
            }
            Text(model.detail).foregroundStyle(Palette.secondaryText).fixedSize(horizontal: false, vertical: true)
            if model.volumes?.isEmpty == false {
                Button("Choose volumes…") { Task { await model.begin() } }
                    .glassButton()
                    .disabled(blocker != nil)
                    .help(blocker ?? "See each one's age and size, and pick what can go")
                    .padding(.top, 4)
            }
        }
        .task { await model.loadIfNeeded() }
        .sheet(isPresented: $model.isShowingSheet, onDismiss: { model.dismiss() }) { DockerVolumesSheet(model: model) }
    }
}

/// Picks which unnamed volumes are deleted. Nothing starts ticked, and deleting asks once more: it can't be undone.
private struct DockerVolumesSheet: View {
    let model: DockerVolumesModel
    @State private var isAsking = false

    var body: some View {
        Group {
            if let report = model.report { result(report) } else { pick }
        }
        .padding(20)
        .frame(width: 600)
        .frame(minHeight: 340, idealHeight: 560, maxHeight: 740)
        .interactiveDismissDisabled(model.isDeleting)
    }

    private var pick: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetTitle(
                systemImage: "cylinder.split.1x2", tone: .orange, title: "Which volumes can go?",
                subtitle: "No container uses these, but any of them can hold a database. Volumes with a name, like "
                    + "myapp_postgres, are never listed here."
            )
            if model.isMeasuring {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Docker is measuring them. That can take a minute or two; you can pick meanwhile.")
                }
                .foregroundStyle(Palette.secondaryText)
            }
            if let problem = model.problem ?? model.sizeProblem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.orange)
            }
            PickList(
                rows: (model.volumes ?? []).map { volume in
                    .init(
                        id: volume.id, title: volume.shortName, detail: model.ageText(volume),
                        sizeText: DisplayText.bytes(volume.bytes), help: volume.name
                    )
                },
                picked: model.picked, pickedText: model.pickedText,
                isLocked: model.isDeleting, toggle: model.toggle, pickAll: model.pickAll, pickNone: model.pickNone
            )
            HStack {
                if model.isDeleting {
                    ProgressView().controlSize(.small)
                    Text("Deleting…").foregroundStyle(Palette.secondaryText)
                }
                Spacer()
                Button("Cancel", role: .cancel) { model.dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.isDeleting)
                // Deliberately not the default button: Return never deletes anything.
                Button(model.confirmTitle + (model.picked.isEmpty ? "" : "…"), role: .destructive) { isAsking = true }
                    .prominentButton(tint: Palette.emberFill)
                    .disabled(!model.canDelete)
            }
        }
        .confirmationDialog("\(model.confirmTitle)?", isPresented: $isAsking) {
            Button(model.confirmTitle, role: .destructive) { Task { await model.deletePicked() } }
        } message: {
            Text("Whatever is in \(model.picked.count == 1 ? "it" : "them"), a database included, is gone for good.")
        }
    }

    private func result(_ report: DockerVolumesModel.Report) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ResultHeader(summary: report.summary, freedBytes: nil, succeeded: report.succeeded)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(report.problems.enumerated()), id: \.offset) { _, line in
                        Text(line).foregroundStyle(Palette.orange).textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Done") { model.dismiss() }.prominentButton().keyboardShortcut(.defaultAction)
            }
        }
    }
}
