import Foundation
import Observation
import SwiftUI
import WidgetKit
import ClasslyCore

/// The app's single source of truth for the timetable and settings.
///
/// Every change is saved to the App Group, then the widgets are asked to reload
/// and the class reminders are rescheduled, so the three always agree.
@MainActor
@Observable
final class ScheduleStore {
    private(set) var timetable: Timetable
    private(set) var settings: AppSettings
    /// Set when saving fails, shown as an alert.
    var errorMessage: String?
    /// Bumped on significant time / time zone changes so views recompute.
    private(set) var clockRevision = 0

    @ObservationIgnored private let storage: SharedStore
    @ObservationIgnored private let notifications: NotificationManager
    @ObservationIgnored private let reloadsWidgets: Bool

    init(storage: SharedStore = AppGroup.store(), notifications: NotificationManager = .shared, reloadsWidgets: Bool = true) {
        self.storage = storage
        self.notifications = notifications
        self.reloadsWidgets = reloadsWidgets
        self.timetable = Timetable(sessions: storage.loadSessions())
        self.settings = storage.loadSettings()
    }

    // MARK: Derived values

    var sessions: [ClassSession] { timetable.sessions }
    var calendar: Calendar { settings.makeCalendar() }
    var engine: ScheduleEngine { ScheduleEngine(calendar: calendar) }
    var formatter: TimeFormatter { TimeFormatter(settings: settings) }
    var isUsingSharedStorage: Bool { storage.isShared }
    var storageDescription: String {
        switch storage.location {
        case .appGroup(let id): return id
        case .local: return "This device only (App Group unavailable)"
        case .custom: return storage.directory.path
        }
    }

    func snapshot(at date: Date) -> DaySnapshot {
        _ = clockRevision
        return engine.snapshot(of: sessions, at: date, upcomingLimit: 12)
    }

    func summary(for snapshot: DaySnapshot) -> StatusSummary {
        StatusSummary.make(for: snapshot, formatter: formatter, calendar: calendar)
    }

    func session(id: UUID) -> ClassSession? { timetable.session(id: id) }

    func sessions(on weekday: Weekday) -> [ClassSession] { timetable.sessions(on: weekday) }

    func conflicts(for candidate: ClassSession) -> [ScheduleConflict] {
        ConflictDetector(engine: engine).conflicts(for: candidate, in: sessions, from: Date())
    }

    /// Weekdays in display order, honoring the first-day-of-week setting.
    var orderedWeekdays: [Weekday] { Weekday.ordered(startingAt: calendar.firstWeekday) }

    // MARK: Editing

    func save(_ session: ClassSession) {
        var cleaned = session
        cleaned.title = session.trimmedTitle
        cleaned.room = session.room.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.professor = session.professor.trimmingCharacters(in: .whitespacesAndNewlines)
        timetable.upsert(cleaned)
        commitSessions()
    }

    func delete(id: UUID) {
        timetable.delete(id: id)
        commitSessions()
    }

    @discardableResult
    func duplicate(id: UUID, to weekday: Weekday? = nil) -> ClassSession? {
        let copy = timetable.duplicate(id: id, to: weekday)
        commitSessions()
        return copy
    }

    func replaceAll(with sessions: [ClassSession]) {
        timetable.replaceAll(with: sessions)
        commitSessions()
    }

    @discardableResult
    func merge(_ sessions: [ClassSession]) -> (added: Int, updated: Int) {
        let result = timetable.merge(sessions)
        commitSessions()
        return result
    }

    func loadSampleWeek() {
        timetable.merge(SampleSchedule.week())
        commitSessions()
    }

    // MARK: Settings

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        var copy = settings
        change(&copy)
        guard copy != settings else { return }
        settings = copy
        do {
            try storage.saveSettings(copy)
        } catch {
            errorMessage = "Couldn't save settings: \(error.localizedDescription)"
        }
        propagate()
    }

    /// A SwiftUI binding to one setting.
    func binding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { newValue in self.updateSettings { $0[keyPath: keyPath] = newValue } }
        )
    }

    // MARK: Backup

    func makeBackup() -> ScheduleBackup {
        ScheduleBackup(sessions: sessions, settings: settings)
    }

    // MARK: System events

    /// Call when the app becomes active: picks up changes, rolls one-shot reminders forward.
    func refreshOnForeground() {
        let onDisk = storage.loadSessions()
        if onDisk != sessions { timetable.replaceAll(with: onDisk) }
        propagate()
    }

    /// Call on time zone changes, midnight, or manual clock changes.
    func handleSignificantTimeChange() {
        clockRevision += 1
        propagate()
    }

    func reloadWidgets() {
        guard reloadsWidgets else { return }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Private

    private func commitSessions() {
        do {
            try storage.saveSessions(sessions)
        } catch {
            errorMessage = "Couldn't save your timetable: \(error.localizedDescription)"
        }
        propagate()
    }

    private func propagate() {
        reloadWidgets()
        notifications.reschedule(sessions: sessions, settings: settings)
    }
}
