import Foundation

/// A day of the week, numbered like `Calendar.Component.weekday` in the
/// Gregorian calendar (1 = Sunday … 7 = Saturday).
public enum Weekday: Int, Codable, CaseIterable, Identifiable, Hashable, Comparable, Sendable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public var id: Int { rawValue }

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The weekday of `date` in `calendar` (which must be Gregorian-numbered).
    public init(date: Date, calendar: Calendar) {
        self = Weekday(rawValue: calendar.component(.weekday, from: date)) ?? .monday
    }

    /// The day after this one, wrapping Saturday → Sunday.
    public var next: Weekday { Weekday(rawValue: rawValue % 7 + 1)! }

    /// The day before this one, wrapping Sunday → Saturday.
    public var previous: Weekday { Weekday(rawValue: (rawValue + 5) % 7 + 1)! }

    /// All seven days, starting at `firstWeekday` (1 = Sunday, 2 = Monday, …).
    public static func ordered(startingAt firstWeekday: Int) -> [Weekday] {
        let first = (1...7).contains(firstWeekday) ? firstWeekday : 2
        return (0..<7).map { Weekday(rawValue: (first - 1 + $0) % 7 + 1)! }
    }

    /// Full localized name, e.g. "Monday".
    public func name(locale: Locale = .current) -> String {
        Self.symbols(locale: locale).full[rawValue - 1]
    }

    /// Short localized name, e.g. "Mon".
    public func shortName(locale: Locale = .current) -> String {
        Self.symbols(locale: locale).short[rawValue - 1]
    }

    /// Very short localized name, e.g. "M".
    public func initial(locale: Locale = .current) -> String {
        Self.symbols(locale: locale).veryShort[rawValue - 1]
    }

    private static func symbols(locale: Locale) -> (full: [String], short: [String], veryShort: [String]) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return (calendar.weekdaySymbols, calendar.shortWeekdaySymbols, calendar.veryShortWeekdaySymbols)
    }
}
