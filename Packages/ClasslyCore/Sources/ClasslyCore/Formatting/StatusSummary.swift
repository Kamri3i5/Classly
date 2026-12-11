import Foundation

/// The words shown for a `ScheduleStatus`, shared by the Today screen, every
/// widget size, and the "Next class" Siri / Shortcuts intent.
public struct StatusSummary: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case noSchedule, beforeClass, inClass, freeTime, done, freeDay
    }

    public var kind: Kind
    /// Small capitalized label: "NEXT CLASS", "CURRENT CLASS", "FREE TIME", "YOU'RE DONE!".
    public var kicker: String
    /// Main line: the class name, or a message such as "No more classes today."
    public var title: String
    /// Second line: "13:30 – 15:00", "Ends at 15:00", "Starts at 16:30", "Enjoy your day."
    public var subtitle: String
    /// "Starts in", "Ends in" or "Free for", shown before a live countdown.
    public var countdownLabel: String?
    /// The moment the live countdown runs to.
    public var countdownTarget: Date?
    /// The class the summary is about (current or next), for colors and deep links.
    public var focus: Occurrence?
    /// The class in progress, for a progress bar.
    public var current: Occurrence?
    public var room: String?
    /// Length of the focused class: "1h 30m".
    public var durationText: String?
    /// Extra line: "Next: Mathematics at 16:30", "Tomorrow: Calculus at 09:00".
    public var footnote: String?

    public init(
        kind: Kind, kicker: String, title: String, subtitle: String,
        countdownLabel: String? = nil, countdownTarget: Date? = nil,
        focus: Occurrence? = nil, current: Occurrence? = nil, room: String? = nil,
        durationText: String? = nil, footnote: String? = nil
    ) {
        self.kind = kind
        self.kicker = kicker
        self.title = title
        self.subtitle = subtitle
        self.countdownLabel = countdownLabel
        self.countdownTarget = countdownTarget
        self.focus = focus
        self.current = current
        self.room = room
        self.durationText = durationText
        self.footnote = footnote
    }

    /// Plain countdown text at `now`, e.g. "Starts in 42 min", for places that cannot show a live timer.
    public func countdownText(at now: Date) -> String? {
        guard let label = countdownLabel, let target = countdownTarget else { return nil }
        return "\(label) \(TimeFormatter.countdown(seconds: target.timeIntervalSince(now)))"
    }

    /// A one-sentence description, used for Siri and accessibility.
    public func sentence(at now: Date) -> String {
        switch kind {
        case .noSchedule:
            return "Your timetable is empty. Add classes in Classly."
        case .beforeClass:
            return [ "Next class: \(title), \(subtitle).", countdownText(at: now).map { "\($0)." }, room.map { "In \($0)." } ]
                .compactMap { $0 }.joined(separator: " ")
        case .inClass:
            return [ "You're in \(title). \(subtitle).", countdownText(at: now).map { "\($0)." }, footnote.map { "\($0)." } ]
                .compactMap { $0 }.joined(separator: " ")
        case .freeTime:
            return [ "Free time. \(title), \(subtitle.lowercasedFirst).", countdownText(at: now).map { "\($0)." } ]
                .compactMap { $0 }.joined(separator: " ")
        case .done, .freeDay:
            return [ "\(title) \(subtitle)", footnote.map { "\($0)." } ].compactMap { $0 }.joined(separator: " ")
        }
    }
}

public extension StatusSummary {
    /// Builds the summary for a snapshot.
    static func make(for snapshot: DaySnapshot, formatter: TimeFormatter, calendar: Calendar) -> StatusSummary {
        let now = snapshot.now
        switch snapshot.status {
        case .noSchedule:
            return StatusSummary(
                kind: .noSchedule, kicker: "CLASSLY", title: "No classes yet",
                subtitle: "Add your timetable to get started."
            )

        case .beforeClasses(let next):
            return StatusSummary(
                kind: .beforeClass, kicker: "NEXT CLASS", title: next.session.trimmedTitle,
                subtitle: formatter.range(of: next.session),
                countdownLabel: "Starts in", countdownTarget: next.start,
                focus: next, room: next.session.room.nonEmpty,
                durationText: TimeFormatter.duration(minutes: next.session.durationMinutes),
                footnote: nil
            )

        case .inClass(let current, let next):
            let footnote: String
            if let next, next.day == snapshot.day {
                footnote = "Next: \(next.session.trimmedTitle) at \(formatter.startTime(of: next.session))"
            } else {
                footnote = "Last class today"
            }
            return StatusSummary(
                kind: .inClass, kicker: "CURRENT CLASS", title: current.session.trimmedTitle,
                subtitle: "Ends at \(formatter.endTime(of: current.session))",
                countdownLabel: "Ends in", countdownTarget: current.end,
                focus: current, current: current, room: current.session.room.nonEmpty,
                durationText: TimeFormatter.duration(minutes: current.session.durationMinutes),
                footnote: footnote
            )

        case .freeTime(let next, _):
            return StatusSummary(
                kind: .freeTime, kicker: "FREE TIME", title: "Next: \(next.session.trimmedTitle)",
                subtitle: "Starts at \(formatter.startTime(of: next.session))",
                countdownLabel: "Free for", countdownTarget: next.start,
                focus: next, room: next.session.room.nonEmpty,
                durationText: TimeFormatter.duration(minutes: next.session.durationMinutes),
                footnote: nil
            )

        case .doneForToday(let next):
            return StatusSummary(
                kind: .done, kicker: "YOU'RE DONE!", title: "No more classes today.",
                subtitle: "Enjoy your day.", focus: next, room: next?.session.room.nonEmpty,
                durationText: next.map { TimeFormatter.duration(minutes: $0.session.durationMinutes) },
                footnote: next.map { laterLine(for: $0, today: snapshot.day, formatter: formatter, calendar: calendar) }
            )

        case .freeDay(let next):
            return StatusSummary(
                kind: .freeDay, kicker: "NO CLASSES TODAY", title: "Free day",
                subtitle: "Enjoy your day.", focus: next, room: next?.session.room.nonEmpty,
                durationText: next.map { TimeFormatter.duration(minutes: $0.session.durationMinutes) },
                footnote: next.map { laterLine(for: $0, today: snapshot.day, formatter: formatter, calendar: calendar) }
            )
        }
    }

    /// "Tomorrow: Calculus at 09:00" / "Monday: Calculus at 09:00" / "Dec 21: Calculus at 09:00".
    static func laterLine(for occurrence: Occurrence, today: LocalDate, formatter: TimeFormatter, calendar: Calendar) -> String {
        "\(dayLabel(for: occurrence.day, today: today, calendar: calendar, locale: formatter.locale)): \(occurrence.session.trimmedTitle) at \(formatter.startTime(of: occurrence.session))"
    }

    /// "Today", "Tomorrow", a weekday name within the coming week, or a short date.
    static func dayLabel(for day: LocalDate, today: LocalDate, calendar: Calendar, locale: Locale) -> String {
        let distance = today.days(to: day, calendar: calendar)
        switch distance {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case 2...6: return day.weekday(in: calendar).name(locale: locale)
        default:
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
            return formatter.string(from: day.noon(in: calendar))
        }
    }
}

extension String {
    /// `nil` for blank strings, otherwise the trimmed string.
    public var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var lowercasedFirst: String {
        guard let first else { return self }
        return first.lowercased() + dropFirst()
    }
}
