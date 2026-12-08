import Foundation

/// E48: the one place a food day's totals are added up. Today, the "What do I eat now?" card, the Planner and Me all
/// use it, so they can never disagree.
public struct DayTotals: Sendable, Equatable {
    public let day: FoodDay
    public let itemCount: Int
    /// The sum of every known value. Unknown values are left out here; see `cover` and `forLimits`.
    public let known: Nutrients
    /// N9: for each nutrient, the share of the day's energy (0 to 1) whose value is known. 1 when nothing is logged.
    public let cover: [Nutrient: Double]
    /// E8: for limit checks, unknown salt, saturated fat, sugars, retinol and energy use cautious stand-ins.
    public let forLimits: Nutrients
    /// E8: the limit bar says "includes estimates" for these.
    public let includesEstimates: Set<Nutrient>
    /// CEO-11: separate eating times (see `EatingTimes`).
    public let eatingTimes: Int

    public init(day: FoodDay, entries: [LogEntry], standIns: StandIns?) {
        let items = entries.filter { $0.foodDay == day }
        self.day = day
        itemCount = items.count

        var known: [Nutrient: Double] = [:]
        var limits: [Nutrient: Double] = [:]
        var estimated = Set<Nutrient>()
        var energyWeight: [Double] = []
        for item in items {
            for nutrient in Nutrient.allCases {
                if let value = item.nutrients[nutrient] {
                    known[nutrient, default: 0] += value
                    limits[nutrient, default: 0] += value
                } else if let standIn = standIns?.per100g(nutrient, group: item.group) {
                    limits[nutrient, default: 0] += standIn * item.grams / 100
                    estimated.insert(nutrient)
                }
            }
            energyWeight.append(item.nutrients[.energyKcal]
                ?? standIns?.per100g(.energyKcal, group: item.group).map { $0 * item.grams / 100 }
                ?? 0)
        }
        self.known = Nutrients(known)
        forLimits = Nutrients(limits)
        includesEstimates = estimated

        let totalWeight = energyWeight.reduce(0, +)
        var cover: [Nutrient: Double] = [:]
        for nutrient in Nutrient.allCases {
            guard totalWeight > 0 else { cover[nutrient] = 1; continue }
            var covered = 0.0
            for (item, weight) in zip(items, energyWeight) where item.nutrients[nutrient] != nil { covered += weight }
            cover[nutrient] = covered / totalWeight
        }
        self.cover = cover
        eatingTimes = EatingTimes.count(items.map(\.eatenAt))
    }

    /// N9: a nutrient is called "low", and counts in N7's gap, only when its cover is at least 70%.
    public func hasEnoughData(_ nutrient: Nutrient) -> Bool {
        (cover[nutrient] ?? 0) >= 0.7
    }
}

/// CEO-11: items eaten within 30 minutes of the one before are one eating time; a longer gap starts a new one.
public enum EatingTimes {
    public static let gap: TimeInterval = 30 * 60

    public static func count(_ times: [Date]) -> Int {
        let sorted = times.sorted()
        guard var last = sorted.first else { return 0 }
        var count = 1
        for time in sorted.dropFirst() {
            if time.timeIntervalSince(last) > gap { count += 1 }
            last = time
        }
        return count
    }
}
