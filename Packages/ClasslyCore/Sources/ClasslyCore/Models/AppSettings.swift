import Foundation

/// User preferences, shared with the widget through the App Group.
public struct AppSettings: Codable, Equatable, Sendable {
    public enum Appearance: String, Codable, CaseIterable, Identifiable, Sendable {
        case system, light, dark
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .system: return "System"
            case .light: return "Light"
            case .dark: return "Dark"
            }
        }
    }

    public enum TimeFormat: String, Codable, CaseIterable, Identifiable, Sendable {
        case system, twelveHour, twentyFourHour
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .system: return "System"
            case .twelveHour: return "12-hour"
            case .twentyFourHour: return "24-hour"
            }
        }
    }

    /// Reminder lead times the user can choose from, in minutes.
    public static let leadTimeOptions = [5, 10, 15, 30, 60]

    public var appearance: Appearance = .system
    public var timeFormat: TimeFormat = .system
    /// 1 = Sunday, 2 = Monday, 7 = Saturday; `nil` follows the device region.
    public var firstWeekday: Int? = nil
    /// When set, class times are read in this time zone instead of the device's.
    public var scheduleTimeZoneID: String? = nil

    public var notificationsEnabled: Bool = false
    /// Minutes before a class to send a reminder; one reminder per value.
    public var notificationLeadTimes: [Int] = [10]

    public var widgetShowsRoom: Bool = true
    public var widgetShowsProfessor: Bool = false
    public var widgetUsesClassColors: Bool = true
    public var widgetShowsTomorrow: Bool = true

    public init() {}

    /// The time zone class times are interpreted in.
    public var scheduleTimeZone: TimeZone {
        scheduleTimeZoneID.flatMap(TimeZone.init(identifier:)) ?? TimeZone.autoupdatingCurrent
    }

    /// Whether class times follow a fixed zone that differs from the device's current one.
    public func isTimeZoneLocked(differentFrom device: TimeZone = .current) -> Bool {
        guard let id = scheduleTimeZoneID, let zone = TimeZone(identifier: id) else { return false }
        return zone.identifier != device.identifier
    }

    /// The calendar every schedule calculation uses: Gregorian weekday numbering,
    /// the schedule's time zone, and the chosen first day of the week.
    public func makeCalendar(locale: Locale = .autoupdatingCurrent) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = scheduleTimeZone
        if let firstWeekday, (1...7).contains(firstWeekday) {
            calendar.firstWeekday = firstWeekday
        } else {
            calendar.firstWeekday = Calendar.autoupdatingCurrent.firstWeekday
        }
        return calendar
    }

    /// Lead times with duplicates and invalid values removed, largest first.
    public var normalizedLeadTimes: [Int] {
        Array(Set(notificationLeadTimes.filter { $0 > 0 && $0 <= 24 * 60 })).sorted(by: >)
    }

    // MARK: Codable (missing keys fall back to defaults so older files keep loading)

    private enum CodingKeys: String, CodingKey {
        case appearance, timeFormat, firstWeekday, scheduleTimeZoneID
        case notificationsEnabled, notificationLeadTimes
        case widgetShowsRoom, widgetShowsProfessor, widgetUsesClassColors, widgetShowsTomorrow
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        appearance = (try? c.decodeIfPresent(Appearance.self, forKey: .appearance)) ?? d.appearance
        timeFormat = (try? c.decodeIfPresent(TimeFormat.self, forKey: .timeFormat)) ?? d.timeFormat
        firstWeekday = (try? c.decodeIfPresent(Int.self, forKey: .firstWeekday)) ?? d.firstWeekday
        scheduleTimeZoneID = (try? c.decodeIfPresent(String.self, forKey: .scheduleTimeZoneID)) ?? d.scheduleTimeZoneID
        notificationsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled)) ?? d.notificationsEnabled
        notificationLeadTimes = (try? c.decodeIfPresent([Int].self, forKey: .notificationLeadTimes)) ?? d.notificationLeadTimes
        widgetShowsRoom = (try? c.decodeIfPresent(Bool.self, forKey: .widgetShowsRoom)) ?? d.widgetShowsRoom
        widgetShowsProfessor = (try? c.decodeIfPresent(Bool.self, forKey: .widgetShowsProfessor)) ?? d.widgetShowsProfessor
        widgetUsesClassColors = (try? c.decodeIfPresent(Bool.self, forKey: .widgetUsesClassColors)) ?? d.widgetUsesClassColors
        widgetShowsTomorrow = (try? c.decodeIfPresent(Bool.self, forKey: .widgetShowsTomorrow)) ?? d.widgetShowsTomorrow
    }
}
