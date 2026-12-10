import AppKit
import CleanAppModel

/// The icon of an app installed on this Mac, read from the app itself, for the sidebar's Claude, Codex and Cursor
/// usage screens (`SidebarSection.appBundleIdentifiers`). Bonsai ships no other company's logo, so a tool whose app
/// isn't installed keeps its symbol. Each lookup is kept for a minute, so installing or removing an app shows soon.
@MainActor
enum InstalledAppIcon {
    private static var cache: [String: (icon: NSImage?, at: Date)] = [:]
    private static let lifetime: TimeInterval = 60

    /// The first installed app's icon among the section's, or nil.
    static func icon(for section: SidebarSection) -> NSImage? {
        for identifier in section.appBundleIdentifiers {
            if let icon = icon(bundleIdentifier: identifier) { return icon }
        }
        return nil
    }

    private static func icon(bundleIdentifier: String) -> NSImage? {
        if let entry = cache[bundleIdentifier], Date().timeIntervalSince(entry.at) < lifetime { return entry.icon }
        let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
        cache[bundleIdentifier] = (icon, Date())
        return icon
    }
}
