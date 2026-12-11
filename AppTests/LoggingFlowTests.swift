import EZFeedRules
import Foundation
import Testing
@testable import EZFeedDev

/// DR-7, DR-12, DR-13, D94: logging through the app's one writer, on made-up sample data.
@MainActor
struct LoggingFlowTests {
    @Test func dr7_ateItLogsAndUndoTakesItAway() async throws {
        let model = await sampleModel()
        let before = model.todayEntries.count
        let food = try #require(model.myFoods.first?.food)
        model.log(food, grams: 50, via: "card")
        #expect(model.todayEntries.count == before + 1)
        #expect(model.banner?.text == "Logged: \(Words.short(food.name)) 50 g")
        #expect(model.banner?.changeID != nil)
        model.undoBanner()
        #expect(model.todayEntries.count == before)
        #expect(model.banner == nil)
    }

    @Test func dr13_saveChangesTheAmountAndADeleteCanBeUndone() async throws {
        let model = await sampleModel()
        let entry = try #require(model.todayEntries.first)
        model.update(LogWriter.changingGrams(of: entry, to: entry.grams * 2))
        let changed = try #require(model.entry(entry.id))
        #expect(changed.grams == entry.grams * 2)
        #expect(changed.nutrients[.energyKcal] == entry.nutrients[.energyKcal].map { $0 * 2 })

        let count = model.todayEntries.count
        model.deleteWithUndo(entry.id)
        #expect(model.todayEntries.count == count - 1)
        #expect(model.banner?.text == "Deleted: \(Words.short(entry.name))")
        model.undoBanner()
        #expect(model.todayEntries.count == count)
        #expect(model.entry(entry.id)?.grams == entry.grams * 2)
    }

    @Test func d94_aFoodLoggedForTheFirstTimeJoinsMyFoods() async throws {
        let model = await sampleModel(.empty)
        let table = try #require(model.table)
        let food = try #require(table.search("courgette").first?.asFood)
        #expect(model.savedFood(for: food.id) == nil)
        model.log(food, grams: 120, via: "check")
        #expect(model.savedFood(for: food.id)?.portionGrams == 120)
        model.log(food, grams: 60, via: "check")
        #expect(model.myFoods.filter { $0.food.id == food.id }.count == 1)
    }

    @Test func dr12_aReminderTapLogsTheLastLunchUnlessLunchIsLogged() async throws {
        // At 11:00 today's lunch is not logged; yesterday's lunch is in the made-up week.
        let model = await sampleModel(.week, clock: "2026-12-08T11:00")
        let yesterday = model.entries(on: FoodDay(year: 2026, month: 12, day: 7))
            .filter { model.mealTimes.meal(at: $0.eatenAt, calendar: london) == .lunch }
        #expect(!yesterday.isEmpty)
        let before = model.todayEntries.count
        model.logSameAsBefore(.lunch, at: at("2026-12-08T14:00"))
        #expect(model.todayEntries.count == before + yesterday.count)
        #expect(model.todayEntries.last?.eatenAt == at("2026-12-08T14:00"))
        // A second tap logs nothing: lunch is logged now.
        model.logSameAsBefore(.lunch, at: at("2026-12-08T14:00"))
        #expect(model.todayEntries.count == before + yesterday.count)
    }

    @Test func dr11_theCardAsksForFoodsUntilTen() async {
        let model = await sampleModel(.empty)
        #expect(model.card.state == .addFoods)
    }
}
