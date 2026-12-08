import Foundation

/// E8: cautious stand-ins for unknown values in limit checks. A food whose salt, saturated fat, sugars, retinol or
/// energy is unknown uses the 95th-percentile value per 100 g of its CoFID food group (of all CoFID foods if it has
/// no group, or its group has no known value). Unknown iodine is not guessed (E9).
public struct StandIns: Sendable {
    public static let nutrients: [Nutrient] = [.energyKcal, .saltG, .saturatesG, .sugarsG, .retinolUg]

    private let byGroup: [String: [Nutrient: Double]]
    private let overall: [Nutrient: Double]

    public init(table: CoFIDTable) {
        var grouped: [String: [Nutrient: [Double]]] = [:]
        var all: [Nutrient: [Double]] = [:]
        for food in table.foods {
            for nutrient in Self.nutrients {
                guard let value = food.per100g[nutrient] else { continue }
                grouped[food.group, default: [:]][nutrient, default: []].append(value)
                all[nutrient, default: []].append(value)
            }
        }
        byGroup = grouped.mapValues { $0.mapValues(Self.percentile95) }
        overall = all.mapValues(Self.percentile95)
    }

    /// The stand-in per 100 g.
    public func per100g(_ nutrient: Nutrient, group: String) -> Double? {
        guard Self.nutrients.contains(nutrient) else { return nil }
        return byGroup[group]?[nutrient] ?? overall[nutrient]
    }

    /// Nearest-rank 95th percentile.
    static func percentile95(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let rank = Int((0.95 * Double(sorted.count)).rounded(.up))
        return sorted[max(0, min(sorted.count - 1, rank - 1))]
    }
}
