import Foundation
import UserNotifications

/// A moment offered for a snoozed chat to come back.
struct SnoozePreset: Identifiable, Hashable {
    let title: String
    let date: Date
    var id: String { title }

    /// Without those that have passed, or that fall on the same day.
    static func all(now: Date = .now, calendar: Calendar = .current) -> [SnoozePreset] {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: today),
              let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow),
              let monday = calendar.nextDate(after: tomorrow, matching: DateComponents(hour: 9, minute: 0, weekday: 2), matchingPolicy: .nextTime)
        else { return [] }
        var presets = [SnoozePreset(title: "Tomorrow", date: morning)]
        if evening > now { presets.insert(SnoozePreset(title: "Later today", date: evening), at: 0) }
        if monday != morning { presets.append(SnoozePreset(title: "Next Monday", date: monday)) }
        return presets
    }

    /// Where to start when none of them fits: a whole hour, at least one from now.
    static func custom(now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: now.addingTimeInterval(3600), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(7200)
    }
}

extension Date {
    /// "Today at 18:00", "Tomorrow at 09:00" or "Monday 5 January at 09:00".
    func dayAtTime(calendar: Calendar = .current) -> String {
        let time = formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(self) { return "Today at \(time)" }
        if calendar.isDateInTomorrow(self) { return "Tomorrow at \(time)" }
        return "\(formatted(.dateTime.weekday(.wide).day().month(.wide))) at \(time)"
    }
}

/// Notifications for chats that come back. They are planned on this iPhone, so they need no server.
enum SnoozeAlerts {
    private static let prefix = "snooze "
    private static let chatKey = "chatId"

    /// Asks once. Later the answer can only be changed in Settings.
    static func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Plans what is missing, and takes back what no longer applies.
    static func update(for snoozed: [String: SavedChatSettings.Snooze]) async {
        let center = UNUserNotificationCenter.current()
        let wanted = Dictionary(uniqueKeysWithValues: snoozed.filter(\.value.alerts).map { ("\(prefix)\($0.key) \($0.value.end)", $0) })
        let planned = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        let shown = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: planned.filter { wanted[$0] == nil })
        center.removeDeliveredNotifications(withIdentifiers: shown.filter { wanted[$0] == nil })
        for (id, (chatId, snooze)) in wanted where !planned.contains(id) {
            let seconds = snooze.date.timeIntervalSinceNow
            guard seconds > 0 else { continue }
            let content = UNMutableNotificationContent()
            // Without the name, because anyone can read a locked screen.
            content.body = "A snoozed chat is ready."
            content.sound = .default
            content.userInfo = [chatKey: chatId]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    static func chatId(of response: UNNotificationResponse) -> String? {
        response.notification.request.content.userInfo[chatKey] as? String
    }
}

/// Hears about notifications that arrive or are tapped.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    private let onOpenChat: @MainActor (String) -> Void

    init(onOpenChat: @escaping @MainActor (String) -> Void) {
        self.onOpenChat = onOpenChat
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    // With completion handlers: the system expects an answer on the main thread, which async versions don't promise.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let chatId = SnoozeAlerts.chatId(of: response)
        Task { @MainActor in
            if let chatId { onOpenChat(chatId) }
            completionHandler()
        }
    }
}
