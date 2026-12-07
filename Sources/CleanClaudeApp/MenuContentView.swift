import AppKit
import CleanAppModel
import SwiftUI

/// The menu-bar window: the app's name (and a "Test mode" tag under BONSAI_SCAN_ROOTS) with Refresh, then the
/// Overview in small: the tree beside what Bonsai can free (the Overview's one total; its tooltip lists the parts) with
/// "Prune <total>…", which opens the one review over the main window, and a link to the Overview; free space with its
/// bar, one status line for the last scan and auto mode, and the app's commands.
struct MenuContentView: View {
    let app: AppModel
    let autoMode: AutoModeModel
    let menuBar: MenuBarModel
    let overview: OverviewModel
    let navigation: NavigationModel
    let cleanAll: CleanAllModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuHeader(app: app)
                .padding(.bottom, 12)
            ReclaimRow(summary: overview.summary, isBusy: app.isCleaningUp, busyText: app.busySentence, prune: {
                // The review is the main window's sheet: the window opens on the Overview and starts it there.
                navigation.show(.overview)
                cleanAll.requestReview()
                openMainWindow()
            }, openOverview: {
                navigation.show(.overview)
                openMainWindow()
            })
            DiskSummaryView(disk: app.disk, level: menuBar.level, canFree: menuBar.reclaimableBytes())
                .padding(.top, 14)
                .padding(.horizontal, 2)
            statusLine
                .padding(.top, 8)
                .padding(.horizontal, 2)
            if app.isQuitting && app.isCleaningUp {
                Label("Finishing the current removal…", systemImage: "hourglass")
                    .font(.caption)
                    .foregroundStyle(Palette.orange)
                    .padding(.top, 8)
            }
            if let problem = app.problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(Palette.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            Divider()
                .padding(.top, 10)
                .padding(.bottom, 6)
            VStack(alignment: .leading, spacing: 1) {
                MenuButton(title: "Open \(AppInfo.name)", systemImage: "macwindow", shortcut: "⌘O") { openMainWindow() }
                    .keyboardShortcut("o")
                MenuSettingsRow()
                MenuButton(title: "Quit \(AppInfo.name)", systemImage: "power", shortcut: "⌘Q") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 300)
        .task { await overview.loadIfNeeded() }
    }

    /// "Scanned 51 minutes ago · Auto mode: off", or what the running scan or auto run is doing.
    private var statusLine: some View {
        let scanning = app.isScanning ? DisplayText.progress(app.progress) : nil
        let lastScan = app.lastScanAt
        let auto = autoMode.isRunning ? "Auto mode is running…" : autoMode.statusText
        return TimelineView(.everyMinute) { _ in
            let scan = scanning
                ?? lastScan.map { "Scanned \($0.formatted(.relative(presentation: .named)))" }
                ?? "Not scanned yet"
            Text("\(scan) · \(auto)")
        }
        .font(.caption)
        .foregroundStyle(Palette.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func openMainWindow() {
        openWindow(id: AppInfo.mainWindowID)
        NSApp.activate()
    }
}

/// The Overview in small: the tree with its pads, "Ready to prune" and what Bonsai can free (the same total as the
/// Overview's headline, `ReclaimSummary`; "–" until something has been measured), then "Prune <total>…" (the one review,
/// over the main window) and a link to the Overview. The tooltip lists the parts.
private struct ReclaimRow: View {
    let summary: ReclaimSummary
    let isBusy: Bool
    let busyText: String
    let prune: () -> Void
    let openOverview: () -> Void

    private var bytes: Int64? {
        summary.pendingParts.count == ReclaimSummary.Part.allCases.count ? nil : summary.totalBytes
    }
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                BonsaiTree(pads: BonsaiTree.pads(summary), height: 78, showsTags: false)
                VStack(alignment: .leading, spacing: 1) {
                    Text(bytes == 0 ? "All pruned" : "Ready to prune")
                        .font(BonsaiFont.display(13, weight: .medium))
                        .foregroundStyle(Palette.secondaryText)
                    Text(bytes == 0 ? "Nothing to free" : DisplayText.bytes(bytes))
                        .font(BonsaiFont.display(bytes == 0 ? 20 : 30))
                        .foregroundStyle(bytes == 0 ? Color.primary : Palette.jadeText)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Button(action: openOverview) {
                        HStack(spacing: 3) {
                            Text("Open the Overview")
                            Image(systemName: "chevron.right").imageScale(.small)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(hovering ? Palette.jadeText : Palette.secondaryText)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering = $0 }
                }
                .accessibilityElement(children: .contain)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(bytes == 0 ? "Nothing to free" : "Ready to prune \(DisplayText.bytes(bytes))")
            if let bytes, bytes > 0 {
                Button(action: prune) {
                    Label("Prune \(DisplayText.bytes(bytes))…", systemImage: "scissors")
                        .frame(maxWidth: .infinity)
                }
                .prominentButton()
                .controlSize(.large)
                .disabled(isBusy)
                .help(isBusy ? busyText : "Review everything in one list over the main window; you confirm before anything goes.")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .cardSurface(cornerRadius: 14)
        .help(summary.partsHelp)
    }
}
