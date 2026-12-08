import CleanAppModel
import SwiftUI

/// The removal sheet after it ran: each item's result and the space freed, measured from the disk.
struct RemovalReportView: View {
    let report: RemovalReport
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ResultHeader(summary: report.summary, freedBytes: report.measuredFreedBytes, succeeded: report.removedCount > 0)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(report.outcomes) { outcome in
                        OutcomeView(outcome: outcome)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            Text("Freed space is measured from the disk, so it can be lower than the estimate "
                + "(files shared with other folders stay until the last copy goes).")
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
            Text(RemovalConfirmation.keptLine)
                .foregroundStyle(Palette.secondaryText)
            HStack {
                Spacer()
                Button("Done", action: done)
                    .prominentButton()
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

private struct OutcomeView: View {
    let outcome: RemovalOutcome

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(outcome.removed ? Palette.jadeText : outcome.changedSinceConfirmed ? Palette.orange : Palette.red)
            VStack(alignment: .leading, spacing: 3) {
                ItemHeader(item: outcome.item)
                if outcome.removed {
                    Text(FreedText.line("Removed", freed: outcome.freedBytes, estimate: outcome.item.estimatedBytes))
                } else if let error = outcome.error {
                    Text(outcome.changedSinceConfirmed ? error : "Not removed: \(error)")
                        .foregroundStyle(outcome.changedSinceConfirmed ? Palette.orange : Palette.red)
                }
                ForEach(outcome.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Palette.orange)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var icon: String {
        if outcome.removed { return "checkmark.circle.fill" }
        return outcome.changedSinceConfirmed ? "arrow.triangle.2.circlepath.circle.fill" : "xmark.octagon.fill"
    }
}
