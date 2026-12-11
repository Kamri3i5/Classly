import Foundation

/// The file format for Settings ▸ Export / Import.
public struct ScheduleBackup: Codable, Equatable, Sendable {
    public static let formatIdentifier = "app.classly.backup"
    public static let currentVersion = 1

    public var format: String
    public var version: Int
    public var exportedAt: Date
    public var sessions: [ClassSession]
    public var settings: AppSettings?

    public init(sessions: [ClassSession], settings: AppSettings?, exportedAt: Date = Date()) {
        self.format = Self.formatIdentifier
        self.version = Self.currentVersion
        self.exportedAt = exportedAt
        self.sessions = sessions
        self.settings = settings
    }

    public enum ImportError: LocalizedError, Equatable {
        case notABackup
        case newerVersion(Int)

        public var errorDescription: String? {
            switch self {
            case .notABackup: return "This file isn't a Classly backup."
            case .newerVersion(let v): return "This backup was made by a newer version of Classly (format \(v))."
            }
        }
    }

    public func encoded() throws -> Data {
        try SharedStore.encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> ScheduleBackup {
        let backup: ScheduleBackup
        do {
            backup = try SharedStore.decoder.decode(ScheduleBackup.self, from: data)
        } catch {
            throw ImportError.notABackup
        }
        guard backup.format == formatIdentifier else { throw ImportError.notABackup }
        guard backup.version <= currentVersion else { throw ImportError.newerVersion(backup.version) }
        return backup
    }
}

/// The timetable as a value, with the editing operations the app offers.
/// Kept free of UI so every operation is unit-tested.
public struct Timetable: Equatable, Sendable {
    public private(set) var sessions: [ClassSession]

    public init(sessions: [ClassSession] = []) {
        self.sessions = sessions
    }

    public func session(id: UUID) -> ClassSession? {
        sessions.first { $0.id == id }
    }

    /// Classes on `weekday`, in start-time order.
    public func sessions(on weekday: Weekday) -> [ClassSession] {
        sessions.filter { $0.weekday == weekday }
            .sorted { ($0.startMinute, $0.durationMinutes, $0.title) < ($1.startMinute, $1.durationMinutes, $1.title) }
    }

    /// Adds a new class, or replaces the class with the same id.
    public mutating func upsert(_ session: ClassSession) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
    }

    @discardableResult
    public mutating func delete(id: UUID) -> ClassSession? {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return nil }
        return sessions.remove(at: index)
    }

    /// Copies a class (to another weekday if given) and adds the copy.
    @discardableResult
    public mutating func duplicate(id: UUID, to weekday: Weekday? = nil, now: Date = Date()) -> ClassSession? {
        guard let original = session(id: id) else { return nil }
        let copy = original.duplicate(to: weekday, now: now)
        sessions.append(copy)
        return copy
    }

    public mutating func replaceAll(with sessions: [ClassSession]) {
        self.sessions = sessions
    }

    /// Imports classes: same id replaces, new ids are added. Returns how many were added and updated.
    @discardableResult
    public mutating func merge(_ incoming: [ClassSession]) -> (added: Int, updated: Int) {
        var added = 0, updated = 0
        for session in incoming {
            if sessions.contains(where: { $0.id == session.id }) { updated += 1 } else { added += 1 }
            upsert(session)
        }
        return (added, updated)
    }
}
