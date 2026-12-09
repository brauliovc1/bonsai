import AppKit
import CleanAppModel
import CleanCore
import SwiftUI

/// The menu-bar item: the bonsai glyph and the bar of what Bonsai can free (`MenuBarImage`), or the glyph alone when the
/// bar is turned off in Settings. The numbers are in the tooltip, the accessibility label and the menu window.
struct MenuBarLabel: View {
    let model: MenuBarModel
    @Environment(\.openWindow) private var openWindow
    /// Read so a change of appearance draws the image again.
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let _ = colorScheme
        Image(nsImage: MenuBarImage.make(
            fraction: model.fillFraction, level: model.level, showsBar: model.showsBar,
            colors: model.colors, description: model.accessibilityText
        ))
        .accessibilityLabel(model.accessibilityText)
        .help(model.helpText)
        // The label lives as long as the app, so a notification click can open the main window through it.
        .onAppear { WindowOpener.shared.openWindow = openWindow }
    }
}

/// Opens the main window from outside a view: opening the app (AppDelegate) and a notification click.
@MainActor
final class WindowOpener {
    static let shared = WindowOpener()

    /// Set by the menu-bar label when it appears at launch. A request made before then, like the window that opens at
    /// launch, waits for it.
    var openWindow: OpenWindowAction? {
        didSet {
            guard openWindow != nil, isWaiting else { return }
            isWaiting = false
            openMainWindow()
        }
    }

    private var isWaiting = false

    func openMainWindow() {
        guard let openWindow else {
            isWaiting = true
            return
        }
        openWindow(id: AppInfo.mainWindowID)
        NSApp.activate()
    }
}
