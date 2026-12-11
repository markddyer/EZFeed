import Foundation
import Testing
@testable import EZFeedRules

@Suite struct MealReminderPlanTests {
    func due(_ entries: [LogEntry], now: String, days: Int = 1) -> [MealReminderPlan.Reminder] {
        MealReminderPlan.due(now: at(now), entries: entries, mealTimes: MealTimes(), calendar: london, days: days)
    }

    @Test func dr12_eachMealStillToEndGetsOneReminderAtItsEnd() {
        let result = due([], now: "2026-12-08T09:00")
        #expect(result.map(\.meal) == [.breakfast, .lunch, .eveningMeal])
        #expect(result.map(\.fireAt) == [at("2026-12-08T10:30"), at("2026-12-08T14:30"), at("2026-12-08T20:30")])
    }

    @Test func dr12_noReminderWhenTheMealIsLogged() {
        let toast = log(food("Toast", [.energyKcal: 250]), 60, "2026-12-08T08:00")
        let result = due([toast], now: "2026-12-08T09:00")
        #expect(result.map(\.meal) == [.lunch, .eveningMeal])
    }

    /// N12: a typed lunch that is not read yet is not forgotten, so "No lunch logged." would be wrong.
    @Test func n12_aTypedMealNotLoggedYetHasNoReminder() {
        let result = MealReminderPlan.due(now: at("2026-12-08T13:00"), entries: [], typedAt: [at("2026-12-08T12:40")],
                                          mealTimes: MealTimes(), calendar: london, days: 1)
        #expect(result.map(\.meal) == [.eveningMeal])
    }

    @Test func dr12_endedMealsAreNotRemindedAgain() {
        #expect(due([], now: "2026-12-08T15:00").map(\.meal) == [.eveningMeal])
    }

    @Test func dr12_aLateLogCountsInTheMeal() {
        let reminder = due([], now: "2026-12-08T09:00").first { $0.meal == .lunch }
        #expect(reminder?.logAt == at("2026-12-08T14:00"))
    }

    @Test func dr14_tomorrowIsPlannedAndAClockChangeKeepsLocalTimes() {
        // 25 October 2026 is the first day of GMT; the reminders stay at local 10:30, 14:30 and 20:30.
        let result = due([], now: "2026-10-24T21:00", days: 2)
        #expect(result.map(\.fireAt) == [at("2026-10-25T10:30"), at("2026-10-25T14:30"), at("2026-10-25T20:30")])
    }
}
