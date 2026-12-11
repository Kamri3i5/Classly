import Foundation
@testable import ClasslyCore

/// Fixed calendars and dates so tests never depend on the machine's clock or zone.
enum TestCalendar {
    static func make(_ zone: String = "Europe/Berlin", firstWeekday: Int = 2) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = firstWeekday
        return calendar
    }
}

extension Calendar {
    /// A wall-clock moment in this calendar's time zone.
    func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = hour
        parts.minute = minute
        parts.second = second
        return date(from: parts)!
    }
}

/// 2026-12-07 is a Monday; 2026-12-11 is a Friday.
enum Fixture {
    static let calendar = TestCalendar.make()
    static let engine = ScheduleEngine(calendar: calendar)
    static let formatter = TimeFormatter(format: .twentyFourHour, locale: Locale(identifier: "en_US_POSIX"))

    static let database = ClassSession(title: "Database Systems", weekday: .monday, start: (13, 30), end: (15, 0), room: "Room 304")
    static let mathematics = ClassSession(title: "Mathematics", weekday: .monday, start: (16, 30), end: (18, 0), room: "Hall A")
    static let morning = ClassSession(title: "Physics", weekday: .monday, start: (9, 0), end: (10, 30), room: "Lab 1")
    static let tuesday = ClassSession(title: "Calculus", weekday: .tuesday, start: (9, 0), end: (10, 0), room: "Room 12")

    static var mondayWeek: [ClassSession] { [morning, database, mathematics, tuesday] }

    static func monday(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.at(2026, 12, 7, hour, minute, second)
    }
}
