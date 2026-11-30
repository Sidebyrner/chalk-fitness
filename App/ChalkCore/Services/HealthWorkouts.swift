import Foundation
import HealthKit
import SwiftData
import ChalkKit

/// Workouts from Apple Health (a Garmin, the Watch, or apps that write there) become
/// activity sources. The server merges them with Strava and Whoop; the phone reads the
/// merged activities back. Read only, like everything Chalk does with Health.
struct HealthWorkout: Sendable {
    let uuid: UUID
    let sport: String
    let bundleId: String
    let startAt: Date
    let endAt: Date
    let movingSeconds: Int
    let distanceM: Double?
    let elevationM: Double?
    var avgHR: Double?
    var maxHR: Double?
    let calories: Double?
}

extension HealthReader {
    /// Days of Health workouts looked at on each sync. Older ones are left as they are.
    static let workoutWindowDays = 60

    func workouts(since start: Date) async -> [HealthWorkout]? {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)
        let samples: [HKWorkout]? = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: .workoutType(), predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, samples, error in
                continuation.resume(returning: error == nil ? (samples as? [HKWorkout] ?? []) : nil)
            }
            healthStore.execute(query)
        }
        guard var mapped = samples?.map(Self.map) else { return nil }
        // Apps such as Whoop and Garmin Connect save the workout and its heart-rate
        // samples separately, so the workout itself carries no heart-rate totals.
        // Then the samples recorded during the workout give the average and max.
        for i in mapped.indices where mapped[i].avgHR == nil {
            guard let hr = await heartRate(from: mapped[i].startAt, to: mapped[i].endAt) else { continue }
            mapped[i].avgHR = hr.avg
            mapped[i].maxHR = mapped[i].maxHR ?? hr.max
        }
        return mapped
    }

    /// Average and max heart rate from every sample inside the window, or nil when there are none.
    private func heartRate(from start: Date, to end: Date) async -> (avg: Double, max: Double)? {
        guard end > start else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [.strictStartDate, .strictEndDate])
        let bpm = HKUnit.count().unitDivided(by: .minute())
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: HKQuantityType(.heartRate), quantitySamplePredicate: predicate,
                                          options: [.discreteAverage, .discreteMax]) { _, stats, _ in
                guard let avg = stats?.averageQuantity()?.doubleValue(for: bpm),
                      let max = stats?.maximumQuantity()?.doubleValue(for: bpm) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: (avg.rounded(), max.rounded()))
            }
            healthStore.execute(query)
        }
    }

    private static func map(_ w: HKWorkout) -> HealthWorkout {
        let distanceTypes: [HKQuantityTypeIdentifier] = [.distanceWalkingRunning, .distanceCycling, .distanceSwimming, .distanceDownhillSnowSports, .distanceCrossCountrySkiing]
        let distance = distanceTypes.lazy.compactMap { w.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: .meter()) }.first
        let elevation = (w.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter())
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let heart = w.statistics(for: HKQuantityType(.heartRate))
        let hr = heart?.averageQuantity()?.doubleValue(for: bpm)
        let maxHR = heart?.maximumQuantity()?.doubleValue(for: bpm)
        let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
        return HealthWorkout(uuid: w.uuid, sport: sport(w.workoutActivityType), bundleId: w.sourceRevision.source.bundleIdentifier,
                             startAt: w.startDate, endAt: w.endDate, movingSeconds: Int(w.duration),
                             distanceM: distance.map { $0.rounded() }, elevationM: elevation.map { $0.rounded() },
                             avgHR: hr.map { $0.rounded() }, maxHR: maxHR.map { $0.rounded() }, calories: kcal.map { $0.rounded() })
    }

    static func sport(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: "run"
        case .cycling, .handCycling: "ride"
        case .walking: "walk"
        case .hiking: "hike"
        case .swimming: "swim"
        case .snowboarding: "snowboard"
        case .downhillSkiing, .crossCountrySkiing: "ski"
        case .climbing: "climb"
        case .traditionalStrengthTraining, .functionalStrengthTraining, .crossTraining, .coreTraining: "strength"
        case .yoga, .pilates, .flexibility, .mindAndBody: "yoga"
        case .elliptical, .rowing, .stairClimbing, .stairs, .highIntensityIntervalTraining, .mixedCardio, .jumpRope: "cardio"
        default: "other"
        }
    }
}

@MainActor
enum HealthWorkoutImport {
    /// Brings the last 60 days of Health workouts into `ActivitySource`, changing only
    /// what differs so unchanged workouts are not sent again. A workout deleted from
    /// Health inside the window is marked deleted here too.
    static func run(context: ModelContext, now: Date = .now) async {
        guard RecoveryRefresh.healthEnabled, HealthReader.isAvailable else { return }
        // Asks only for types not yet answered, such as heart rate for someone who
        // switched Health on before Chalk read it. Otherwise it returns at once.
        try? await HealthReader.shared.requestAccess()
        let since = now.addingTimeInterval(-Double(HealthReader.workoutWindowDays) * 86_400)
        guard let workouts = await HealthReader.shared.workouts(since: since) else { return }
        let existing = ((try? context.fetch(FetchDescriptor<ActivitySource>(predicate: #Predicate { $0.source == "health" }))) ?? [])
        var byId = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var seen = Set<UUID>()

        for w in workouts {
            let id = StableId.named("source|health|\(w.uuid.uuidString)")
            seen.insert(id)
            let record = byId[id] ?? {
                let r = ActivitySource(id: id, source: "health", externalId: w.uuid.uuidString, sport: w.sport, startAt: w.startAt, endAt: w.endAt)
                context.insert(r)
                byId[id] = r
                return r
            }()
            let before = SyncEngine.hash(record.encode()) + String(describing: record.deletedAt)
            record.sport = w.sport
            record.healthSourceBundleId = w.bundleId
            record.startAt = w.startAt
            record.endAt = w.endAt
            record.movingSeconds = w.movingSeconds
            record.distanceM = w.distanceM
            record.elevationM = w.elevationM
            record.avgHR = w.avgHR
            record.maxHR = w.maxHR
            record.calories = w.calories
            record.deletedAt = nil
            if SyncEngine.hash(record.encode()) + String(describing: record.deletedAt) != before { record.updatedAt = now }
        }
        for record in existing where record.deletedAt == nil && record.startAt >= since && !seen.contains(record.id) {
            record.deletedAt = now
            record.updatedAt = now
        }
        try? context.save()
    }
}
