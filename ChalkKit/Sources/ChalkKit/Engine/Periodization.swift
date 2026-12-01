import Foundation

/// The phase of a training week (ADAPTATION.md section 11, rules B1 to B4).
public enum Phase: String, Codable, Sendable, CaseIterable {
    /// As written: the weight climbs by P5.
    case build
    /// Main lifts a half RPE harder; the reps hold, so the weight carries it.
    case intensify
    /// Half the sets, two RPE easier, same weight. Not counted for progression.
    case deload
    /// In season: leg and hinge accessories lose a set, the rest as written.
    case maintain

    public var label: String {
        switch self {
        case .build: "Building"
        case .intensify: "Intensifying"
        case .deload: "Deload"
        case .maintain: "Maintaining"
        }
    }

    /// One line for Today.
    public var summary: String {
        switch self {
        case .build: "Sets as written; the weight goes up when you earn it."
        case .intensify: "Main lifts stop a half RPE later. Same reps, heavier."
        case .deload: "Half the sets, easier effort, same weight. Recovery is the work this week."
        case .maintain: "Fewer leg sets to keep your legs fresh for riding. Mobility as written."
        }
    }
}

/// Where a week sits in its block.
public struct BlockPosition: Sendable, Equatable {
    public var phase: Phase
    /// 0-based week within the block.
    public var week: Int
    public var length: Int

    public init(phase: Phase, week: Int, length: Int) {
        self.phase = phase
        self.week = week
        self.length = length
    }

    public var isLastWeek: Bool { week == length - 1 }
}

public enum Periodization {
    public static let defaultPattern: [Phase] = [.build, .build, .intensify, .deload]
    /// B4: this many red days in the last seven make the week a deload.
    public static let redDaysForDeload = 5
    public static let intensifyRPEStep = 0.5
    public static let rpeCap = 9.0
    public static let deloadRPEDrop = 2.0

    /// B1: the phase of the week containing `date`. The pattern repeats from the week of
    /// `blockStart`; weeks before it count as its first week.
    public static func position(on date: Date, blockStart: Date, pattern: [Phase], calendar: Calendar) -> BlockPosition {
        let phases = pattern.isEmpty ? defaultPattern : pattern
        let index = WeekMath.templateWeekIndex(planStart: blockStart, date: date, weekCount: phases.count, calendar: calendar)
        return BlockPosition(phase: phases[index], week: index, length: phases.count)
    }

    /// B2: what a phase does to one exercise. Warm-ups, mobility and shoulder work are
    /// never changed; prehab has its own progression.
    public static func adjust(_ phase: Phase, sets: Int, rpe: Double?, block: BlockType, area: BodyArea?) -> (sets: Int, rpe: Double?) {
        guard block == .mainLift || block == .accessory else { return (sets, rpe) }
        switch phase {
        case .build:
            return (sets, rpe)
        case .intensify:
            guard block == .mainLift else { return (sets, rpe) }
            return (sets, rpe.map { min(rpeCap, $0 + intensifyRPEStep) })
        case .deload:
            return (max(1, (sets + 1) / 2), rpe.map { max(5, $0 - deloadRPEDrop) })
        case .maintain:
            guard block == .accessory, area == .legs else { return (sets, rpe) }
            return (max(1, sets - 1), rpe)
        }
    }

    /// B4: the last seven days of recovery, oldest first. Five or more red days turn the
    /// current week into a deload, whatever the pattern says.
    public static func needsDeload(lastSevenDays bands: [Band?]) -> Bool {
        bands.suffix(7).filter { $0 == .red }.count >= redDaysForDeload
    }
}
