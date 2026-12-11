import Foundation

/// Reads and writes the timetable and settings as JSON files in a directory
/// that both the app and the widget extension can reach (the App Group container).
///
/// Files are written atomically (write to a temporary file, then rename), so the
/// widget never reads a half-written file even if it runs while the app saves.
public final class SharedStore: @unchecked Sendable {
    public enum Location: Equatable, Sendable {
        /// The App Group container: the widget sees the same data.
        case appGroup(String)
        /// The app's own Application Support folder: used when the App Group is
        /// not configured or not provisioned. The widget cannot see this data.
        case local
        /// A custom directory (tests).
        case custom
    }

    public static let scheduleFileName = "schedule.json"
    public static let settingsFileName = "settings.json"

    public let directory: URL
    public let location: Location
    private let fileManager = FileManager.default

    public init(directory: URL, location: Location = .custom) {
        self.directory = directory
        self.location = location
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// The store in the App Group container named by `identifier`, or a local
    /// fallback if the container is not available on this build.
    public static func shared(appGroupIdentifier identifier: String?) -> SharedStore {
        #if canImport(Darwin)
        if let identifier, !identifier.isEmpty,
           let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return SharedStore(
                directory: container.appendingPathComponent("Classly", isDirectory: true),
                location: .appGroup(identifier)
            )
        }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return SharedStore(directory: base.appendingPathComponent("Classly", isDirectory: true), location: .local)
    }

    public var isShared: Bool {
        if case .appGroup = location { return true }
        return false
    }

    // MARK: Schedule

    private struct ScheduleFile: Codable {
        var version: Int = 1
        var sessions: [ClassSession]
    }

    public func loadSessions() -> [ClassSession] {
        guard let data = try? Data(contentsOf: url(Self.scheduleFileName)) else { return [] }
        return (try? Self.decoder.decode(ScheduleFile.self, from: data))?.sessions ?? []
    }

    public func saveSessions(_ sessions: [ClassSession]) throws {
        let data = try Self.encoder.encode(ScheduleFile(sessions: sessions))
        try data.write(to: url(Self.scheduleFileName), options: .atomic)
    }

    // MARK: Settings

    public func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: url(Self.settingsFileName)) else { return AppSettings() }
        return (try? Self.decoder.decode(AppSettings.self, from: data)) ?? AppSettings()
    }

    public func saveSettings(_ settings: AppSettings) throws {
        let data = try Self.encoder.encode(settings)
        try data.write(to: url(Self.settingsFileName), options: .atomic)
    }

    // MARK: Helpers

    private func url(_ name: String) -> URL {
        directory.appendingPathComponent(name, isDirectory: false)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
