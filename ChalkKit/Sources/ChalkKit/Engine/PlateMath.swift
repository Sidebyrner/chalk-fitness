import Foundation

/// What a lift's weight is loaded on, read from the exercise's equipment, and how a
/// total breaks down into plates. A bar's weight is the total, bar included; a
/// dumbbell's weight is one dumbbell.
public enum LoadTool: Equatable, Sendable {
    case bar(name: String, weight: Double)
    case dumbbell
    /// Plates hung from a dip belt, for weighted pull-ups, chin-ups and dips. The
    /// weight is what is added to bodyweight. Never inferred from equipment alone:
    /// the app picks it for bodyweight moves done on a bar or dip bars.
    case belt
    case plain

    public init(equipment: String) {
        let e = equipment.lowercased()
        if e.contains("trap bar") { self = .bar(name: "trap bar", weight: 45) }
        else if e.contains("safety squat bar") { self = .bar(name: "safety bar", weight: 65) }
        else if e.contains("ez bar") { self = .bar(name: "EZ bar", weight: 25) }
        else if e.contains("dumbbell") || e.contains("kettlebell") { self = .dumbbell }
        else if e.contains("barbell") { self = .bar(name: "bar", weight: 45) }
        else { self = .plain }
    }
}

public enum PlateMath {
    /// Plates a commercial gym has, heaviest first, in pounds.
    public static let plates: [Double] = [45, 35, 25, 10, 5, 2.5]

    public struct Load: Equatable, Sendable {
        /// One side, heaviest (nearest the bar's middle) first.
        public var perSide: [Double]
        /// The total these plates and the bar make. Differs from the asked weight when
        /// it can't be loaded exactly or is under the bar.
        public var loadable: Double
        public var underBar: Bool
    }

    /// The fewest plates for `total` on a bar of `bar` pounds. Rounds down to what can
    /// be loaded with the smallest plate on each side.
    public static func load(_ total: Double, bar: Double) -> Load {
        guard total >= bar else { return Load(perSide: [], loadable: bar, underBar: true) }
        var left = (total - bar) / 2
        var side: [Double] = []
        for plate in plates {
            while left + 0.0001 >= plate {
                side.append(plate)
                left -= plate
            }
        }
        return Load(perSide: side, loadable: bar + 2 * side.reduce(0, +), underBar: false)
    }

    /// The fewest plates for `total` hung on one belt, heaviest first. Rounds down to
    /// what the plates can make.
    public static func stack(_ total: Double) -> [Double] {
        var left = max(0, total)
        var stack: [Double] = []
        for plate in plates {
            while left + 0.0001 >= plate {
                stack.append(plate)
                left -= plate
            }
        }
        return stack
    }

    /// The ruler's step: the exercise's increment, but no coarser than 5 lb, so any
    /// weight the gym can make is one notch away.
    public static func step(increment: Double) -> Double {
        guard increment > 0 else { return 5 }
        return min(increment, 5)
    }
}
