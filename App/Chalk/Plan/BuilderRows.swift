import SwiftUI
import ChalkKit

// The rows of the session builder. Every block's header and every move is a row of one
// flat list, so a move can be dragged from one block into another.

enum BuilderRow: Identifiable, Hashable {
    /// A block's title, menu and notes.
    case header(blockId: UUID)
    /// A move in a block that holds a list of moves.
    case move(plannedId: UUID, blockId: UUID)
    /// What a climbing, hangboard, circuit or swim block holds.
    case body(blockId: UUID)
    /// A move-list block with nothing in it yet.
    case empty(blockId: UUID)

    var id: String {
        switch self {
        case let .header(b): "h-\(b)"
        case let .move(p, _): "m-\(p)"
        case let .body(b): "b-\(b)"
        case let .empty(b): "e-\(b)"
        }
    }

    var blockId: UUID {
        switch self {
        case let .header(b), let .body(b), let .empty(b): b
        case let .move(_, b): b
        }
    }

    var isMove: Bool { if case .move = self { true } else { false } }
}

extension BlockType {
    /// Blocks that hold a list of moves, rather than a target, a protocol or a set.
    var holdsMoves: Bool {
        switch self {
        case .warmup, .mainLift, .accessory, .shoulderAccessory, .campus, .cooldown: true
        default: false
        }
    }
}

/// The builder's colour for a block: climbing and pool in theirs, shoulder and mobility
/// work in sand, the rest in the session's own colour.
func builderColor(_ type: BlockType, session: SessionKind) -> Color {
    switch type.family {
    case .climbing: .climb
    case .swimming: .swim
    case .mobility: .mobility
    case .lifting: type == .shoulderAccessory ? .mobility : session.color
    }
}

/// A block's title: what kind of training, what block, and how much is in it.
struct BlockHeaderView: View {
    let block: PlannedBlock
    let sessionKind: SessionKind
    let count: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            PlanKindTile(symbol: block.type.planSymbol, color: builderColor(block.type, session: sessionKind), size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(block.type.family.tag.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(builderColor(block.type, session: sessionKind))
                Text(block.type.label)
                    .font(.display(19, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                // At the largest sizes the count goes under the name, so the name keeps the width.
                if typeSize.isAccessibilitySize { countText }
            }
            Spacer(minLength: 8)
            if !typeSize.isAccessibilitySize { countText }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var countText: some View {
        Text(count)
            .font(.footnote.weight(.medium).monospacedDigit())
            .foregroundStyle(Color.mute)
    }
}

/// The pool's title: every swim set in a row sits under it.
struct PoolHeaderView: View {
    let sessionKind: SessionKind
    let count: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            PlanKindTile(symbol: BlockType.swim.planSymbol, color: .swim, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(BlockFamily.swimming.tag.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.swim)
                Text("Pool")
                    .font(.display(19, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                Text(count)
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .foregroundStyle(Color.mute)
            }
            Spacer(minLength: 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The round "more" button on a block's header.
struct BlockMenuLabel: View {
    var body: some View {
        Image(systemName: "ellipsis")
            .font(.body.weight(.bold))
            .foregroundStyle(Color.ink)
            .frame(width: 44, height: 44)
            .background(Color.tint.opacity(0.7), in: Circle())
            .contentShape(Circle())
    }
}

/// A climbing, hangboard or circuit block, closed: what it asks for in a line.
struct BlockBodySummary: View {
    let block: PlannedBlock
    let open: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(BuilderText.summary(block))
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
                .animation(Motion.snappy, value: BuilderText.summary(block))
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.mute)
                .rotationEffect(.degrees(open ? 180 : 0))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// A move, closed: figure, name and what it asks for.
struct BuilderMoveSummary: View {
    let planned: PlannedExercise
    let exercise: Exercise?
    let open: Bool

    var body: some View {
        HStack(spacing: 12) {
            if let exercise {
                MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 46)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(exercise?.name ?? "Unknown move")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let exercise, exercise.shoulderRisk != .none, !open { ShoulderChip() }
                }
                Text(line)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(Color.ink.opacity(0.72))
                    .contentTransition(.numericText())
                    .animation(Motion.snappy, value: line)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.mute)
                .rotationEffect(.degrees(open ? 180 : 0))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    /// "3 × 8 to 10 · RPE 8 · 1:30 rest".
    private var line: String {
        "\(PlanText.prescription(planned, exercise).replacingOccurrences(of: ", RPE", with: " · RPE")) · \(Format.duration(seconds: planned.restSeconds)) rest"
    }
}

/// The surface behind a move or a block's contents: a rounded card with a little air.
struct BuilderCard: View {
    var highlighted = false

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Color.surface)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(highlighted ? Color.accent.opacity(0.7) : Color.line.opacity(0.7), lineWidth: highlighted ? 1.5 : 1)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, Metrics.margin - 4)
    }
}

extension View {
    /// Places a builder row in the plain list: no separators, the card's insets.
    func builderRow(card: Bool, highlighted: Bool = false) -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: card ? 4 : 0, leading: Metrics.margin + 10, bottom: card ? 4 : 0,
                                      trailing: Metrics.margin + 10))
            .listRowBackground(Group {
                if card { BuilderCard(highlighted: highlighted) } else { Color.clear }
            })
    }
}

enum BuilderText {
    /// One line for a block that isn't a list of moves.
    static func summary(_ block: PlannedBlock) -> String {
        switch block.type {
        case .hangboard:
            let load = (block.loadLb ?? 0) == 0 ? "" : ", \(Format.load(block.loadLb ?? 0, bodyweight: true))"
            let reps = block.reps ?? 6
            let hang = reps > 1 ? "\(reps) × \(block.hangSeconds ?? 7) sec" : "\(block.hangSeconds ?? 7) sec"
            return "\(block.edgeMm ?? 20) mm \(block.grip.label), \(block.sets ?? 4) sets of \(hang)\(load)"
        case .circuit:
            let line = (CircuitPreset.matching(block.circuit).map { "\($0.name): " } ?? "") + block.circuitLine
            return block.targetGrade.map { "\(line), around \($0)" } ?? line
        case .swim:
            guard let set = block.swimSet else { return "No set yet" }
            return "\(set.role.label): \(PoolText.line(set))"
        case .openClimb:
            return "Climb what you like for \(Format.minutes(block.targetMinutes ?? 60))"
        default:
            let grade = block.targetGrade.map { "Around \($0)" }
            let minutes = block.targetMinutes.map { Format.minutes($0) }
            let line = [grade, minutes].compactMap { $0 }.joined(separator: ", ")
            return line.isEmpty ? "Climbing" : line
        }
    }
}
