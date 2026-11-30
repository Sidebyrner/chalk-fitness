import Foundation

/// ADAPTATION.md section 4. Pure: same inputs, same decision.
public enum RecoveryRules {
    public struct Context: Sendable {
        public var today: WeekSession
        public var week: [WeekSession]
        public var reading: RecoveryReading?
        public var yesterdayBand: Band?
        public var thresholds: Thresholds

        public init(today: WeekSession, week: [WeekSession], reading: RecoveryReading?,
                    yesterdayBand: Band?, thresholds: Thresholds = Thresholds()) {
            self.today = today
            self.week = week
            self.reading = reading
            self.yesterdayBand = yesterdayBand
            self.thresholds = thresholds
        }
    }

    public enum Action: Sendable, Equatable {
        /// R1 and R6.
        case none
        /// R2, possibly with R5 on top.
        case scale(Scaling)
        /// R3: today trades places with an easier session later this week.
        case swap(with: UUID)
        /// R3 when no swap fits: today becomes the minimum workout.
        case minimum
        /// R4: today is rest and comes off the week's target.
        case rest
    }

    /// Where removed max hangs go (R2a).
    public enum HangMove: Sendable, Equatable {
        case attach(to: UUID)
        case drop
    }

    public struct Decision: Sendable, Equatable {
        public var rule: String
        public var band: Band?
        /// The band acted on, after R5.
        public var effectiveBand: Band?
        public var action: Action
        public var hangs: HangMove?
    }

    /// Nil when the rules do not apply: the session is under way, done, or not a
    /// planned training session.
    public static func decide(_ c: Context) -> Decision? {
        guard c.today.status == .planned, c.today.kind != .minimum else { return nil }

        // R6
        guard let reading = c.reading else {
            return Decision(rule: "R6", band: nil, effectiveBand: nil, action: .none, hangs: nil)
        }
        let band = c.thresholds.band(reading.score)
        let shortSleep = (reading.sleepHours ?? 24) < c.thresholds.shortSleepHours

        // R4
        if band == .red, c.yesterdayBand == .red {
            return Decision(rule: "R4", band: band, effectiveBand: band, action: .rest, hangs: nil)
        }

        // R3
        if band == .red {
            if c.today.intensity == .easy {
                return scaled(c, rule: "R3", band: band, effective: .red, shortSleep: shortSleep)
            }
            if let partner = swapPartner(c) {
                return Decision(rule: "R3", band: band, effectiveBand: band, action: .swap(with: partner), hangs: nil)
            }
            return Decision(rule: "R3", band: band, effectiveBand: band, action: .minimum, hangs: nil)
        }

        // R5, then R2
        let effective: Band = (shortSleep && band == .green) ? .yellow : band
        if effective == .yellow {
            return scaled(c, rule: shortSleep ? "R5" : "R2", band: band, effective: effective, shortSleep: shortSleep)
        }

        // R1
        return Decision(rule: "R1", band: band, effectiveBand: band, action: .none, hangs: nil)
    }

    private static func scaled(_ c: Context, rule: String, band: Band, effective: Band, shortSleep: Bool) -> Decision {
        let scaling = Scaling(capHighRPE: shortSleep)
        let hangs: HangMove? = c.today.hasMaxHangs ? hangTarget(c) : nil
        return Decision(rule: rule, band: band, effectiveBand: effective, action: .scale(scaling), hangs: hangs)
    }

    /// R2a: the next climbing session this week that keeps 48 hours from every
    /// other finger session, treating the moved hangs as hard.
    static func hangTarget(_ c: Context) -> HangMove {
        var eased = c.today
        eased.intensity = .moderate
        let week = c.week.map { $0.id == eased.id ? eased : $0 }
        let candidates = week
            .filter { $0.day > c.today.day && $0.kind == .climb && $0.status == .planned }
            .sorted { $0.day < $1.day }
        for candidate in candidates {
            var hard = candidate
            hard.intensity = .hard
            hard.stressesFingers = true
            if Spacing.allows(hard, on: candidate.day, in: week) { return .attach(to: candidate.id) }
        }
        return .drop
    }

    /// R3: the earliest later session of lower intensity where both sessions
    /// still pass the spacing rules after trading days.
    static func swapPartner(_ c: Context) -> UUID? {
        let candidates = c.week
            .filter { $0.day > c.today.day && $0.status == .planned && $0.kind != .minimum && $0.intensity.rank < c.today.intensity.rank }
            .sorted { $0.day < $1.day }
        for candidate in candidates {
            var movedToday = c.today
            movedToday.day = candidate.day
            var movedCandidate = candidate
            movedCandidate.day = c.today.day
            let swapped = c.week.map { s -> WeekSession in
                if s.id == movedToday.id { return movedToday }
                if s.id == movedCandidate.id { return movedCandidate }
                return s
            }
            if Spacing.allows(movedToday, on: movedToday.day, in: swapped),
               Spacing.allows(movedCandidate, on: movedCandidate.day, in: swapped) {
                return candidate.id
            }
        }
        return nil
    }
}
