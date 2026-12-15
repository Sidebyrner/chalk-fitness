import Foundation
import ChalkKit

// One-tap starting points in the session builder, taken from the routines in
// docs/CLIMBING.md and the swim templates in docs/SWIMMING.md §7. Each one fills in the
// numbers; everything stays editable afterwards.

/// A climbing circuit's shape: 4x4s, linked circuits, on the minute, ARC, route intervals.
struct CircuitPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let style: CircuitStyle
    let rounds: Int
    let perRound: Int
    var workSeconds = 60
    var restSeconds = 0
    let roundRestSeconds: Int

    static let all: [CircuitPreset] = [
        CircuitPreset(id: "4x4", name: "4x4", style: .rounds, rounds: 4, perRound: 4, roundRestSeconds: 240),
        CircuitPreset(id: "linked", name: "Linked", style: .rounds, rounds: 5, perRound: 3, roundRestSeconds: 240),
        CircuitPreset(id: "otm", name: "On the minute", style: .everyInterval, rounds: 2, perRound: 8,
                      workSeconds: 60, roundRestSeconds: 300),
        CircuitPreset(id: "arc", name: "ARC 20", style: .timed, rounds: 2, perRound: 1,
                      workSeconds: 1200, roundRestSeconds: 600),
        CircuitPreset(id: "intervals", name: "Route intervals", style: .timed, rounds: 1, perRound: 10,
                      workSeconds: 60, restSeconds: 60, roundRestSeconds: 0),
    ]

    var circuit: Circuit {
        Circuit(style: style, rounds: rounds, perRound: perRound, workSeconds: workSeconds,
                restSeconds: restSeconds, roundRestSeconds: roundRestSeconds)
    }

    /// What it is for and how hard to pick the problems, in the coach's voice.
    var note: String {
        switch id {
        case "4x4": "Power endurance. Problems two or three grades below your max. Run it 2 to 4 weeks, then switch."
        case "linked": "Power endurance. Three problems three or four below max, linked into 15 to 25 moves."
        case "otm": "Power endurance and technique when tired. A problem two to four below max at the top of each minute."
        case "arc": "Easy, continuous climbing on low-angle terrain, no pump, about 2 of 10. Good on a low recovery day."
        default: "A less steep wall at about 4 of 10, never to failure. Climb for longer as it gets easy."
        }
    }

    /// The preset these numbers match, if any.
    static func matching(_ circuit: Circuit) -> CircuitPreset? {
        all.first { p in
            p.style == circuit.style && p.rounds == circuit.rounds && p.perRound == circuit.perRound
                && p.roundRestSeconds == circuit.roundRestSeconds
                && (p.style == .rounds || p.workSeconds == circuit.workSeconds)
                && (p.style != .timed || p.restSeconds == circuit.restSeconds)
        }
    }
}

/// A hangboard protocol: repeaters or max hangs.
struct HangPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let hangSeconds: Int
    let restSeconds: Int
    let reps: Int
    let sets: Int
    let setRestSeconds: Int

    static let all: [HangPreset] = [
        HangPreset(id: "repeaters", name: "Repeaters 7:3", hangSeconds: 7, restSeconds: 3, reps: 6, sets: 4, setRestSeconds: 180),
        HangPreset(id: "max", name: "Max hangs", hangSeconds: 10, restSeconds: 0, reps: 1, sets: 3, setRestSeconds: 180),
    ]

    var note: String {
        id == "max"
            ? "10 second hangs at a load you could hold for 13. Bodyweight or less."
            : "About half of your max effort. Finger strength endurance."
    }

    static func matching(_ block: PlannedBlock) -> HangPreset? {
        all.first { p in
            p.hangSeconds == (block.hangSeconds ?? 7) && p.reps == (block.reps ?? 6) && p.sets == (block.sets ?? 4)
                && p.setRestSeconds == (block.setRestSeconds ?? 180) && (p.reps == 1 || p.restSeconds == (block.restSeconds ?? 3))
        }
    }
}

/// A whole pool session in one tap: warm-up, drills, main set and cool-down.
struct SwimShape: Identifiable {
    let id: String
    let name: String
    let note: String
    let sets: [SwimSet]

    var metres: Int { sets.reduce(0) { $0 + $1.metres } }

    static let all: [SwimShape] = [
        SwimShape(id: "short", name: "Short swim", note: "About 12 minutes. It always counts as the day's swim.", sets: [
            SwimSet(role: .warmup, distanceM: 100),
            SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 15, drill: "catch-up"),
            SwimSet(role: .main, reps: 4, distanceM: 25, restSeconds: 15, effort: .steady),
            SwimSet(role: .cooldown, distanceM: 100),
        ]),
        SwimShape(id: "technique", name: "Technique", note: "Form first: drills, then easy swimming, counting strokes.", sets: [
            SwimSet(role: .warmup, stroke: .choice, distanceM: 200),
            SwimSet(role: .drill, stroke: .drill, reps: 6, distanceM: 50, restSeconds: 20, drill: "catch-up"),
            SwimSet(role: .main, reps: 4, distanceM: 50, restSeconds: 15),
            SwimSet(role: .cooldown, stroke: .back, distanceM: 100),
        ]),
        SwimShape(id: "aerobic", name: "Aerobic", note: "Steady hundreds with short rests, then some kick.", sets: [
            SwimSet(role: .warmup, distanceM: 200),
            SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 15, drill: "six-kick-switch"),
            SwimSet(role: .main, reps: 6, distanceM: 100, restSeconds: 20, effort: .steady),
            SwimSet(role: .kick, stroke: .kick, reps: 4, distanceM: 25, restSeconds: 15, gear: [.kickboard]),
            SwimSet(role: .cooldown, distanceM: 100),
        ]),
        SwimShape(id: "css", name: "CSS", note: "Hundreds at your CSS pace, hard but even. Once you can swim 400 steadily.", sets: [
            SwimSet(role: .warmup, distanceM: 200),
            SwimSet(role: .warmup, reps: 4, distanceM: 50, restSeconds: 15, effort: .steady),
            SwimSet(role: .main, reps: 8, distanceM: 100, restSeconds: 15, effort: .css),
            SwimSet(role: .cooldown, distanceM: 100),
        ]),
        SwimShape(id: "speed", name: "Speed", note: "Short and quick with full recovery.", sets: [
            SwimSet(role: .warmup, distanceM: 200),
            SwimSet(role: .warmup, reps: 4, distanceM: 50, restSeconds: 15, effort: .steady),
            SwimSet(role: .main, reps: 10, distanceM: 25, restSeconds: 40, effort: .fast),
            SwimSet(role: .main, reps: 2, distanceM: 100, restSeconds: 120, effort: .css),
            SwimSet(role: .cooldown, distanceM: 100),
        ]),
        SwimShape(id: "long", name: "Long swim", note: "For a day you only swim. Set the long one to this phase's distance.", sets: [
            SwimSet(role: .warmup, distanceM: 200),
            SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 50, restSeconds: 20, drill: "catch-up"),
            SwimSet(role: .main, distanceM: 600, effort: .steady),
            SwimSet(role: .cooldown, distanceM: 100),
        ]),
    ]
}

@MainActor
extension Store {
    func apply(_ preset: CircuitPreset, to block: PlannedBlock, now: Date = .now) {
        block.circuitRaw = preset.style.rawValue
        block.sets = preset.rounds
        block.reps = preset.perRound
        block.hangSeconds = preset.workSeconds
        block.restSeconds = preset.restSeconds
        block.setRestSeconds = preset.roundRestSeconds
        // ARC is easy terrain; it has no grade to aim at.
        if preset.id == "arc" { block.targetGrade = nil } else if block.targetGrade == nil { block.targetGrade = "V3" }
        touch(block, now: now)
    }

    func apply(_ preset: HangPreset, to block: PlannedBlock, now: Date = .now) {
        block.hangSeconds = preset.hangSeconds
        block.restSeconds = preset.restSeconds
        block.reps = preset.reps
        block.sets = preset.sets
        block.setRestSeconds = preset.setRestSeconds
        touch(block, now: now)
    }

    /// One swim set at the end of the session's pool sets.
    @discardableResult
    func addSwimSet(_ set: SwimSet = SwimSet(role: .main, distanceM: 200), to session: PlannedSession,
                    now: Date = .now) -> PlannedBlock {
        let block = addBlockInOrder(.swim, in: session, now: now)
        block.swimSet = set
        touch(block, now: now)
        return block
    }

    /// Adds a whole swim, set by set, after any pool sets already there.
    @discardableResult
    func addSwimShape(_ shape: SwimShape, to session: PlannedSession, now: Date = .now) -> [PlannedBlock] {
        shape.sets.map { addSwimSet($0, to: session, now: now) }
    }

    /// Takes several blocks off at once, such as all of a pool's sets; undoable as one.
    func remove(_ blocks: [PlannedBlock], label: String, now: Date = .now) -> Removal {
        var removal = Removal(label: label)
        for block in blocks {
            let taken = remove(block, now: now)
            removal.blocks += taken.blocks
            removal.exercises += taken.exercises
        }
        return removal
    }
}
