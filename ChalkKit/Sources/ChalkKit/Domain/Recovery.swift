import Foundation

public enum Band: String, Codable, Sendable, CaseIterable {
    case green, yellow, red

    public var label: String {
        switch self {
        case .green: "Recovered well"
        case .yellow: "Recovery is middling"
        case .red: "Recovery is low"
        }
    }
}

/// Where a reading came from. Whoop arrives in Phase 4; until then a score
/// typed in from the Whoop app is `manual`, and Health data gives `estimate`.
public enum RecoverySource: String, Codable, Sendable {
    case whoop, manual, estimate

    /// Higher wins when a day has more than one reading.
    public var preference: Int {
        switch self {
        case .whoop: 3
        case .manual: 2
        case .estimate: 1
        }
    }

    public var label: String {
        switch self {
        case .whoop: "Whoop"
        case .manual: "Entered"
        case .estimate: "Estimated"
        }
    }
}

public struct RecoveryReading: Sendable, Equatable {
    public var score: Int
    public var sleepHours: Double?
    public var source: RecoverySource

    public init(score: Int, sleepHours: Double? = nil, source: RecoverySource) {
        self.score = min(100, max(0, score))
        self.sleepHours = sleepHours
        self.source = source
    }
}

public struct Thresholds: Sendable, Equatable {
    public var greenMin: Int
    public var redMax: Int
    public var shortSleepHours: Double

    public init(greenMin: Int = 67, redMax: Int = 33, shortSleepHours: Double = 5) {
        self.greenMin = greenMin
        self.redMax = redMax
        self.shortSleepHours = shortSleepHours
    }

    public func band(_ score: Int) -> Band {
        if score >= greenMin { return .green }
        if score <= redMax { return .red }
        return .yellow
    }
}
