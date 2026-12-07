import CleanAppModel
import SwiftUI

/// The Claude usage screen. Read-only: it shows where Claude's own data takes space and points to Claude's own Storage
/// settings. The total is the headline; the parts, the largest transcript folders (each with its share as a bar), the
/// installed versions and the desktop app's largest items are cards. Its only button is Refresh.
struct ClaudeUsageView: View {
    let model: ClaudeUsageModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(
                    title: model.report == nil ? "Claude's data" : "\(model.totalText) of Claude data",
                    subtitle: "Where Claude's transcripts, history and app data take space on this Mac."
                )
                Label(ClaudeUsageModel.note, systemImage: "info.circle")
                    .foregroundStyle(Palette.secondaryText)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.tint(.blue), in: RoundedRectangle(cornerRadius: 14))
                if model.report == nil {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Measuring Claude's folders…").foregroundStyle(Palette.secondaryText)
                    }
                } else {
                    totals
                    transcripts
                    HStack(alignment: .top, spacing: 16) {
                        versions
                        desktop
                    }
                    ForEach(model.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(Palette.orange)
                    }
                }
                HStack(spacing: 10) {
                    if model.isScanning {
                        ProgressView().controlSize(.small)
                    }
                    if let date = model.lastScanAt {
                        Text("Scanned \(date, format: .relative(presentation: .named))").foregroundStyle(Palette.secondaryText)
                    }
                }
                .font(.callout)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .gardenBackground()
        .navigationTitle("Claude usage")
        .toolbar {
            ToolbarItem {
                Button { Task { await model.refresh() } } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Measure again")
                .disabled(model.isScanning)
            }
        }
        .task { if model.report == nil { await model.refresh() } }
    }

    private var totals: some View {
        HStack(spacing: 0) {
            ForEach(Array(model.summaryLines.enumerated()), id: \.element.id) { index, line in
                if index > 0 {
                    Divider().padding(.vertical, 6)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(line.sizeText).font(BonsaiFont.rowNumber).monospacedDigit()
                    Text(line.title).font(.callout.weight(.medium))
                    Text(line.detail ?? " ").font(.caption).foregroundStyle(Palette.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 14)
        .cardSurface()
    }

    private var transcripts: some View {
        let largest = Double(model.transcriptRows.map(\.bytes).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Largest transcript folders").font(BonsaiFont.section)
            if model.transcriptRows.isEmpty {
                Text("No transcripts found.").foregroundStyle(Palette.secondaryText)
            }
            ForEach(model.transcriptRows) { row in
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(row.title)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help([row.project.folderName, row.note].compactMap { $0 }.joined(separator: "\n"))
                            if row.folderGone {
                                Badge(text: "folder gone", tone: .orange)
                                    .help("The project this transcript folder belongs to no longer exists")
                            }
                        }
                        GeometryReader { proxy in
                            Capsule().fill(Palette.moss(1))
                                .frame(width: max(proxy.size.width * Double(row.bytes) / max(largest, 1), 4))
                        }
                        .frame(height: 4)
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(row.sizeText).font(BonsaiFont.listNumber).monospacedDigit()
                        .frame(width: 80, alignment: .trailing)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(18)
        .cardSurface()
    }

    private var versions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Claude Code versions").font(BonsaiFont.section)
            if model.versionNames.isEmpty {
                Text("None installed here.").foregroundStyle(Palette.secondaryText)
            } else {
                Text(model.versionNames.joined(separator: ", ")).foregroundStyle(Palette.secondaryText)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }

    private var desktop: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Claude desktop app: largest items").font(BonsaiFont.section)
            if model.desktopRows.isEmpty {
                Text("No desktop app data found.").foregroundStyle(Palette.secondaryText)
            }
            ForEach(model.desktopRows) { row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.title)
                    Spacer()
                    Text(row.sizeText).font(BonsaiFont.listNumber).monospacedDigit()
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }
}
