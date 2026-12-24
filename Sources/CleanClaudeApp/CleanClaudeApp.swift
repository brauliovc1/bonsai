import AppKit
import CleanAppModel
import CleanCore
import SwiftUI

/// The menu-bar app: a menu-bar window with the disk summary, the main window (it opens on the Overview),
/// and the Settings window. No Dock icon (LSUIElement) except while the main window is open. The main window opens
/// when someone opens the app, and again when they open it while it runs (AppDelegate).
///
/// At launch: the first scan, the free-space label (every five minutes), and auto clean's scheduler (a check
/// now, hourly and a few minutes after a wake; each runs only when auto clean is on and a day has passed).
/// Quitting waits for a removal in progress (AppDelegate).
@main
struct CleanClaudeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var models: ScreenModels

    init() {
        // Moves the settings folder from clean-claude to Bonsai first, when it should (PLAN §10.2), waiting at most
        // a moment for another process's lock: this runs before anything shows, and the next launch tries again.
        let launch = CleanEnvironment.launch(lockTimeout: SettingsFolderMove.appLockTimeout)
        let app = AppModel(environment: launch.environment)
        app.launchNotice = launch.notice
        AppDelegate.app = app
        let navigation = NavigationModel()
        let notifier = SystemNotifier { section in
            navigation.show(section)
            WindowOpener.shared.openMainWindow()
        }
        let hasBundle = Bundle.main.bundleIdentifier != nil
        let models = ScreenModels(
            app: app,
            processes: .live(cursorAppRunning: CursorAppProbe.isRunning),
            navigation: navigation,
            notifier: notifier,
            loginItems: hasBundle ? SystemLoginItems() : nil,
            appName: AppInfo.name
        )
        _models = State(initialValue: models)
        // A notification's buttons: Clean runs the always-safe set in the background and reports; Review opens the main
        // window on the Overview with the one review over it.
        notifier.act = { [cleanAll = models.cleanAll] action in
            switch action {
            case .cleanSafeSet:
                Task { await cleanAll.cleanSafeSet() }
            case .review:
                navigation.show(.overview)
                cleanAll.requestReview()
                WindowOpener.shared.openMainWindow()
            }
        }
        app.requestRefresh()
        models.menuBar.startRefreshing()
        models.autoScheduler.start(
            wakeCenter: NSWorkspace.shared.notificationCenter,
            wakeName: NSWorkspace.didWakeNotification
        )
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(
                app: models.app, autoMode: models.autoMode, menuBar: models.menuBar, overview: models.overview,
                navigation: models.navigation, cleanAll: models.cleanAll
            )
        } label: {
            MenuBarLabel(model: models.menuBar)
        }
        .menuBarExtraStyle(.window)

        Window(AppInfo.name, id: AppInfo.mainWindowID) {
            MainWindowView(models: models)
        }
        .defaultSize(width: 1280, height: 700)

        Settings {
            SettingsView(model: models.settings, autoMode: models.autoMode, launchAtLogin: models.launchAtLogin)
        }
    }
}

enum AppInfo {
    /// From Info.plist, so renaming the app (PLAN D1) needs no code change. "Bonsai" when run
    /// outside the bundle (`swift run`).
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Bonsai"
    static let mainWindowID = "main"
}
