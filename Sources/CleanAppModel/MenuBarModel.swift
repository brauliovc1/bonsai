import CleanCore
import Foundation
import Observation

/// The menu-bar label: the bonsai glyph and a bar filled with what Bonsai can free, on the Overview bar's scale (the
/// free space a cleanup would leave): empty when there is nothing to prune, orange below the low-space warning and red
/// under half of it. Used space Bonsai can't free (macOS, apps, your own files) isn't drawn. With the bar turned off in
/// Settings (`showsBar`), the tree alone takes those colours. Each level's colour can be changed in Settings (`colors`),
/// including the menu bar's own colours for any of them. The exact numbers are in the tooltip and the accessibility
/// label; at most one low-space notification a day (the date is kept in `settings.json`).
@MainActor
@Observable
public final class MenuBarModel {
    public static let refreshInterval: Duration = .seconds(5 * 60)
    /// At most one low-space notification per this many seconds.
    public static let noticeInterval: TimeInterval = 86_400

    /// How the bar is drawn.
    public enum Level: Sendable, Equatable {
        /// Free space not known yet: an empty bar.
        case unknown
        case normal
        /// Free below the low-space warning: orange.
        case low
        /// Free below half the warning: red.
        case veryLow
    }

    public let app: AppModel
    let notifier: any Notifier
    let appName: String
    private var refreshTask: Task<Void, Never>?
    /// The last low-space notification this app posted, in case its date could not be saved.
    private var lastNotice: Date?
    /// A check is measuring what its buttons offer: the next refresh doesn't start a second one.
    @ObservationIgnored private var isCheckingLowSpace = false

    public init(app: AppModel, notifier: any Notifier = SilentNotifier(), appName: String = "Bonsai") {
        self.app = app
        self.notifier = notifier
        self.appName = appName
    }

    /// What Bonsai can free: the Overview's total, nil until something has been measured. `ScreenModels` sets it.
    @ObservationIgnored public var reclaimableBytes: @MainActor () -> Int64? = { nil }
    /// For the low-space notification's buttons: what the always-safe set holds, the whole total, and what Docker could
    /// free at most on top of it, measured first if needed. `ScreenModels` sets it; nil: no buttons.
    @ObservationIgnored var lowSpaceSizes: (@MainActor () async -> (safe: Int64, total: Int64, upTo: Int64))?

    public var freeSpaceText: String { FreeSpaceText.label(app.disk.freeBytes) }
    /// The icon draws the bar beside the tree (`Settings.menuBarShowsBar`).
    public var showsBar: Bool { app.settings.menuBarShowsBar }
    /// The icon's colour in each level of free space (`Settings.menuBarColors`).
    public var colors: MenuBarColors { app.settings.menuBarColors }
    public var isLow: Bool { FreeSpaceText.isLow(app.disk.freeBytes, warningGB: app.settings.lowSpaceWarningGB) }

    /// The bar's fill: what Bonsai can free as a share of the free space it would leave (`SpaceBreakdown`), 0...1;
    /// 0 when that or the disk is unknown.
    public var fillFraction: Double {
        guard let canFree = reclaimableBytes(),
              let space = SpaceBreakdown(free: app.disk.freeBytes, total: app.disk.totalBytes, canFree: canFree)
        else { return 0 }
        return space.canFreeFraction
    }

    /// Low and very low need only the free space; normal needs the disk's size too (to fill the bar).
    public var level: Level {
        Self.level(of: app.disk, warningGB: app.settings.lowSpaceWarningGB)
    }

    /// The menu-bar rule every bar in the app follows (PLAN §8.1): accent normally, orange below the low-space
    /// warning, red under half of it; never red just for being nearly full.
    public static func level(of disk: DiskSpaceModel, warningGB: Int) -> Level {
        let free = disk.freeBytes
        guard free != nil else { return .unknown }
        if FreeSpaceText.isVeryLow(free, warningGB: warningGB) { return .veryLow }
        if FreeSpaceText.isLow(free, warningGB: warningGB) { return .low }
        return disk.usedFraction == nil ? .unknown : .normal
    }

    /// "Bonsai: 23 GB free of 460 GB, 26 GB ready to free"; read by VoiceOver for the menu-bar item.
    public var accessibilityText: String {
        guard app.disk.freeBytes != nil else { return "\(appName): free space unknown" }
        let free = "\(appName): \(freeSpaceText) free of \(FreeSpaceText.label(app.disk.totalBytes))"
        guard let canFree = reclaimableBytes(), canFree > 0 else { return free }
        return "\(free), \(FreeSpaceText.label(canFree)) ready to free"
    }

    /// The tooltip: the accessibility text, and the warning when space is low.
    public var helpText: String {
        guard isLow else { return accessibilityText }
        return "\(accessibilityText), below your \(app.settings.lowSpaceWarningGB) GB warning"
    }

    /// Measures the free space again and warns when it is low.
    public func refresh() async {
        measure()
        await checkLowSpace()
    }

    private func measure() {
        if app.disk.folder == nil { app.disk.point(at: app.environment.homeDirectory) }
        app.disk.refresh()
    }

    /// Measures now and every five minutes until `stopRefreshing()`. The low-space check runs beside the loop: it can wait
    /// for the person to answer macOS's permission question, and the free space goes on being measured meanwhile.
    public func startRefreshing() {
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                measure()
                Task { await self.checkLowSpace() }
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }

    public func stopRefreshing() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    /// Posts the low-space notification when space is low and none was posted in the last day. The first time, macOS asks
    /// whether Bonsai may show notifications: here, when there is something to say, so nobody misses the warning because
    /// they never turned auto clean on. Not allowed: nothing is measured or posted. The date is saved only when a
    /// notification was really shown (not allowed = nothing written, also no settings.json on a fresh install).
    /// Unreadable settings = no notification.
    public func checkLowSpace() async {
        guard isLow, let free = app.disk.freeBytes, !isCheckingLowSpace else { return }
        isCheckingLowSpace = true
        defer { isCheckingLowSpace = false }
        let now = app.environment.now()
        guard let settings = try? SettingsEditor.current(app) else { return }
        for last in [settings.lowSpaceNotifiedAt, lastNotice].compactMap({ $0 })
        where last <= now && now.timeIntervalSince(last) < Self.noticeInterval {
            return
        }
        guard await notifier.requestAuthorization() else { return }
        let sizes = await lowSpaceSizes?()
        let posted = await notifier.post(.lowSpace(
            freeBytes: free, warningGB: settings.lowSpaceWarningGB, volumeName: app.disk.volumeName,
            safeBytes: sizes?.safe, canFreeBytes: sizes?.total, upToBytes: sizes?.upTo, appName: appName
        ))
        guard posted else { return }
        lastNotice = now
        _ = try? SettingsEditor.update(app) { $0.lowSpaceNotifiedAt = now }
    }
}
