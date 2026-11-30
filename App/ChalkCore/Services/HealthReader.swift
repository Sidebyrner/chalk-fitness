import Foundation
import HealthKit
import ChalkKit

/// Reads Apple Health for an estimated recovery score when no Whoop reading
/// exists. Read only: Chalk never writes to Health (CLAUDE.md §2).
final class HealthReader: @unchecked Sendable {
    static let shared = HealthReader()
    let healthStore = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        // Heart rate, energy and distance are what a workout's statistics are built
        // from; without them a workout arrives with no heart rate or distance.
        [HKCategoryType(.sleepAnalysis), HKQuantityType(.restingHeartRate),
         HKQuantityType(.heartRateVariabilitySDNN), HKObjectType.workoutType(),
         HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned),
         HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
         HKQuantityType(.distanceSwimming), HKQuantityType(.distanceDownhillSnowSports),
         HKQuantityType(.distanceCrossCountrySkiing)]
    }

    func requestAccess() async throws {
        try await healthStore.requestAuthorization(toShare: [], read: readTypes)
    }

    /// Today's HRV and resting HR against the two weeks before, and last night's sleep.
    func estimateInputs(for day: Date, calendar: Calendar) async -> RecoveryEstimate.Inputs {
        let start = calendar.startOfDay(for: day)
        let from = calendar.date(byAdding: .day, value: -RecoveryEstimate.baselineDays, to: start) ?? start
        async let hrv = dailyAverages(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), from: from, through: start, calendar: calendar)
        async let rhr = dailyAverages(.restingHeartRate, unit: .count().unitDivided(by: .minute()), from: from, through: start, calendar: calendar)
        async let sleep = sleepHours(endingOn: day, calendar: calendar)
        let h = await hrv, r = await rhr
        return RecoveryEstimate.Inputs(hrv: h[start], hrvHistory: history(h, before: start),
                                       restingHR: r[start], restingHRHistory: history(r, before: start),
                                       sleepHours: await sleep)
    }

    private func history(_ values: [Date: Double], before day: Date) -> [Double] {
        values.filter { $0.key < day }.sorted { $0.key < $1.key }.map(\.value)
    }

    private func dailyAverages(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, through: Date, calendar: Calendar) async -> [Date: Double] {
        let type = HKQuantityType(id)
        guard let end = calendar.date(byAdding: .day, value: 1, to: through) else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: end, options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                    options: .discreteAverage, anchorDate: from,
                                                    intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, results, _ in
                var out: [Date: Double] = [:]
                results?.enumerateStatistics(from: from, to: end) { stats, _ in
                    if let v = stats.averageQuantity()?.doubleValue(for: unit) {
                        out[calendar.startOfDay(for: stats.startDate)] = v
                    }
                }
                continuation.resume(returning: out)
            }
            healthStore.execute(query)
        }
    }

    /// Asleep time between 6 pm the day before and noon. Covers a 1 am bedtime after a close.
    func sleepHours(endingOn day: Date, calendar: Calendar) async -> Double? {
        let midnight = calendar.startOfDay(for: day)
        let start = midnight.addingTimeInterval(-6 * 3600)
        let end = midnight.addingTimeInterval(12 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: HKCategoryType(.sleepAnalysis), predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let asleep = (samples as? [HKCategorySample])?.filter {
                    HKCategoryValueSleepAnalysis.allAsleepValues.contains(HKCategoryValueSleepAnalysis(rawValue: $0.value) ?? .awake)
                } ?? []
                guard !asleep.isEmpty else { return continuation.resume(returning: nil) }
                // Several sources (Watch, Whoop, phone) can overlap; merge intervals before summing.
                let intervals = asleep.map { ($0.startDate, $0.endDate) }.sorted { $0.0 < $1.0 }
                var total: TimeInterval = 0
                var current = intervals[0]
                for next in intervals.dropFirst() {
                    if next.0 <= current.1 {
                        current.1 = max(current.1, next.1)
                    } else {
                        total += current.1.timeIntervalSince(current.0)
                        current = next
                    }
                }
                total += current.1.timeIntervalSince(current.0)
                continuation.resume(returning: total / 3600)
            }
            healthStore.execute(query)
        }
    }
}

/// Keeps today's estimate current when Health is switched on.
@MainActor
enum RecoveryRefresh {
    static let healthKey = "ChalkHealthEnabled"

    static var healthEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: healthKey) }
        set { UserDefaults.standard.set(newValue, forKey: healthKey) }
    }

    /// Also brings in Health workouts, so they count before the server has merged them.
    static func refreshEstimate(store: Store, now: Date = .now) async {
        guard healthEnabled, HealthReader.isAvailable else { return }
        await HealthWorkoutImport.run(context: store.context, now: now)
        let inputs = await HealthReader.shared.estimateInputs(for: now, calendar: store.calendar)
        guard let score = RecoveryEstimate.score(inputs) else { return }
        store.saveRecovery(score: score, sleepHours: inputs.sleepHours, source: .estimate, on: now,
                           hrv: inputs.hrv, restingHR: inputs.restingHR)
    }
}
