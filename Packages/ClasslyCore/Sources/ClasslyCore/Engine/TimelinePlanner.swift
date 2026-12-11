import Foundation

/// Decides when the widget's content must change.
///
/// WidgetKit cannot refresh every second, and each timeline reload spends a
/// limited daily budget. So the widget gets one timeline that already contains
/// an entry for every moment its static content changes: each class start,
/// each class end and each midnight. Live countdowns between those moments are
/// drawn by `Text(timerInterval:)` / `ProgressView(timerInterval:)`, which the
/// system animates without reloading the widget.
public struct TimelinePlan: Equatable, Sendable {
    /// Entry dates, ascending, starting at "now".
    public let entryDates: [Date]
    /// When WidgetKit should ask for a new timeline.
    public let reloadDate: Date
}

public struct TimelinePlanner: Sendable {
    public let engine: ScheduleEngine
    /// How far ahead the timeline reaches.
    public var horizon: TimeInterval
    /// Upper bound on entries, to keep the widget extension's memory use small.
    public var maxEntries: Int

    public init(engine: ScheduleEngine, horizon: TimeInterval = 36 * 3600, maxEntries: Int = 120) {
        self.engine = engine
        self.horizon = horizon
        self.maxEntries = max(2, maxEntries)
    }

    public func plan(for sessions: [ClassSession], from now: Date) -> TimelinePlan {
        let end = now.addingTimeInterval(horizon)
        var dates = Set<Date>()

        for occurrence in engine.occurrences(of: sessions, overlapping: DateInterval(start: now, end: end)) {
            if occurrence.start > now && occurrence.start <= end { dates.insert(occurrence.start) }
            if occurrence.end > now && occurrence.end <= end { dates.insert(occurrence.end) }
        }

        // Midnights: "today" changes even when no class starts or ends.
        var midnight = engine.startOfNextDay(after: now)
        while midnight <= end {
            dates.insert(midnight)
            midnight = engine.startOfNextDay(after: midnight)
        }

        var sorted = [now] + dates.sorted()
        var reloadDate = end
        if sorted.count > maxEntries {
            sorted = Array(sorted.prefix(maxEntries))
            reloadDate = sorted.last ?? end
        }
        return TimelinePlan(entryDates: sorted, reloadDate: reloadDate)
    }
}
