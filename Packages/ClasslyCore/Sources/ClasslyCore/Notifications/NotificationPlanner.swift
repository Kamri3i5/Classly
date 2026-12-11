import Foundation

/// One reminder to hand to `UNUserNotificationCenter`.
public struct PlannedNotification: Equatable, Sendable {
    public enum Trigger: Equatable, Sendable {
        /// Repeats every week at this wall-clock time (Gregorian weekday, 1 = Sunday).
        case weekly(weekday: Int, hour: Int, minute: Int)
        /// Fires once at this moment.
        case once(Date)
    }

    /// Deterministic: the same class, lead time (and date, for one-off reminders)
    /// always gives the same identifier, so re-adding replaces instead of duplicating.
    public let identifier: String
    public let sessionID: UUID
    public let leadMinutes: Int
    public let title: String
    public let body: String
    public let trigger: Trigger
    /// When this reminder fires next; used to keep the soonest ones under the system limit.
    public let nextFireDate: Date
}

/// Works out which class reminders should be pending. Pure logic: the app's
/// `NotificationManager` turns the result into `UNNotificationRequest`s.
///
/// iOS keeps at most 64 pending local notifications per app, so the planner
/// keeps the soonest `maxPending`. Weekly classes use repeating weekly triggers,
/// which keep working even if the app is not opened for weeks. Every-other-week
/// and one-off classes use one-shot triggers, refreshed each time the app opens
/// or the timetable changes.
public struct NotificationPlanner: Sendable {
    public static let identifierPrefix = "classly.reminder."
    public static let maxPending = 60
    /// How far ahead one-shot reminders are scheduled.
    public static let oneShotHorizonDays = 28

    public let engine: ScheduleEngine
    public let formatter: TimeFormatter

    public init(engine: ScheduleEngine, formatter: TimeFormatter) {
        self.engine = engine
        self.formatter = formatter
    }

    /// - Parameter useRepeatingTriggers: pass `false` when class times are locked to a
    ///   time zone other than the device's; repeating triggers follow the device clock.
    public func plan(
        sessions: [ClassSession],
        leadTimes: [Int],
        now: Date,
        useRepeatingTriggers: Bool = true,
        limit: Int = NotificationPlanner.maxPending
    ) -> [PlannedNotification] {
        let leads = Array(Set(leadTimes.filter { $0 > 0 && $0 <= 24 * 60 })).sorted()
        guard !leads.isEmpty else { return [] }

        var result: [PlannedNotification] = []
        for session in sessions where !session.trimmedTitle.isEmpty {
            if useRepeatingTriggers, session.recurrence == .weekly {
                guard let next = engine.nextOccurrence(of: session, after: now, lookaheadDays: 8) else { continue }
                for lead in leads {
                    let trigger = Self.weeklyTrigger(for: session, leadMinutes: lead)
                    var fire = next.start.addingTimeInterval(TimeInterval(-lead * 60))
                    if fire <= now { fire = fire.addingTimeInterval(7 * 24 * 3600) }
                    result.append(makeNotification(
                        session: session, lead: lead, trigger: trigger, fireDate: fire,
                        identifier: "\(Self.identifierPrefix)\(session.id.uuidString).weekly.\(lead)"
                    ))
                }
            } else {
                let lookahead = Self.oneShotHorizonDays
                let meetings: [Occurrence]
                if case .once(let day) = session.recurrence {
                    meetings = engine.occurrence(of: session, on: day).map { [$0] } ?? []
                } else {
                    meetings = engine.upcoming([session], after: now, lookaheadDays: lookahead)
                }
                for meeting in meetings {
                    for lead in leads {
                        let fire = meeting.start.addingTimeInterval(TimeInterval(-lead * 60))
                        guard fire > now else { continue }
                        result.append(makeNotification(
                            session: session, lead: lead, trigger: .once(fire), fireDate: fire,
                            identifier: "\(Self.identifierPrefix)\(session.id.uuidString).\(meeting.day).\(lead)"
                        ))
                    }
                }
            }
        }

        result.sort { $0.nextFireDate != $1.nextFireDate ? $0.nextFireDate < $1.nextFireDate : $0.identifier < $1.identifier }
        return Array(result.prefix(max(0, limit)))
    }

    /// Wall-clock weekday/time `leadMinutes` before the class, wrapping across
    /// midnight and across the week (Sunday 00:05 minus 15 min = Saturday 23:50).
    public static func weeklyTrigger(for session: ClassSession, leadMinutes: Int) -> PlannedNotification.Trigger {
        let minutesPerWeek = 7 * 24 * 60
        let weekMinute = (session.weekday.rawValue - 1) * 24 * 60 + session.startMinute - leadMinutes
        let wrapped = ((weekMinute % minutesPerWeek) + minutesPerWeek) % minutesPerWeek
        return .weekly(weekday: wrapped / (24 * 60) + 1, hour: (wrapped % (24 * 60)) / 60, minute: wrapped % 60)
    }

    private func makeNotification(
        session: ClassSession, lead: Int, trigger: PlannedNotification.Trigger, fireDate: Date, identifier: String
    ) -> PlannedNotification {
        let when = lead >= 60 && lead % 60 == 0 ? (lead == 60 ? "1 hour" : "\(lead / 60) hours") : "\(lead) min"
        var details = [formatter.range(of: session)]
        if let room = session.room.nonEmpty { details.append(room) }
        return PlannedNotification(
            identifier: identifier,
            sessionID: session.id,
            leadMinutes: lead,
            title: "\(session.trimmedTitle) in \(when)",
            body: details.joined(separator: " · "),
            trigger: trigger,
            nextFireDate: fireDate
        )
    }
}
