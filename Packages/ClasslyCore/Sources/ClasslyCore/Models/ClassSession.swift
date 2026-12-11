import Foundation

/// How often a class repeats.
public enum Recurrence: Codable, Hashable, Sendable {
    /// Every week on the class's weekday.
    case weekly
    /// Every other week. The class takes place in the week containing `anchor`
    /// and in every second week before and after it.
    case biweekly(anchor: LocalDate)
    /// A single class on one date.
    case once(date: LocalDate)

    public var isRepeating: Bool {
        if case .once = self { return false }
        return true
    }
}

/// One class in the timetable, defined in wall-clock time.
///
/// Times are stored as minutes after midnight rather than as `Date`s, so
/// "Mondays 13:30" stays 13:30 through daylight saving changes and travel.
/// A class may cross midnight: `startMinute + durationMinutes` can exceed 1440.
public struct ClassSession: Codable, Identifiable, Hashable, Sendable {
    public static let minutesPerDay = 24 * 60
    public static let maximumDurationMinutes = 12 * 60

    public var id: UUID
    public var title: String
    public var weekday: Weekday
    /// Minutes after midnight, 0..<1440.
    public var startMinute: Int
    /// Length of the class in minutes, at least 1.
    public var durationMinutes: Int
    public var room: String
    public var professor: String
    public var color: ClassColor
    public var notes: String
    public var recurrence: Recurrence
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        weekday: Weekday,
        startMinute: Int,
        durationMinutes: Int,
        room: String = "",
        professor: String = "",
        color: ClassColor = .blue,
        notes: String = "",
        recurrence: Recurrence = .weekly,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.weekday = weekday
        self.startMinute = ((startMinute % Self.minutesPerDay) + Self.minutesPerDay) % Self.minutesPerDay
        self.durationMinutes = max(1, durationMinutes)
        self.room = room
        self.professor = professor
        self.color = color
        self.notes = notes
        self.recurrence = recurrence
        // Whole seconds, so the value survives the ISO 8601 JSON round trip unchanged.
        self.createdAt = Date(timeIntervalSince1970: createdAt.timeIntervalSince1970.rounded(.down))
    }

    /// Convenience initializer using hours and minutes, e.g. `start: (13, 30), end: (15, 0)`.
    /// An end earlier than the start means the class ends the next day.
    public init(
        id: UUID = UUID(),
        title: String,
        weekday: Weekday,
        start: (hour: Int, minute: Int),
        end: (hour: Int, minute: Int),
        room: String = "",
        professor: String = "",
        color: ClassColor = .blue,
        notes: String = "",
        recurrence: Recurrence = .weekly
    ) {
        let startMinute = start.hour * 60 + start.minute
        let endMinute = end.hour * 60 + end.minute
        self.init(
            id: id, title: title, weekday: weekday, startMinute: startMinute,
            durationMinutes: Self.duration(fromStart: startMinute, toEnd: endMinute),
            room: room, professor: professor, color: color, notes: notes, recurrence: recurrence
        )
    }

    /// Minutes from `start` to `end`, both minutes after midnight. An end at or
    /// before the start is read as the next day.
    public static func duration(fromStart start: Int, toEnd end: Int) -> Int {
        let difference = end - start
        return difference > 0 ? difference : difference + minutesPerDay
    }

    /// Minutes after midnight of the start day at which the class ends (may exceed 1440).
    public var endMinute: Int { startMinute + durationMinutes }

    /// Wall-clock end time, 0..<1440.
    public var endMinuteOfDay: Int { endMinute % Self.minutesPerDay }

    public var crossesMidnight: Bool { endMinute > Self.minutesPerDay }

    public var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Whether the class takes place (starts) on `date`.
    public func occurs(on date: LocalDate, calendar: Calendar) -> Bool {
        switch recurrence {
        case .weekly:
            return date.weekday(in: calendar) == weekday
        case .biweekly(let anchor):
            guard date.weekday(in: calendar) == weekday else { return false }
            let days = anchor.days(to: date, calendar: calendar)
            // Same week parity as the anchor: 0..<7 days into a 14-day cycle.
            return ((days % 14) + 14) % 14 < 7
        case .once(let onceDate):
            return onceDate == date
        }
    }

    /// A copy with a new identity, optionally moved to another day.
    public func duplicate(to newWeekday: Weekday? = nil, now: Date = Date()) -> ClassSession {
        var copy = self
        copy.id = UUID()
        copy.createdAt = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        if let newWeekday {
            copy.weekday = newWeekday
            if case .once(let date) = recurrence {
                // Keep a one-off class in the same week, on the new weekday.
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
                let shift = newWeekday.rawValue - date.weekday(in: calendar).rawValue
                copy.recurrence = .once(date: date.adding(days: shift, calendar: calendar))
            }
        }
        return copy
    }

    // MARK: Codable (tolerant of missing optional fields in imported files)

    private enum CodingKeys: String, CodingKey {
        case id, title, weekday, startMinute, durationMinutes, room, professor, color, notes, recurrence, createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            title: try c.decode(String.self, forKey: .title),
            weekday: try c.decode(Weekday.self, forKey: .weekday),
            startMinute: try c.decode(Int.self, forKey: .startMinute),
            durationMinutes: try c.decode(Int.self, forKey: .durationMinutes),
            room: try c.decodeIfPresent(String.self, forKey: .room) ?? "",
            professor: try c.decodeIfPresent(String.self, forKey: .professor) ?? "",
            color: (try? c.decodeIfPresent(ClassColor.self, forKey: .color)) ?? .blue,
            notes: try c.decodeIfPresent(String.self, forKey: .notes) ?? "",
            recurrence: try c.decodeIfPresent(Recurrence.self, forKey: .recurrence) ?? .weekly,
            createdAt: try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(weekday, forKey: .weekday)
        try c.encode(startMinute, forKey: .startMinute)
        try c.encode(durationMinutes, forKey: .durationMinutes)
        try c.encode(room, forKey: .room)
        try c.encode(professor, forKey: .professor)
        try c.encode(color, forKey: .color)
        try c.encode(notes, forKey: .notes)
        try c.encode(recurrence, forKey: .recurrence)
        try c.encode(createdAt, forKey: .createdAt)
    }
}

/// The colors a class can be tagged with. Mapped to SwiftUI colors in the UI layer.
public enum ClassColor: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case blue, indigo, purple, pink, red, orange, yellow, green, mint, teal, cyan, brown, gray

    public var id: String { rawValue }

    public var displayName: String { rawValue.capitalized }

    /// A pleasant default for the n-th class a user creates.
    public static func suggested(index: Int) -> ClassColor {
        let rotation: [ClassColor] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .red, .mint, .yellow]
        return rotation[((index % rotation.count) + rotation.count) % rotation.count]
    }
}
