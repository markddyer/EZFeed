import Foundation
import Testing
@testable import EZFeedRules

@Suite struct LeftoversTests {
    func batch(_ cooked: String, rice: Bool = false, servings: Int = 4) -> Batch {
        Batch(recipe: .recipe(UUID()), name: "Chilli", cookedAt: at(cooked), hasRice: rice, freezesWell: true,
              servings: servings)
    }

    @Test func e1_cookedAt0430ExpiresAt0430TwoDaysLater() {
        let chilli = batch("2026-12-08T04:30")
        #expect(chilli.fridgeDeadline == at("2026-12-10T04:30"))
        #expect(chilli.ready(at: at("2026-12-10T04:30")).count == 4)
        #expect(chilli.ready(at: at("2026-12-10T04:31")).isEmpty)
        #expect(chilli.expired(at: at("2026-12-10T04:31")).count == 4)
    }

    @Test func e1_riceIsSafeFor24Hours() {
        let risotto = batch("2026-12-08T18:00", rice: true)
        #expect(risotto.fridgeDeadline == at("2026-12-09T18:00"))
        #expect(risotto.ready(at: at("2026-12-09T18:01")).isEmpty)
    }

    @Test func e1_aClockChangeDoesNotStretchTheTime() {
        // BST ends on 25 October 2026: 48 real hours end one clock hour earlier.
        #expect(batch("2026-10-24T18:00").fridgeDeadline == at("2026-10-26T17:00"))
    }

    @Test func e1_nothingIsSafeBeforeItIsCooked() {
        #expect(batch("2026-12-08T18:00").ready(at: at("2026-12-08T17:00")).isEmpty)
    }

    @Test func n6_aDishWithRiceIsFound() {
        func rice(_ text: String, group: String? = nil) -> Bool {
            LeftoverClock.hasRice([RecipeLine(text: text, foodID: group == nil ? nil : "cofid:1", setBy: .page)]) { _ in group }
        }
        #expect(rice("300g basmati rice, rinsed") && rice("200g rice, cooked in coconut milk") && rice("risotto"))
        #expect(rice("250g pouch of grains", group: "AC"))
        #expect(!rice("200g rice noodles") && !rice("1 tbsp rice wine vinegar") && !rice("150g pasta", group: "AD"))
    }

    @Test func e1_askedTwoDaysLaterThePlannedDayIsAnAnswer() {
        let planned = FoodDay(year: 2026, month: 12, day: 7)
        let late = CookedWhen.tapped(at: at("2026-12-09T09:00"), planned: planned, mealTimes: MealTimes(),
                                     calendar: london)
        guard case .ask(let answers) = late else { Issue.record("not asked"); return }
        #expect(answers.map(\.kind) == [.plannedDay, .yesterdayEvening, .earlierToday])
        // Never later than the real cooking: the start of that food day.
        #expect(answers[0].cookedAt == at("2026-12-07T04:00"))
    }

    @Test func e1_tapTheNextDayAsksCookedWhen() {
        let planned = FoodDay(year: 2026, month: 12, day: 8)
        #expect(CookedWhen.tapped(at: at("2026-12-08T19:00"), planned: planned, mealTimes: MealTimes(),
                                  calendar: london) == .now)
        // 01:00 still belongs to the cooking day (DR-14).
        #expect(CookedWhen.tapped(at: at("2026-12-09T01:00"), planned: planned, mealTimes: MealTimes(),
                                  calendar: london) == .now)
        let late = CookedWhen.tapped(at: at("2026-12-09T09:00"), planned: planned, mealTimes: MealTimes(),
                                     calendar: london)
        #expect(late == .ask([
            .init(kind: .yesterdayEvening, cookedAt: at("2026-12-08T14:30")),
            .init(kind: .earlierToday, cookedAt: at("2026-12-09T04:00")),
        ]))
        #expect(CookedWhen.shouldAsk(planned: planned, cooked: false, now: at("2026-12-09T08:00"), calendar: london))
        #expect(!CookedWhen.shouldAsk(planned: planned, cooked: false, now: at("2026-12-08T22:00"), calendar: london))
        #expect(!CookedWhen.shouldAsk(planned: planned, cooked: true, now: at("2026-12-09T08:00"), calendar: london))
    }

    @Test func e1_freezingAfterTheDeadlineMarksPastSafeTime() {
        var chilli = batch("2026-12-08T18:00")
        chilli.froze([3], at: at("2026-12-08T21:00"))
        chilli.froze([4], at: at("2026-12-10T18:01"))
        #expect(chilli.portions.map(\.place) == [.fridge, .fridge, .frozen, .pastSafeTime])
        // Nothing brings a late portion back.
        chilli.movedToFridge(4, at: at("2026-12-11T18:00"))
        #expect(chilli.portions[3].place == .pastSafeTime)
        #expect(!chilli.isSafe(chilli.portions[3], at: at("2026-12-11T18:30")))
    }

    @Test func n6_aDefrostedPortionIsSafeFor24Hours() {
        var chilli = batch("2026-12-08T18:00")
        chilli.froze([3], at: at("2026-12-08T21:00"))
        #expect(!chilli.isSafe(chilli.portions[2], at: at("2026-12-09T12:00")))  // frozen: not ready to eat
        chilli.movedToFridge(3, at: at("2026-12-13T20:00"))
        #expect(chilli.isSafe(chilli.portions[2], at: at("2026-12-14T20:00")))
        #expect(!chilli.isSafe(chilli.portions[2], at: at("2026-12-14T20:01")))
        // A second tap does not start the 24 hours again, and it is never frozen twice.
        chilli.movedToFridge(3, at: at("2026-12-14T19:00"))
        #expect(chilli.portions[2].movedAt == at("2026-12-13T20:00"))
        chilli.froze([3], at: at("2026-12-14T10:00"))
        #expect(chilli.portions[2].place == .pastSafeTime)
    }

    @Test func n6_ateItTakesThePortionThatExpiresFirst() {
        var chilli = batch("2026-12-08T18:00", servings: 3)
        chilli.froze([1], at: at("2026-12-08T21:00"))
        chilli.movedToFridge(1, at: at("2026-12-09T08:00"))
        #expect(chilli.ate(at: at("2026-12-09T19:00")) == 1)
        #expect(chilli.ate(at: at("2026-12-09T19:00")) == 2)
        #expect(chilli.ate(at: at("2026-12-11T19:00")) == nil)
    }
}
