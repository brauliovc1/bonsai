import AppKit
import CleanAppModel
import SwiftUI

/// The Overview's last row: whether auto clean is on, what it does or when it runs next, and a button to its
/// settings ("Turn on…" opens them on the auto clean tab). A card like the category list above it.
struct AutoCleanRow: View {
    let line: AutoCleanLine
    let settings: SettingsModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            IconTile(systemImage: "clock.arrow.2.circlepath", tone: line.isOn ? .green : .grey, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title).font(.system(size: 15, weight: .semibold))
                Text(line.detail)
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if line.isRunning {
                ProgressView().controlSize(.small)
            }
            Button(line.buttonTitle) {
                settings.selectedTab = .autoMode
                openSettings()
                // The app has no Dock icon until a window opens; bring Settings forward.
                NSApp.activate()
            }
            .glassButton()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .cardSurface()
    }
}
