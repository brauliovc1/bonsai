import AppKit
import CleanAppModel

/// Opening Bonsai shows its main window: when someone starts it (not when macOS starts it at login, for Launch at
/// login), and whenever they open it again while it runs, from Finder, Spotlight, Launchpad or the Dock. Otherwise the
/// menu-bar icon is the only way in, and it can be out of sight, behind a MacBook's notch or in a full menu bar, so
/// Bonsai looked as if it hadn't opened.
///
/// Quit waits for a cleanup in progress: the removal running finishes and is logged, the rest of the run is
/// left alone, then the app quits. Without this, `git worktree remove` would finish deleting after the app
/// exited, with nothing logged and no Restore.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by the App at launch.
    static var app: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !Self.launchedAsLoginItem {
            WindowOpener.shared.openMainWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowOpener.shared.openMainWindow()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let app = Self.app, app.isCleaningUp else { return .terminateNow }
        Task {
            await app.prepareToQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Whether macOS started the app as a login item, as the launch's open-application event says. It is the current
    /// Apple event only while the launch is being handled, which includes `applicationDidFinishLaunching`.
    private static var launchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
    }
}
