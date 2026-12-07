import CleanAppModel
import Foundation
import UserNotifications

/// Notifications through UNUserNotificationCenter. Clicking one opens the main window on the screen it
/// names; its buttons (the low-space notification's "Clean <size>" and "Review") go to `act`. Without an app bundle
/// (`swift run`) nothing is shown: the center needs one.
///
/// A button's title can hold a size, and macOS takes buttons from the notification's category, so each notification
/// with buttons registers its category again, with these titles, right before it is posted (one category per kind;
/// a newer one replaces the older notification anyway).
@MainActor
final class SystemNotifier: NSObject, Notifier, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter?
    private let open: @MainActor (SidebarSection) -> Void
    /// What a button does; the app sets it once its models exist.
    var act: @MainActor (NotificationContent.Action.Kind) -> Void = { _ in }
    /// The categories registered so far, by identifier: registering replaces the whole set.
    private var categories: [String: UNNotificationCategory] = [:]

    /// `open`: shows the main window on a screen (called when a notification is clicked).
    init(open: @escaping @MainActor (SidebarSection) -> Void) {
        center = Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
        self.open = open
        super.init()
        center?.delegate = self
    }

    func requestAuthorization() async -> Bool {
        guard let center else { return false }
        return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(_ content: NotificationContent) async -> Bool {
        guard let center else { return false }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return false }
        let message = UNMutableNotificationContent()
        message.title = content.title
        message.body = content.body
        message.userInfo = ["opens": content.opens.rawValue]
        if !content.actions.isEmpty {
            register(content)
            message.categoryIdentifier = content.identifier
        }
        do {
            try await center.add(UNNotificationRequest(identifier: content.identifier, content: message, trigger: nil))
            return true
        } catch {
            return false
        }
    }

    /// Clean works in the background (the app isn't brought forward); Review opens the main window.
    private func register(_ content: NotificationContent) {
        let actions = content.actions.map { action in
            UNNotificationAction(
                identifier: action.kind.rawValue, title: action.title,
                options: action.kind == .review ? [.foreground] : []
            )
        }
        categories[content.identifier] = UNNotificationCategory(
            identifier: content.identifier, actions: actions, intentIdentifiers: [], options: []
        )
        center?.setNotificationCategories(Set(categories.values))
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let section = response.notification.request.content.userInfo["opens"] as? String
        await responded(response.actionIdentifier, section: section)
    }

    /// Shown also while the app is in front (a menu-bar app often is).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    private func responded(_ action: String, section: String?) {
        if let kind = NotificationContent.Action.Kind(rawValue: action) {
            act(kind)
            return
        }
        // Dismissed without a click: nothing to do.
        guard action != UNNotificationDismissActionIdentifier else { return }
        open(section.flatMap(SidebarSection.init(rawValue:)) ?? .overview)
    }
}
