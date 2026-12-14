import Foundation

/// A swim drill's "How it's done" card (SWIMMING.md section 8). Text only: the move
/// figures are upright patterns and don't show swimming.
public struct SwimDrill: Sendable, Equatable, Identifiable {
    /// Stable id, stored on a planned swim block.
    public var id: String
    public var name: String
    public var purpose: String
    public var cues: [String]
    public var stopIf: String

    public static func named(_ id: String) -> SwimDrill? {
        all.first { $0.id == id }
    }

    public static let all: [SwimDrill] = [
        SwimDrill(id: "kick-on-side", name: "Kick on side", purpose: "Balance and the breathing position.",
                  cues: ["Bottom arm long, ear on the arm.", "One goggle stays in the water.", "Small kick from the hip."],
                  stopIf: "You lift your head to breathe."),
        SwimDrill(id: "six-kick-switch", name: "6-kick switch", purpose: "Rotation and timing.",
                  cues: ["Six kicks on one side, then one stroke to the other.", "Rotate from the hips.", "Breathe out underwater."],
                  stopIf: "The switch turns into a scramble."),
        SwimDrill(id: "catch-up", name: "Catch-up", purpose: "A long stroke and a clean entry.",
                  cues: ["One hand waits in front until the other arrives.", "Enter fingertips first.", "Hand in line with the shoulder, not across the middle."],
                  stopIf: "The front shoulder pinches."),
        SwimDrill(id: "fingertip-drag", name: "Fingertip drag", purpose: "A relaxed, high-elbow recovery.",
                  cues: ["Drag your fingertips along the surface.", "The elbow leads.", "The hand enters in front of the shoulder."],
                  stopIf: "You feel it at the top of the shoulder."),
        SwimDrill(id: "snorkel-swim", name: "Snorkel swim", purpose: "Head position and a steady breath out.",
                  cues: ["Eyes down, no breathing turn.", "Breathe out steadily through the snorkel.", "Hands stay outside the centre line."],
                  stopIf: "Water in the snorkel makes you lift your head."),
        SwimDrill(id: "single-arm", name: "Single arm", purpose: "The catch and the pull.",
                  cues: ["The other arm stays long in front.", "Breathe to the side of the working arm.", "Elbow above the hand at the catch."],
                  stopIf: "The working shoulder complains."),
        SwimDrill(id: "fist-swim", name: "Fist swim", purpose: "Using the forearm in the pull.",
                  cues: ["Close both fists.", "Feel the forearm hold the water.", "Open the hands for the last length."],
                  stopIf: "The stroke turns into a windmill."),
        SwimDrill(id: "backstroke-kick", name: "Backstroke kick", purpose: "Hip position and an easy recovery.",
                  cues: ["Ears in the water, chin slightly up.", "Hips at the surface.", "Small, quick kick."],
                  stopIf: "Your neck strains."),
        SwimDrill(id: "breaststroke-arms", name: "Breaststroke arms with flutter kick", purpose: "A gentle change of stroke.",
                  cues: ["A small pull in front of the shoulders.", "No wide sweep.", "Easy flutter kick."],
                  stopIf: "The pull goes wide behind the shoulders."),
        SwimDrill(id: "board-kick", name: "Kick with the board", purpose: "Leg fitness and a break for the arms.",
                  cues: ["Hold the far end of the board lightly.", "Kick from the hips.", "Breathe forward, or use the snorkel."],
                  stopIf: "The arms-forward position aches."),
    ]
}
