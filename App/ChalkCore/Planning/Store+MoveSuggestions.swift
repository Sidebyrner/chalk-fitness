import Foundation
import SwiftData
import ChalkKit

/// Moves worth offering first when adding to a session, so the ones you want are near
/// the top of the picker instead of somewhere in the whole library.
struct MoveSuggestions: Equatable {
    /// Moves you logged most recently, newest first.
    var recent: [UUID] = []
    /// Moves that go with this session: done in it before, or planned next to the moves
    /// it already has.
    var usual: [UUID] = []
    /// The session's name, for the section title.
    var sessionName: String = ""

    var isEmpty: Bool { recent.isEmpty && usual.isEmpty }
}

@MainActor
extension Store {
    /// Suggestions for adding moves to `session`. Moves already in it are left out, and a
    /// move offered as usual is not offered again as recent.
    func moveSuggestions(for session: PlannedSession, limit: Int = 6) -> MoveSuggestions {
        let inSession = Set(blocks(of: session).flatMap { plannedExercises(of: $0) }.map(\.exerciseId))
        let live = Set(((try? context.fetch(FetchDescriptor<Exercise>())) ?? [])
            .filter { $0.deletedAt == nil }.map(\.id))

        let usual = usualMoves(for: session, excluding: inSession)
            .filter { live.contains($0) }
            .prefix(limit)
        let recent = recentMoves(scanning: 400)
            .filter { live.contains($0) && !inSession.contains($0) && !usual.contains($0) }
            .prefix(limit)
        return MoveSuggestions(recent: Array(recent), usual: Array(usual), sessionName: session.name)
    }

    /// Distinct moves from your most recent logged sets, newest first.
    func recentMoves(scanning count: Int) -> [UUID] {
        var d = FetchDescriptor<SetLog>(sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        d.fetchLimit = count
        var seen = Set<UUID>()
        var out: [UUID] = []
        for set in (try? context.fetch(d)) ?? [] where set.deletedAt == nil && !set.isWarmup {
            if seen.insert(set.exerciseId).inserted { out.append(set.exerciseId) }
        }
        return out
    }

    /// Ranked: moves logged when you did this session count most, then moves planned in
    /// other sessions beside the moves this one has, then moves in sessions of the same kind.
    private func usualMoves(for session: PlannedSession, excluding inSession: Set<UUID>) -> [UUID] {
        var score: [UUID: Int] = [:]

        // Done in this session before.
        let sessionId = session.id
        let logs = (try? context.fetch(FetchDescriptor<WorkoutLog>(
            predicate: #Predicate { $0.plannedSessionId == sessionId }))) ?? []
        let logIds = Set(logs.filter { $0.deletedAt == nil }.map(\.id))
        if !logIds.isEmpty {
            for set in (try? context.fetch(FetchDescriptor<SetLog>())) ?? []
            where set.deletedAt == nil && logIds.contains(set.workoutLogId) {
                score[set.exerciseId, default: 0] += 3
            }
        }

        // Planned beside these moves, or in a session of the same kind.
        if let plan = activePlan() {
            for week in weeks(of: plan) {
                for other in sessions(inWeek: week.id) where other.id != session.id && other.deletedAt == nil {
                    let moves = Set(blocks(of: other).flatMap { plannedExercises(of: $0) }.map(\.exerciseId))
                    let shared = moves.intersection(inSession).count
                    let sameKind = other.kind == session.kind && session.kind != .minimum
                    guard shared > 0 || sameKind else { continue }
                    for move in moves { score[move, default: 0] += 2 * shared + (sameKind ? 1 : 0) }
                }
            }
        }

        return score.filter { !inSession.contains($0.key) && $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.uuidString < $1.key.uuidString }
            .map(\.key)
    }
}
