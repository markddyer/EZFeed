import EZFeedRules
import Foundation
import HealthKit

/// What Apple Health gave this time the app opened (CEO-6, CEO-13). Read fresh, held in memory only, never saved in
/// the synced profile (N10).
struct HealthSnapshot: Sendable, Equatable {
    var weightKg: Double?
    var weightAt: Date?
    var heightCm: Double?
    var days: [HealthDay] = []

    static let none = HealthSnapshot()

    /// E6: readings outside the ranges are ignored; the newest good reading wins.
    static func make(weights: [(kg: Double, at: Date)], heightsCm: [(cm: Double, at: Date)], days: [HealthDay])
        -> HealthSnapshot {
        let weight = weights.filter { HealthRanges.weightKg.contains($0.kg) }.max { $0.at < $1.at }
        let height = heightsCm.filter { HealthRanges.heightCm.contains($0.cm) }.max { $0.at < $1.at }
        return HealthSnapshot(weightKg: weight?.kg, weightAt: weight?.at, heightCm: height?.cm, days: days)
    }
}

/// CEO-6: Health has no weight from the last 7 days ("lose some weight") or 14 days (other goals): ask for one.
enum WeightCheck {
    static func needsWeight(lastReading: Date?, goal: Goal, now: Date) -> Bool {
        guard let lastReading else { return true }
        let days = goal == .loseWeight ? 7.0 : 14.0
        return now.timeIntervalSince(lastReading) > days * 86_400
    }
}

/// Reads Apple Health on the phone, read only (CEO T3, ENG-T8).
struct HealthReader: Sendable {
    private let store = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.bodyMass), HKQuantityType(.height), HKQuantityType(.basalEnergyBurned),
        HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate),
    ]

    func requestAccess() async -> Bool {
        guard Self.isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            return true
        } catch {
            return false
        }
    }

    func read(now: Date, calendar: Calendar) async -> HealthSnapshot {
        guard Self.isAvailable else { return .none }
        async let weights = samples(.bodyMass, unit: .gramUnit(with: .kilo))
        async let heights = samples(.height, unit: .meterUnit(with: .centi))
        async let days = energyDays(now: now, calendar: calendar)
        return HealthSnapshot.make(
            weights: await weights.map { ($0.value, $0.at) },
            heightsCm: await heights.map { ($0.value, $0.at) },
            days: await days)
    }

    private func samples(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async
        -> [(value: Double, at: Date)] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 20)
        let results = (try? await descriptor.result(for: store)) ?? []
        return results.map { ($0.quantity.doubleValue(for: unit), $0.endDate) }
    }

    /// The last 15 days: resting and active energy per day, and the hours with a heart-rate reading (how long the
    /// watch was worn, E56).
    private func energyDays(now: Date, calendar: Calendar) async -> [HealthDay] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -15, to: today) else { return [] }
        async let resting = daily(.basalEnergyBurned, start: start, end: today, calendar: calendar)
        async let active = daily(.activeEnergyBurned, start: start, end: today, calendar: calendar)
        async let worn = wornHours(start: start, end: today, calendar: calendar)
        let (restingByDay, activeByDay, wornByDay) = await (resting, active, worn)
        var days: [HealthDay] = []
        var day = start
        while day < today {
            days.append(HealthDay(day: day, restingKcal: restingByDay[day], activeKcal: activeByDay[day],
                                  wornHours: Double(wornByDay[day] ?? 0)))
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? today
        }
        return days
    }

    private func daily(_ identifier: HKQuantityTypeIdentifier, start: Date, end: Date,
                       calendar: Calendar) async -> [Date: Double] {
        let range = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: range),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var values: [Date: Double] = [:]
        for statistics in collection.statistics() {
            if let sum = statistics.sumQuantity() {
                values[calendar.startOfDay(for: statistics.startDate)] = sum.doubleValue(for: .kilocalorie())
            }
        }
        return values
    }

    private func wornHours(start: Date, end: Date, calendar: Calendar) async -> [Date: Int] {
        let range = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: range),
            options: .discreteAverage, anchorDate: start, intervalComponents: DateComponents(hour: 1))
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var hours: [Date: Int] = [:]
        for statistics in collection.statistics() where statistics.averageQuantity() != nil {
            hours[calendar.startOfDay(for: statistics.startDate), default: 0] += 1
        }
        return hours
    }
}
