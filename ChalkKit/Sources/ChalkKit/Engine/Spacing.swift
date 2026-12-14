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

    /// Takes up a training day. A minimum workout, an easy swim-only day, a missed or
    /// dropped session does not.
    public var isTrainingDay: Bool {
        guard kind != .minimum, !isEasySwim else { return false }
        switch status {
        case .planned, .inProgress, .done, .partial: return true
        default: return false
        }
    }

    /// An easy or technique swim-only day: it never counts as a training day.
    public var isEasySwim: Bool { kind == .swim && intensity == .easy }

    /// Has the day, whatever happened, so nothing else can be moved onto it.
    public var occupiesDay: Bool {
        if isTrainingDay || status == .minimum { return true }
        guard kind == .swim else { return false }
        switch status {
        case .planned, .inProgress, .done, .partial: return true
        default: return false
        }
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

    /// Why a session can't sit on a day, so the plan editor can say so.
    public enum Conflict: Sendable, Equatable {
        /// Within 48 hours of another finger session, one of them hard. `with` is its day.
        case fingers(with: Int)
        /// Back to back with another shoulder-heavy day.
        case shoulder(with: Int)
        /// It would make more than three training days in a row.
        case tooManyInARow(Int)
    }

    /// The first rule `session` would break on `day`, or nil when it fits. The session
    /// itself is ignored wherever else it appears in `week`.
    public static func conflict(_ session: WeekSession, on day: Int, in week: [WeekSession]) -> Conflict? {
        let others = week.filter { $0.id != session.id && $0.isTrainingDay }
        if session.stressesFingers {
            for other in others where other.stressesFingers && (other.intensity == .hard || session.intensity == .hard) {
                if abs(other.day - day) < 2 { return .fingers(with: other.day) }
            }
        }
        if session.stressesShoulder {
            for other in others where other.stressesShoulder && abs(other.day - day) <= 1 {
                return .shoulder(with: other.day)
            }
        }
        // An easy swim-only day doesn't add to a run of training days.
        guard !session.isEasySwim else { return nil }
        let days = Set(others.map(\.day)).union([day])
        var start = day, end = day
        while days.contains(start - 1) { start -= 1 }
        while days.contains(end + 1) { end += 1 }
        let run = end - start + 1
        return run > maxDaysInARow ? .tooManyInARow(run) : nil
    }

    /// Whether `session` may sit on `day`, given the rest of the week.
    public static func allows(_ session: WeekSession, on day: Int, in week: [WeekSession]) -> Bool {
        conflict(session, on: day, in: week) == nil
    }
}
