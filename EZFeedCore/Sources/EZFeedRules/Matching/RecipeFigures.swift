import Foundation

/// E3: who set a recipe line's food and grams. An AI answer never changes a line the owner set.
public enum LineSetBy: String, Sendable, Codable {
    case page, ai, owner
}

/// One ingredient line of a copied recipe (N2): its food and grams, or "none" (missing), or "negligible".
public struct RecipeLine: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    /// The line as the page gives it (or as the AI check fixed it, DR-25).
    public var text: String
    /// `FoodRef.choiceID` form ("cofid:11-1034"); nil means "none": no food fits yet (N2's "Missing").
    public var foodID: String?
    /// Grams of the chosen food, in that food's state (E55); nil while unclear (CEO-8 (3)).
    public var grams: Double?
    /// N2: water, or herbs and spices under 5 g (never salt): adds nothing.
    public var negligible: Bool
    /// E55: the state the line's weight was stated in.
    public var state: WeightState
    /// "1 large onion: about 180 g".
    public var reason: String
    public var setBy: LineSetBy
    /// CEO-8 (3): the answer for this line could not be used; the owner sets it.
    public var unclear: Bool

    public init(id: UUID = UUID(), text: String, foodID: String? = nil, grams: Double? = nil, negligible: Bool = false,
                state: WeightState = .raw, reason: String = "", setBy: LineSetBy = .page, unclear: Bool = false) {
        self.id = id
        self.text = text
        self.foodID = foodID
        self.grams = grams
        self.negligible = negligible
        self.state = state
        self.reason = reason
        self.setBy = setBy
        self.unclear = unclear
    }

    /// N2 (owner, 9 Dec 2026): only for serving ("rice, to serve"): never counted, never missing.
    public var toServe: Bool { IngredientLine.isToServe(text) }
    /// Counts towards the figures.
    public var counts: Bool { !toServe && !negligible && !unclear && foodID != nil && (grams ?? 0) > 0 }
    /// N2: "Missing: 1 ingredient (sumac)".
    public var missing: Bool { !toServe && !negligible && foodID == nil }
    /// Waits for the owner: unclear, or a food with no grams.
    public var waits: Bool { !toServe && !negligible && !missing && (unclear || grams == nil) }
}

/// N1, N2: a recipe's worked-out figures. Lines with a food and grams count; "negligible" adds nothing; a missing
/// or unclear line makes the figures "incomplete" (the Planner and "What do I eat now?" skip the recipe, N3).
public struct RecipeTotals: Sendable, Equatable {
    public var batch: Nutrients
    public var batchGrams: Double
    /// N2: the missing lines' words, for "Missing: 1 ingredient (sumac)".
    public var missing: [String]
    public var waiting: Int

    public var complete: Bool { missing.isEmpty && waiting == 0 }

    /// A nutrient counts as known when lines with no value for it weigh at most 5% of the recipe (build step 4's
    /// choice: a pinch of an unmeasured spice does not make iron unknown); otherwise it is unknown, never a low guess.
    public static let unknownShare = 0.05

    public init(lines: [RecipeLine], food: (String) -> Food?) {
        var sums: [Nutrient: Double] = [:]
        var lacking: [Nutrient: Double] = [:]
        var grams = 0.0
        for line in lines where line.counts {
            guard let id = line.foodID, let weight = line.grams, let item = food(id) else { continue }
            grams += weight
            for nutrient in Nutrient.allCases {
                if let value = item.per100g[nutrient] {
                    sums[nutrient, default: 0] += value * weight / 100
                } else {
                    lacking[nutrient, default: 0] += weight
                }
            }
        }
        batchGrams = grams
        var known: [Nutrient: Double] = [:]
        for (nutrient, sum) in sums where (lacking[nutrient] ?? 0) <= grams * Self.unknownShare {
            known[nutrient] = sum
        }
        batch = Nutrients(known)
        missing = lines.filter(\.missing).map { IngredientLine.parse($0.text).foodWords.isEmpty
            ? $0.text : IngredientLine.parse($0.text).foodWords }
        waiting = lines.filter(\.waits).count
    }

    public func perServing(_ servings: Double) -> Nutrients {
        let share = servings > 0 ? 1 / servings : 1
        return Nutrients(batch.values.mapValues { $0 * share })
    }

    /// One serving's weight in grams; 0 when nothing counts yet.
    public func servingGrams(_ servings: Double) -> Double { servings > 0 ? batchGrams / servings : batchGrams }
}

/// N1: the line most likely behind a difference from the page's figures (words: `Words.figureCause`).
public struct FigureCause: Sendable, Equatable {
    public enum Why: Sendable, Equatable { case noAmount, guess, otherKind }

    public var lineID: UUID
    public var food: String
    public var grams: Double
    public var why: Why

    public init(lineID: UUID, food: String, grams: Double, why: Why) {
        self.lineID = lineID
        self.food = food
        self.grams = grams
        self.why = why
    }
}

/// N1, E35: the figures disagree only when a label value differs from the page's by more than 15% and by more than a
/// small amount.
public enum FigureCompare {
    public static let margin = 0.15
    /// E35: 50 kcal; 3 g of protein, fat, carbohydrate or sugars; 1 g of saturates or fibre; 0.3 g of salt.
    public static let smallAmount: [Nutrient: Double] = [
        .energyKcal: 50, .proteinG: 3, .fatG: 3, .carbohydrateG: 3, .sugarsG: 3, .saturatesG: 1, .fibreG: 1,
        .saltG: 0.3,
    ]

    public static func differs(worked: Double, page: Double, nutrient: Nutrient) -> Bool {
        let gap = abs(worked - page)
        return gap > (smallAmount[nutrient] ?? 0) && gap > page * margin
    }

    /// The label values that disagree, in label order. Unknown or unclear values are never compared.
    public static func disagreeing(worked: Nutrients, page: PageFigures) -> [Nutrient] {
        Nutrient.label.filter { nutrient in
            guard !page.unclear.contains(nutrient), let pageValue = page.perServing[nutrient],
                  let workedValue = worked[nutrient] else { return false }
            return differs(worked: workedValue, page: pageValue, nutrient: nutrient)
        }
    }

    /// N1's likely cause: the line giving the most of the value that differs most, and why its figure is not sure.
    /// Build step 4's choice: the phone names it from the worked-out figures, because the check runs before them.
    /// Nil for a line the owner set (the owner already knows), and when no one line can explain the gap.
    public static func likelyCause(_ nutrients: [Nutrient], worked: Nutrients, page: PageFigures, lines: [RecipeLine],
                                   food: (String) -> Food?) -> FigureCause? {
        let worst = nutrients.max { first, second in
            relative(first, worked, page) < relative(second, worked, page)
        }
        guard let worst else { return nil }
        let counted = lines.filter(\.counts)
        let top = counted.max { first, second in share(of: worst, first, food) < share(of: worst, second, food) }
        let total = counted.reduce(0) { $0 + share(of: worst, $1, food) }
        guard let top, top.setBy != .owner, let grams = top.grams, let item = top.foodID.flatMap(food), total > 0,
              let workedValue = worked[worst], let pageValue = page.perServing[worst] else { return nil }
        // The line must be big enough to explain the gap: with none of it, or twice as much, the gap is closed. Tinned
        // tomatoes never explain a page with 1 g more salt.
        guard workedValue * share(of: worst, top, food) / total >= abs(workedValue - pageValue) else { return nil }
        return FigureCause(lineID: top.id, food: item.name, grams: grams, why: why(top.text))
    }

    /// "Salt and pepper (to taste)" has no amount; "2 onions" is a guessed weight; "500g beef mince" is exact, so the
    /// page may mean another kind of the food.
    static func why(_ text: String) -> FigureCause.Why {
        let line = IngredientLine.parse(text)
        let words = IngredientLine.normalise(text).lowercased()
        let weighed = words.range(of: #"\d\s*(g|kg|gram|grams|oz|lb|ml|l)\b"#, options: .regularExpression) != nil
        let measured = weighed || (line.unit != nil && line.unit != .pinch)
        if measured, !words.contains("to taste") { return .otherKind }
        return line.amount == nil ? .noAmount : .guess
    }

    private static func relative(_ nutrient: Nutrient, _ worked: Nutrients, _ page: PageFigures) -> Double {
        guard let pageValue = page.perServing[nutrient], let workedValue = worked[nutrient] else { return 0 }
        return abs(workedValue - pageValue) / max(pageValue, 0.001)
    }

    private static func share(of nutrient: Nutrient, _ line: RecipeLine, _ food: (String) -> Food?) -> Double {
        guard let id = line.foodID, let grams = line.grams, let value = food(id)?.per100g[nutrient] else { return 0 }
        return value * grams / 100
    }

    /// N1 "Use page figures": the page's label values (never an unclear one) in place of the worked-out ones;
    /// vitamins and minerals stay worked out.
    public static func usingPage(_ worked: Nutrients, page: PageFigures) -> Nutrients {
        var result = worked
        for nutrient in Nutrient.label where !page.unclear.contains(nutrient) {
            if let value = page.perServing[nutrient] { result[nutrient] = value }
        }
        return result
    }
}
