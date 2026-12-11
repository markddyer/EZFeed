import Foundation

/// The week's plan against the targets (N15): "Meets 7 of 9 targets" and "Iron: 80% (some data missing)".
public struct PlanReport: Sendable, Equatable {
    public struct Target: Sendable, Equatable {
        public let nutrient: Nutrient
        /// The share of the target reached, 1 for 100%. Unknown values count as nothing (N15).
        public let share: Double
        /// Some planned food has no value for this nutrient.
        public let someMissing: Bool

        /// E42: 90% or more over the week.
        public var isMet: Bool { share >= 0.9 }
    }

    public let targets: [Target]

    /// DR-3: how close the plan is to its targets, 1 for all of them: the average share, with none counted over 100%.
    public var closeness: Double {
        targets.isEmpty ? 0 : targets.reduce(0) { $0 + min(1, $1.share) } / Double(targets.count)
    }

    public var met: Int { targets.filter(\.isMet).count }
    /// The lowest first.
    public var low: [Target] { targets.filter { !$0.isMet }.sorted { $0.share < $1.share } }

    /// - Parameter days: every day's food, eaten and planned; days with too little logged are left out by the caller.
    public init(days: [[LogEntry]], targets: DayTargets) {
        let entries = days.flatMap { $0 }
        let energy = entries.reduce(0) { $0 + ($1.nutrients[.energyKcal] ?? 0) }
        self.targets = days.isEmpty ? [] : NowCard.chased.compactMap { nutrient, _ in
            guard let daily = NowCard.daily(nutrient, targets), daily > 0 else { return nil }
            let amount = entries.reduce(0) { $0 + ($1.nutrients[nutrient] ?? 0) }
            let unknown = entries.filter { $0.nutrients[nutrient] == nil }
                .reduce(0) { $0 + ($1.nutrients[.energyKcal] ?? 0) }
            return Target(nutrient: nutrient, share: amount / (daily * Double(days.count)),
                          someMissing: energy > 0 && unknown / energy > 0.05)
        }
    }
}

/// N15: "suggests up to 5 no-preparation foods from CoFID that would help."
public enum HelpfulFoods {
    /// UK table foods eaten as they are, with a usual portion.
    static let list: [(id: String, grams: Double)] = [
        ("14-318", 100), ("14-319", 120), ("14-327", 160), ("14-321", 150), ("14-324", 100), ("14-371", 60),
        ("14-388", 80), ("14-325", 80), ("14-386", 75), ("14-392", 40), ("14-896", 30), ("14-879", 30), ("14-811", 30),
        ("14-845", 20), ("14-842", 20), ("12-555", 150), ("12-539", 100), ("12-313", 200), ("13-496", 80),
        ("13-519", 80), ("11-981", 80), ("11-823", 30), ("14-892", 20), ("13-556", 50), ("16-416", 100),
        ("16-424", 90),
    ]

    /// The foods that add most to a short day within its limits, not already in the library.
    public static func suggest(for note: PlanNote, in context: PlanContext, table: CoFIDTable, most: Int = 5) -> [Food] {
        var library = context
        library.foods = list.compactMap { item in
            guard var food = table.food(id: item.id)?.asFood, context.food(food.id) == nil else { return nil }
            food.portionGrams = item.grams
            return PlanFood(food: food, grams: item.grams, slots: [.snack])
        } + context.foods.map { food in
            // The owner's own foods count in the day, but are never suggested here.
            var food = food
            food.slots = []
            return food
        }
        let row = PlanRow(day: note.day, slot: .snack, food: .own(UUID()), name: "", grams: 0)
        return Planner.swapChoices(for: row, in: library, most: most).map(\.food)
    }
}
