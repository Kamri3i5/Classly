import Foundation

/// A calendar day with no time and no time zone ("2026-12-11").
///
/// Schedules are defined in wall-clock terms, so a one-off class on a given
/// day stays on that day even if the device changes time zone.
public struct LocalDate: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day containing `date` in `calendar`.
    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Noon on this day. Noon exists on every day in every time zone, unlike
    /// midnight, which some zones skip when daylight saving time begins.
    public func noon(in calendar: Calendar) -> Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = 12
        return calendar.date(from: parts) ?? Date(timeIntervalSinceReferenceDate: 0)
    }

    /// The first moment of this day in `calendar`.
    public func startOfDay(in calendar: Calendar) -> Date {
        calendar.startOfDay(for: noon(in: calendar))
    }

    /// The span of this day in `calendar` (23, 24 or 25 hours long).
    public func interval(in calendar: Calendar) -> DateInterval {
        let start = startOfDay(in: calendar)
        let end = adding(days: 1, calendar: calendar).startOfDay(in: calendar)
        return DateInterval(start: start, end: max(end, start))
    }

    public func adding(days: Int, calendar: Calendar) -> LocalDate {
        guard days != 0 else { return self }
        let moved = calendar.date(byAdding: .day, value: days, to: noon(in: calendar)) ?? noon(in: calendar)
        return LocalDate(moved, calendar: calendar)
    }

    public func weekday(in calendar: Calendar) -> Weekday {
        Weekday(date: noon(in: calendar), calendar: calendar)
    }

    /// Whole calendar days from `self` to `other` (negative if `other` is earlier).
    public func days(to other: LocalDate, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: noon(in: calendar), to: other.noon(in: calendar)).day ?? 0
    }
}
