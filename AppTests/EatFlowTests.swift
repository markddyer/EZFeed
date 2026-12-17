import EZFeedRules
import Foundation
import Testing
@testable import EZFeedDev

/// DR-31: "What do I eat now?" has one answer, and one tap logs all of it.
@MainActor
struct EatFlowTests {
    private func planned(clock: String = "2026-12-09T12:30") async -> AppModel {
        let model = await sampleModel(.week, clock: clock)
        await model.planIfDue()
        return model
    }

    @Test func dr31_thePlannedMealIsTheAnswerAndIsNotOfferedAgain() async throws {
        let model = await planned()
        #expect(model.eatSlot == .lunch)
        let meal = model.plannedNow
        #expect(!meal.isEmpty && meal.allSatisfy { $0.day == model.today && $0.slot == .lunch })
        // After the dishes, the food with the most energy comes first.
        let energy = meal.filter { if case .recipe = $0.food { false } else { true } }
            .map { model.nutrient(.energyKcal, in: [$0]) ?? 0 }
        #expect(energy == energy.sorted(by: >))
        let foods = Set(meal.map(\.food))
        #expect(!model.otherIdeas.contains { foods.contains($0.food.id) })
        #expect(model.otherIdeas.count <= 3)
    }

    @Test func dr31_withNothingPlannedTheIdeaIsTheAnswer() async throws {
        let model = await sampleModel(.day)
        #expect(model.plannedNow.isEmpty)
        guard case .suggest(let list) = model.card.state else { Issue.record("no idea"); return }
        // "Something else" leaves out the one on the card.
        #expect(model.otherIdeas.map(\.food.id) == list.dropFirst().map(\.food.id))
    }

    @Test func dr31_oneTapLogsTheWholeMealAndOneUndoTakesItBack() async throws {
        let model = await planned()
        let meal = model.plannedNow, before = model.todayEntries.count
        try #require(meal.count > 1)
        model.eat(meal)
        await model.planSettled()
        #expect(model.todayEntries.count == before + meal.count)
        #expect(model.banner?.text == "Logged: \(meal.count) items")
        #expect(model.plannedNow.isEmpty)
        for row in meal {
            let now = try #require(model.plan.rows.first { $0.id == row.id })
            #expect(model.isEaten(now))
        }
        model.undoBanner()
        await model.planSettled()
        #expect(model.todayEntries.count == before)
        #expect(Set(model.plannedNow.map(\.id)) == Set(meal.map(\.id)))
    }

    /// E1: a dish that is not cooked yet gives the meal its name, and is cooked before it is eaten.
    @Test func dr31_aDishToCookLeadsTheMeal() async throws {
        let model = await planned(clock: "2026-12-09T18:00")
        let recipe = try #require(model.recipes.first(where: model.isUsable))
        await model.addToPlan(recipe, todayOnly: true)
        await model.planSettled()
        #expect(model.eatSlot == .eveningMeal)
        #expect(model.plannedNow.first?.food == recipe.ref)
        let dish = try #require(model.toCook(model.plannedNow))
        model.cooked(dish, at: model.now)
        #expect(model.toCook(model.plannedNow) == nil)
        #expect(model.plannedNow.first?.food == recipe.ref)
    }

    @Test func n14_theOpenListIsInTwoEvenHalves() {
        #expect(ShoppingView.halves([]) == 0)
        #expect(ShoppingView.halves([4]) == 1)
        #expect(ShoppingView.halves([6, 1, 3, 8, 1]) == 3)
        #expect(ShoppingView.halves([1, 1, 1, 1]) == 2)
    }

    @Test func dr30_theNewLinesAreShort() throws {
        #expect(Words.restOfName("Yogurt, Greek style, plain") == "Greek style, plain")
        #expect(Words.restOfName("Oatcakes") == nil)
        #expect(Words.with("300 g", [("Bread rolls, wholemeal", "60 g")]).hasPrefix("300 g with 60 g bread rolls"))
        #expect(Words.foods(["Pasta, plain, boiled", "Eggs, chicken, boiled"]) == "Pasta, eggs")
        #expect(Words.gives(amount: "150 g", kcal: 180.4, protein: 9.6) == "150 g · 180 kcal · 10 g protein")
        #expect(Words.gives(amount: nil, kcal: 1_088, protein: nil) == "1,088 kcal")
        #expect(Words.toBuy(11) == "11 to buy")
        #expect(Words.recipesSaved(3) == "3 saved")
        let monday = FoodDay(year: 2026, month: 12, day: 7), sunday = FoodDay(year: 2026, month: 12, day: 13)
        #expect(Words.planWeek(monday, today: sunday, calendar: london) == "7 to 13 December")
        #expect(Words.planWeek(FoodDay(year: 2026, month: 12, day: 14), today: sunday, calendar: london)
            == "Next week · 14 to 20 December")
    }

    /// A row's name and amount together say what the shared list says.
    @Test func n14_aShoppingRowSaysTheSameInTwoParts() async throws {
        let list = await planned().shopping.toBuy
        #expect(!list.isEmpty)
        for item in list {
            let row = Words.shoppingRow(item)
            #expect([row.name, row.amount].filter { !$0.isEmpty }.joined(separator: " ") == Words.shopping(item))
        }
    }
}
