import Foundation
import Observation
import ClasslyCore

/// What the class editor is doing.
enum EditorMode: Hashable {
    case add(Weekday?)
    case edit(ClassSession)
    /// Editing a copy that has not been saved yet.
    case duplicate(ClassSession)
}

/// Navigation state: selected tab and presented sheet, driven by taps and deep links.
@MainActor
@Observable
final class AppRouter {
    enum Tab: Hashable {
        case today, week, settings
    }

    enum Sheet: Identifiable, Hashable {
        case detail(UUID)
        case editor(EditorMode)

        var id: String {
            switch self {
            case .detail(let id): return "detail-\(id.uuidString)"
            case .editor(.add(let day)): return "add-\(day?.rawValue ?? 0)"
            case .editor(.edit(let session)): return "edit-\(session.id.uuidString)"
            case .editor(.duplicate(let session)): return "duplicate-\(session.id.uuidString)"
            }
        }
    }

    var selectedTab: Tab = .today
    var selectedWeekday: Weekday?
    var sheet: Sheet?

    func open(_ url: URL) {
        guard let link = DeepLink(url: url) else { return }
        open(link)
    }

    func open(_ link: DeepLink) {
        switch link {
        case .today:
            sheet = nil
            selectedTab = .today
        case .week(let day):
            sheet = nil
            selectedTab = .week
            if let day { selectedWeekday = day }
        case .classDetail(let id):
            selectedTab = .today
            sheet = .detail(id)
        case .addClass(let day):
            sheet = .editor(.add(day))
        case .settings:
            sheet = nil
            selectedTab = .settings
        }
    }

    func present(_ sheet: Sheet) { self.sheet = sheet }
}
