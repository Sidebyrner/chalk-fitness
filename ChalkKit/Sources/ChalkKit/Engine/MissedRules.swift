import Foundation

/// ADAPTATION.md section 5: what happens to a session that was not done.
public enum MissedRules {
    public enum Outcome: Sendable, Equatable {
        /// M2: to a free day later this week. It has no clock time until re-booked.
        case move(toDay: Int)
        /// M3: its main lifts fold into a later lifting session.
        case merge(into: UUID)
        /// M4: it takes the day of a lower-priority session, which is dropped.
        case replace(UUID)
        /// M4 and M5: it is dropped.
        case drop
    }

    /// - Parameters:
    ///   - today: 0 Monday to 6 Sunday.
    ///   - allowToday: false after 9 pm, when nothing moves onto today.
    public static func reshuffle(_ missed: WeekSession, week: [WeekSession], today: Int, allowToday: Bool) -> Outcome {
        let firstDay = allowToday ? today : today + 1
        guard firstDay <= 6 else { return .drop }

        // M2
        for day in firstDay...6 where !week.contains(where: { $0.id != missed.id && $0.day == day && $0.occupiesDay }) {
            if Spacing.allows(missed, on: day, in: week) { return .move(toDay: day) }
        }

        let remaining = week
            .filter { $0.id != missed.id && $0.day >= firstDay && $0.status == .planned && $0.kind != .minimum }
            .sorted { $0.day < $1.day }

        // M3: lifting only.
        if missed.kind == .lift, let target = remaining.first(where: { $0.kind == .lift }) {
            return .merge(into: target.id)
        }

        // M4: the least protected of the missed session and what remains goes.
        guard let victim = (remaining + [missed]).min(by: { protection($0) < protection($1) }), victim.id != missed.id else {
            return .drop
        }
        let without = week.filter { $0.id != victim.id }
        return Spacing.allows(missed, on: victim.day, in: without) ? .replace(victim.id) : .drop
    }

    /// Higher is more protected: climbing, then lifting, then anything else;
    /// within a kind, by plan priority; later in the week loses ties.
    static func protection(_ s: WeekSession) -> Int {
        let kind: Int = switch s.kind {
        case .climb: 300
        case .lift: 200
        default: 100
        }
        return kind - s.priority * 10 - s.day
    }

    /// M3: which accessories the receiving session sheds, lowest priority (last)
    /// first, until the added minutes fit within `slack` of the original length.
    public static func shed(adding added: Int, removable: [(id: UUID, minutes: Int)], slack: Int = 10) -> [UUID] {
        var over = added - slack
        var removed: [UUID] = []
        for item in removable.reversed() where over > 0 {
            removed.append(item.id)
            over -= item.minutes
        }
        return removed
    }
}
