import Foundation

/// Example data: the opt-in "Try a sample week" timetable, and the content the
/// widget gallery shows before the user has added classes. Nothing in the
/// engine depends on these.
public enum SampleSchedule {
    /// A typical university week, Monday to Friday.
    public static func week() -> [ClassSession] {
        [
            ClassSession(title: "Database Systems", weekday: .monday, start: (9, 0), end: (10, 30), room: "Room 304", professor: "Dr. Patel", color: .blue),
            ClassSession(title: "Linear Algebra", weekday: .monday, start: (11, 0), end: (12, 30), room: "Hall B", professor: "Prof. Novak", color: .orange),
            ClassSession(title: "Operating Systems", weekday: .monday, start: (14, 0), end: (15, 30), room: "Lab 2", color: .green),
            ClassSession(title: "Mathematics", weekday: .tuesday, start: (10, 0), end: (11, 30), room: "Hall A", professor: "Prof. Silva", color: .purple),
            ClassSession(title: "Database Systems Lab", weekday: .tuesday, start: (13, 30), end: (15, 0), room: "Room 304", color: .teal),
            ClassSession(title: "Computer Networks", weekday: .wednesday, start: (9, 30), end: (11, 0), room: "Room 210", professor: "Dr. Kim", color: .indigo),
            ClassSession(title: "Linear Algebra", weekday: .wednesday, start: (12, 0), end: (13, 30), room: "Hall B", professor: "Prof. Novak", color: .orange),
            ClassSession(title: "Software Engineering", weekday: .wednesday, start: (16, 30), end: (18, 0), room: "Room 118", color: .pink),
            ClassSession(title: "Operating Systems", weekday: .thursday, start: (10, 0), end: (11, 30), room: "Lab 2", color: .green),
            ClassSession(title: "Mathematics", weekday: .thursday, start: (13, 30), end: (15, 0), room: "Hall A", professor: "Prof. Silva", color: .purple),
            ClassSession(title: "Seminar: Ethics in Computing", weekday: .friday, start: (11, 0), end: (12, 30), room: "Room 501", color: .mint,
                         recurrence: .biweekly(anchor: LocalDate(Date(), calendar: Calendar(identifier: .gregorian)))),
        ]
        .map { (session: ClassSession) -> ClassSession in
            // Every-other-week anchor must be a Friday: shift it onto the class's weekday.
            guard case .biweekly(let anchor) = session.recurrence else { return session }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
            var copy = session
            let shift = session.weekday.rawValue - anchor.weekday(in: calendar).rawValue
            copy.recurrence = .biweekly(anchor: anchor.adding(days: shift, calendar: calendar))
            return copy
        }
    }

    /// Classes placed around `now` so widget previews show a realistic "next class".
    public static func preview(now: Date, calendar: Calendar) -> [ClassSession] {
        let weekday = Weekday(date: now, calendar: calendar)
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let minute = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
        let rounded = (minute / 5) * 5
        let firstStart = min(rounded + 40, 22 * 60)
        return [
            ClassSession(title: "Statistics", weekday: weekday, startMinute: max(0, rounded - 120), durationMinutes: 90,
                         room: "Room 112", color: .green),
            ClassSession(title: "Database Systems", weekday: weekday, startMinute: firstStart, durationMinutes: 90,
                         room: "Room 304", professor: "Dr. Patel", color: .blue),
            ClassSession(title: "Mathematics", weekday: weekday, startMinute: min(firstStart + 180, 23 * 60), durationMinutes: 60,
                         room: "Hall A", color: .purple),
        ]
    }
}
