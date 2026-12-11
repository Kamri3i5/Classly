import WidgetKit
import Foundation
import ClasslyCore

/// Everything one widget render needs, computed ahead of time for its date.
struct ClasslyEntry: TimelineEntry {
    let date: Date
    let snapshot: DaySnapshot
    let summary: StatusSummary
    let settings: AppSettings
    let formatter: TimeFormatter
    let calendar: Calendar
    let isEmpty: Bool
    /// True when the widget cannot reach the App Group (signing not set up).
    let storageUnavailable: Bool

    var deepLink: URL {
        if isEmpty { return DeepLink.addClass(nil).url }
        if let id = summary.focus?.session.id { return DeepLink.classDetail(id).url }
        return DeepLink.today.url
    }
}

/// Builds the widget timeline from the shared timetable.
///
/// One entry is created for every moment the displayed content changes (class
/// starts, class ends, midnight) over the next 36 hours; countdowns between
/// entries animate on their own. The app also calls
/// `WidgetCenter.reloadAllTimelines()` whenever the timetable or settings change.
struct ClasslyTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClasslyEntry {
        Self.previewEntry(at: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (ClasslyEntry) -> Void) {
        let data = Self.load()
        if context.isPreview && data.sessions.isEmpty {
            completion(Self.previewEntry(at: Date()))
        } else {
            completion(Self.entry(at: Date(), data: data))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClasslyEntry>) -> Void) {
        let data = Self.load()
        let now = Date()
        let engine = ScheduleEngine(settings: data.settings)
        let plan = TimelinePlanner(engine: engine).plan(for: data.sessions, from: now)
        let entries = plan.entryDates.map { Self.entry(at: $0, data: data) }
        completion(Timeline(entries: entries, policy: .after(plan.reloadDate)))
    }

    // MARK: Building entries

    struct StoredData {
        let sessions: [ClassSession]
        let settings: AppSettings
        let shared: Bool
    }

    static func load() -> StoredData {
        let store = AppGroup.store()
        return StoredData(sessions: store.loadSessions(), settings: store.loadSettings(), shared: store.isShared)
    }

    static func entry(at date: Date, data: StoredData) -> ClasslyEntry {
        let engine = ScheduleEngine(settings: data.settings)
        let formatter = TimeFormatter(settings: data.settings)
        let snapshot = engine.snapshot(of: data.sessions, at: date, upcomingLimit: 12)
        return ClasslyEntry(
            date: date,
            snapshot: snapshot,
            summary: StatusSummary.make(for: snapshot, formatter: formatter, calendar: engine.calendar),
            settings: data.settings,
            formatter: formatter,
            calendar: engine.calendar,
            isEmpty: data.sessions.isEmpty,
            storageUnavailable: !data.shared
        )
    }

    /// Realistic sample content for the widget gallery.
    static func previewEntry(at date: Date) -> ClasslyEntry {
        let settings = AppSettings()
        let calendar = settings.makeCalendar()
        let data = StoredData(sessions: SampleSchedule.preview(now: date, calendar: calendar), settings: settings, shared: true)
        let built = Self.entry(at: date, data: data)
        return ClasslyEntry(
            date: built.date, snapshot: built.snapshot, summary: built.summary, settings: built.settings,
            formatter: built.formatter, calendar: built.calendar, isEmpty: false, storageUnavailable: false
        )
    }
}
