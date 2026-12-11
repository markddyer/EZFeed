import Foundation
import Testing
@testable import EZFeedRules

@Suite struct PlanWeekTests {
    let monday = FoodDay(year: 2026, month: 12, day: 14)

    @Test func dr24_nextWeeksPlanIsDueFromSunday1800() {
        func target(_ time: String) -> FoodDay { PlanWeek.target(now: at(time), calendar: london) }
        #expect(target("2026-12-13T17:59") == FoodDay(year: 2026, month: 12, day: 7))
        #expect(target("2026-12-13T18:00") == monday)
        #expect(target("2026-12-14T01:00") == monday)  // still Sunday's food day (DR-14)
        #expect(target("2026-12-14T08:00") == monday)
        #expect(PlanWeek.nextRun(after: at("2026-12-13T17:00"), calendar: london) == at("2026-12-13T18:00"))
        #expect(PlanWeek.nextRun(after: at("2026-12-13T18:00"), calendar: london) == at("2026-12-20T18:00"))
    }

    @Test func dr31_theTimeOfDayGivesTheMeal() {
        func slot(_ time: String) -> PlanSlot { MealTimes().slot(at: at("2026-12-09T\(time)"), calendar: london) }
        #expect(slot("04:00") == .breakfast)
        #expect(slot("08:30") == .breakfast)
        #expect(slot("12:30") == .lunch)
        #expect(slot("16:00") == .snack)
        #expect(slot("18:30") == .eveningMeal)
        #expect(slot("23:30") == .eveningMeal)
        #expect(slot("03:59") == .eveningMeal)  // still the day before (DR-14)
    }

    @Test func e59_openedMondayMorningAfterAMissedSundayTheWeekIsStillDue() {
        func due(_ time: String, planned: Set<FoodDay> = [], startedOn: FoodDay) -> FoodDay? {
            PlanWeek.due(now: at(time), planned: planned, startedOn: startedOn, calendar: london)
        }
        let used = FoodDay(year: 2026, month: 12, day: 9)
        #expect(due("2026-12-14T08:00", startedOn: used) == monday)
        #expect(due("2026-12-16T08:00", startedOn: used) == monday)
        #expect(due("2026-12-14T08:00", planned: [monday], startedOn: used) == nil)
        // First used on Wednesday: no plan by itself until the next Sunday 18:00.
        #expect(due("2026-12-10T08:00", startedOn: used) == nil)
    }

    @Test func dr24_aBigUnplannedLunchTakesLunchsPlaceAndASmallOneDoesNot() {
        let targets = PlanKit.targets()
        let pizza = fixed("Pizza", [.energyKcal: 250]), biscuit = fixed("Biscuit", [.energyKcal: 450])
        func replaced(_ entries: [LogEntry], rows: [PlanRow] = []) -> Set<PlanSlot> {
            PlanDay.replaced(on: PlanKit.monday, logged: entries, rows: rows, targets: targets, mealTimes: MealTimes(),
                             calendar: london)
        }
        #expect(replaced([log(pizza, 300, "2026-12-07T12:40")]) == [.lunch])
        #expect(replaced([log(biscuit, 15, "2026-12-07T12:40")]) == [])
        #expect(replaced([log(biscuit, 60, "2026-12-07T16:00")]) == [.snack])
        // A planned row that was ticked is not "something else".
        let eaten = log(pizza, 300, "2026-12-07T12:40")
        let row = PlanRow(day: PlanKit.monday, slot: .lunch, food: pizza.id, name: "Pizza", grams: 300,
                          entryID: eaten.id)
        #expect(replaced([eaten], rows: [row]) == [])
    }

    @Test func dr24_onlyMealsStillToComeAreOpen() {
        let open = PlanDay.open([PlanKit.day(0), PlanKit.day(1)], now: at("2026-12-07T14:45"), mealTimes: MealTimes(),
                                calendar: london)
        #expect(open == [PlanMeal(day: PlanKit.day(0), slot: .snack), PlanMeal(day: PlanKit.day(0), slot: .eveningMeal)]
            + PlanKit.meals(1..<2))
    }

    @Test func dr24_loggingAPlannedFoodAnotherWayTicksItsRow() {
        let porridge = PlanKit.goodLibrary[0]
        let rows = [PlanKit.row(porridge, 0, .breakfast), PlanKit.row(porridge, 1, .breakfast)]
        let entry = log(porridge.food, 300, "2026-12-07T09:30")
        func ticked(_ rows: [PlanRow], eaten: Set<UUID> = []) -> PlanRow? {
            PlanDay.row(for: entry, in: rows, eaten: eaten, mealTimes: MealTimes(), calendar: london)
        }
        #expect(ticked(rows) == rows[0])
        var done = rows
        done[0].entryID = UUID()
        #expect(ticked(done, eaten: [done[0].entryID!]) == nil)
        #expect(ticked(done) == done[0])  // its entry was undone, so the row is open again
    }

    @Test func n15_theReportCountsUnknownValuesAsNothingAndSaysSo() {
        let targets = PlanKit.targets()
        var partly = fixed("Packet", [.energyKcal: 1000, .proteinG: 25, .fibreG: 12])
        partly.per100g[.ironMg] = nil
        let day = [log(partly, 250, "2026-12-07T12:00")]
        let report = PlanReport(days: [day], targets: targets)
        #expect(report.targets.count == 9)
        #expect(report.met == 3)
        let iron = report.low.first { $0.nutrient == .ironMg }
        #expect(iron?.share == 0)
        #expect(iron?.someMissing == true)
        #expect(report.low.first { $0.nutrient == .calciumMg }?.someMissing == false)
    }

    @Test func n15_upToFiveHelpfulFoodsThatFitAndAreNotAlreadyThere() throws {
        let table = try CoFIDTable.bundled()
        #expect(HelpfulFoods.list.allSatisfy { table.food(id: $0.id) != nil })
        let banana = PlanFood(food: table.food(id: "14-318")!.asFood, grams: 100, slots: [.snack])
        let context = PlanKit.context([banana], never: NeverList(["nuts", "almond", "cashew"]))
        let note = PlanNote(day: PlanKit.monday, kind: .tooFewFoods(nil), neededKcal: 2375)
        let foods = HelpfulFoods.suggest(for: note, in: context, table: table)
        #expect(foods.count == 5)
        #expect(!foods.contains { $0.id == banana.food.id })
        #expect(!foods.contains { context.never.verdict(for: $0) != .allowed })
    }

    @Test func n14_theListBuysABatchOnceInTheRecipesWords() throws {
        let table = try CoFIDTable.bundled()
        func food(_ id: String) -> Food? { table.food(id: String(id.dropFirst(6)))?.asFood }
        let chilli = ShoppingList.Cooking(lines: [
            RecipeLine(text: "2 onions", foodID: "cofid:13-496", grams: 300),
            RecipeLine(text: "150g rice", foodID: "cofid:11-862", grams: 400),
            RecipeLine(text: "1 tsp ground cumin", negligible: true),
            RecipeLine(text: "500ml boiling water", negligible: true),
            RecipeLine(text: "soured cream, to serve"),
        ])
        let banana = table.food(id: "14-318")!.asFood
        let list = ShoppingList.make(foods: [(banana, 100), (banana, 200), (food("cofid:13-496")!, 80)],
                                     cookings: [chilli], food: food)
        #expect(list.map(\.name) == ["Bananas, flesh only", "Carrots, old, raw", "Ground cumin", "Rice"])
        #expect(list[0].grams == 300)
        // Bought for a snack and for the chilli: one line with the total.
        #expect(list[1].line == nil && list[1].grams > 80)
        #expect(list[2].line == "1 tsp ground cumin" && list[2].aisle == .cupboard)
        // The dry weight the recipe asks for, not the cooked weight.
        #expect(list[3].line == "150g rice" && list[3].grams == 150)
    }

    @Test func n14_boiledDryGoodsAreBoughtDryAndCookedMeatSaysSo() throws {
        let table = try CoFIDTable.bundled()
        func buy(_ search: String, _ grams: Double) throws -> ShoppingItem {
            let food = try #require(table.search(search).first?.asFood)
            return try #require(ShoppingList.make(foods: [(food, grams)], cookings: []) { _ in nil }.first)
        }
        // E55: boiled pasta is 2.4 times its dry weight, boiled rice and lentils 2.5 times.
        #expect(try buy("pasta wholewheat boiled", 2_000).grams == 840)
        #expect(try buy("rice brown boiled", 500).grams == 200)
        #expect(try buy("lentils green boiled", 150).grams == 60)
        #expect(try !buy("rice brown boiled", 500).isCooked)
        // A tin is bought as it is; the beans were never dry in the owner's kitchen.
        let beans = try buy("baked beans canned", 400)
        #expect(beans.grams == 400 && !beans.isCooked)
        #expect(try buy("salmon grilled", 240).isCooked && buy("porridge semi-skimmed milk", 250).isCooked)
        #expect(try !buy("cheese cheddar", 90).isCooked && !buy("potatoes old boiled", 180).isCooked)
    }

    @Test func planner_plainIngredientsAreNeverPlannedOnTheirOwn() throws {
        let table = try CoFIDTable.bundled()
        func slots(_ search: String) -> Set<PlanSlot> {
            guard let food = table.search(search).first?.asFood else {
                Issue.record("no UK food for \(search)")
                return []
            }
            return MealFit.slots(for: food, isRecipe: false, portionGrams: 100)
        }
        for ingredient in ["olive oil", "flour wheat white", "onions raw", "chicken light meat raw", "baking powder",
                           "wine red", "lentils red split dried raw", "sugar white", "soy sauce"] {
            #expect(slots(ingredient).isEmpty, "\(ingredient)")
        }
        #expect(slots("yogurt greek").contains(.breakfast))
        #expect(slots("chicken breast grilled") == [.lunch, .eveningMeal])
        #expect(slots("oatcakes plain") == [.snack])
        #expect(slots("bananas").contains(.snack))
        let recipe = food("Chicken and oat cakes", [:])
        #expect(MealFit.slots(for: food("Chilli con carne", [:]), isRecipe: true, portionGrams: 400)
            == [.lunch, .eveningMeal])
        #expect(MealFit.slots(for: recipe, isRecipe: true, portionGrams: 400) == [.snack])
        #expect(MealFit.slots(for: food("Tomato pasta sauce", [:]), isRecipe: true, portionGrams: 100).isEmpty)
        #expect(MealFit.slots(for: food("Made-up tuna sandwich", [.energyKcal: 210]), isRecipe: false,
                              portionGrams: 180) == [.lunch])
        // The owner's own name for a scanned food changes nothing: the pack's name decides.
        var renamed = food("Made-up tuna sandwich", [.energyKcal: 210])
        renamed.packName = renamed.name
        renamed.name = "Cake shop treat"
        #expect(MealFit.slots(for: renamed, isRecipe: false, portionGrams: 180) == [.lunch])
    }
}
