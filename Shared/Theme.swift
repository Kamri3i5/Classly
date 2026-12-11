import SwiftUI
import ClasslyCore

// Compiled into both the app and the widget extension.

extension ClassColor {
    var color: Color {
        switch self {
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .teal: return .teal
        case .cyan: return .cyan
        case .brown: return .brown
        case .gray: return .gray
        }
    }
}

extension AppSettings.Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension StatusSummary.Kind {
    /// SF Symbol for the status.
    var symbol: String {
        switch self {
        case .noSchedule: return "calendar.badge.plus"
        case .beforeClass: return "clock"
        case .inClass: return "book.fill"
        case .freeTime: return "cup.and.saucer.fill"
        case .done: return "checkmark.seal.fill"
        case .freeDay: return "sun.max.fill"
        }
    }
}

extension StatusSummary {
    /// The accent for this status: the class color when there is a class in focus.
    func tint(useClassColors: Bool = true) -> Color {
        switch kind {
        case .done: return .green
        case .freeDay, .noSchedule: return .accentColor
        case .freeTime: return useClassColors ? (focus?.session.color.color ?? .teal) : .teal
        case .beforeClass, .inClass: return useClassColors ? (focus?.session.color.color ?? .accentColor) : .accentColor
        }
    }
}

enum Metrics {
    static let cardRadius: CGFloat = 22
    static let rowRadius: CGFloat = 18
}

extension Recurrence {
    func label(calendar: Calendar, locale: Locale = .current) -> String {
        switch self {
        case .weekly: return "Every week"
        case .biweekly: return "Every 2 weeks"
        case .once(let date):
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")
            return "Once · " + formatter.string(from: date.noon(in: calendar))
        }
    }
}
