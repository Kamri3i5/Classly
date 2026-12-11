import Foundation
import Observation
import ClasslyCore

/// Form state for adding, editing or duplicating a class.
@Observable
final class ClassEditorViewModel {
    enum RepeatKind: String, CaseIterable, Identifiable {
        case weekly, biweekly, once
        var id: String { rawValue }
        var title: String {
            switch self {
            case .weekly: return "Weekly"
            case .biweekly: return "Every 2 wks"
            case .once: return "Once"
            }
        }
    }

    let mode: EditorMode
    let id: UUID
    let createdAt: Date

    var title: String
    var room: String
    var professor: String
    var notes: String
    var color: ClassColor
    var weekday: Weekday
    /// Wall-clock start and end, edited with time pickers (only hour and minute are used).
    var startTime: Date
    var endTime: Date
    var repeatKind: RepeatKind
    /// For every-other-week classes: whether the first meeting is this week or next.
    var biweeklyStartsThisWeek: Bool
    var onceDate: Date

    @ObservationIgnored private let scheduleCalendar: Calendar
    @ObservationIgnored private let pickerCalendar = Calendar.current
    @ObservationIgnored private let original: ClassSession?

    init(mode: EditorMode, calendar: Calendar, existingCount: Int, now: Date = Date()) {
        self.mode = mode
        self.scheduleCalendar = calendar

        let base: ClassSession
        switch mode {
        case .add(let day):
            let nextHour = min(((calendar.component(.hour, from: now) + 1) % 24), 22)
            base = ClassSession(
                title: "",
                weekday: day ?? Weekday(date: now, calendar: calendar),
                startMinute: nextHour * 60,
                durationMinutes: 90,
                color: ClassColor.suggested(index: existingCount)
            )
            original = nil
        case .edit(let session):
            base = session
            original = session
        case .duplicate(let session):
            base = session
            original = nil
        }

        id = base.id
        createdAt = base.createdAt
        title = base.title
        room = base.room
        professor = base.professor
        notes = base.notes
        color = base.color
        weekday = base.weekday
        let picker = Calendar.current
        startTime = Self.pickerDate(minute: base.startMinute, calendar: picker, now: now)
        endTime = Self.pickerDate(minute: base.endMinuteOfDay, calendar: picker, now: now)

        switch base.recurrence {
        case .weekly:
            repeatKind = .weekly
            biweeklyStartsThisWeek = true
            onceDate = now
        case .biweekly:
            repeatKind = .biweekly
            let engine = ScheduleEngine(calendar: calendar)
            let thisWeeksDay = engine.week(containing: now).first { $0.weekday(in: calendar) == base.weekday }
            biweeklyStartsThisWeek = thisWeeksDay.map { base.occurs(on: $0, calendar: calendar) } ?? true
            onceDate = now
        case .once(let date):
            repeatKind = .once
            biweeklyStartsThisWeek = true
            onceDate = date.noon(in: picker)
        }
    }

    // MARK: Derived

    var navigationTitle: String {
        switch mode {
        case .add: return "New Class"
        case .edit: return "Edit Class"
        case .duplicate: return "Duplicate Class"
        }
    }

    var isEditingExisting: Bool {
        if case .edit = mode { return true }
        return false
    }

    var startMinute: Int { minuteOfDay(startTime) }
    var endMinute: Int { minuteOfDay(endTime) }
    var durationMinutes: Int { ClassSession.duration(fromStart: startMinute, toEnd: endMinute) }
    var endsNextDay: Bool { endMinute < startMinute }

    var durationText: String {
        durationMinutes >= ClassSession.minutesPerDay ? "—" : TimeFormatter.duration(minutes: durationMinutes)
    }

    /// The weekday the class will be saved on (a one-off class takes its date's weekday).
    var effectiveWeekday: Weekday {
        repeatKind == .once ? LocalDate(onceDate, calendar: pickerCalendar).weekday(in: pickerCalendar) : weekday
    }

    var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var hasChanges: Bool {
        guard let original else { return canSave || !room.isEmpty || !professor.isEmpty || !notes.isEmpty }
        return makeSession() != original
    }

    /// Date of the first meeting for an every-other-week class, for the hint under the picker.
    func biweeklyFirstDate(now: Date = Date()) -> Date? {
        anchorDate(now: now)?.noon(in: scheduleCalendar)
    }

    // MARK: Building

    func makeSession(now: Date = Date()) -> ClassSession {
        let recurrence: Recurrence
        switch repeatKind {
        case .weekly:
            recurrence = .weekly
        case .biweekly:
            recurrence = .biweekly(anchor: anchorDate(now: now) ?? LocalDate(now, calendar: scheduleCalendar))
        case .once:
            recurrence = .once(date: LocalDate(onceDate, calendar: pickerCalendar))
        }
        return ClassSession(
            id: id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            weekday: effectiveWeekday,
            startMinute: startMinute,
            durationMinutes: durationMinutes,
            room: room.trimmingCharacters(in: .whitespacesAndNewlines),
            professor: professor.trimmingCharacters(in: .whitespacesAndNewlines),
            color: color,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            recurrence: recurrence,
            createdAt: createdAt
        )
    }

    var validationErrors: [ClassValidationError] {
        ClassValidator.validate(makeSession())
    }

    // MARK: Helpers

    private func anchorDate(now: Date) -> LocalDate? {
        let engine = ScheduleEngine(calendar: scheduleCalendar)
        guard let thisWeek = engine.week(containing: now).first(where: { $0.weekday(in: scheduleCalendar) == weekday }) else {
            return nil
        }
        return biweeklyStartsThisWeek ? thisWeek : thisWeek.adding(days: 7, calendar: scheduleCalendar)
    }

    private func minuteOfDay(_ date: Date) -> Int {
        let parts = pickerCalendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private static func pickerDate(minute: Int, calendar: Calendar, now: Date) -> Date {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: now) ?? now
    }
}
