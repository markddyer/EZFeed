import EZFeedRules
import Foundation

/// DR-31: what the Eat tab shows. The plan's meal for this time of day comes first, all its foods as one; only with
/// nothing planned does the N7 card answer. So there is one answer to "What do I eat now?", never two.
extension AppModel {
    /// The meal Eat is about now.
    var eatSlot: PlanSlot { mealTimes.slot(at: now, calendar: calendar) }

    /// Today's planned food for this meal that is still to eat.
    var plannedNow: [PlanRow] {
        guard planOn else { return [] }
        return meal(eatSlot, on: today).filter { !isEaten($0) && savedFood(for: $0.food) != nil }
    }

    /// One meal of a day: a cooked dish first, then the food with the most energy. The first one gives the meal its name.
    func meal(_ slot: PlanSlot, on day: FoodDay) -> [PlanRow] {
        func rank(_ row: PlanRow) -> (Int, Double) {
            let isDish = if case .recipe = row.food { true } else { false }
            return (isDish ? 0 : 1, -(nutrient(.energyKcal, in: [row]) ?? 0))
        }
        return rows(on: day).filter { $0.slot == slot }.sorted { rank($0) < rank($1) }
    }

    /// What these rows add. nil when no food here has the value.
    func nutrient(_ nutrient: Nutrient, in rows: [PlanRow]) -> Double? {
        let values = rows.compactMap { row in
            savedFood(for: row.food)?.food.per100g[nutrient].map { $0 * row.grams / 100 }
        }
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    /// The food to cook before this meal can be eaten (E1).
    func toCook(_ meal: [PlanRow]) -> PlanRow? {
        meal.first { if case .cook = source($0) { !isEaten($0) } else { false } }
    }

    /// "Something else": the N7 ideas, best first, without what the card shows already.
    var otherIdeas: [NowCandidate] {
        let planned = Set(plannedNow.map(\.food))
        switch card.state {
        case .suggest(let list):
            return planned.isEmpty ? Array(list.dropFirst()) : list.filter { !planned.contains($0.food.id) }.prefix(3).map { $0 }
        case .onTrack(let offer), .limitReached(_, let offer), .caloriesDone(let offer):
            return planned.isEmpty ? [] : offer.map { [$0] }?.filter { !planned.contains($0.food.id) } ?? []
        case .off, .addFoods:
            return []
        }
    }
}
