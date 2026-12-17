import EZFeedRules
import Foundation
import SwiftData
import Testing
@testable import EZFeedDev

/// Build step 5 through the app: the week's plan, Swap, re-planning, cooked batches and the shopping list. Made-up
/// sample data only.
@MainActor
struct PlanFlowTests {
    /// The made-up week on Wednesday 9 December 2026 at 08:30, with its plan made.
    func plannedWeek(clock: String = "2026-12-09T08:30") async -> AppModel {
        let model = await sampleModel(.week, clock: clock)
        await model.planIfDue()
        return model
    }

    func soup(_ model: AppModel) throws -> RecipeRecord { try #require(model.recipes.first(where: model.isUsable)) }

    /// No planned day breaks a hard rule.
    func breaksNothing(_ model: AppModel) throws {
        let context = try #require(model.planContext(rows: model.upcoming))
        #expect(Planner.recheck(context, from: model.today).isEmpty)
    }

    // MARK: Sunday's plan (E59, DR-24)

    @Test func e59_openingOnMondayMorningMakesTheWeeksPlan() async throws {
        let model = await sampleModel(.week, clock: "2026-12-07T08:00")
        #expect(!model.hasWeekPlan)
        await model.planIfDue()
        #expect(model.hasWeekPlan)
        #expect(model.weekPlan(FoodDay(year: 2026, month: 12, day: 7))?.madeBy == "sunday")
        #expect(Set(model.plan.rows.map(\.day)) == Set(model.planDays))
        try breaksNothing(model)
        // A second open changes nothing.
        let rows = model.plan.rows
        await model.planIfDue()
        #expect(model.plan.rows == rows)
    }

    @Test func e59_afterSundayEveningNextWeekIsPlanned() async throws {
        let model = await plannedWeek(clock: "2026-12-13T18:05")
        #expect(model.planWeek == FoodDay(year: 2026, month: 12, day: 14))
        #expect(Words.week(model.planWeek, today: model.today, calendar: london) == "Next week · 14 to 20 December")
        #expect(model.plan.rows.allSatisfy { $0.day >= model.planWeek })
    }

    @Test func e59_noPlanByItselfInTheWeekTheAppIsFirstUsed() async {
        let model = await sampleModel(.day)
        await model.planIfDue()
        #expect(model.plan.rows.isEmpty)
        await model.makeWeekPlan(by: .owner)
        #expect(model.hasWeekPlan)
        #expect(model.plan.rows.allSatisfy { $0.day >= model.today })
    }

    @Test func dr26_targetsOffPausesThePlanner() async {
        let model = await sampleModel(.week)
        model.editProfile { $0.sex = Sex.female.rawValue; $0.pregnant = true }
        await model.planIfDue()
        await model.makeWeekPlan(by: .owner)
        #expect(model.plan.rows.isEmpty && model.shopping.isEmpty)
    }

    // MARK: A tap while the week is being planned (CI, 11 December 2026: "Cook today" lost its Undo)

    /// Tonight is the owner's dish (a side may stand beside it, at most 3 foods), with its Undo; the rest of the week
    /// is planned around it.
    private func cooksToday(_ model: AppModel, _ recipe: RecipeRecord) throws {
        let dinner = model.rows(on: model.today).filter { $0.slot == .eveningMeal }
        #expect(dinner.filter(\.pinned).map(\.food) == [recipe.ref])
        #expect(dinner.count <= 3)
        #expect(model.planLines.last?.canUndo == true)
        #expect(model.hasWeekPlan)
        try breaksNothing(model)
    }

    @Test func dr24_cookTodayWhileTheWeekIsPlannedKeepsTheDishAndItsUndo() async throws {
        let model = await sampleModel(.week, clock: "2026-12-09T17:00")
        let recipe = try soup(model)
        let week = Task { await model.planIfDue() }
        while !model.plan.isPlanning { await Task.yield() }
        await model.addToPlan(recipe, todayOnly: true)
        await week.value
        await model.planSettled()
        try cooksToday(model, recipe)
    }

    @Test func dr24_cookTodayJustBeforeTheWeekIsPlannedKeepsTheDishAndItsUndo() async throws {
        let model = await sampleModel(.week, clock: "2026-12-09T17:00")
        let recipe = try soup(model)
        await model.addToPlan(recipe, todayOnly: true)
        await model.planIfDue()
        await model.planSettled()
        try cooksToday(model, recipe)
    }

    @Test func dr24_aSwapWhileTheWeekIsPlannedAgainKeepsItsMealAndItsUndo() async throws {
        let model = await plannedWeek()
        let row = try #require(model.upcoming.first { $0.day > model.today && $0.slot == .eveningMeal })
        let choice = try #require(model.swapChoices(for: row).first)
        let beside = model.rows(on: row.day).filter { $0.slot == row.slot && $0.id != row.id }.map(\.food)
        let week = Task { await model.makeWeekPlan(by: .owner) }
        while !model.plan.isPlanning { await Task.yield() }
        for _ in 0..<20 { await Task.yield() }  // the search runs now
        #expect(model.plan.isPlanning)
        model.swap(row, to: choice)
        await week.value
        await model.planSettled()
        let dinner = model.rows(on: row.day).filter { $0.slot == row.slot }
        #expect(Set(dinner.map(\.food)) == Set(beside + [choice.food.id]) && dinner.count == beside.count + 1)
        #expect(model.planLines.contains { $0.canUndo })
        try breaksNothing(model)
    }

    /// CI, 11 December 2026: lunch logged as something else while the week's first plan was made was planned too,
    /// so Plan offered "Swap lunch" for a meal already eaten.
    @Test func dr24_aMealEatenWhileTheWeekIsPlannedIsNotPlanned() async throws {
        let model = await sampleModel(.week, clock: "2026-12-09T12:30")
        #expect(model.plan.rows.isEmpty)
        let week = Task { await model.planIfDue() }
        while !model.plan.isPlanning { await Task.yield() }
        try await Task.sleep(for: .milliseconds(30))  // the search runs now, off the main thread (about 1 s)
        #expect(model.plan.isPlanning)
        let food = try #require(model.myFoods.map(\.food)
            .max { ($0.per100g[.energyKcal] ?? 0) < ($1.per100g[.energyKcal] ?? 0) })
        let kcal = try #require(food.per100g[.energyKcal])
        model.log(food, grams: (60_000 / kcal).rounded(), via: "card") // about 600 kcal: a meal, not a bite
        await week.value
        await model.planSettled()
        #expect(model.hasWeekPlan)
        #expect(!model.rows(on: model.today).contains { $0.slot == .lunch })
        #expect(model.rows(on: model.today).contains { $0.slot == .eveningMeal })
    }

    // MARK: Swap and re-planning (DR-24, E54)

    /// Owner, 10 December 2026: a scanned food's new name shows on the plan and the shopping list too, and nothing
    /// else of the plan moves.
    @Test func owner_aNewFoodNameShowsOnThePlan() async throws {
        let model = await sampleModel(.day)
        await model.makeWeekPlan(by: .owner)
        let packet = try #require(model.myFoods.first { $0.canRename })
        let before = model.plan.rows
        #expect(before.contains { $0.food == packet.ref })
        model.rename(packet, to: "Beef lasagne")
        await model.planSettled()
        #expect(model.plan.rows.filter { $0.food == packet.ref }.allSatisfy { $0.name == "Beef lasagne" })
        #expect(Set(model.plan.rows.map(\.id)) == Set(before.map(\.id)))
        #expect(model.shopping.toBuy.contains { $0.name == "Beef lasagne" })
        model.rename(packet, to: "")
        await model.planSettled()
        #expect(Set(model.plan.rows.map(\.name)) == Set(before.map(\.name)))
    }

    @Test func dr24_swapGivesThreeChoicesAndUndoRestoresThePlan() async throws {
        let model = await plannedWeek()
        let before = model.plan.rows
        let later = before.filter { $0.day > model.today }
        let row = try #require(model.upcoming.first { $0.day == model.today && $0.slot == .eveningMeal })
        let choices = model.swapChoices(for: row)
        #expect(choices.count == 3)
        model.swap(row, to: choices[0])
        await model.planSettled()
        #expect(model.rows(on: model.today).contains { $0.food == choices[0].food.id && $0.pinned })
        #expect(model.plan.rows.filter { $0.day > model.today } == later)
        try breaksNothing(model)
        let change = try #require(model.planLines.last)
        model.undo(change)
        await model.planSettled()
        #expect(Set(model.plan.rows.map(\.id)) == Set(before.map(\.id)))
        #expect(model.planLines.isEmpty)
    }

    @Test func dr24_aSwapOnALaterDayChangesOnlyThatRow() async throws {
        let model = await plannedWeek()
        let row = try #require(model.upcoming.first { $0.day > model.today && $0.slot == .lunch })
        let choice = try #require(model.swapChoices(for: row).first)
        let others = model.plan.rows.filter { $0.id != row.id }
        model.swap(row, to: choice)
        await model.planSettled()
        #expect(model.plan.rows.filter { $0.food != choice.food.id || !$0.pinned }.count == others.count)
        #expect(Set(others.map(\.id)).isSubset(of: Set(model.plan.rows.map(\.id))))
    }

    @Test func dr24_anUnplannedLogPlansTheRestOfTodayAgainAndItsUndoRestoresIt() async throws {
        let model = await plannedWeek()
        let before = model.plan.rows
        let planned = Set(model.rows(on: model.today).map(\.food))
        // A big unplanned breakfast.
        let food = try #require(model.planFoods.first { !planned.contains($0.food.id) && $0.slots.contains(.eveningMeal) })
        model.log(food.food, grams: 500, via: "check")
        await model.planSettled()
        #expect(model.plan.rows.filter { $0.day > model.today } == before.filter { $0.day > model.today })
        try breaksNothing(model)
        model.undoBanner()
        await model.planSettled()
        #expect(Set(model.plan.rows.map(\.id)) == Set(before.map(\.id)))
    }

    @Test func dr24_eatingAPlannedFoodTicksItsRowAndChangesNothingElse() async throws {
        let model = await plannedWeek()
        let row = try #require(model.upcoming.first { $0.day == model.today })
        let count = model.plan.rows.count
        model.eat([row])
        await model.planSettled()
        let ticked = try #require(model.plan.rows.first { $0.id == row.id })
        #expect(model.isEaten(ticked))
        #expect(model.plan.rows.count == count && model.planLines.isEmpty)
        // Undo takes the tick away.
        model.undoBanner()
        await model.planSettled()
        #expect(!model.isEaten(try #require(model.plan.rows.first { $0.id == row.id })))
    }

    @Test func e54_aFoodPutOnTheNeverListLeavesThePlan() async throws {
        let model = await plannedWeek()
        let row = try #require(model.upcoming.first { $0.name.hasPrefix("Pasta") })
        model.addNever("pasta")
        await model.planSettled()
        #expect(!model.upcoming.contains { $0.food == row.food })
        let lines = model.planLines
        #expect(!lines.isEmpty && lines.allSatisfy { !$0.canUndo && ($0.text ?? "").hasSuffix("never list") })
        try breaksNothing(model)
    }

    @Test func e54_oilyFishOverTheWeeklyLimitSwapsTheLaterRowAndUndoKeepsIt() async throws {
        let model = await plannedWeek()
        let salmon = try #require(model.planFoods.first { $0.food.kind.contains(.oilyFish) && $0.slots.contains(.eveningMeal) })
        let friday = model.today.adding(days: 2, calendar: london)
        let row = try #require(model.upcoming.first { $0.day == friday && $0.slot == .eveningMeal })
        // N18 (14 December 2026): the plan now fills Friday's dinner to its limits, so the rest of that dinner goes
        // first, or the salmon would break the day's protein limit, not the week's oily fish limit.
        model.setPlanRows(model.plan.rows.filter {
            $0.food != salmon.food.id && !($0.day == friday && $0.slot == .eveningMeal && $0.id != row.id)
        })
        model.swap(row, to: salmon)
        await model.planSettled()
        #expect(model.upcoming.filter { $0.food == salmon.food.id }.map(\.day) == [friday])
        for _ in 0..<4 { model.log(salmon.food, grams: 10, via: "check") }
        await model.planSettled()
        #expect(!model.upcoming.contains { $0.food == salmon.food.id })
        let change = try #require(model.planLines.first { $0.byLimit })
        #expect(change.text == "Friday's salmon swapped: oily fish limit")
        model.undo(change)
        await model.planSettled()
        // The owner's choice: the app leaves it now.
        #expect(model.upcoming.filter { $0.food == salmon.food.id }.map(\.day) == [friday])
    }

    // MARK: Cooked batches (N6, E1)

    @Test func n6_cookEatFreezeAndMove() async throws {
        let model = await plannedWeek(clock: "2026-12-09T17:00")
        let recipe = try soup(model)
        model.setPlanRows(model.plan.rows.filter { $0.food != recipe.ref })
        await model.addToPlan(recipe, todayOnly: true)
        await model.planSettled()
        let row = try #require(model.upcoming.first { $0.day == model.today && $0.food == recipe.ref })
        #expect(model.source(row) == .cook(of: 4))
        #expect(row.cooks)

        model.cooked(row, at: model.now)
        #expect(model.stock.count == 1)
        let batch = try #require(model.stock.first)
        #expect(batch.cookedAt == model.now && batch.portions.count == 4 && batch.freezesWell)
        #expect(model.source(row) == .fridge(portion: 1, of: 4, batch: batch.id))

        model.eat([try #require(model.plan.rows.first { $0.id == row.id })])
        await model.planSettled()
        #expect(model.stock[0].portions.map(\.place) == [.eaten, .fridge, .fridge, .fridge])
        #expect(model.cookedQuestions.isEmpty)
        // Undo gives the portion back.
        model.undoBanner()
        #expect(model.stock[0].portions[0].place == .fridge)

        let freeze = try #require(model.freezesNow.first)
        model.froze(freeze)
        #expect(model.stock[0].portions.filter { $0.place == .frozen }.map(\.number) == freeze.portions)
        model.movedToFridge(batch: batch.id, portion: freeze.portions[0])
        let moved = try #require(model.stock[0].portions.first { $0.number == freeze.portions[0] })
        #expect(moved.place == .defrosting && moved.movedAt == model.now)
    }

    @Test func e1_undoOfCookedItTakesTheBatchAway() async throws {
        let model = await plannedWeek(clock: "2026-12-09T17:00")
        let recipe = try soup(model)
        await model.addToPlan(recipe, todayOnly: true)
        let row = try #require(model.upcoming.first { $0.day == model.today && $0.food == recipe.ref })
        model.cooked(row, at: model.now)
        #expect(model.stock.count == 1)
        model.undoBanner()
        #expect(model.stock.isEmpty)
        #expect(model.plan.rows.first { $0.id == row.id }?.cooks == row.cooks)
    }

    @Test func e1_noCookedItTapAsksTheNextDayAndPlansNoLeftovers() async throws {
        let model = await plannedWeek()
        let recipe = try soup(model)
        let yesterday = model.today.adding(days: -1, calendar: london)
        var cooking = PlanRow(day: yesterday, slot: .eveningMeal, food: recipe.ref, name: recipe.name, grams: 300)
        cooking.cooks = true
        let leftover = PlanRow(day: model.today, slot: .lunch, food: recipe.ref, name: recipe.name, grams: 300)
        model.setPlanRows(model.plan.rows.filter { $0.food != recipe.ref } + [cooking, leftover])
        #expect(model.cookedQuestions.map(\.id) == [cooking.id])
        #expect(model.source(leftover) == .waiting)
        let answers = model.cookedAnswers(cooking)
        #expect(answers.map(\.kind) == [.yesterdayEvening, .earlierToday])
        model.cooked(cooking, at: answers[0].cookedAt)
        #expect(model.cookedQuestions.isEmpty)
        let batch = try #require(model.stock.first)
        #expect(model.source(leftover) == .fridge(portion: 1, of: 4, batch: batch.id))
    }

    @Test func e1_notCookedMakesTheNextMealTheCooking() async throws {
        let model = await plannedWeek()
        let recipe = try soup(model)
        var cooking = PlanRow(day: model.today.adding(days: -1, calendar: london), slot: .eveningMeal, food: recipe.ref,
                              name: recipe.name, grams: 300)
        cooking.cooks = true
        let next = PlanRow(day: model.today, slot: .lunch, food: recipe.ref, name: recipe.name, grams: 300)
        model.setPlanRows(model.plan.rows.filter { $0.food != recipe.ref } + [cooking, next])
        model.notCooked(cooking)
        #expect(model.cookedQuestions.isEmpty && model.stock.isEmpty)
        #expect(model.source(next) == .cook(of: 4))
    }

    // MARK: Recipe page

    @Test func dr24_addToThisWeekPutsTheRecipeOnALaterDayWithUndo() async throws {
        let model = await plannedWeek()
        let recipe = try soup(model)
        model.setPlanRows(model.plan.rows.filter { $0.food != recipe.ref })
        let before = Set(model.plan.rows.map(\.id))
        await model.addToPlan(recipe, todayOnly: false)
        await model.planSettled()
        let row = try #require(model.upcoming.first { $0.food == recipe.ref && $0.pinned })
        #expect(row.day > model.today && row.slot == .eveningMeal)
        try breaksNothing(model)
        model.undo(try #require(model.planLines.last))
        await model.planSettled()
        #expect(Set(model.plan.rows.map(\.id)) == before)
    }

    @Test func e29_aRecipeNotCheckedYetIsNeverPlanned() async throws {
        let model = await plannedWeek()
        let waiting = try #require(model.recipes.first { !model.isUsable($0) })
        let before = model.plan.rows
        await model.addToPlan(waiting, todayOnly: false)
        #expect(model.plan.rows == before)
        #expect(!model.planFoods.contains { $0.food.id == waiting.ref })
    }

    // MARK: Shopping (N14)

    @Test func n14_gotAndStapleAreRemembered() async throws {
        let model = await plannedWeek()
        let list = model.shopping
        let first = try #require(list.toBuy.first), second = try #require(list.toBuy.last)
        #expect(first.id != second.id)
        model.setGot(first, true)
        model.setStaple(second, true)
        model.reload()
        #expect(model.shopping.toBuy.count == list.toBuy.count - 2)
        #expect(model.shopping.staples.map(\.id) == [second.id])
        #expect(!model.shoppingText(model.shopping).contains(Words.shopping(first)))
        model.setGot(first, false)
        model.setStaple(second, false)
        #expect(model.shopping.toBuy.count == list.toBuy.count)
    }

    @Test func n14_aCookedDishLeavesTheList() async throws {
        let model = await plannedWeek(clock: "2026-12-09T17:00")
        let recipe = try soup(model)
        model.setPlanRows([])
        #expect(model.shopping.isEmpty)
        let row = PlanRow(day: model.today, slot: .eveningMeal, food: recipe.ref, name: recipe.name, grams: 300)
        model.setPlanRows([row])
        #expect(model.shopping.toBuy.contains { $0.line == "2 onions" })
        model.cooked(row, at: model.now)
        #expect(model.shopping.isEmpty)
    }

    @Test func n14_remindersOnlyGetLinesThatAreNotThere() {
        #expect(RemindersExport.missing(["Oats 400 g", "2 onions", "2 onions"], in: ["oats 400 g", "Milk"]) == ["2 onions"])
    }

    // MARK: Store (E26, E50)

    @Test func e50_aPlanAndABatchComeBackEqual() throws {
        let container = try StoreOpen.inMemory()
        let day = FoodDay(year: 2026, month: 12, day: 9)
        var row = PlanRow(day: day, slot: .snack, food: .packet(barcode: "5000000000000"), name: "Made-up bar", grams: 35,
                          entryID: UUID(), pinned: true, cooks: true)
        row.putBack = true
        let note = PlanNote(day: day, kind: .tooFewFoods(.salt), neededKcal: 1_900)
        let plan = PlanRecord()
        plan.rows = [row]
        plan.notes = [note]
        container.mainContext.insert(plan)
        var batch = Batch(recipe: .recipe(UUID()), name: "Made-up chilli", cookedAt: at("2026-12-08T18:00"), hasRice: true,
                          freezesWell: true, servings: 4)
        batch.froze([3, 4], at: at("2026-12-08T20:00"))
        batch.movedToFridge(3, at: at("2026-12-09T20:00"))
        container.mainContext.insert(BatchRecord(batch))
        try container.mainContext.save()
        #expect(try container.mainContext.fetch(FetchDescriptor<PlanRecord>()).first?.rows == [row])
        #expect(try container.mainContext.fetch(FetchDescriptor<PlanRecord>()).first?.notes == [note])
        #expect(try container.mainContext.fetch(FetchDescriptor<BatchRecord>()).first?.batch == batch)
    }

    @Test func e26_aRowFromANewerBuildDoesNotStopTheOthers() throws {
        let record = PlanRecord()
        let row = PlanRow(day: FoodDay(year: 2026, month: 12, day: 9), slot: .lunch, food: .cofid("13-145"), name: "Made-up",
                          grams: 10)
        let good = try #require(String(data: JSONEncoder().encode(row), encoding: .utf8))
        record.rowsJSON = Data("[\(good.replacing("\"lunch\"", with: "\"brunch\"")), \(good)]".utf8)
        #expect(record.rows == [row])
    }
}
