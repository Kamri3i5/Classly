import Foundation

/// A clash between a class being edited and an existing class.
public struct ScheduleConflict: Equatable, Sendable, Identifiable {
    public let existing: ClassSession
    /// The first date on which the two classes overlap.
    public let day: LocalDate
    public var id: UUID { existing.id }
}

/// Finds classes that would overlap in time with a candidate class.
///
/// Rather than reasoning about recurrence rules separately, it places both
/// classes on the real calendar with the same engine the rest of the app uses
/// and checks the meetings for overlap, so weekly, every-other-week, one-off
/// and past-midnight classes are all compared the same way.
public struct ConflictDetector: Sendable {
    public let engine: ScheduleEngine

    public init(engine: ScheduleEngine) {
        self.engine = engine
    }

    /// Classes in `sessions` that overlap `candidate`, judged from `referenceDate` onwards.
    /// Classes touching end-to-start (15:00 end, 15:00 start) do not conflict.
    public func conflicts(for candidate: ClassSession, in sessions: [ClassSession], from referenceDate: Date = Date()) -> [ScheduleConflict] {
        let calendar = engine.calendar
        let today = LocalDate(referenceDate, calendar: calendar)

        return sessions.compactMap { other -> ScheduleConflict? in
            guard other.id != candidate.id else { return nil }

            let window: DateInterval
            if let day = Self.onceDate(candidate) ?? Self.onceDate(other) {
                // A one-off class can only clash around its own date, and only if not yet past.
                guard day >= today.adding(days: -1, calendar: calendar) else { return nil }
                let start = day.adding(days: -1, calendar: calendar).startOfDay(in: calendar)
                let end = day.adding(days: 2, calendar: calendar).startOfDay(in: calendar)
                window = DateInterval(start: start, end: end)
            } else {
                // Two full weeks (plus margins) cover every weekly / every-other-week pairing.
                let start = today.adding(days: -1, calendar: calendar).startOfDay(in: calendar)
                let end = today.adding(days: 16, calendar: calendar).startOfDay(in: calendar)
                window = DateInterval(start: start, end: end)
            }

            let mine = engine.occurrences(of: [candidate], overlapping: window)
            let theirs = engine.occurrences(of: [other], overlapping: window)
            for a in mine {
                if let b = theirs.first(where: { a.overlaps($0) }) {
                    return ScheduleConflict(existing: other, day: min(a.day, b.day))
                }
            }
            return nil
        }
        .sorted { ($0.day, $0.existing.startMinute) < ($1.day, $1.existing.startMinute) }
    }

    private static func onceDate(_ session: ClassSession) -> LocalDate? {
        if case .once(let date) = session.recurrence { return date }
        return nil
    }
}
