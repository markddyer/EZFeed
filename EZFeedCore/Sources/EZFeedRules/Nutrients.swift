import Foundation

/// Every nutrient the app counts. Raw values are stable: they are stored in the log (E2, E26) and must never be
/// renamed. Amounts are per the food's amount (per 100 g in the food table).
public enum Nutrient: String, CaseIterable, Sendable, Codable, CodingKeyRepresentable {
    case energyKcal, proteinG, fatG, saturatesG, carbohydrateG, sugarsG, fibreG, saltG
    case potassiumMg, calciumMg, magnesiumMg, phosphorusMg, ironMg, copperMg, zincMg, seleniumUg, iodineUg
    case retinolUg, vitaminAUg, vitaminDUg, vitaminEMg, thiaminMg, riboflavinMg, niacinMg, vitaminB6Mg
    case vitaminB12Ug, folateUg, vitaminCMg
    /// N16: total omega-3 fats (CoFID's total n-3 polyunsaturated fat; "omega-3" on a pack). Shown, never chased.
    case omega3G

    /// The 8 values on a UK nutrition label (N9).
    public static let label: [Nutrient] = [
        .energyKcal, .fatG, .saturatesG, .carbohydrateG, .sugarsG, .fibreG, .proteinG, .saltG,
    ]
}

/// A set of nutrient amounts. A missing nutrient is unknown, never zero (N3, N9).
public struct Nutrients: Sendable, Hashable, Codable {
    public private(set) var values: [Nutrient: Double]

    public init(_ values: [Nutrient: Double] = [:]) {
        self.values = values.filter { $0.value.isFinite && $0.value >= 0 }
    }

    /// nil means unknown.
    public subscript(_ nutrient: Nutrient) -> Double? {
        get { values[nutrient] }
        set {
            if let newValue, newValue.isFinite, newValue >= 0 {
                values[nutrient] = newValue
            } else {
                values[nutrient] = nil
            }
        }
    }

    /// The amounts for `grams` of a food whose values are per 100 g.
    public func forGrams(_ grams: Double) -> Nutrients {
        Nutrients(values.mapValues { $0 * grams / 100 })
    }
}
