import Foundation

/// What is happening in the student's day at a given moment.
public enum ScheduleStatus: Equatable, Sendable {
    /// The timetable is empty.
    case noSchedule
    /// There are classes today and none has finished yet (A: before class).
    case beforeClasses(next: Occurrence)
    /// A class is in progress (B: during class). `next` is the following class, today or later.
    case inClass(current: Occurrence, next: Occurrence?)
    /// Between two classes today (C). `since` is when the previous class ended.
    case freeTime(next: Occurrence, since: Date)
    /// Today's classes are over (D). `next` is the first class after today, if any.
    case doneForToday(next: Occurrence?)
    /// No classes at all today. `next` is the first class after today, if any.
    case freeDay(next: Occurrence?)

    /// The class the user should look at: the current one, or else the next one.
    public var focus: Occurrence? {
        switch self {
        case .noSchedule: return nil
        case .beforeClasses(let next): return next
        case .inClass(let current, _): return current
        case .freeTime(let next, _): return next
        case .doneForToday(let next), .freeDay(let next): return next
        }
    }

    /// The next class to start after now.
    public var nextClass: Occurrence? {
        switch self {
        case .noSchedule: return nil
        case .beforeClasses(let next), .freeTime(let next, _): return next
        case .inClass(_, let next), .doneForToday(let next), .freeDay(let next): return next
        }
    }

    public var currentClass: Occurrence? {
        if case .inClass(let current, _) = self { return current }
        return nil
    }
}

/// The state of one day at one moment: today's classes, what is next, and the status.
public struct DaySnapshot: Sendable {
    public let now: Date
    public let day: LocalDate
    /// Classes overlapping today (including one that started yesterday and runs past midnight).
    public let classes: [Occurrence]
    /// Classes starting after `now`, soonest first, today or later.
    public let upcoming: [Occurrence]
    public let status: ScheduleStatus

    public init(now: Date, day: LocalDate, classes: [Occurrence], upcoming: [Occurrence], status: ScheduleStatus) {
        self.now = now
        self.day = day
        self.classes = classes
        self.upcoming = upcoming
        self.status = status
    }

    public func phase(of occurrence: Occurrence) -> OccurrencePhase {
        if occurrence.end <= now { return .completed }
        if occurrence.contains(now) { return .current }
        return .upcoming
    }

    public var totalCount: Int { classes.count }
    public var completedCount: Int { classes.filter { $0.end <= now }.count }
    /// Classes today that have not finished (current + upcoming).
    public var remainingCount: Int { classes.filter { $0.end > now }.count }
    /// Today's classes that have not finished, in order.
    public var remainingClasses: [Occurrence] { classes.filter { $0.end > now } }

    /// The upcoming classes that fall on the next day that has classes after today.
    public var nextClassDay: (day: LocalDate, classes: [Occurrence])? {
        guard let first = upcoming.first(where: { $0.day != day }) else { return nil }
        return (first.day, upcoming.filter { $0.day == first.day })
    }
}
