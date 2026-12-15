import Foundation
import SwiftData
import ChalkKit

/// Picking moves without filling anything in: each move gets a prescription (your last
/// one for it, or the default for its pattern) and lands in the block it belongs in.
@MainActor
extension Store {
    /// Block order within a session; a new block is slotted in by this.
    /// Swimming comes last: the pool is after the gym (SWIMMING.md).
    static let blockOrder: [BlockType] = [.warmup, .mainLift, .hangboard, .limitBoulder, .board, .campus, .routes, .circuit,
                                          .volume, .openClimb, .accessory, .shoulderAccessory, .cooldown, .swim]

    /// What a move gets when added: your most recent prescription for it, or its defaults.
    func prescription(for exercise: Exercise) -> DefaultPrescription {
        let defaults = DefaultPrescription.for(pattern: exercise.pattern, category: exercise.category, measure: exercise.measure)
        let exerciseId = exercise.id
        var d = FetchDescriptor<PlannedExercise>(predicate: #Predicate { $0.exerciseId == exerciseId },
                                                 sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        d.fetchLimit = 4
        guard let last = ((try? context.fetch(d)) ?? []).first(where: { $0.deletedAt == nil }) else { return defaults }
        return .init(sets: last.sets, repMin: last.repMin, repMax: last.repMax, rpeTarget: last.rpeTarget,
                     restSeconds: last.restSeconds, progression: last.progression, role: defaults.role)
    }

    static func blockType(for role: DefaultPrescription.Role) -> BlockType {
        switch role {
        case .main: .mainLift
        case .accessory: .accessory
        case .shoulder: .shoulderAccessory
        case .mobility: .cooldown
        }
    }

    /// Adds the moves to a session in the order picked, each in its block. Main lifts past
    /// the second go to accessories, so a long pick list still reads sensibly.
    @discardableResult
    func addMoves(_ exercises: [Exercise], to session: PlannedSession, now: Date = .now) -> [PlannedExercise] {
        var added: [PlannedExercise] = []
        for exercise in exercises {
            var type = Self.blockType(for: prescription(for: exercise).role)
            if type == .mainLift, let main = blocks(of: session).first(where: { $0.type == .mainLift }),
               plannedExercises(of: main).count >= 2 {
                type = .accessory
            }
            let block = blocks(of: session).first { $0.type == type } ?? addBlockInOrder(type, in: session, now: now)
            added.append(add(exercise, to: block, now: now))
        }
        session.updatedAt = now
        save()
        return added
    }

    /// A new block of `type`, placed among the session's blocks by `blockOrder`.
    @discardableResult
    func addBlockInOrder(_ type: BlockType, in session: PlannedSession, now: Date = .now) -> PlannedBlock {
        let block = addBlock(to: session, type: type, now: now)
        let rank = { (t: BlockType) in Self.blockOrder.firstIndex(of: t) ?? Self.blockOrder.count }
        let sorted = blocks(of: session).sorted { (rank($0.type), $0.order) < (rank($1.type), $1.order) }
        reorder(sorted, now: now)
        return block
    }
}
