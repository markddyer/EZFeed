import Foundation

/// One eaten item. E2: it keeps its own copy of the name, grams and every nutrient as they were when logged, plus a
/// link to the food, so editing a library food changes future logs only.
public struct LogEntry: Hashable, Sendable, Identifiable {
    public let id: UUID
    public var eatenAt: Date
    /// DR-14, DR-13: the food day it counts for. Set from `eatenAt`; the owner can move it in the sheet.
    public var foodDay: FoodDay
    public var name: String
    public var grams: Double
    /// The amounts for `grams` (not per 100 g). Unknown values stay unknown (N3).
    public var nutrients: Nutrients
    public var food: FoodRef
    public var group: String
    public var kind: FoodKind
    public var ingredientsKnown: Bool

    public init(id: UUID, eatenAt: Date, foodDay: FoodDay, name: String, grams: Double, nutrients: Nutrients,
                food: FoodRef, group: String, kind: FoodKind, ingredientsKnown: Bool) {
        self.id = id
        self.eatenAt = eatenAt
        self.foodDay = foodDay
        self.name = name
        self.grams = grams
        self.nutrients = nutrients
        self.food = food
        self.group = group
        self.kind = kind
        self.ingredientsKnown = ingredientsKnown
    }
}

/// E2: the one log writer. Every way of logging (plan, Recent, scan, Type it) makes its entry here, so the snapshot
/// is always taken the same way.
public enum LogWriter {
    public static func entry(for food: Food, grams: Double, eatenAt: Date, calendar: Calendar,
                             id: UUID = UUID()) -> LogEntry {
        LogEntry(
            id: id,
            eatenAt: eatenAt,
            foodDay: FoodDay(containing: eatenAt, calendar: calendar),
            name: food.name,
            grams: grams,
            nutrients: food.per100g.forGrams(grams),
            food: food.id,
            group: food.group,
            kind: food.kind,
            ingredientsKnown: food.ingredientsKnown)
    }

    /// N8: the quick amounts, as multiples of the default amount.
    public static let quickAmounts: [Double] = [0.25, 0.5, 1, 1.5, 2]

    /// What several items add together. A value unknown for any of them is unknown for the total, never a low guess.
    public static func total(_ entries: [LogEntry]) -> Nutrients {
        guard let first = entries.first else { return Nutrients() }
        var total = first.nutrients.values
        for entry in entries.dropFirst() {
            for (nutrient, amount) in total { total[nutrient] = entry.nutrients[nutrient].map { amount + $0 } }
        }
        return Nutrients(total)
    }

    /// A changed amount: every nutrient scales with the grams; nothing is re-read from the library (E2).
    public static func changingGrams(of entry: LogEntry, to grams: Double) -> LogEntry {
        var changed = entry
        if entry.grams > 0 {
            changed.nutrients = Nutrients(entry.nutrients.values.mapValues { $0 * grams / entry.grams })
        }
        changed.grams = grams
        return changed
    }
}
