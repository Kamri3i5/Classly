import Foundation

/// URLs that open a specific screen: used by widgets and notifications.
///
///     classly://today
///     classly://week          classly://week/2   (2 = Monday)
///     classly://class/<UUID>
///     classly://add           classly://add/2
///     classly://settings
public enum DeepLink: Equatable, Hashable, Sendable {
    case today
    case week(Weekday?)
    case classDetail(UUID)
    case addClass(Weekday?)
    case settings

    public static let scheme = "classly"

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        let host = url.host?.lowercased() ?? ""
        let argument = url.pathComponents.first { $0 != "/" }
        switch host {
        case "", "today":
            self = .today
        case "week":
            self = .week(argument.flatMap(Int.init).flatMap(Weekday.init(rawValue:)))
        case "class":
            guard let argument, let id = UUID(uuidString: argument) else { return nil }
            self = .classDetail(id)
        case "add":
            self = .addClass(argument.flatMap(Int.init).flatMap(Weekday.init(rawValue:)))
        case "settings":
            self = .settings
        default:
            return nil
        }
    }

    public var url: URL {
        let path: String
        switch self {
        case .today: path = "today"
        case .week(let day): path = day.map { "week/\($0.rawValue)" } ?? "week"
        case .classDetail(let id): path = "class/\(id.uuidString)"
        case .addClass(let day): path = day.map { "add/\($0.rawValue)" } ?? "add"
        case .settings: path = "settings"
        }
        return URL(string: "\(Self.scheme)://\(path)")!
    }
}
