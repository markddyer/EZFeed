import Foundation
import Testing
@testable import EZFeedRules

/// A food with every value known and a fixed ID, so two uses are equal.
func fixed(_ name: String, _ values: [Nutrient: Double]) -> Food {
    var all = Dictionary(uniqueKeysWithValues: Nutrient.allCases.map { ($0, 0.0) })
    all.merge(values) { _, new in new }
    return Food(id: .cofid("test-" + name), name: name, per100g: Nutrients(all), portionGrams: 100)
}

@Suite struct NowCardTests {
    static let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)

    func targets(_ goal: Goal = .eatBetter) -> DayTargets {
        var profile = Self.man
        profile.goal = goal
        guard case .targets(let targets) = Targets.make(profile, need: EnergyNeed(kcal: 2500, source: .typedLevel))
        else { fatalError("targets expected") }
        return targets
    }

    /// A food with every value the card and limits use known.
    func full(_ name: String, _ values: [Nutrient: Double]) -> Food {
        var all = Dictionary(uniqueKeysWithValues: Nutrient.allCases.map { ($0, 0.0) })
        all.merge(values) { _, new in new }
        return food(name, all)
    }

    func card(_ entries: [LogEntry], _ candidates: [NowCandidate], time: String, goal: Goal = .eatBetter,
              never: NeverList = NeverList(), mealsNotRead: Int = 0) -> NowCard {
        let targets = targets(goal)
        let check = LimitCheck(targets: targets, standIns: nil,
                               today: FoodDay(containing: at(time), calendar: london), entries: entries,
                               calendar: london)
        return NowCard.make(targets: targets, limits: check, candidates: candidates, never: never,
                            eatenInLastDay: [], mealsNotRead: mealsNotRead, window: EatingWindow(), now: at(time),
                            calendar: london)
    }

    let apple = NowCandidate(food: fixed("Apple", [.energyKcal: 50, .fibreG: 2]), grams: 100, liked: true)
    let chicken = NowCandidate(food: fixed("Chicken", [.energyKcal: 160, .proteinG: 30, .saltG: 0.2]), grams: 150)
    let crisps = NowCandidate(food: fixed("Crisps", [.energyKcal: 530, .saltG: 1.4, .saturatesG: 3]), grams: 25)

    /// A breakfast that covers every chased nutrient's share of the day by 08:30 (about 11% of each target).
    var bigBreakfast: LogEntry {
        log(full("Breakfast", [.energyKcal: 400, .proteinG: 20, .fibreG: 8, .vitaminCMg: 20, .folateUg: 50,
                               .vitaminB12Ug: 1, .ironMg: 2, .calciumMg: 200, .potassiumMg: 800]),
            100, "2026-12-08T08:00")
    }

    @Test func e33_at0830WithEveryGapZeroTheCardSaysOnTrack() {
        let result = card([bigBreakfast], [chicken, apple, crisps], time: "2026-12-08T08:30")
        #expect(result.state == .onTrack(ifHungry: apple), "\(result.state)")
    }

    @Test func n3_aPassedOilyFishLimitStillLetsAnAppleThrough() {
        let mackerel = Food(id: .cofid("test-mackerel"), name: "Mackerel", per100g: Nutrients([.energyKcal: 200]),
                            portionGrams: 100, group: "JC", kind: .oilyFish)
        let week = (3...7).map { log(mackerel, 100, "2026-12-0\($0)T18:00") }
        let fish = NowCandidate(food: mackerel, grams: 100, liked: true)
        let result = card(week, [fish, apple], time: "2026-12-08T14:00")
        #expect(result.state == .suggest([apple]), "\(result.state)")
    }

    @Test func n3_tunaIsNotOilyFishButMackerelIs() {
        #expect(!CoFIDFood.kind(name: "Tuna, canned in brine, drained", group: "JC").contains(.oilyFish))
        #expect(!CoFIDFood.kind(name: "Tuna, flesh only, raw", group: "JC").contains(.oilyFish))
        #expect(CoFIDFood.kind(name: "Mackerel, flesh only, grilled", group: "JC").contains(.oilyFish))
    }

    @Test func n7_atTheStartOfTheWindowNothingIsDue() {
        #expect(EatingWindow().shareGone(at: at("2026-12-08T07:00"), calendar: london) == 0)
        #expect(EatingWindow().shareGone(at: at("2026-12-08T14:00"), calendar: london) == 0.5)
        #expect(EatingWindow().shareGone(at: at("2026-12-09T01:00"), calendar: london) == 1)
        if case .onTrack = card([], [apple], time: "2026-12-08T06:30").state {} else {
            Issue.record("expected On track before the eating window")
        }
    }

    @Test func n7_proteinGapPicksTheProteinFood() {
        let result = card([], [apple, chicken], time: "2026-12-08T13:00")
        guard case .suggest(let list) = result.state else { Issue.record("expected suggestions"); return }
        #expect(list.first?.food.name == "Chicken")
        #expect(list.count == 2)
    }

    @Test func e30_aWaitingMealCountsAsAQuarterOfTheEnergyTarget() {
        let lunch = log(full("Soup", [.energyKcal: 500]), 100, "2026-12-08T12:30")
        let totals = DayTotals(day: lunch.foodDay, entries: [lunch], standIns: nil)
        let share = EatingWindow().shareGone(at: at("2026-12-08T13:00"), calendar: london)
        let without = NowCard.gaps(targets: targets(), today: totals, mealsNotRead: 0, shareGone: share)
        let with = NowCard.gaps(targets: targets(), today: totals, mealsNotRead: 1, shareGone: share)
        #expect((without[.energyKcal] ?? 0) > 0)
        #expect(with[.energyKcal] == 0)  // 500 + 625 kcal is more than 43% of 2,500
        #expect(with[.proteinG] == without[.proteinG])  // nothing else changes
        #expect(card([lunch], [apple], time: "2026-12-08T13:00", mealsNotRead: 1).mealsNotRead == 1)
    }

    @Test func e34_saltLimitReachedOffersTheLowestSaltChoice() {
        let salty = log(full("Ham", [.energyKcal: 100, .saltG: 6.5]), 100, "2026-12-08T12:00")  // already over
        // Every choice has salt, so salt blocks everything: name it and offer the lowest-salt choice.
        let blocked = card([salty], [crisps, chicken], time: "2026-12-08T13:00")
        #expect(blocked.state == .limitReached(.salt, offer: chicken), "\(blocked.state)")
        // A salt-free apple still fits, so it is suggested (the red salt line stays on Today).
        let withApple = card([salty], [crisps, chicken, apple], time: "2026-12-08T13:00")
        #expect(withApple.state == .suggest([apple]), "\(withApple.state)")
    }

    @Test func e34_eachLimitIsNamed() {
        let cases: [(Nutrient, Double, LimitKind)] = [
            (.saturatesG, 28, .saturates), (.sugarsG, 90, .sugars), (.retinolUg, 10_500, .vitaminA),
        ]
        for (nutrient, amount, kind) in cases {
            let eaten = log(full("Lots", [.energyKcal: 100, nutrient: amount]), 100, "2026-12-08T12:00")
            let result = card([eaten], [NowCandidate(food: full("Snack", [.energyKcal: 100, nutrient: 1]), grams: 100)],
                              time: "2026-12-08T13:00")
            guard case .limitReached(let named, _) = result.state else {
                Issue.record("expected \(kind), got \(result.state)")
                continue
            }
            #expect(named == kind)
        }
    }

    @Test func e34_weightLossCeilingOffersNothing() {
        let big = log(full("Big lunch", [.energyKcal: 2150]), 100, "2026-12-08T12:00")  // ceiling 2,150 at need 2,500
        let result = card([big], [apple, chicken], time: "2026-12-08T15:00", goal: .loseWeight)
        #expect(result.state == .limitReached(.energy, offer: nil))
    }

    @Test func e34_otherGoalsPast110PercentOfferTheLightestChoice() {
        let big = log(full("Feast", [.energyKcal: 2750]), 100, "2026-12-08T12:00")
        let result = card([big], [chicken, apple], time: "2026-12-08T20:00")
        #expect(result.state == .caloriesDone(lightest: apple), "\(result.state)")
    }

    /// Owner, 10 December 2026: a scanned food can have the owner's own name. Both names count for the "never" list.
    @Test func d14_aNewNameNeverHidesWhatThePackSays() {
        var bar = Food(id: .packet(barcode: "5000000000093"), name: "Made-up Peanut Bar", per100g: Nutrients([:]),
                       ingredientsText: "Oats, honey")
        #expect(NeverList(["peanuts"]).verdict(for: bar) == .blocked("peanuts"))
        bar.packName = bar.name
        bar.name = "Gym snack"
        #expect(bar.ruleName == "Made-up Peanut Bar")
        #expect(NeverList(["peanuts"]).verdict(for: bar) == .blocked("peanuts"))
        #expect(NeverList(["gym snack"]).verdict(for: bar) == .blocked("gym snack"))
        #expect(NeverList(["egg"]).verdict(for: bar) == .allowed)
    }

    @Test func d14_neverListFoodsAreNeverSuggested() {
        let result = card([], [chicken, apple], time: "2026-12-08T13:00", never: NeverList(["chicken"]))
        guard case .suggest(let list) = result.state else { Issue.record("expected suggestions"); return }
        #expect(list.map(\.food.name) == ["Apple"])
    }

    @Test func n4_moreEnergySkipsAnythingOver40PercentOfTheDay() {
        let feast = NowCandidate(food: full("Feast", [.energyKcal: 1100, .proteinG: 60]), grams: 100)
        let result = card([], [feast, chicken], time: "2026-12-08T19:00", goal: .moreEnergy)
        guard case .suggest(let list) = result.state else { Issue.record("expected suggestions"); return }
        #expect(list.map(\.food.name) == ["Chicken"])
    }
}

/// N18 (owner's choice B, 14 December 2026): the lazy score.
@Suite struct LazyScoreTests {
    @Test func n18_foodFromThePackIsTen() {
        #expect(LazyScore.score(handsOnMinutes: 0, washingUpItems: 0) == 10)
    }

    @Test func n18_theFirstTwoToWashAndSixIngredientsAreFree() {
        #expect(LazyScore.score(handsOnMinutes: 0, washingUpItems: 2, ingredients: 6) == 10)
    }

    /// 10 - 2.5 (15 minutes) - 2.25 (3 things past the first 2) - 0.4 (2 ingredients past the first 6) = 4.85.
    @Test func n18_fifteenMinutesFiveToWashEightIngredientsIsFive() {
        #expect(LazyScore.score(handsOnMinutes: 15, washingUpItems: 5, ingredients: 8) == 5)
    }

    @Test func n18_oneCookSeveralMealsAddsOne() {
        let score = { (freezes: Bool, servings: Double) in
            LazyScore.score(handsOnMinutes: 15, washingUpItems: 5, ingredients: 8, freezesWell: freezes,
                            servings: servings)
        }
        #expect(score(true, 4) == 6)
        #expect(score(true, 3) == 6)
        #expect(score(true, 2) == 5)
        #expect(score(false, 4) == 5)
    }

    @Test func n18_eachPartHasALimitAndTheScoreIsNeverUnderOne() {
        #expect(LazyScore.score(handsOnMinutes: 600, washingUpItems: 0) == 5)
        #expect(LazyScore.score(handsOnMinutes: 0, washingUpItems: 30) == 7)
        #expect(LazyScore.score(handsOnMinutes: 0, washingUpItems: 0, ingredients: 60) == 8)
        #expect(LazyScore.score(handsOnMinutes: 600, washingUpItems: 30, ingredients: 60) == 1)
    }

    @Test func n18_theScoreIsNeverOverTen() {
        #expect(LazyScore.score(handsOnMinutes: 0, washingUpItems: 0, freezesWell: true, servings: 6) == 10)
    }
}
