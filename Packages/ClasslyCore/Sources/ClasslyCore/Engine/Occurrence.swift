import Foundation

/// A class placed on the real time line: one concrete meeting of a `ClassSession`.
public struct Occurrence: Identifiable, Hashable, Sendable {
    public let session: ClassSession
    /// The local day the class starts on.
    public let day: LocalDate
    public let start: Date
    public let end: Date

    public init(session: ClassSession, day: LocalDate, start: Date, end: Date) {
        self.session = session
        self.day = day
        self.start = start
        self.end = end
    }

    public var id: String { "\(session.id.uuidString)@\(day)" }

    public var duration: TimeInterval { end.timeIntervalSince(start) }

    /// True from the start (inclusive) to the end (exclusive).
    public func contains(_ date: Date) -> Bool { start <= date && date < end }

    public func overlaps(_ other: Occurrence) -> Bool { start < other.end && other.start < end }

    public func overlaps(_ interval: DateInterval) -> Bool { start < interval.end && end > interval.start }

    /// 0…1 through the class at `date`.
    public func progress(at date: Date) -> Double {
        guard duration > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(start) / duration))
    }
}

/// Where a class stands relative to "now".
public enum OccurrencePhase: String, Sendable {
    case completed, current, upcoming
}
