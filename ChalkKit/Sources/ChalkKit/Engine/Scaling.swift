import Foundation

/// How a session is eased on a low-recovery day (R2, with R5 on top).
public struct Scaling: Codable, Sendable, Equatable {
    public var rpeDrop: Double
    public var accessorySetCut: Int
    /// Limit and project bouldering becomes volume about two grades under max.
    public var limitToVolume: Bool
    /// Max hangs come out today and move (R2a).
    public var removeMaxHangs: Bool
    /// R5: no set planned at RPE 9 or above.
    public var capHighRPE: Bool

    public init(rpeDrop: Double = 1, accessorySetCut: Int = 1, limitToVolume: Bool = true,
                removeMaxHangs: Bool = true, capHighRPE: Bool = false) {
        self.rpeDrop = rpeDrop
        self.accessorySetCut = accessorySetCut
        self.limitToVolume = limitToVolume
        self.removeMaxHangs = removeMaxHangs
        self.capHighRPE = capHighRPE
    }

    public static let volumeGradeDrop = 2
    public static let rpeCeiling: Double = 8

    /// Sets and RPE target for one planned exercise in a block of this type.
    public func adjust(sets: Int, rpe: Double?, block: BlockType) -> (sets: Int, rpe: Double?) {
        var sets = sets
        var rpe = rpe
        switch block {
        case .mainLift:
            rpe = rpe.map { $0 - rpeDrop }
        case .accessory, .shoulderAccessory:
            if sets > 1 { sets = max(1, sets - accessorySetCut) }
        default:
            break
        }
        if capHighRPE, let r = rpe, r >= 9 { rpe = Self.rpeCeiling }
        return (sets, rpe)
    }

    /// Whether a block survives today.
    public func keeps(_ block: BlockType) -> Bool {
        !(removeMaxHangs && block == .hangboard)
    }
}
