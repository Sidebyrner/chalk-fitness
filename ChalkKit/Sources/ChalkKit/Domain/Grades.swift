import Foundation

public enum GradeSystem: String, Codable, Sendable, CaseIterable {
    case vScale = "v"
    case yds
}

/// Climbing grades. A grade's index is its position in its system's list, which is
/// what gets stored as `gradeIndex` and charted. Indexes are only comparable within
/// one system.
public enum Grades {
    public static let vScale: [String] = ["VB"] + (0...12).map { "V\($0)" }

    public static let yds: [String] = ["5.6", "5.7", "5.8", "5.9"]
        + (10...13).flatMap { n in ["a", "b", "c", "d"].map { "5.\(n)\($0)" } }

    public static func labels(_ system: GradeSystem) -> [String] {
        switch system {
        case .vScale: vScale
        case .yds: yds
        }
    }

    public static func index(of label: String, in system: GradeSystem) -> Int? {
        labels(system).firstIndex(of: label)
    }

    public static func label(at index: Int, in system: GradeSystem) -> String {
        let all = labels(system)
        return all[min(max(index, 0), all.count - 1)]
    }

    /// Moves a grade up or down, clamped to the ends of the scale. An unknown label
    /// falls back to a sensible middle grade.
    public static func step(_ label: String, by delta: Int, in system: GradeSystem) -> String {
        let start = index(of: label, in: system) ?? defaultIndex(system)
        return self.label(at: start + delta, in: system)
    }

    public static func defaultLabel(_ system: GradeSystem) -> String {
        label(at: defaultIndex(system), in: system)
    }

    static func defaultIndex(_ system: GradeSystem) -> Int {
        switch system {
        case .vScale: 4    // V3
        case .yds: 6       // 5.10c
        }
    }
}
