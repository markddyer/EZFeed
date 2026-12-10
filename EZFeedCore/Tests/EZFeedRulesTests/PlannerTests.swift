import Foundation
import Testing
@testable import EZFeedRules

/// Made-up foods and people for the Planner's tests.
enum PlanKit {
    static func targets(_ goal: Goal = .eatBetter, need: Double = 2500, sex: Sex = .male, weight: Double = 80)
        -> DayTargets {
        let profile = Profile(ageYears: 45, sex: sex, heightCm: 178, weightKg: weight, goal: goal)
        guard case .targets(let targets) = Targets.make(profile, need: EnergyNeed(kcal: need, source: .typedLevel))
        else { fatalError("targets expected") }
        return targets
    }

    static func food(_ name: String, _ values: [Nutrient: Double], grams: Double = 100,
                     slots: Set<PlanSlot> = Set(PlanSlot.allCases), kind: FoodKind = [], liked: Bool = false,
                     lazy: Double = 10, dish: PlanFood.Dish? = nil) -> PlanFood {
        var food = fixed(name, values)
        food.kind = kind
        return PlanFood(food: food, grams: grams, slots: slots, liked: liked, lazyScore: lazy, dish: dish)
    }

    static let monday = FoodDay(year: 2026, month: 12, day: 7)

    static func day(_ offset: Int) -> FoodDay { monday.adding(days: offset, calendar: london) }

    static func meals(_ days: Range<Int>, slots: [PlanSlot] = PlanSlot.allCases) -> [PlanMeal] {
        days.flatMap { day in slots.map { PlanMeal(day: PlanKit.day(day), slot: $0) } }
    }

    static func context(_ foods: [PlanFood], targets: DayTargets = targets(), never: NeverList = NeverList(),
                        logged: [LogEntry] = [], rows: [PlanRow] = [], stock: [Batch] = [],
                        now: String = "2026-12-07T05:00") -> PlanContext {
        PlanContext(targets: targets, standIns: nil, foods: foods, never: never, logged: logged, rows: rows,
                    stock: stock, now: at(now), calendar: london)
    }

    static func row(_ food: PlanFood, _ day: Int, _ slot: PlanSlot, pinned: Bool = false) -> PlanRow {
        PlanRow(day: PlanKit.day(day), slot: slot, food: food.food.id, name: food.food.name, grams: food.grams,
                pinned: pinned)
    }

    /// A week of food that can meet every target: porridge, sandwich, fruit, yogurt, nuts and three dishes.
    static let goodLibrary: [PlanFood] = [
        food("Porridge", [.energyKcal: 110, .proteinG: 5, .fibreG: 2, .ironMg: 1.5, .calciumMg: 90, .potassiumMg: 150,
                          .folateUg: 15, .vitaminB12Ug: 0.4, .saturatesG: 0.8, .saltG: 0.1, .sugarsG: 3],
             grams: 300, slots: [.breakfast], liked: true),
        food("Bran flakes", [.energyKcal: 340, .proteinG: 11, .fibreG: 15, .ironMg: 12, .folateUg: 300,
                             .vitaminB12Ug: 2, .potassiumMg: 550, .sugarsG: 18, .saltG: 0.8], grams: 50,
             slots: [.breakfast]),
        food("Milk", [.energyKcal: 47, .proteinG: 3.5, .calciumMg: 120, .potassiumMg: 155, .vitaminB12Ug: 0.9,
                      .saturatesG: 1.1, .sugarsG: 4.7, .saltG: 0.1, .iodineUg: 30], grams: 200,
             slots: [.breakfast, .snack]),
        food("Tuna sandwich", [.energyKcal: 215, .proteinG: 13, .fibreG: 3.5, .ironMg: 1.5, .calciumMg: 80,
                               .potassiumMg: 230, .folateUg: 25, .vitaminB12Ug: 1, .saturatesG: 0.8, .saltG: 0.7,
                               .sugarsG: 2], grams: 200, slots: [.lunch]),
        food("Bean salad", [.energyKcal: 130, .proteinG: 7, .fibreG: 7, .ironMg: 2, .calciumMg: 50, .potassiumMg: 350,
                            .folateUg: 60, .vitaminCMg: 12, .saturatesG: 0.5, .saltG: 0.3, .sugarsG: 2], grams: 300,
             slots: [.lunch, .eveningMeal]),
        food("Banana", [.energyKcal: 81, .proteinG: 1.2, .fibreG: 1.4, .potassiumMg: 330, .vitaminCMg: 9,
                        .folateUg: 14, .sugarsG: 18], grams: 100, slots: [.breakfast, .lunch, .snack], liked: true),
        food("Orange", [.energyKcal: 36, .proteinG: 1, .fibreG: 1.7, .potassiumMg: 120, .vitaminCMg: 52,
                        .folateUg: 33, .calciumMg: 24, .sugarsG: 8], grams: 160, slots: [.breakfast, .snack, .lunch]),
        food("Almonds", [.energyKcal: 610, .proteinG: 21, .fibreG: 12, .ironMg: 3, .calciumMg: 240, .potassiumMg: 730,
                         .folateUg: 48, .saturatesG: 4.4, .sugarsG: 4], grams: 30, slots: [.snack, .breakfast]),
        food("Chilli", [.energyKcal: 140, .proteinG: 9, .fibreG: 4, .ironMg: 2, .potassiumMg: 350, .folateUg: 25,
                        .vitaminCMg: 10, .vitaminB12Ug: 0.7, .saturatesG: 1.1, .saltG: 0.4, .sugarsG: 3],
             grams: 450, slots: [.lunch, .eveningMeal], liked: true, lazy: 5,
             dish: .init(servings: 4, hasRice: false, freezesWell: true)),
        food("Risotto", [.energyKcal: 150, .proteinG: 5, .fibreG: 2, .ironMg: 0.6, .potassiumMg: 150, .folateUg: 15,
                         .saturatesG: 1.5, .saltG: 0.5, .sugarsG: 1], grams: 400, slots: [.lunch, .eveningMeal],
             lazy: 4, dish: .init(servings: 2, hasRice: true, freezesWell: false)),
        food("Salmon traybake", [.energyKcal: 150, .proteinG: 11, .fibreG: 2, .ironMg: 0.7, .potassiumMg: 380,
                                 .folateUg: 25, .vitaminCMg: 12, .vitaminB12Ug: 2, .saturatesG: 1.3, .saltG: 0.2,
                                 .sugarsG: 2], grams: 400, slots: [.eveningMeal], kind: .oilyFish, lazy: 6,
             dish: .init(servings: 2, hasRice: false, freezesWell: false)),
    ]

    /// The limits a plan breaks, checked the slow way with `LimitCheck` alone: a limit counts as broken when its day
    /// or window is over and a planned row there adds to it.
    static func broken(_ rows: [PlanRow], in context: PlanContext) -> [String] {
        let planned = Planner.entries(rows, in: context)
        let all = context.logged + Planner.entries(context.rows, in: context) + planned
        var found: [String] = []
        let days = Set(planned.map(\.foodDay))
        let ends = Set(days.flatMap { day in (0...6).map { day.adding(days: $0, calendar: london) } })
        for end in ends.sorted() {
            let check = LimitCheck(targets: context.targets, standIns: context.standIns, today: end, entries: all,
                                   calendar: london)
            let first = end.adding(days: -6, calendar: london)
            for kind in check.breaches() {
                let weekly: Bool = [.vitaminA, .liver, .oilyFish].contains(kind)
                let adds = planned.contains { entry in
                    (weekly ? entry.foodDay >= first && entry.foodDay <= end : entry.foodDay == end)
                        && LimitLoad(entry, standIns: context.standIns).adds.kinds.contains(kind)
                }
                // E36: the protein cap gives way to the N5 floor.
                if adds, !(kind == .protein && context.targets.goal == .loseWeight) { found.append("\(end) \(kind)") }
            }
        }
        for row in rows where !context.never.allows(context.food(row.food)!.food) { found.append("never \(row.name)") }
        return found
    }
}

@Suite struct PlannerTests {
    @Test func n15_neverBreaksAHardRuleInAThousandRandomLibraries() async {
        let failures = await withTaskGroup(of: [String].self) { group in
            for part in 0..<10 {
                group.addTask {
                    var failures: [String] = []
                    for number in 0..<100 { failures += Self.randomCase(UInt64(part * 100 + number)) }
                    return failures
                }
            }
            return await group.reduce(into: []) { $0 += $1 }
        }
        #expect(failures.isEmpty, "\(failures.prefix(10))")
    }

    /// One random library, person, log and kitchen; returns what the plan breaks.
    static func randomCase(_ seed: UInt64) -> [String] {
        var random = SeededRandom(seed: seed &+ 77)
        func upTo(_ most: Double) -> Double { random.share() * most }
        let goals: [Goal] = [.eatBetter, .loseWeight, .moreEnergy, .moreProtein]
        let targets = PlanKit.targets(goals[random.below(4)], need: 1700 + upTo(1500),
                                      sex: random.below(2) == 0 ? .male : .female, weight: 55 + upTo(50))
        let foods = (0..<(1 + random.below(12))).map { number -> PlanFood in
            var kind: FoodKind = []
            if random.below(6) == 0 { kind.insert(.oilyFish) }
            if random.below(8) == 0 { kind.insert(.liver) }
            var slots = Set(PlanSlot.allCases.filter { _ in random.below(2) == 0 })
            if slots.isEmpty { slots = [.lunch] }
            let dish = random.below(3) > 0 ? nil
                : PlanFood.Dish(servings: 1 + random.below(5), hasRice: random.below(2) == 0,
                                freezesWell: random.below(2) == 0)
            var food = PlanKit.food("F\(number)", [
                .energyKcal: 30 + upTo(500), .proteinG: upTo(30), .fibreG: upTo(12), .saltG: upTo(2.5),
                .saturatesG: upTo(12), .sugarsG: upTo(40), .retinolUg: random.below(4) == 0 ? upTo(9000) : 0,
                .iodineUg: random.below(5) == 0 ? upTo(900) : 0, .vitaminCMg: upTo(40), .folateUg: upTo(80),
                .vitaminB12Ug: upTo(2), .ironMg: upTo(4), .calciumMg: upTo(200), .potassiumMg: upTo(500),
            ], grams: 30 + upTo(350), slots: slots, kind: kind, liked: random.below(2) == 0, lazy: upTo(10),
               dish: dish)
            if random.below(10) == 0 { food.food.ingredientsText = "flour, peanuts" }
            return food
        }
        var logged: [LogEntry] = []
        for day in -6...0 where random.below(3) > 0 {
            let food = foods[random.below(foods.count)]
            let time = PlanKit.day(day).start(calendar: london).addingTimeInterval(4 * 3600)
            logged.append(LogWriter.entry(for: food.food, grams: food.grams, eatenAt: time, calendar: london))
        }
        let stock = foods.filter { $0.dish != nil && random.below(2) == 0 }.map { food in
            var batch = Batch(recipe: food.food.id, name: food.food.name,
                              cookedAt: at("2026-12-07T09:00").addingTimeInterval(-upTo(80) * 3600),
                              hasRice: food.dish!.hasRice, freezesWell: food.dish!.freezesWell,
                              servings: food.dish!.servings)
            if random.below(2) == 0 { batch.froze([1, 2], at: batch.cookedAt.addingTimeInterval(upTo(60) * 3600)) }
            return batch
        }
        let context = PlanKit.context(foods, targets: targets, never: NeverList(["peanut"]), logged: logged,
                                      stock: stock, now: "2026-12-07T09:00")
        let days = 1 + random.below(7)
        let outcome = Planner.plan(context, meals: PlanKit.meals(0..<days), seed: seed, steps: 250)
        var failures = PlanKit.broken(outcome.rows, in: context)
        failures += unsafeLeftovers(outcome.rows, in: context)
        for (meal, rows) in Dictionary(grouping: outcome.rows, by: { PlanMeal(day: $0.day, slot: $0.slot) }) {
            for row in rows where !context.food(row.food)!.slots.contains(meal.slot) { failures.append("slot") }
        }
        for (_, rows) in Dictionary(grouping: outcome.rows, by: \.day)
        where Set(rows.map(\.food)).count != rows.count { failures.append("same food twice in a day") }
        return failures.map { "seed \(seed): \($0)" }
    }

    /// N6, checked apart from the Planner: every fridge portion is eaten inside its time, and no batch gives more
    /// portions than it has.
    static func unsafeLeftovers(_ rows: [PlanRow], in context: PlanContext) -> [String] {
        var failures: [String] = []
        let dishes = Dictionary(uniqueKeysWithValues: context.foods.compactMap { food in
            food.dish.map { (food.food.id, $0) }
        })
        let portions = PlanPortions(rows: rows, dishes: dishes, stock: context.stock, mealTimes: context.mealTimes,
                                    now: context.now, calendar: london)
        for (recipe, rows) in Dictionary(grouping: rows, by: \.food) {
            guard let dish = dishes[recipe] else { continue }
            var cookedAt: Date?
            var left = 0
            var used = Set<String>()
            for row in rows.sorted(by: { ($0.day, $0.slot) < ($1.day, $1.slot) }) {
                let time = max(context.now, context.mealTimes.usualTime(row.slot, on: row.day, calendar: london))
                switch portions.sources[row.id] {
                case .single, .cook:
                    cookedAt = time
                    left += dish.servings - 1
                case .fridge(_, _, nil):
                    left -= 1
                    let hours = cookedAt.map { time.timeIntervalSince($0) / 3600 } ?? .infinity
                    if hours > (dish.hasRice ? 24 : 48) { failures.append("\(row.name) planned after \(hours) h") }
                case .fridge(let number, _, let id?):
                    let batch = context.stock.first { $0.id == id }!
                    let portion = batch.portions.first { $0.number == number }!
                    if !batch.isSafe(portion, at: time) { failures.append("\(row.name) from stock too late") }
                    if !used.insert("\(id) \(number)").inserted { failures.append("portion eaten twice") }
                case .frozen(_, _, nil):
                    left -= 1
                    if !dish.freezesWell { failures.append("\(row.name) does not freeze") }
                case .frozen(let number, _, let id?):
                    let batch = context.stock.first { $0.id == id }!
                    let place = batch.portions.first { $0.number == number }!.place
                    if place != .frozen, !(place == .fridge && batch.freezesWell) { failures.append("not frozen") }
                    if !used.insert("\(id) \(number)").inserted { failures.append("portion eaten twice") }
                case .waiting, nil: failures.append("no source")
                }
                if left < 0 { failures.append("\(row.name): more portions than cooked") }
            }
        }
        return failures
    }

    @Test func e42_aGoodLibraryReachesNinetyPercentOfEveryTarget() {
        for goal in [Goal.eatBetter, .loseWeight, .moreEnergy, .moreProtein] {
            let context = PlanKit.context(PlanKit.goodLibrary, targets: PlanKit.targets(goal))
            let outcome = Planner.plan(context, meals: PlanKit.meals(0..<7), steps: 20_000)
            #expect(outcome.notes.isEmpty, "\(goal): \(outcome.notes)")
            #expect(PlanKit.broken(outcome.rows, in: context).isEmpty)
            let totals = TargetLoad(Nutrients(Planner.entries(outcome.rows, in: context).reduce(into: [:]) { sum, entry in
                for (nutrient, value) in entry.nutrients.values { sum[nutrient, default: 0] += value }
            }))
            for (nutrient, amount) in [(Nutrient.energyKcal, totals.energy), (.proteinG, totals.protein),
                                       (.fibreG, totals.fibre), (.ironMg, totals.iron), (.calciumMg, totals.calcium),
                                       (.vitaminCMg, totals.vitaminC), (.folateUg, totals.folate),
                                       (.vitaminB12Ug, totals.b12), (.potassiumMg, totals.potassium)] {
                let share = amount / 7 / NowCard.daily(nutrient, context.targets)!
                #expect(share >= 0.9, "\(goal) \(nutrient): \(Int(share * 100))%")
            }
        }
    }

    @Test func e18_theSameSeedGivesTheSamePlan() {
        let context = PlanKit.context(PlanKit.goodLibrary)
        func names(_ seed: UInt64) -> [String] {
            Planner.plan(context, meals: PlanKit.meals(0..<3), seed: seed, steps: 1500).rows
                .map { "\($0.day) \($0.slot) \($0.name) \($0.grams)" }
        }
        #expect(names(5) == names(5))
    }

    @Test func e18_itStopsAtItsTimeLimitWithAValidPlan() {
        let context = PlanKit.context(PlanKit.goodLibrary)
        let clock = ContinuousClock()
        let start = clock.now
        let outcome = Planner.plan(context, meals: PlanKit.meals(0..<7), steps: 100_000_000, seconds: 0.5)
        #expect(clock.now - start < .seconds(3))
        #expect(!outcome.rows.isEmpty)
        #expect(PlanKit.broken(outcome.rows, in: context).isEmpty)
    }

    /// Small cases, solved exactly by trying every plan: the search finds the same best score.
    @Test func e18_smallCasesMatchTheExactAnswer() {
        for seed in UInt64(0)..<40 {
            var random = SeededRandom(seed: seed &+ 500)
            let foods = (0..<4).map { number in
                PlanKit.food("S\(number)", [
                    .energyKcal: 100 + random.share() * 350, .proteinG: random.share() * 20,
                    .fibreG: random.share() * 8, .saltG: random.share() * 1.6, .saturatesG: random.share() * 6,
                    .sugarsG: random.share() * 20, .ironMg: random.share() * 4, .vitaminCMg: random.share() * 30,
                ], grams: 150 + random.share() * 200, slots: number < 2 ? [.breakfast, .eveningMeal] : [.lunch, .eveningMeal],
                   liked: number == 1, lazy: random.share() * 10)
            }
            let context = PlanKit.context(foods, targets: PlanKit.targets(need: 2000))
            let meals = PlanKit.meals(0..<1, slots: [.breakfast, .lunch, .eveningMeal])
            var exact = Planner.search(context, meals: meals, current: [])!.search
            let empty = exact
            func options(_ foods: [Int]) -> [[PlanSearch.Item]] {
                foods.reduce([[]]) { lists, food in
                    lists + lists.flatMap { list in (1...2).map { list + [PlanSearch.Item(food: food, portions: $0)] } }
                }.filter { $0.count <= 3 }
            }
            var best = exact.cost
            for breakfast in options([0, 1]) {
                for lunch in options([2, 3]) {
                    let taken = Set((breakfast + lunch).map(\.food))
                    for evening in options([0, 1, 2, 3].filter { !taken.contains($0) }) {
                        let cells = [breakfast, lunch, [], evening]
                        exact = empty
                        guard exact.take(cells) else { continue }
                        best = min(best, exact.cost)
                    }
                }
            }
            let found = Planner.solve(context, meals: meals, steps: Planner.stepsForToday)!
            #expect(found.cost <= best + 0.000_1, "seed \(seed): found \(found.cost), best \(best)")
        }
    }

    @Test func e41_likesAndLazyFoodsOnlyBreakTies() {
        let plain: [Nutrient: Double] = [.energyKcal: 250, .proteinG: 12, .fibreG: 5]
        let liked = PlanKit.food("Liked", plain, grams: 300, slots: [.lunch], liked: true)
        let other = PlanKit.food("Other", plain, grams: 300, slots: [.lunch])
        let better = PlanKit.food("Better", [.energyKcal: 250, .proteinG: 20, .fibreG: 9, .ironMg: 4], grams: 300,
                                  slots: [.lunch], lazy: 4)
        let targets = PlanKit.targets(need: 1600)
        let meals = [PlanMeal(day: PlanKit.monday, slot: .lunch)]
        func first(_ foods: [PlanFood]) -> String? {
            let single = foods.map { food in var food = food; food.dish = .init(servings: 1, hasRice: false, freezesWell: false); return food }
            return Planner.plan(PlanKit.context(single, targets: targets), meals: meals, steps: 500).rows.first?.name
        }
        #expect(first([other, liked]) == "Liked")
        // A better fit wins over a liked food: with room for all three, all are used; with one meal's energy left,
        // the better one is.
        let logged = [log(fixed("Earlier", [.energyKcal: 850, .proteinG: 20]), 100, "2026-12-07T08:00")]
        let context = PlanKit.context([liked, better].map { food in
            var food = food
            food.dish = .init(servings: 1, hasRice: false, freezesWell: false)
            return food
        }, targets: targets, logged: logged)
        #expect(Planner.plan(context, meals: meals, steps: 500).rows.map(\.name) == ["Better"])
    }

    // MARK: N15: when it does not all fit

    @Test func e58_aSaltyLibraryIsNamedWithProof() {
        let ready = (0..<6).map {
            PlanKit.food("Ready meal \($0)", [.energyKcal: 110, .proteinG: 6, .saltG: 1.2], grams: 400,
                         slots: [.lunch, .eveningMeal])
        }
        let targets = PlanKit.targets(.loseWeight, need: 2100, sex: .female, weight: 75)
        let context = PlanKit.context(ready, targets: targets)
        let outcome = Planner.plan(context, meals: PlanKit.meals(0..<1), steps: 500)
        #expect(outcome.notes == [PlanNote(day: PlanKit.monday, kind: .tooFewFoods(.salt), neededKcal: 1400)])
        #expect(PlanKit.broken(outcome.rows, in: context).isEmpty)
        #expect(!outcome.rows.isEmpty)  // what fits is still planned
    }

    @Test func e58_aTinyLibraryHasTooFewFoods() {
        let context = PlanKit.context([PlanKit.food("Apple", [.energyKcal: 50], slots: [.snack])])
        let outcome = Planner.plan(context, meals: PlanKit.meals(0..<1), steps: 200)
        #expect(outcome.notes.map(\.kind) == [.tooFewFoods(nil)])
    }

    @Test func e58_withoutProofItSaysBestPlanSoFar() {
        // Plenty of energy with salt alone and with saturates alone, but each food is high in one of them.
        let salty = PlanKit.food("Salty", [.energyKcal: 200, .saltG: 1.0], grams: 350)
        let fatty = PlanKit.food("Fatty", [.energyKcal: 200, .saturatesG: 4.5], grams: 350)
        let outcome = Planner.plan(PlanKit.context([salty, fatty]), meals: PlanKit.meals(0..<1), steps: 500)
        #expect(outcome.notes.map(\.kind) == [.bestSoFar])
    }

    // MARK: Leftovers (N6)

    @Test func n6_aBatchDishIsCookedOnceAndEatenInTime() {
        let chilli = PlanKit.goodLibrary.first { $0.food.name == "Chilli" }!
        let rows = [(0, PlanSlot.eveningMeal), (1, .lunch), (2, .eveningMeal), (4, .eveningMeal)]
            .map { PlanKit.row(chilli, $0.0, $0.1) }
        let portions = PlanPortions(rows: rows, dishes: [chilli.food.id: chilli.dish!], stock: [],
                                    mealTimes: MealTimes(), now: at("2026-12-07T09:00"), calendar: london)
        #expect(rows.map { portions.sources[$0.id] } == [
            .cook(of: 4), .fridge(portion: 2, of: 4, batch: nil),
            // Exactly 48 hours later is too close: it comes from the freezer.
            .frozen(portion: 3, of: 4, batch: nil), .frozen(portion: 4, of: 4, batch: nil),
        ])
        #expect(portions.labelled(rows).map(\.cooks) == [true, false, false, false])
    }

    @Test func n6_theRealBatchSaysWhatToFreezeAndWhatToMove() {
        let chilli = PlanKit.goodLibrary.first { $0.food.name == "Chilli" }!
        var batch = Batch(recipe: chilli.food.id, name: "Chilli", cookedAt: at("2026-12-07T18:30"), hasRice: false,
                          freezesWell: true, servings: 4)
        batch.ate(at: at("2026-12-07T19:00"))
        let rows = [PlanKit.row(chilli, 1, .lunch), PlanKit.row(chilli, 4, .eveningMeal)]
        func portions(_ batch: Batch, _ now: String) -> PlanPortions {
            PlanPortions(rows: rows, dishes: [chilli.food.id: chilli.dish!], stock: [batch], mealTimes: MealTimes(),
                         now: at(now), calendar: london)
        }
        let tonight = portions(batch, "2026-12-07T20:00")
        #expect(tonight.freezes == [.init(batch: batch.id, name: "Chilli", portions: [3, 4])])
        #expect(tonight.sources[rows[0].id] == .fridge(portion: 2, of: 4, batch: batch.id))
        #expect(tonight.sources[rows[1].id] == .frozen(portion: 3, of: 4, batch: batch.id))
        #expect(tonight.moves.isEmpty)
        batch.froze([3, 4], at: at("2026-12-07T21:00"))
        let later = portions(batch, "2026-12-08T09:00")
        #expect(later.freezes.isEmpty)
        // Dinner is at 19:00 the next day. At 21:00 the evening before, its 24 hours end 2 hours after dinner.
        #expect(later.moves == [.init(batch: batch.id, name: "Chilli", portion: 3, day: PlanKit.day(4),
                                      moveAt: later.moves[0].moveAt)])
        let dinner = MealTimes().usualTime(.eveningMeal, on: PlanKit.day(4), calendar: london)
        #expect(later.moves[0].moveAt == dinner.addingTimeInterval(-22 * 3600))
    }

    @Test func e1_noLeftoversUntilCookedWhenIsAnswered() {
        let chilli = PlanKit.goodLibrary.first { $0.food.name == "Chilli" }!
        let rows = [PlanKit.row(chilli, 1, .lunch)]
        let portions = PlanPortions(rows: rows, dishes: [chilli.food.id: chilli.dish!], stock: [],
                                    unanswered: [chilli.food.id], mealTimes: MealTimes(),
                                    now: at("2026-12-08T09:00"), calendar: london)
        #expect(portions.sources[rows[0].id] == .waiting)
    }

    // MARK: Re-check and swap (E54, DR-24)

    @Test func e54_extraSalmonOnMondaySwapsOnlyThursdaysSalmon() {
        let salmon = PlanKit.food("Salmon", [.energyKcal: 200, .proteinG: 20], slots: [.eveningMeal], kind: .oilyFish)
        let chicken = PlanKit.food("Chicken", [.energyKcal: 160, .proteinG: 28], slots: [.eveningMeal])
        let soup = PlanKit.food("Soup", [.energyKcal: 60, .proteinG: 3], grams: 300, slots: [.eveningMeal, .lunch])
        let rows = [PlanKit.row(salmon, 1, .eveningMeal), PlanKit.row(soup, 2, .eveningMeal),
                    PlanKit.row(salmon, 3, .eveningMeal), PlanKit.row(soup, 4, .eveningMeal)]
        // A woman may have 2 portions a week: the plan has both. Then she eats salmon on Monday.
        let targets = PlanKit.targets(need: 2000, sex: .female, weight: 65)
        let before = PlanKit.context([salmon, chicken, soup], targets: targets, rows: rows)
        #expect(Planner.recheck(before, from: PlanKit.day(1)).isEmpty)
        var after = before
        after.logged = [log(salmon.food, 100, "2026-12-07T13:00")]
        let swaps = Planner.recheck(after, from: PlanKit.day(1))
        #expect(swaps.map(\.old) == [rows[2]])
        #expect(swaps.first?.new?.name == "Chicken")
        #expect(swaps.first?.reason == .limit(.oilyFish))
    }

    @Test func e54_aNewNeverWordSwapsItsRowsAndAnEmptyKitchenLeavesTheMealOpen() {
        let peanut = PlanKit.food("Peanut noodles", [.energyKcal: 180], slots: [.lunch])
        let rows = [PlanKit.row(peanut, 2, .lunch, pinned: true)]
        let context = PlanKit.context([peanut], never: NeverList(["peanuts"]), rows: rows)
        #expect(Planner.recheck(context, from: PlanKit.day(1)) == [
            PlanSwap(old: rows[0], new: nil, reason: .never("peanuts")),
        ])
    }

    @Test func dr24_swapShowsThreeChoicesThatFitAndNotTheSameFood() {
        let context = PlanKit.context(PlanKit.goodLibrary)
        let outcome = Planner.plan(context, meals: PlanKit.meals(0..<1), steps: 2000)
        var planned = context
        planned.rows = outcome.rows
        let lunch = outcome.rows.first { $0.slot == .lunch }!
        // Today: the other uneaten rows re-plan after a swap, so they do not block a choice.
        let rest = Set(outcome.rows.map(\.id))
        let choices = Planner.swapChoices(for: lunch, in: planned, replanned: rest)
        #expect(choices.count == 3)
        let blocked = Planner.blocked(for: lunch, in: planned, replanned: rest)
        for choice in choices {
            #expect(choice.slots.contains(.lunch))
            #expect(choice.food.id != lunch.food)
            // Nor a food the same meal already has.
            #expect(!outcome.rows.contains { $0.slot == .lunch && $0.food == choice.food.id })
            #expect(blocked[choice.food.id] == nil)
        }
    }

    @Test func dr24_aReplanWithNothingNewKeepsThePlan() {
        let context = PlanKit.context(PlanKit.goodLibrary)
        let meals = PlanKit.meals(0..<1)
        let first = Planner.plan(context, meals: meals, steps: 4000)
        let again = Planner.plan(context, meals: meals, current: first.rows, seed: 9, steps: 2000)
        #expect(Set(again.rows.map(\.id)) == Set(first.rows.map(\.id)))
    }

    @Test func dr24_rowsTheOwnerChoseStayAndCount() {
        var context = PlanKit.context(PlanKit.goodLibrary)
        let sandwich = PlanKit.goodLibrary[3]
        context.rows = [PlanKit.row(sandwich, 0, .lunch, pinned: true)]
        let outcome = Planner.plan(context, meals: PlanKit.meals(0..<1), steps: 2000)
        #expect(!outcome.rows.contains { $0.food == sandwich.food.id })
        #expect(PlanKit.broken(outcome.rows, in: context).isEmpty)
        let energy = Planner.entries(outcome.rows + context.rows, in: context)
            .reduce(0) { $0 + ($1.nutrients[.energyKcal] ?? 0) }
        #expect(context.targets.energyAimKcal.contains(energy), "\(energy)")
    }
}
