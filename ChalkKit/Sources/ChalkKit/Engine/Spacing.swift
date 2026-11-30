import Foundation

/// One scheduled session in the current week, reduced to what the rules need.
public struct WeekSession: Sendable, Equatable, Identifiable {
    public var id: UUID
    /// 0 Monday to 6 Sunday.
    public var day: Int
    public var kind: SessionKind
    public var intensity: Intensity
    /// 1 is highest.
    public var priority: Int
    public var stressesShoulder: Bool
    public var stressesFingers: Bool
    public var hasMaxHangs: Bool
    public var hasLimitBouldering: Bool
    public var status: SessionStatus
    public var minutes: Int

    public init(id: UUID = UUID(), day: Int, kind: SessionKind, intensity: Intensity, priority: Int = 2,
                stressesShoulder: Bool = false, stressesFingers: Bool = false, hasMaxHangs: Bool = false,
                hasLimitBouldering: Bool = false, status: SessionStatus = .planned, minutes: Int = 60) {
        self.id = id
        self.day = day
        self.kind = kind
        self.intensity = intensity
        self.priority = priority
        self.stressesShoulder = stressesShoulder
        self.stressesFingers = stressesFingers
        self.hasMaxHangs = hasMaxHangs
        self.hasLimitBouldering = hasLimitBouldering
        self.status = status
        self.minutes = minutes
    }

    /// Takes up a training day. A minimum workout, a missed or dropped session does not.
    public var isTrainingDay: Bool {
        guard kind != .minimum else { return false }
        switch status {
        case .planned, .inProgress, .done, .partial: return true
        default: return false
        }
    }

    /// Has the day, whatever happened, so nothing else can be moved onto it.
    public var occupiesDay: Bool {
        isTrainingDay || status == .minimum
    }
}

extension Intensity {
    public var rank: Int {
        switch self {
        case .easy: 0
        case .moderate: 1
        case .hard: 2
        }
    }
}

/// ADAPTATION.md section 6.
public enum Spacing {
    public static let maxDaysInARow = 3

    /// Whether `session` may sit on `day`, given the rest of the week. The session
    /// itself is ignored wherever else it appears in `week`.
    public static func allows(_ session: WeekSession, on day: Int, in week: [WeekSession]) -> Bool {
        let others = week.filter { $0.id != session.id && $0.isTrainingDay }

        // 48 hours between finger sessions when either one is hard.
        if session.stressesFingers {
            for other in others where other.stressesFingers && (other.intensity == .hard || session.intensity == .hard) {
                if abs(other.day - day) < 2 { return false }
            }
        }

        // No shoulder-heavy days back to back.
        if session.stressesShoulder {
            for other in others where other.stressesShoulder && abs(other.day - day) <= 1 {
                return false
            }
        }

        // No more than three training days in a row.
        let days = Set(others.map(\.day)).union([day])
        var start = day, end = day
        while days.contains(start - 1) { start -= 1 }
        while days.contains(end + 1) { end += 1 }
        return end - start + 1 <= maxDaysInARow
    }
}
