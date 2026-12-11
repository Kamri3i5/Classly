import Foundation
import UserNotifications
import ClasslyCore

/// Schedules class reminders with `UNUserNotificationCenter` and routes taps on them.
///
/// Duplicates are impossible by construction: every reminder has a deterministic
/// identifier (class + lead time, plus date for one-off reminders), stale Classly
/// reminders are removed before new ones are added, and adding a request whose
/// identifier is already pending replaces it.
@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    /// Called with a deep link when the user taps a reminder.
    var onOpenURL: ((URL) -> Void)? {
        didSet {
            if let url = pendingURL, let onOpenURL {
                pendingURL = nil
                onOpenURL(url)
            }
        }
    }

    private var pendingURL: URL?
    private var rescheduleTask: Task<Void, Never>?
    private let center = UNUserNotificationCenter.current()

    /// Must be called before the app finishes launching so taps that launch the app are delivered.
    func activate() {
        center.delegate = self
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Asks for permission; returns whether reminders can be shown.
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Replaces all pending Classly reminders with the ones the timetable needs now.
    func reschedule(sessions: [ClassSession], settings: AppSettings) {
        rescheduleTask?.cancel()
        let previous = rescheduleTask
        rescheduleTask = Task { [center] in
            await previous?.value   // never run two reschedules at once
            guard !Task.isCancelled else { return }

            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(NotificationPlanner.identifierPrefix) }

            let status = await center.notificationSettings().authorizationStatus
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            guard settings.notificationsEnabled, allowed else {
                center.removePendingNotificationRequests(withIdentifiers: ours)
                return
            }

            let planner = NotificationPlanner(
                engine: ScheduleEngine(settings: settings),
                formatter: TimeFormatter(settings: settings)
            )
            let plan = planner.plan(
                sessions: sessions,
                leadTimes: settings.notificationLeadTimes,
                now: Date(),
                useRepeatingTriggers: !settings.isTimeZoneLocked()
            )
            let wanted = Set(plan.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: ours.filter { !wanted.contains($0) })

            for item in plan {
                guard !Task.isCancelled else { return }
                try? await center.add(Self.request(for: item))
            }
        }
    }

    private static func request(for item: PlannedNotification) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.sound = .default
        content.threadIdentifier = item.sessionID.uuidString
        content.userInfo = ["url": DeepLink.classDetail(item.sessionID).url.absoluteString]

        let trigger: UNNotificationTrigger
        switch item.trigger {
        case .weekly(let weekday, let hour, let minute):
            var parts = DateComponents()
            parts.weekday = weekday
            parts.hour = hour
            parts.minute = minute
            trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
        case .once(let date):
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        }
        return UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger)
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let link = (response.notification.request.content.userInfo["url"] as? String).flatMap(URL.init(string:))
        Task { @MainActor in
            if let link {
                if let onOpenURL = self.onOpenURL { onOpenURL(link) } else { self.pendingURL = link }
            }
            completionHandler()
        }
    }
}
