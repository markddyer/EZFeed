import EZFeedRules
import Foundation

/// DR-37 (R8, the owner's review, 14 December 2026): a recipe is counted in servings, not grams. A serving's counted
/// weight leaves out water, so a bowl of soup showed as 232 g. The stored entry keeps its grams and figures (E2).
extension AppModel {
    /// "1 serving" for a recipe, "150 g" for any other food.
    func amount(_ grams: Double, of food: FoodRef) -> String {
        servings(grams, of: food).map(Words.servings) ?? Words.grams(grams)
    }

    /// The servings these grams are. Only for a recipe, and only a whole number of quarter servings: an entry logged
    /// before its recipe changed keeps its grams.
    func servings(_ grams: Double, of food: FoodRef) -> Double? {
        guard case .recipe = food, let portion = savedFood(for: food)?.portionGrams, portion > 0, grams > 0 else {
            return nil
        }
        let quarters = (grams / portion * 4).rounded()
        guard quarters >= 1, abs(grams / portion * 4 - quarters) < 0.02 else { return nil }
        return quarters / 4
    }

    /// Eat's card: "150 g · 180 kcal · 10 g protein".
    func gives(_ pick: NowCandidate) -> String {
        let eaten = pick.food.per100g.forGrams(pick.grams)
        return Words.gives(amount: amount(pick.grams, of: pick.food.id), kcal: eaten[.energyKcal],
                           protein: eaten[.proteinG])
    }
}
