import Foundation
import Testing
@testable import EZFeedRules

let london: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/London")!
    return calendar
}()

/// A local London time, "2026-12-08T08:30".
func at(_ text: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_GB_POSIX")
    formatter.timeZone = london.timeZone
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
    return formatter.date(from: text)!
}

func food(_ name: String, _ values: [Nutrient: Double], group: String = "", kind: FoodKind = [],
          ingredientsKnown: Bool = true, ingredients: String? = nil) -> Food {
    Food(id: .own(UUID()), name: name, per100g: Nutrients(values), portionGrams: 100, group: group, kind: kind,
         ingredientsKnown: ingredientsKnown, ingredientsText: ingredients)
}

func log(_ food: Food, _ grams: Double = 100, _ time: String) -> LogEntry {
    LogWriter.entry(for: food, grams: grams, eatenAt: at(time), calendar: london)
}

@Suite struct FoodDayTests {
    @Test func dr14_snackAt0030CountsForTheDayBefore() {
        #expect(FoodDay(containing: at("2026-12-09T00:30"), calendar: london) == FoodDay(year: 2026, month: 12, day: 8))
        #expect(FoodDay(containing: at("2026-12-09T03:59"), calendar: london) == FoodDay(year: 2026, month: 12, day: 8))
        #expect(FoodDay(containing: at("2026-12-09T04:00"), calendar: london) == FoodDay(year: 2026, month: 12, day: 9))
        #expect(FoodDay(containing: at("2027-01-01T01:00"), calendar: london) == FoodDay(year: 2026, month: 12, day: 31))
    }

    @Test func dr14_clockChangeDaysAre25And23HoursLong() {
        // BST ends at 02:00 on Sunday 25 October 2026, inside the food day of Saturday 24 October.
        let autumn = FoodDay(year: 2026, month: 10, day: 24)
        #expect(autumn.end(calendar: london).timeIntervalSince(autumn.start(calendar: london)) == 25 * 3600)
        // BST starts at 01:00 on Sunday 29 March 2026, inside the food day of Saturday 28 March.
        let spring = FoodDay(year: 2026, month: 3, day: 28)
        #expect(spring.end(calendar: london).timeIntervalSince(spring.start(calendar: london)) == 23 * 3600)
        let normal = FoodDay(year: 2026, month: 12, day: 8)
        #expect(normal.end(calendar: london).timeIntervalSince(normal.start(calendar: london)) == 24 * 3600)
    }
}

@Suite struct LogTests {
    @Test func e2_editingALibraryFoodLeavesLastWeeksTotalsUnchanged() {
        var yoghurt = food("Yoghurt", [.energyKcal: 100, .proteinG: 10])
        let monday = log(yoghurt, 150, "2026-12-07T08:00")
        yoghurt.per100g = Nutrients([.energyKcal: 200, .proteinG: 1])  // the owner edits the food
        let tuesday = log(yoghurt, 150, "2026-12-08T08:00")
        let mondayTotals = DayTotals(day: monday.foodDay, entries: [monday, tuesday], standIns: nil)
        #expect(mondayTotals.known[.energyKcal] == 150)
        #expect(mondayTotals.known[.proteinG] == 15)
        #expect(DayTotals(day: tuesday.foodDay, entries: [monday, tuesday], standIns: nil).known[.energyKcal] == 300)
    }

    @Test func n8_changingTheAmountScalesTheEntrysOwnFigures() {
        let entry = log(food("Soup", [.energyKcal: 50, .saltG: 0.5]), 200, "2026-12-08T12:00")
        let half = LogWriter.changingGrams(of: entry, to: 100)
        #expect(half.nutrients[.energyKcal] == 50)
        #expect(half.nutrients[.saltG] == 0.5)
        #expect(half.nutrients[.fibreG] == nil)
    }

    @Test func n9_coverIsTheShareOfEnergyWithTheValueKnown() {
        let withFibre = log(food("Oats", [.energyKcal: 300, .fibreG: 9]), 100, "2026-12-08T08:00")
        let noFibre = log(food("Crisps", [.energyKcal: 100]), 100, "2026-12-08T12:00")
        let totals = DayTotals(day: withFibre.foodDay, entries: [withFibre, noFibre], standIns: nil)
        #expect(totals.cover[.fibreG] == 0.75)
        #expect(totals.hasEnoughData(.fibreG))
        #expect(totals.cover[.energyKcal] == 1)
        let empty = DayTotals(day: withFibre.foodDay, entries: [], standIns: nil)
        #expect(empty.cover[.fibreG] == 1)
    }

    @Test func ceo11_eatingTimesAndLoggedDays() {
        let snack = food("Apple", [.energyKcal: 50])
        let today = FoodDay(year: 2026, month: 12, day: 8)
        let oneSnack = [log(snack, 100, "2026-12-08T15:00")]
        #expect(!LogQueries.isLoggedDay(today, entries: oneSnack))
        let twoItemsOneTime = [log(snack, 100, "2026-12-08T08:00"), log(snack, 100, "2026-12-08T08:20"),
                               log(snack, 100, "2026-12-08T13:00")]
        #expect(DayTotals(day: today, entries: twoItemsOneTime, standIns: nil).eatingTimes == 2)
        #expect(!LogQueries.isLoggedDay(today, entries: twoItemsOneTime))
        let threeTimes = twoItemsOneTime + [log(snack, 100, "2026-12-09T00:30")]  // counts for 8 December
        #expect(LogQueries.isLoggedDay(today, entries: threeTimes))
        let yesterday = FoodDay(year: 2026, month: 12, day: 7)
        #expect(LogQueries.loggedDays([yesterday, today], entries: threeTimes) == 1)
    }

    @Test func ceo4_recentShowsTheLast7DaysOncePerFoodWithTheLastAmount() {
        let tea = food("Tea", [.energyKcal: 1])
        let toast = food("Toast", [.energyKcal: 250])
        let entries = [log(tea, 250, "2026-12-01T07:59"),  // over 7 days ago
                       log(toast, 40, "2026-12-03T08:00"), log(tea, 300, "2026-12-07T08:00"),
                       log(toast, 80, "2026-12-08T08:00")]
        let recent = LogQueries.recent(entries, now: at("2026-12-08T08:00"), calendar: london)
        #expect(recent.map(\.name) == ["Toast", "Tea"])
        #expect(recent.map(\.grams) == [80, 300])
    }

    @Test func ceo4_sameAsYesterdayUsesTheLastDayWithThatMeal() {
        let soup = food("Soup", [.energyKcal: 50])
        let bread = food("Bread", [.energyKcal: 250])
        let entries = [log(soup, 300, "2026-12-05T12:30"), log(bread, 40, "2026-12-05T12:35"),
                       log(bread, 40, "2026-12-07T08:00")]  // yesterday: breakfast only
        let today = FoodDay(year: 2026, month: 12, day: 8)
        let lunch = LogQueries.sameAsYesterday(.lunch, entries: entries, today: today, mealTimes: MealTimes(),
                                               calendar: london)
        #expect(lunch.map(\.name) == ["Soup", "Bread"])
        let evening = LogQueries.sameAsYesterday(.eveningMeal, entries: entries, today: today,
                                                 mealTimes: MealTimes(), calendar: london)
        #expect(evening.isEmpty)
        #expect(MealTimes().meal(at: at("2026-12-08T10:29"), calendar: london) == .breakfast)
        #expect(MealTimes().meal(at: at("2026-12-08T20:30"), calendar: london) == nil)
    }
}

@Suite struct LimitTests {
    static let table: CoFIDTable = try! CoFIDTable.bundled()
    static let standIns = StandIns(table: table)
    static let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)

    var targets: DayTargets {
        guard case .targets(let targets) = Targets.make(Self.man, need: EnergyNeed(kcal: 2500, source: .typedLevel))
        else { fatalError("targets expected") }
        return targets
    }

    func check(_ entries: [LogEntry], today: String = "2026-12-08T12:00") -> LimitCheck {
        LimitCheck(targets: targets, standIns: Self.standIns,
                   today: FoodDay(containing: at(today), calendar: london), entries: entries, calendar: london)
    }

    @Test func e8_unknownSaltAndEnergyUseThe95thPercentileOfTheGroup() throws {
        let group = "DG"
        let saltStandIn = try #require(Self.standIns.per100g(.saltG, group: group))
        let energyStandIn = try #require(Self.standIns.per100g(.energyKcal, group: group))
        let known = Self.table.foods.filter { $0.group == group }.compactMap { $0.per100g[.saltG] }.sorted()
        #expect(saltStandIn >= known[known.count * 9 / 10])
        let mystery = log(food("Mystery veg", [.proteinG: 2], group: group), 200, "2026-12-08T12:00")
        let totals = DayTotals(day: mystery.foodDay, entries: [mystery], standIns: Self.standIns)
        #expect(abs((totals.forLimits[.saltG] ?? 0) - saltStandIn * 2) < 0.000_001)
        #expect(abs((totals.forLimits[.energyKcal] ?? 0) - energyStandIn * 2) < 0.000_001)
        #expect(totals.includesEstimates.isSuperset(of: [.saltG, .energyKcal]))
        #expect(totals.known[.saltG] == nil)
        // E9: iodine is never guessed.
        #expect(Self.standIns.per100g(.iodineUg, group: group) == nil)
        // A food with no group uses all of CoFID.
        #expect(Self.standIns.per100g(.saltG, group: "") != nil)
    }

    /// A food with every limited value known, so no stand-in applies.
    func labelled(_ name: String, _ values: [Nutrient: Double]) -> Food {
        var all: [Nutrient: Double] = [.energyKcal: 0, .saltG: 0, .saturatesG: 0, .sugarsG: 0, .retinolUg: 0]
        all.merge(values) { _, new in new }
        return food(name, all)
    }

    @Test func n3_saltOverSixGramsIsBlocked() {
        let crisps = labelled("Crisps", [.energyKcal: 500, .saltG: 1.5])
        let today = [log(crisps, 300, "2026-12-08T10:00")]  // 4.5 g
        #expect(check(today).breaches(adding: [log(crisps, 100, "2026-12-08T12:00")]).isEmpty)  // 6.0 g: at the limit
        #expect(check(today).breaches(adding: [log(crisps, 110, "2026-12-08T12:00")]) == [.salt])
    }

    @Test func e34_limitsComeInOrder() {
        let heavy = food("Feast", [.energyKcal: 3000, .saltG: 8, .saturatesG: 40, .sugarsG: 100])
        #expect(check([]).breaches(adding: [log(heavy, 100, "2026-12-08T12:00")])
            == [.energy, .salt, .saturates, .sugars])
    }

    @Test func e38_liverOnSundayBlocksLiverOnMonday() {
        let pate = Self.table.search("pate liver").first!.asFood
        #expect(pate.kind.contains(.liver))
        let sunday = log(pate, 50, "2026-12-06T12:00")
        #expect(check([sunday], today: "2026-12-07T12:00").breaches(adding: [log(pate, 50, "2026-12-07T12:00")])
            .contains(.liver))
        // Seven food days later the window has moved on.
        #expect(!check([sunday], today: "2026-12-13T12:00").breaches(adding: [log(pate, 50, "2026-12-13T12:00")])
            .contains(.liver))
    }

    @Test func e38_vitaminAIsAWeeklyAverage() {
        let liverish = food("Retinol-rich", [.energyKcal: 100, .retinolUg: 3000])
        // 3,000 µg a day for 3 days = 9,000 µg; the 7-day allowance is 10,500 µg.
        let earlier = ["2026-12-03T12:00", "2026-12-04T12:00", "2026-12-05T12:00"].map { log(liverish, 100, $0) }
        #expect(!check(earlier).breaches(adding: [log(liverish, 50, "2026-12-08T12:00")]).contains(.vitaminA))
        #expect(check(earlier).breaches(adding: [log(liverish, 60, "2026-12-08T12:00")]).contains(.vitaminA))
    }

    @Test func e9_iodineOver940IsBlockedAndUnknownIodineIsNotGuessed() {
        let seaweed = food("Seaweed snack", [.energyKcal: 30, .iodineUg: 2000])
        #expect(check([]).breaches(adding: [log(seaweed, 50, "2026-12-08T12:00")]) == [.iodine])
        let unknown = food("Mystery", [.energyKcal: 30])
        #expect(check([]).breaches(adding: [log(unknown, 100, "2026-12-08T12:00")]).isEmpty)
    }

    @Test func e36_proteinAbove16PerKgIsSkipped() {
        let shake = food("Protein shake", [.energyKcal: 100, .proteinG: 80])
        #expect(check([]).breaches(adding: [log(shake, 160, "2026-12-08T12:00")]).isEmpty)  // 128 g
        #expect(check([]).breaches(adding: [log(shake, 170, "2026-12-08T12:00")]) == [.protein])
    }

    @Test func n3_oilyFishCountsPortionsInTheWeek() {
        let mackerel = Self.table.foods.first { $0.group == "JC" }!.asFood
        let week = ["2026-12-03T18:00", "2026-12-04T18:00", "2026-12-05T18:00", "2026-12-06T18:00"]
            .map { log(mackerel, 100, $0) }
        #expect(check(week).breaches(adding: [log(mackerel, 100, "2026-12-08T18:00")]).contains(.oilyFish))
    }

    @Test func n16_oilyFishPortionsCountTodayAndTheSixFoodDaysBefore() {
        let mackerel = Self.table.foods.first { $0.group == "JC" }!.asFood
        let bread = Self.table.search("bread wholemeal").first!.asFood
        let entries = [
            log(mackerel, 100, "2026-12-01T18:00"),  // 7 food days before: outside the window
            log(mackerel, 100, "2026-12-02T18:00"),
            log(bread, 50, "2026-12-05T08:00"),
            log(mackerel, 80, "2026-12-08T12:00"),
        ]
        #expect(check(entries).oilyFishPortions == 2)
        #expect(check([]).oilyFishPortions == 0)
        #expect(targets.limits.oilyFishAimPerWeek == 1)
        #expect(targets.limits.oilyFishPerWeek == 4)
    }

    @Test func r3_14_drinkIsHighInSugarsAbove1125Per100ml() {
        let cola = Self.table.search("cola").first { $0.name == "Cola" }!.asFood
        #expect(cola.kind.contains(.drink))
        let juice = food("Juice drink", [.sugarsG: 12], kind: .drink)
        let biscuit = food("Biscuit", [.sugarsG: 12])
        #expect(Sugars.isHigh(juice))
        #expect(!Sugars.isHigh(biscuit))
        #expect(Sugars.isHigh(food("Sweets", [.sugarsG: 23])))
        #expect(!Sugars.isHigh(food("Unknown", [:])))
        let powder = Self.table.foods.first { $0.name.lowercased().contains("powder") && $0.group.hasPrefix("P") }!
        #expect(!powder.asFood.kind.contains(.drink))
    }

    @Test func e34_reachedNamesLimitsAlreadyHit() {
        let crisps = labelled("Crisps", [.energyKcal: 500, .saltG: 2])
        let today = [log(crisps, 300, "2026-12-08T10:00")]  // 6 g salt
        #expect(check(today).reached() == [.salt])
    }
}

@Suite struct NeverListTests {
    @Test func e5_packetWithNoIngredientsIsNotSuggestedWhileTheListHasEntries() {
        let packet = food("Mystery bar", [.energyKcal: 200], ingredientsKnown: false, ingredients: "")
        #expect(NeverList(["peanuts"]).verdict(for: packet) == .ingredientsUnknown)
        #expect(NeverList().verdict(for: packet) == .allowed)
    }

    @Test func d14_cofidFoodNamedOnTheListIsBlocked() throws {
        let table = try CoFIDTable.bundled()
        let peanutButter = try #require(table.search("peanut butter").first).asFood
        #expect(NeverList(["Peanuts"]).verdict(for: peanutButter) == .blocked("Peanuts"))
    }

    @Test func d14_recipeLineOnTheListIsBlocked() {
        let chilli = food("Chilli", [.energyKcal: 150], ingredients: "beef mince; kidney beans; chopped tomatoes; sesame oil")
        #expect(NeverList(["sesame"]).verdict(for: chilli) == .blocked("sesame"))
        #expect(NeverList(["shellfish"]).verdict(for: chilli) == .allowed)
    }

    /// "tomatoes" did not find "tomato" before 11 December 2026.
    @Test(arguments: [("tomatoes", "Tomato soup"), ("strawberries", "Strawberry jam"), ("anchovies", "Anchovy paste"),
                      ("eggs", "Egg mayonnaise"), ("olives", "Olives, green"), ("cookies", "Cookie dough")])
    func d14_aPluralOnTheListFindsTheSingular(word: String, name: String) {
        #expect(NeverList([word]).verdict(for: food(name, [:])) == .blocked(word))
        #expect(NeverList([word]).blocks(name))
    }

    @Test func d14_aPluralDoesNotBlockAnotherWord() {
        #expect(!NeverList(["cookies"]).blocks("Chicken, cooked"))
    }

    @Test func d14_emptyListChangesNothing() {
        #expect(NeverList(["", "  "]).isEmpty)
        #expect(NeverList().allows(food("Anything", [:], ingredientsKnown: false)))
    }
}

/// Owner, 11 December 2026: "Not keen on", softer than the "never" list.
@Suite struct DislikeListTests {
    @Test(arguments: [("aubergine", "Aubergines, roasted"), ("Aubergines", "Lamb and aubergine traybake"),
                      ("butternut squash", "Easy butternut squash soup"), ("potatoes", "Potato cakes"),
                      ("radish", "radishes"), ("blueberries", "Blueberry oats")])
    func n13_findsTheFoodInAnyNumber(word: String, text: String) {
        #expect(DislikeList([word]).names(["One pot", text]))
    }

    @Test(arguments: [("peas", "Chickpea curry"), ("ham", "Hamburger"), ("butternut squash", "Butternut soup"),
                      ("egg", "Eggplant dip")])
    func n13_neverFindsAnotherFood(word: String, text: String) {
        #expect(!DislikeList([word]).names([text]))
    }

    @Test func n13_twoTextsAreNotOne() {
        #expect(!DislikeList(["butternut squash"]).names(["butternut", "squash"]))
        #expect(!DislikeList(["", " - "]).names(["Anything"]))
    }

    /// Owner, 11 December 2026: the page's own lines for 4 people.
    @Test(arguments: [("aubergine", "2 large aubergines, cubed"), ("aubergine", "400g aubergine"),
                      ("kidney beans", "400g tin kidney beans, drained"), ("aubergine", "About 500g aubergines"),
                      ("aubergine", "One aubergine"), ("olives", "50g pitted olives"), ("onions", "1 onion, chopped"),
                      ("peppers", "2 red peppers, sliced"), ("coconut", "400ml coconut milk"),
                      ("peanut", "4 tbsp peanut butter"), ("chicken", "4 chicken thighs")])
    func n13_aMainIngredientOnThePage(word: String, line: String) {
        #expect(DislikeList([word]).isMain(in: ["200g rice", line], servings: 4))
    }

    @Test(arguments: [("garlic", "3 garlic cloves, crushed"), ("garlic", "1 tsp garlic powder (if you have)"),
                      ("olives", "2 tbsp olive oil"), ("olives", "Olive oil"), ("chicken", "500ml chicken stock"),
                      ("beef", "1 beef stock cube"), ("peppers", "Salt and freshly ground black pepper"),
                      ("peppers", "Salt and pepper, to taste"), ("tomatoes", "2 tbsp tomato purée"),
                      ("aubergine", "Aubergine wedges, to serve"), ("parsley", "handful of parsley"),
                      ("peas", "400g tin chickpeas")])
    func n13_aSmallAmountIsNotMain(word: String, line: String) {
        #expect(!DislikeList([word]).isMain(in: ["200g rice", line], servings: 4))
    }

    /// 2 tbsp of peanut butter is a lot for one person, and little for 6. Servings not given: 2.
    @Test func n13_mainDependsOnTheServings() {
        let list = DislikeList(["peanut butter"]), line = ["2 tbsp peanut butter"]
        #expect(list.isMain(in: line, servings: 1) && list.isMain(in: line, servings: nil))
        #expect(!list.isMain(in: line, servings: 6))
    }
}
