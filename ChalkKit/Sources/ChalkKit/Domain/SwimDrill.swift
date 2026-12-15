import Foundation

/// A swim drill's card (SWIMMING.md section 8): what it is for, how to do it, what goes wrong,
/// what it should feel like, and when to stop.
///
/// The catalogue lives in `shared/swim-drills.json`, which the server and `routines.py` read.
/// `all` is the same list for the phone, where ChalkKit cannot reach files outside the package;
/// `SwimTests.drillsMatchSharedCatalogue` fails if the two ever differ. Ids are stored on planned
/// swim blocks and swim logs, so never rename one.
public struct SwimDrill: Codable, Sendable, Equatable, Identifiable {
    /// How much a drill asks of the shoulder (SWIMMING.md section 4).
    public enum ShoulderLoad: String, Codable, Sendable, CaseIterable, Comparable {
        case low, moderate, high

        public var label: String {
            switch self {
            case .low: "Easy on the shoulder"
            case .moderate: "Some shoulder load"
            case .high: "Hard on the shoulder"
            }
        }

        private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
        public static func < (a: Self, b: Self) -> Bool { a.rank < b.rank }
    }

    /// A common way the drill goes wrong, and the fix.
    public struct Fault: Codable, Sendable, Equatable {
        public var fault: String
        public var fix: String

        public init(fault: String, fix: String) {
            self.fault = fault
            self.fix = fix
        }
    }

    /// Stable id, stored on a planned swim block and a swim log.
    public var id: String
    public var name: String
    public var purpose: String
    /// Three short cues, in the order to think of them.
    public var cues: [String]
    public var faults: [Fault]
    /// What it should feel like when it's right.
    public var feel: String
    public var gear: [SwimGear]
    public var shoulderLoad: ShoulderLoad
    /// Why it has that shoulder load.
    public var shoulderNote: String
    /// The phases of the 26 week progression it suits (`SwimPhase` raw values, 1 to 5).
    public var phases: [Int]
    /// A simpler drill that builds toward this one.
    public var easier: String?
    /// The next drill along.
    public var harder: String?
    public var stopIf: String
    /// SWIMMING.md's evidence label: S, M, C or O.
    public var evidence: String

    public init(id: String, name: String, purpose: String, cues: [String], faults: [Fault] = [], feel: String = "",
                gear: [SwimGear] = [], shoulderLoad: ShoulderLoad = .low, shoulderNote: String = "",
                phases: [Int] = [1, 2, 3, 4, 5], easier: String? = nil, harder: String? = nil,
                stopIf: String, evidence: String = "C") {
        self.id = id
        self.name = name
        self.purpose = purpose
        self.cues = cues
        self.faults = faults
        self.feel = feel
        self.gear = gear
        self.shoulderLoad = shoulderLoad
        self.shoulderNote = shoulderNote
        self.phases = phases
        self.easier = easier
        self.harder = harder
        self.stopIf = stopIf
        self.evidence = evidence
    }

    /// How a drill felt, logged as 1 to 5 on a swim (`SwimLog.feel`). Index 0 is feel 1.
    public static let feelScale = ["Fell apart", "Shaky", "Getting there", "Smooth", "Clicked"]

    /// "Smooth" for 4; nil outside 1 to 5.
    public static func feelLabel(_ feel: Int) -> String? {
        feelScale.indices.contains(feel - 1) ? feelScale[feel - 1] : nil
    }

    public static func named(_ id: String) -> SwimDrill? {
        all.first { $0.id == id }
    }

    /// The name inside a sentence: "6-kick switch", "catch-up".
    public var inlineName: String {
        guard let first = name.first, name.dropFirst().first?.isLowercase ?? true else { return name }
        return first.lowercased() + name.dropFirst()
    }

    public static let all: [SwimDrill] = SwimDrillCatalogue.all
}
