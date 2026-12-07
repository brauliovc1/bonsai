import AppKit
import CleanAppModel
import SwiftUI

/// The Overview's last row: whether auto clean is on, what it does or when it runs next, and a button to its
/// settings ("Turn on…" opens them on the auto mode tab). A card like the category list above it.
struct AutoCleanRow: View {
    let line: AutoCleanLine
    let settings: SettingsModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "clock.arrow.2.circlepath")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title).font(.headline)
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
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.stroke))
    }
}
