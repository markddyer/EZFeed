import EZFeedAI
import EZFeedRules
import Foundation
import SwiftData
import Testing
@testable import EZFeedDev

/// Holds every answer until the test lets it go, for E4's late results.
actor PausedTransport: AITransport {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var calls = 0

    func send(_ request: AISend) async throws -> AIExchange {
        calls += 1
        await withCheckedContinuation { waiting.append($0) }
        return try await RecordedTransport().send(request)
    }

    var held: Int { waiting.count }

    func releaseAll() {
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

/// Build step 6 through the app: typed meals (ENG-T16) and the fridge photo (Part 7). Recorded answers: nothing here
/// calls Claude.
@MainActor
struct MealFlowTests {
    func model(_ sample: SampleData = .day, clock: String = "2026-12-08T12:30", transport: any AITransport = RecordedTransport())
        async -> AppModel {
        let model = AppModel(launch: AppLaunch(sample: sample, screen: .today, clock: at(clock)), calendar: london,
                             transport: transport)
        await model.start()
        return model
    }

    static let noSignal = ScriptedTransport.Step.fail(URLError(.notConnectedToInternet))

    /// The soup recipe, cooked today: a batch of 4.
    func cookedSoup(_ model: AppModel) throws -> RecipeRecord {
        let recipe = try #require(model.recipes.first(where: model.isUsable))
        let row = PlanRow(day: model.today, slot: .eveningMeal, food: recipe.ref, name: recipe.name, grams: 300)
        model.setPlanRows([row])
        model.cooked(row, at: model.now)
        model.setPlanRows([])
        return recipe
    }

    func portionsLeft(_ model: AppModel) -> Int { model.stock.flatMap(\.portions).filter { $0.place != .eaten }.count }

    // MARK: Reading and logging (N2, E39, E40, E19)

    @Test func e39_aTunaSandwichIsSplitAndLoggedOnlyAfterLogAll() async throws {
        let model = await model()
        let before = model.entries.count
        let id = model.typeMeal(" Tuna sandwich ")
        #expect(await model.readMeal(id) == .read)
        let meal = try #require(model.meal(id))
        #expect(meal.words == "Tuna sandwich")
        let names = meal.items.compactMap { model.food(of: $0)?.name }
        #expect(names.count == 3)
        #expect(names[0].hasPrefix("Bread") && names[1].hasPrefix("Tuna") && names[2].hasPrefix("Mayonnaise"))
        // E19: nothing is logged before the owner's tap.
        #expect(model.entries.count == before)

        model.logMeal(id, items: meal.items, at: meal.eatenAt, seconds: 12, waited: false)
        #expect(model.entries.count == before + 3)
        #expect(model.waitingMeals.isEmpty)
        #expect(model.banner?.text == "Logged: 3 items")
        #expect(model.todayEntries.suffix(3).map(\.grams) == [80, 70, 15])
        // D94: the new foods joined My foods.
        #expect(model.savedFood(for: try #require(model.todayEntries.last).food) != nil)
        // One Undo takes all three away; a meal typed just now does not come back as waiting.
        model.undoBanner()
        #expect(model.entries.count == before)
        #expect(model.waitingMeals.isEmpty)
    }

    @Test func e40_aBowlOfMySoupLogsOnePortionAndCountsDownTheBatch() async throws {
        let model = await model(.week, clock: "2026-12-09T18:00")
        let soup = try cookedSoup(model)
        let left = portionsLeft(model)
        let id = model.typeMeal("a bowl of my lentil soup")
        #expect(await model.readMeal(id) == .read)
        let meal = try #require(model.meal(id))
        #expect(meal.items.map(\.foodID) == [soup.ref.choiceID])
        let portion = try #require(model.savedFood(for: soup.ref)?.portionGrams)
        #expect(meal.items.first?.grams == portion)

        model.logMeal(id, items: meal.items, at: meal.eatenAt, seconds: nil, waited: false)
        #expect(portionsLeft(model) == left - 1)
        model.undoBanner()
        #expect(portionsLeft(model) == left)
    }

    @Test func e39_anItemWithNoFoodHoldsTheMealBackUntilTheOwnerPicksOne() async throws {
        let model = await model(.day)
        let before = model.entries.count
        let id = model.typeMeal("a zorblatt and an apple")
        await model.readMeal(id)
        var items = try #require(model.meal(id)).items
        #expect(items.map { $0.foodID == nil } == [true, false])
        model.logMeal(id, items: items, at: model.now, seconds: nil, waited: false)
        #expect(model.entries.count == before)
        #expect(model.meal(id) != nil)

        // The owner's own choice is kept with the meal (E3), then it logs.
        items[0].foodID = try #require(model.search("hummus").first).id.choiceID
        model.changeMeal(id, items: items, eatenAt: at("2026-12-08T11:00"))
        #expect(model.meal(id)?.items == items)
        #expect(await model.readMeal(id) == .ignored)
        #expect(model.meal(id)?.items == items)
        model.logMeal(id, items: items, at: at("2026-12-08T11:00"), seconds: nil, waited: false)
        #expect(model.entries.count == before + 2)
    }

    @Test func n2_wordsWithNoFoodGiveNoItems() async throws {
        let model = await model()
        let id = model.typeMeal("nothing at all")
        #expect(await model.readMeal(id) == .read)
        #expect(model.meal(id)?.items.isEmpty == true)
        model.logMeal(id, items: [], at: model.now, seconds: nil, waited: false)
        #expect(model.meal(id) != nil)
    }

    // MARK: Waiting for signal (N12, E30)

    @Test func n12_noSignalKeepsTheWordsAndTheTimeAndReadsThemLater() async throws {
        let sandwich = TypedItemsAnswer(items: [.init(words: "banana", name: "bananas", grams: 100)])
        let transport = ScriptedTransport([Self.noSignal, .answer(.typedItems(sandwich)),
                                           .answer(.foodPick(FoodPickAnswer(picks: [.init(item: 0, choiceID: "none")])))])
        let model = await model(.day, transport: transport)
        let calories = model.todayTotals.known[.energyKcal]
        let id = model.typeMeal("banana")
        #expect(await model.readMeal(id) == .later(AIFailure(code: .noSignal)))
        let meal = try #require(model.meal(id))
        #expect(!meal.isRead && meal.eatenAt == at("2026-12-08T12:30") && meal.tries == 0)
        #expect(Words.mealState(meal, reading: false) == "Waiting to read")
        // Unknown, not zero: it is not in the totals, and the card says so.
        #expect(model.todayTotals.known[.energyKcal] == calories)
        #expect(model.card.mealsNotRead == 1)

        await model.catchUpAI()
        #expect(model.meal(id)?.isRead == true)
        // Read, but not logged: the owner confirms it.
        #expect(model.card.mealsNotRead == 1)
        #expect(Words.mealsNotRead(1, allRead: true) == "1 meal to check.")
    }

    /// E30: a waiting meal counts as a quarter of the day's energy target, so the card suggests less.
    @Test func e30_aWaitingMealClosesPartOfTheEnergyGap() async throws {
        let model = await model(.day, transport: ScriptedTransport([]))
        let targets = try #require(model.targets)
        let share = model.eatingWindow.shareGone(at: model.now, calendar: london)
        let without = NowCard.gaps(targets: targets, today: model.todayTotals, mealsNotRead: model.mealsNotRead, shareGone: share)
        _ = model.typeMeal("banana")
        let with = NowCard.gaps(targets: targets, today: model.todayTotals, mealsNotRead: model.mealsNotRead, shareGone: share)
        let before = try #require(without[.energyKcal]), after = try #require(with[.energyKcal])
        #expect(before > 0 && abs(after - max(0, before - 0.25)) < 0.000_001)
        #expect(with[.fibreG] == without[.fibreG])
        // Yesterday's waiting meal does not count today.
        let old = try #require(model.waitingMeals.first)
        old.eatenAt = at("2026-12-07T12:30")
        #expect(model.mealsNotRead == 0)
        #expect(model.waitingMeals(on: FoodDay(year: 2026, month: 12, day: 7)).count == 1)
    }

    @Test func n12_threeRefusedAnswersStopTheAutomaticTries() async throws {
        let bad = TypedItemsAnswer(items: [.init(words: "x", name: " ", grams: 1)])
        let transport = ScriptedTransport(Array(repeating: .answer(.typedItems(bad)), count: 5))
        let model = await model(.day, transport: transport)
        let id = model.typeMeal("x")
        for _ in 0..<5 { await model.retryWaitingMeals() }
        #expect(await transport.calls == 3)
        #expect(Words.mealState(try #require(model.meal(id)), reading: false) == "Can't read these words")
        // The owner's own tap still tries.
        await model.readMeal(id)
        #expect(await transport.calls == 4)
    }

    @Test func n12_aWaitingMealCanBeLoggedByHandAndUndoPutsItBack() async throws {
        let model = await model(.day, transport: ScriptedTransport([]))
        let id = model.typeMeal("banana")
        await model.readMeal(id)
        model.pickFoodsByHand(id)
        let food = try #require(model.search("bananas").first)
        let item = MealItem(words: "", name: food.name, foodID: food.id.choiceID, grams: 100, choices: [])
        let before = model.entries.count
        model.logMeal(id, items: [item], at: model.now, seconds: nil, waited: true)
        #expect(model.entries.count == before + 1 && model.waitingMeals.isEmpty)
        model.undoBanner()
        #expect(model.entries.count == before)
        #expect(model.meal(id)?.items == [item])
        model.deleteMeal(id, undo: true)
        #expect(model.waitingMeals.isEmpty)
        model.undoBanner()
        #expect(model.meal(id)?.words == "banana")
    }

    // MARK: One read, one log (E4)

    func until(_ done: () async -> Bool) async {
        for _ in 0..<200 where !(await done()) { try? await Task.sleep(for: .milliseconds(5)) }
    }

    /// E4: two reads at once send one request; a meal deleted while it is read stays deleted.
    @Test func e4_aLateAnswerForADeletedMealIsIgnored() async {
        let transport = PausedTransport()
        let model = await model(.day, transport: transport)
        let before = model.entries.count
        let id = model.typeMeal("tuna sandwich")
        let first = Task { await model.readMeal(id) }
        await until { await transport.held == 1 }
        #expect(await model.readMeal(id) == .ignored)
        #expect(await transport.calls == 1)

        model.deleteMeal(id, undo: false)
        await transport.releaseAll()
        await until { await transport.held == 1 }
        await transport.releaseAll()
        #expect(await first.value == .ignored)
        #expect(model.waitingMeals.isEmpty)
        #expect(model.entries.count == before)
    }

    /// E4: deleted, put back with Undo and read again: only the new read counts, so the meal is there once.
    @Test func e4_anOldReadNeverFillsAMealThatCameBack() async throws {
        let transport = PausedTransport()
        let model = await model(.day, transport: transport)
        let id = model.typeMeal("tuna sandwich")
        let old = Task { await model.readMeal(id) }
        await until { await transport.held == 1 }
        model.deleteMeal(id, undo: true)
        model.undoBanner()
        let new = Task { await model.readMeal(id) }
        await until { await transport.held == 2 }
        await transport.releaseAll()
        await until { await transport.held == 2 }
        await transport.releaseAll()
        #expect(Set([await old.value, await new.value].map { $0 == .read }) == [true, false])
        #expect(await old.value == .ignored)
        #expect(model.waitingMeals.count == 1)
        #expect(model.meal(id)?.items.count == 3)
    }

    @Test func e4_pickingByHandWinsOverALateAnswer() async {
        let transport = PausedTransport()
        let model = await model(.day, transport: transport)
        let id = model.typeMeal("tuna sandwich")
        let read = Task { await model.readMeal(id) }
        await until { await transport.held == 1 }
        model.pickFoodsByHand(id)
        await transport.releaseAll()
        await until { await transport.held == 1 }
        await transport.releaseAll()
        #expect(await read.value == .ignored)
        #expect(model.meal(id)?.items.isEmpty == true)
    }

    @Test func e50_aTypedMealComesBackEqual() throws {
        let container = try StoreOpen.inMemory()
        let record = MealRecord()
        record.words = "made-up words"
        record.eatenAt = at("2026-12-08T12:30")
        record.items = [MealItem(words: "made-up", name: "made-up", foodID: "cofid:1", grams: 5, choices: ["cofid:1"])]
        container.mainContext.insert(record)
        try container.mainContext.save()
        let copy = TypedMealCopy(record)
        let read = try #require(try container.mainContext.fetch(FetchDescriptor<MealRecord>()).first)
        #expect(TypedMealCopy(read) == copy)
        #expect(TypedMealCopy(MealRecord(copy)) == copy)
    }

    // MARK: Ideas from my fridge (Part 7, N7, N14, N12)

    @Test func part7_aFridgePhotoGivesRankedIdeasAndNoIngredients() async throws {
        let model = await model()
        guard case .found(let seen) = await model.readFridge(Data([1])) else {
            Issue.record("expected foods")
            return
        }
        #expect(seen.count == 8)
        let refs = Set(seen.compactMap { model.food(of: $0)?.id })
        guard case .suggest(let ideas) = model.fridgeIdeas(seen) else {
            Issue.record("expected ideas, got \(model.fridgeIdeas(seen))")
            return
        }
        #expect(!ideas.isEmpty && ideas.count <= 3)
        #expect(ideas.allSatisfy { refs.contains($0.food.id) })
        #expect(!ideas.contains { $0.food.name.hasPrefix("Butter") || $0.food.name.hasPrefix("Onions") })
    }

    /// N14, E19: the photo finds its lines, and the list changes only when the owner taps.
    @Test func n14_theFridgeFindsItsShoppingLinesAndTicksNothingByItself() async throws {
        let model = await model(.week, clock: "2026-12-09T08:30")
        await model.makeWeekPlan(by: .owner)
        let recipe = try #require(model.recipes.first(where: model.isUsable))
        model.setPlanRows([PlanRow(day: model.today, slot: .eveningMeal, food: recipe.ref, name: recipe.name, grams: 300)])
        guard case .found(let seen) = await model.readFridge(Data([1])) else {
            Issue.record("expected foods")
            return
        }
        let lines = model.fridgeLines(seen)
        #expect(lines.map(\.line) == ["2 onions"])
        #expect(model.shopping.got.isEmpty)
        model.setGot(try #require(lines.first), true)
        #expect(!model.shopping.toBuy.contains { $0.line == "2 onions" })
        #expect(model.fridgeLines(seen).isEmpty)
    }

    /// N12: the owner is looking at the screen, so a busy AI fails at once and is not tried again.
    @Test func n12_aFridgePhotoIsNeverTriedAgain() async {
        let transport = ScriptedTransport([.fail(recordedOverloaded)])
        let model = await model(.day, transport: transport)
        #expect(await model.readFridge(Data([1])) == .failed)
        #expect(await transport.calls == 1)
        let empty = await self.model(.day, transport: ScriptedTransport([.answer(.fridge(FridgeAnswer(foods: [])))]))
        #expect(await empty.readFridge(Data([1])) == .nothing)
    }
}
