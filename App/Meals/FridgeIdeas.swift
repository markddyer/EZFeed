import EZFeedAI
import EZFeedRules
import Foundation

/// What one fridge photo became (N12: nothing is saved and nothing is tried again).
enum FridgeRead: Equatable {
    case found([MealItem])
    /// "No foods found."
    case nothing
    /// "Can't read the photo. Try later."
    case failed
}

/// "Ideas from my fridge" (Part 7): the AI lists the foods a photo shows; the phone ranks them (N7) and finds their
/// shopping lines (N14). There is no stock count, and the photo is not kept.
extension AppModel {
    func readFridge(_ photo: Data) async -> FridgeRead {
        let looked = await gateway.run(.fridge(FridgePhotoRequest(), photo: photo)) { (reply: AIReply) -> Result<[CheckedTypedItem], AICheckFailure> in
            guard case .fridge(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return FridgeCheck.check(answer, end: .complete)
        }
        guard case .success(let items) = looked else { return .failed }
        guard !items.isEmpty else { return .nothing }
        // Recipes are dishes, not foods in a fridge.
        let own = myFoods.filter { $0.refKind != "recipe" && !$0.readingLater }.map(\.food)
        let table = table
        guard case .success(let seen) = await pickFoods(items, job: .fridgePick, shortlist: {
            TypedMeal.shortlist(for: $0, own: own, table: table)
        }) else { return .failed }
        return .found(seen)
    }

    /// N7: the best of the foods seen, as the card ranks the library. Ingredients nobody eats alone (butter, raw onions)
    /// are never an idea.
    func fridgeIdeas(_ seen: [MealItem]) -> NowCard.State {
        var refs = Set<FoodRef>()
        let candidates = seen.compactMap { item -> NowCandidate? in
            guard let food = food(of: item), refs.insert(food.id).inserted else { return nil }
            let record = savedFood(for: food.id)
            let saved = record.flatMap { $0.portionGrams > 0 ? $0.portionGrams : nil }
            let grams = saved ?? item.grams ?? 100
            guard !MealFit.slots(for: food, isRecipe: false, portionGrams: grams).isEmpty else { return nil }
            return NowCandidate(food: food, grams: grams, liked: record?.liked ?? false, lazyScore: record.map { lazyScore(of: $0) } ?? 10)
        }
        let state = nowCard(candidates).state
        // Part 7: at most 3.
        if case .suggest(let list) = state { return .suggest(Array(list.prefix(3))) }
        return state
    }

    /// N14: the lines still to buy that the photo shows.
    func fridgeLines(_ seen: [MealItem]) -> [ShoppingItem] {
        ShoppingMatch.seen(shopping.toBuy, in: seen.map { .init(name: $0.name, food: food(of: $0)?.id) })
    }
}
