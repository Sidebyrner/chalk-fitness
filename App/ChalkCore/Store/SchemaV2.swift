import Foundation
import SwiftData

// SwiftData schema, version 2 (Phase 4): version 1 plus imported activities.
// See docs/DATA_MODEL.md section 7. The server deduplicates; the phone uploads
// Health workouts as sources and reads the merged activities back.

enum ChalkSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        ChalkSchemaV1.models + [Activity.self, ActivitySource.self]
    }

    /// One workout from another sport, after deduplication. Written by the server; the
    /// phone may only change `countsTowardConsistency`.
    @Model final class Activity {
        @Attribute(.unique) var id: UUID
        var sport: String
        var sportFamily: String
        var name: String
        var startAt: Date
        var endAt: Date
        var movingSeconds: Int
        var distanceM: Double?
        var elevationM: Double?
        var avgHR: Double?
        var strain: Double?
        var calories: Double?
        /// "health", "strava", "whoop", in that order when present.
        var sources: [String]
        var countsTowardConsistency: Bool
        /// Set when the activity is a workout also logged in Chalk; it then counts once, as the log.
        var workoutLogId: UUID?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID, sport: String, startAt: Date, endAt: Date) {
            self.id = id
            self.sport = sport
            self.sportFamily = "other"
            self.name = ""
            self.startAt = startAt
            self.endAt = endAt
            self.movingSeconds = Int(endAt.timeIntervalSince(startAt))
            self.sources = []
            self.countsTowardConsistency = true
            self.updatedAt = .now
        }

        var minutes: Int { movingSeconds / 60 }
        /// Counts on its own toward the week: switched on and not already a Chalk log.
        var countsOnItsOwn: Bool { deletedAt == nil && countsTowardConsistency && workoutLogId == nil }
    }

    /// A workout as one source recorded it. The phone writes the Health ones.
    @Model final class ActivitySource {
        @Attribute(.unique) var id: UUID
        var source: String
        var externalId: String
        var healthSourceBundleId: String?
        var sport: String
        var name: String?
        var startAt: Date
        var endAt: Date
        var movingSeconds: Int
        var distanceM: Double?
        var elevationM: Double?
        var avgHR: Double?
        var strain: Double?
        var calories: Double?
        /// Set by the server when it groups the source.
        var activityId: UUID?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID, source: String, externalId: String, sport: String, startAt: Date, endAt: Date) {
            self.id = id
            self.source = source
            self.externalId = externalId
            self.sport = sport
            self.startAt = startAt
            self.endAt = endAt
            self.movingSeconds = Int(endAt.timeIntervalSince(startAt))
            self.updatedAt = .now
        }
    }
}
