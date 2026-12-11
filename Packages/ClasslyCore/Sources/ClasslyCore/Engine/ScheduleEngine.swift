import Foundation

/// Turns wall-clock class definitions into real dates and works out what is
/// happening at any moment. All results depend only on the sessions, the
/// calendar (time zone, first weekday) and the `Date` passed in: nothing is
/// hard-coded and nothing reads the clock on its own, which keeps it testable.
public struct ScheduleEngine: Sendable {
    public let calendar: Calendar

    /// How far ahead to look for "the next class". Three weeks covers weekly
    /// and every-other-week classes even around a week with no classes.
    public static let defaultLookaheadDays = 21

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    public init(settings: AppSettings) {
        self.calendar = settings.makeCalendar()
    }

    // MARK: Placing classes on the time line

    /// The meeting of `session` that starts on `day`, if it meets that day.
    public func occurrence(of session: ClassSession, on day: LocalDate) -> Occurrence? {
        guard session.occurs(on: day, calendar: calendar) else { return nil }
        let start = wallClock(minute: session.startMinute, on: day)
        let endDayOffset = session.endMinute / ClassSession.minutesPerDay
        let endDay = day.adding(days: endDayOffset, calendar: calendar)
        var end = wallClock(minute: session.endMinuteOfDay, on: endDay)
        if end <= start {
            // Only possible around a daylight-saving jump; fall back to elapsed time.
            end = start.addingTimeInterval(TimeInterval(session.durationMinutes * 60))
        }
        return Occurrence(session: session, day: day, start: start, end: end)
    }

    /// Every class that starts on `day`, sorted.
    public func occurrences(of sessions: [ClassSession], startingOn day: LocalDate) -> [Occurrence] {
        sessions.compactMap { occurrence(of: $0, on: day) }.sorted(by: Self.order)
    }

    /// Every class that overlaps `interval` (including one that began before it), sorted.
    public func occurrences(of sessions: [ClassSession], overlapping interval: DateInterval) -> [Occurrence] {
        guard !sessions.isEmpty else { return [] }
        // A class lasts at most 24h, so one starting the day before can still reach in.
        var day = LocalDate(interval.start, calendar: calendar).adding(days: -1, calendar: calendar)
        let lastDay = LocalDate(interval.end, calendar: calendar)
        var result: [Occurrence] = []
        while day <= lastDay {
            for session in sessions {
                if let occurrence = occurrence(of: session, on: day), occurrence.overlaps(interval) {
                    result.append(occurrence)
                }
            }
            day = day.adding(days: 1, calendar: calendar)
        }
        return result.sorted(by: Self.order)
    }

    /// Every class that overlaps the calendar day containing `date`.
    public func occurrences(of sessions: [ClassSession], onDayContaining date: Date) -> [Occurrence] {
        occurrences(of: sessions, overlapping: dayInterval(containing: date))
    }

    /// Classes that start strictly after `date`, soonest first.
    public func upcoming(
        _ sessions: [ClassSession],
        after date: Date,
        limit: Int = .max,
        lookaheadDays: Int = ScheduleEngine.defaultLookaheadDays
    ) -> [Occurrence] {
        let end = calendar.date(byAdding: .day, value: lookaheadDays, to: date) ?? date
        let window = DateInterval(start: date, end: max(end, date))
        return Array(occurrences(of: sessions, overlapping: window).filter { $0.start > date }.prefix(limit))
    }

    /// The next meeting of a single session after `date`, if any within the lookahead.
    public func nextOccurrence(of session: ClassSession, after date: Date, lookaheadDays: Int = ScheduleEngine.defaultLookaheadDays) -> Occurrence? {
        if case .once(let day) = session.recurrence {
            guard let only = occurrence(of: session, on: day), only.start > date else { return nil }
            return only
        }
        return upcoming([session], after: date, limit: 1, lookaheadDays: lookaheadDays).first
    }

    // MARK: Days

    public func dayInterval(containing date: Date) -> DateInterval {
        LocalDate(date, calendar: calendar).interval(in: calendar)
    }

    public func startOfNextDay(after date: Date) -> Date {
        LocalDate(date, calendar: calendar).adding(days: 1, calendar: calendar).startOfDay(in: calendar)
    }

    /// The dates of the week containing `date`, starting at the calendar's first weekday.
    public func week(containing date: Date) -> [LocalDate] {
        let today = LocalDate(date, calendar: calendar)
        let weekday = today.weekday(in: calendar).rawValue
        let offset = ((weekday - calendar.firstWeekday) % 7 + 7) % 7
        let first = today.adding(days: -offset, calendar: calendar)
        return (0..<7).map { first.adding(days: $0, calendar: calendar) }
    }

    // MARK: Status

    /// Everything the Today screen and the widgets need at `now`.
    public func snapshot(of sessions: [ClassSession], at now: Date, upcomingLimit: Int = 8) -> DaySnapshot {
        let today = occurrences(of: sessions, onDayContaining: now)
        let later = self.upcoming(sessions, after: now, limit: max(1, upcomingLimit))
        let status = Self.status(sessions: sessions, today: today, upcoming: later, now: now)
        return DaySnapshot(
            now: now,
            day: LocalDate(now, calendar: calendar),
            classes: today,
            upcoming: later,
            status: status
        )
    }

    /// The schedule status at `now`.
    public func status(of sessions: [ClassSession], at now: Date) -> ScheduleStatus {
        snapshot(of: sessions, at: now, upcomingLimit: 1).status
    }

    static func status(sessions: [ClassSession], today: [Occurrence], upcoming: [Occurrence], now: Date) -> ScheduleStatus {
        guard !sessions.isEmpty else { return .noSchedule }

        // If classes overlap, the one ending first is "current".
        if let current = today.filter({ $0.contains(now) }).min(by: { $0.end < $1.end }) {
            let next = upcoming.first { $0.id != current.id }
            return .inClass(current: current, next: next)
        }

        guard !today.isEmpty else { return .freeDay(next: upcoming.first) }

        let remaining = today.filter { $0.start > now }
        guard let next = remaining.first else { return .doneForToday(next: upcoming.first) }

        if let previous = today.filter({ $0.end <= now }).max(by: { $0.end < $1.end }) {
            return .freeTime(next: next, since: previous.end)
        }
        return .beforeClasses(next: next)
    }

    // MARK: Helpers

    /// `minute` minutes after midnight on `day`. In a daylight-saving gap the
    /// next valid time is used (02:30 on a spring-forward night becomes 03:00).
    func wallClock(minute: Int, on day: LocalDate) -> Date {
        let dayStart = day.startOfDay(in: calendar)
        return calendar.date(
            bySettingHour: minute / 60, minute: minute % 60, second: 0, of: dayStart,
            matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward
        ) ?? dayStart.addingTimeInterval(TimeInterval(minute * 60))
    }

    static func order(_ a: Occurrence, _ b: Occurrence) -> Bool {
        if a.start != b.start { return a.start < b.start }
        if a.end != b.end { return a.end < b.end }
        if a.session.title != b.session.title { return a.session.title < b.session.title }
        return a.session.id.uuidString < b.session.id.uuidString
    }
}
