import Foundation

/// Problems that stop a class from being saved. Time conflicts are reported
/// separately by `ConflictDetector`, because the user may choose to keep them.
public enum ClassValidationError: Error, Equatable, Sendable, LocalizedError {
    case emptyTitle
    case titleTooLong
    case invalidDuration
    case tooLong

    public var errorDescription: String? {
        switch self {
        case .emptyTitle: return "Give the class a name."
        case .titleTooLong: return "The name is too long (100 characters at most)."
        case .invalidDuration: return "The class must end after it starts."
        case .tooLong: return "A class can't be longer than 12 hours. Check the start and end times."
        }
    }
}

public enum ClassValidator {
    public static func validate(_ session: ClassSession) -> [ClassValidationError] {
        var errors: [ClassValidationError] = []
        if session.trimmedTitle.isEmpty { errors.append(.emptyTitle) }
        if session.trimmedTitle.count > 100 { errors.append(.titleTooLong) }
        if session.durationMinutes <= 0 || session.durationMinutes >= ClassSession.minutesPerDay {
            errors.append(.invalidDuration)
        } else if session.durationMinutes > ClassSession.maximumDurationMinutes {
            errors.append(.tooLong)
        }
        return errors
    }
}
