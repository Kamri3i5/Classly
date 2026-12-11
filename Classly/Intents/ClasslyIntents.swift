import AppIntents
import Foundation
import ClasslyCore

/// "What's my next class?" for Siri, Spotlight and the Shortcuts app.
/// Reads the same App Group data the widget uses and answers with the same wording.
struct NextClassIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Class"
    static var description = IntentDescription("Tells you what class is next, when it starts and where.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let storage = AppGroup.store()
        let sessions = storage.loadSessions()
        let settings = storage.loadSettings()
        let engine = ScheduleEngine(settings: settings)
        let now = Date()
        let snapshot = engine.snapshot(of: sessions, at: now)
        let summary = StatusSummary.make(for: snapshot, formatter: TimeFormatter(settings: settings), calendar: engine.calendar)
        let sentence = summary.sentence(at: now)
        return .result(value: sentence, dialog: IntentDialog(stringLiteral: sentence))
    }
}

/// Opens Classly on the Today screen.
struct OpenTodayIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Today's Schedule"
    static var description = IntentDescription("Opens Classly on today's classes.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct ClasslyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextClassIntent(),
            phrases: [
                "What's my next class in \(.applicationName)",
                "Next class in \(.applicationName)",
                "When is my next \(.applicationName) class"
            ],
            shortTitle: "Next Class",
            systemImageName: "clock"
        )
        AppShortcut(
            intent: OpenTodayIntent(),
            phrases: ["Show today's schedule in \(.applicationName)"],
            shortTitle: "Today's Schedule",
            systemImageName: "calendar"
        )
    }
}
