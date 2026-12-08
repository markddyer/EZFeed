import Foundation
import Testing
@testable import EZFeedRules

@Suite struct TodayStatusTests {
    func targets(_ goal: Goal = .eatBetter) -> DayTargets {
        var profile = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)
        profile.goal = goal
        guard case .targets(let targets) = Targets.make(profile, need: EnergyNeed(kcal: 2500, source: .typedLevel))
        else { fatalError("targets expected") }
        return targets
    }

    func full(_ name: String, _ values: [Nutrient: Double], kind: FoodKind = []) -> Food {
        var all = Dictionary(uniqueKeysWithValues: Nutrient.allCases.map { ($0, 0.0) })
        all.merge(values) { _, new in new }
        return food(name, all, kind: kind)
    }

    func status(_ entries: [LogEntry], time: String, goal: Goal = .eatBetter) -> TodayStatus {
        let targets = targets(goal)
        let check = LimitCheck(targets: targets, standIns: nil, today: FoodDay(containing: at(time), calendar: london),
                               entries: entries, calendar: london)
        return TodayStatus.make(targets: targets, limits: check,
                                shareGone: EatingWindow().shareGone(at: at(time), calendar: london))
    }

    @Test func dr27_theNumbersLineShowsEatenAndTarget() {
        let breakfast = log(full("Oats", [.energyKcal: 400, .proteinG: 20, .fibreG: 5]), 100, "2026-12-08T08:00")
        let result = status([breakfast], time: "2026-12-08T09:00")
        #expect(result.numbers.map(\.nutrient) == [.energyKcal, .proteinG, .fibreG])
        #expect(result.numbers.map(\.eaten) == [400, 20, 5])
        #expect(result.numbers.map(\.target) == [2500, 60, 30])
    }

    @Test func dr1_lowTodayNamesTheTwoBiggestGapsAndNeverEnergy() {
        // At 14:00 half the window is gone. Everything is on track except fibre (gap 0.4) and vitamin C (0.375).
        let lunch = log(full("Lunch", [.energyKcal: 1000, .proteinG: 30, .fibreG: 3, .vitaminCMg: 5, .folateUg: 100,
                                       .vitaminB12Ug: 0.75, .ironMg: 4.35, .calciumMg: 350, .potassiumMg: 1750]),
                        100, "2026-12-08T13:00")
        let result = status([lunch], time: "2026-12-08T14:00")
        #expect(result.low == [.fibreG, .vitaminCMg])
    }

    @Test func dr1_nothingIsLowAtTheStartOfTheEatingWindow() {
        #expect(status([], time: "2026-12-08T07:00").low.isEmpty)
    }

    @Test func dr26_targetsOffShowsAmountsOnly() {
        let snack = log(full("Crisps", [.energyKcal: 130, .saltG: 0.4]), 100, "2026-12-08T10:00")
        let today = DayTotals(day: FoodDay(containing: at("2026-12-08T10:00"), calendar: london), entries: [snack],
                              standIns: nil)
        let result = TodayStatus.totalsOnly(today)
        #expect(result.numbers.allSatisfy { $0.target == nil })
        #expect(result.saltEaten == 0.4)
        #expect(result.low.isEmpty && result.warnings.isEmpty)
    }

    @Test func dr9_saltOverSixGramsWarnsButExactlySixDoesNot() {
        let atLimit = log(full("Soup", [.energyKcal: 100, .saltG: 6]), 100, "2026-12-08T12:00")
        #expect(status([atLimit], time: "2026-12-08T13:00").warnings.isEmpty)
        let over = log(full("Soup", [.energyKcal: 100, .saltG: 6.4]), 100, "2026-12-08T12:00")
        #expect(status([over], time: "2026-12-08T13:00").warnings == [.dailyLimit(.salt, .saltG, value: 6.4)])
    }

    @Test func dr9_energyTargetReachedAndTheWeightLossCeilingPassed() {
        let big = log(full("Feast", [.energyKcal: 2510]), 100, "2026-12-08T19:00")
        #expect(status([big], time: "2026-12-08T20:00").warnings == [.energyReached(eaten: 2510, target: 2500)])
        // Lose some weight at a need of 2,500: target 1,900, ceiling 2,050.
        let over = log(full("Feast", [.energyKcal: 2170]), 100, "2026-12-08T19:00")
        let result = status([over], time: "2026-12-08T20:00", goal: .loseWeight)
        #expect(result.warnings == [.overCeiling(byKcal: 120)])
    }

    @Test func e38_liverTwiceInSevenDaysIsAWeeklyWarning() {
        let pate = full("Liver pate", [.energyKcal: 100], kind: .liver)
        let entries = [log(pate, 20, "2026-12-03T12:00"), log(pate, 20, "2026-12-08T12:00")]
        #expect(status(entries, time: "2026-12-08T13:00").warnings == [.weeklyLimit(.liver)])
    }
}
