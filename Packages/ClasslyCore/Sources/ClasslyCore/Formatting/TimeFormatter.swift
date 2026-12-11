import Foundation

/// Formats class times and durations consistently in the app, widgets and notifications.
public final class TimeFormatter: @unchecked Sendable {
    public let format: AppSettings.TimeFormat
    public let locale: Locale
    private let clockFormatter: DateFormatter
    private static let utc = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!

    public init(format: AppSettings.TimeFormat = .system, locale: Locale = .autoupdatingCurrent) {
        self.format = format
        self.locale = locale
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = Self.utc
        switch format {
        case .twentyFourHour:
            formatter.dateFormat = "HH:mm"
        case .twelveHour:
            formatter.dateFormat = "h:mm a"
        case .system:
            formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale) ?? "HH:mm"
        }
        self.clockFormatter = formatter
    }

    public convenience init(settings: AppSettings, locale: Locale = .autoupdatingCurrent) {
        self.init(format: settings.timeFormat, locale: locale)
    }

    /// "13:30" or "1:30 PM" for a number of minutes after midnight (wraps past 24h).
    public func string(minuteOfDay: Int) -> String {
        let minute = ((minuteOfDay % 1440) + 1440) % 1440
        return clockFormatter.string(from: Date(timeIntervalSinceReferenceDate: TimeInterval(minute * 60)))
    }

    /// "13:30 – 15:00"
    public func range(of session: ClassSession) -> String {
        "\(string(minuteOfDay: session.startMinute)) – \(string(minuteOfDay: session.endMinuteOfDay))"
    }

    public func startTime(of session: ClassSession) -> String { string(minuteOfDay: session.startMinute) }
    public func endTime(of session: ClassSession) -> String { string(minuteOfDay: session.endMinuteOfDay) }

    /// "45 min", "1h", "1h 30m".
    public static func duration(minutes: Int) -> String {
        let minutes = max(0, minutes)
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }

    /// A time span rounded up to whole minutes: "42 min", "1h 15m", "<1 min".
    public static func countdown(seconds: TimeInterval) -> String {
        guard seconds > 0 else { return "0 min" }
        if seconds < 60 { return "<1 min" }
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes >= 24 * 60 {
            let days = minutes / (24 * 60)
            return days == 1 ? "1 day" : "\(days) days"
        }
        return duration(minutes: minutes)
    }
}
