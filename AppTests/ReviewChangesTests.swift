import EZFeedAI
import EZFeedRules
import Foundation
import Synchronization
import Testing
@testable import EZFeedDev

/// The owner's review, 14 December 2026 (`docs/reviews/2026-12-14-app-review.md`): the lazy score, the sort and the
/// stored lines.
@MainActor
struct LazyAndSortTests {
    private func recipe(_ name: String, minutesAgo: Double, handsOn: Double, toWash: Int, lines: [RecipeLine],
                        prep: Int = 0, cook: Int = 0, checked: Bool = true, freezes: Bool = false,
                        servings: Double = 2) -> RecipeRecord {
        let record = RecipeRecord()
        record.name = name
        record.createdAt = Date(timeIntervalSince1970: 1_800_000_000 - minutesAgo * 60)
        record.handsOnMinutes = handsOn
        record.washingUpItems = toWash
        record.lines = lines
        record.prepMinutes = prep
        record.cookMinutes = cook
        record.freezesWell = freezes
        record.servings = servings
        record.checkState = (checked ? RecipeState.checked : .notChecked).rawValue
        return record
    }

    private func lines(_ count: Int) -> [RecipeLine] {
        (0..<count).map { RecipeLine(text: "100g food \($0)", foodID: "x", grams: 100, setBy: .ai) }
    }

    /// 10 - 2.5 (15 minutes) - 2.25 (5 to wash) - 0.4 (8 ingredients) = 4.85.
    @Test func n18_aRecipesScoreCountsMinutesWashingAndIngredients() {
        let plain = recipe("a", minutesAgo: 0, handsOn: 15, toWash: 5, lines: lines(8))
        #expect(plain.lazyScore == 5)
        #expect(Words.lazyParts(minutes: plain.handsOnMinutes, toWash: plain.washingUpItems,
                                ingredients: plain.scoredIngredients) == "15 min · 5 to wash · 8 ingredients")
    }

    @Test func n18_aPinchOfSpiceAndAToServeLineDoNotCount() {
        let extra = [RecipeLine(text: "1 tsp ground cumin", negligible: true, setBy: .ai),
                     RecipeLine(text: "crusty bread, to serve", setBy: .page)]
        let record = recipe("a", minutesAgo: 0, handsOn: 15, toWash: 5, lines: lines(8) + extra)
        #expect(record.scoredIngredients == 8)
        #expect(record.lazyScore == 5)
    }

    @Test func n18_oneCookSeveralMealsAddsOne() {
        #expect(recipe("a", minutesAgo: 0, handsOn: 15, toWash: 5, lines: lines(8), freezes: true, servings: 4)
            .lazyScore == 6)
    }

    @Test func n18_aRecipesFoodTakesTheRecipesScore() async throws {
        let model = await sampleModel(.week)
        let recipe = try #require(model.recipes.first { $0.state == .checked })
        let food = try #require(model.savedFood(for: recipe.ref))
        #expect(model.lazyScore(of: food) == recipe.lazyScore)
        let plain = try #require(model.ownFoods.first)
        #expect(model.lazyScore(of: plain) == plain.lazyScore)
    }

    @Test func dr35_theSortIsNewestLaziestOrQuickest() {
        let slow = recipe("slow", minutesAgo: 0, handsOn: 30, toWash: 6, lines: lines(12), prep: 30, cook: 60)
        let lazy = recipe("lazy", minutesAgo: 10, handsOn: 5, toWash: 1, lines: lines(4), prep: 5, cook: 40)
        let quick = recipe("quick", minutesAgo: 20, handsOn: 12, toWash: 3, lines: lines(7), prep: 10, cook: 5)
        let waiting = recipe("waiting", minutesAgo: 30, handsOn: 0, toWash: 0, lines: lines(3), checked: false)
        let newestFirst = [slow, lazy, quick, waiting]
        #expect(RecipeSort.newest.sorted(newestFirst).map(\.name) == ["slow", "lazy", "quick", "waiting"])
        // A recipe that is not checked yet has no score: it comes last.
        #expect(RecipeSort.laziest.sorted(newestFirst).map(\.name) == ["lazy", "quick", "slow", "waiting"])
        // A recipe with no times comes last.
        #expect(RecipeSort.quickest.sorted(newestFirst).map(\.name) == ["quick", "lazy", "slow", "waiting"])
    }

    @Test func dr35_equalRecipesKeepTheNewestFirst() {
        let first = recipe("first", minutesAgo: 0, handsOn: 10, toWash: 2, lines: lines(5), prep: 10, cook: 10)
        let second = recipe("second", minutesAgo: 10, handsOn: 10, toWash: 2, lines: lines(5), prep: 10, cook: 10)
        #expect(RecipeSort.laziest.sorted([first, second]).map(\.name) == ["first", "second"])
        #expect(RecipeSort.quickest.sorted([first, second]).map(\.name) == ["first", "second"])
    }

    @Test func e63_aRecipesStoredLinesAreDecodedOnce() {
        let record = recipe("a", minutesAgo: 0, handsOn: 10, toWash: 2, lines: lines(5))
        let before = DecodedLines.shared.decodes
        for _ in 0..<20 { #expect(record.lines.count == 5) }
        #expect(DecodedLines.shared.decodes == before + 1)
        record.lines = lines(6)
        #expect(record.lines.count == 6)
        #expect(DecodedLines.shared.decodes == before + 2)
    }
}

/// The owner's review, 14 December 2026: amounts and list pages (E62, N19 to N21, DR-36).
@MainActor
struct AmountAndListPageTests {
    /// A made-up list page that names itself one `Recipe` with every ingredient of its recipes and no method.
    static let listPage: String = {
        let lines = (0..<45).map { "\"100g made-up food \($0)\"" }.joined(separator: ",")
        return """
        <html><head><title>Made-up easy recipes | Example Recipes</title>
        <script type="application/ld+json">
        {"@context":"https://schema.org","@type":"Recipe","name":"Made-up easy recipes","recipeIngredient":[\(lines)]}
        </script></head><body><main><h1>Made-up easy recipes</h1>
        <p>Forty-five made-up recipes for a test, each with a short line of words that says nothing.</p></main>
        </body></html>
        """
    }()

    private func model(_ transport: any AITransport) async -> AppModel {
        let model = AppModel(launch: AppLaunch(sample: .empty, screen: .today, clock: at("2026-12-08T18:30")),
                             calendar: london, transport: transport)
        await model.start()
        return model
    }

    @Test func e62_aListPageIsNotARecipeAndCallsNoAI() async {
        let transport = FailingFirst(0)
        let model = await model(transport)
        let outcome = await model.copyRecipe(link: "https://www.example.com/recipes/collection/made-up-easy",
                                             page: Self.listPage)
        guard case .failed(.noRecipe) = outcome else {
            Issue.record("expected No recipe on this page")
            return
        }
        #expect(model.recipes.isEmpty)
        #expect(await transport.jobs.isEmpty)
    }

    @Test func n20_aCountedOnionIsTheSameOnEveryCopy() async throws {
        let model = await model(RecordedTransport())
        guard case .copied(let record) = await model.copyRecipe(link: RecipeFlowTests.link, page: RecipeFlowTests.page)
        else {
            Issue.record("expected a copy")
            return
        }
        let onion = try #require(record.lines.first { $0.text == "1 onion" })
        // 150 g as bought (N20), less its skin (E55): the phone's figure, whatever the AI says.
        #expect(onion.state == .asBought)
        #expect(onion.grams == 135)
        #expect(model.countedAs(onion) == .peeled)
        #expect(Words.counted(135, model.countedAs(onion)) == "135 g peeled")
    }

    @Test func dr36_aLineWithNoChangeHasNoWord() async throws {
        let model = await model(RecordedTransport())
        guard case .copied(let record) = await model.copyRecipe(link: RecipeFlowTests.link, page: RecipeFlowTests.page)
        else {
            Issue.record("expected a copy")
            return
        }
        let lentils = try #require(record.lines.first { $0.text == "200g red lentils" })
        #expect(model.countedAs(lentils) == nil || model.countedAs(lentils) == .cooked)
        #expect(Words.counted(246, .drained) == "246 g drained")
        #expect(Words.counted(17, .cube) == "17 g cube")
        #expect(Words.counted(200, nil) == "200 g")
    }
}

/// DR-37 (R8, R9): a recipe is counted in servings.
@MainActor
struct ServingsTests {
    @Test func dr37_aRecipeIsShownInServingsAndAFoodInGrams() async throws {
        let model = await sampleModel(.week)
        let recipe = try #require(model.recipes.first { $0.state == .checked })
        let food = try #require(model.savedFood(for: recipe.ref))
        let portion = food.portionGrams
        #expect(portion > 0)
        #expect(model.amount(portion, of: recipe.ref) == "1 serving")
        #expect(model.amount(portion / 2, of: recipe.ref) == "½ serving")
        #expect(model.amount(portion * 1.5, of: recipe.ref) == "1½ servings")
        #expect(model.amount(portion * 2, of: recipe.ref) == "2 servings")
        // An entry logged before the recipe changed keeps its grams.
        #expect(model.amount(portion * 0.87, of: recipe.ref) == Words.grams(portion * 0.87))
        let plain = try #require(model.ownFoods.first)
        #expect(model.amount(150, of: plain.ref) == "150 g")
    }

    @Test func dr37_loggingARecipeSaysOneServingAndKeepsItsGrams() async throws {
        let model = await sampleModel(.week)
        let recipe = try #require(model.recipes.first { $0.state == .checked })
        let food = try #require(model.savedFood(for: recipe.ref))
        let entry = model.log(food.food, grams: food.portionGrams, via: "check")
        #expect(entry.grams == food.portionGrams)
        #expect(model.banner?.text == "Logged: \(Words.short(entry.name)) 1 serving")
    }

    @Test func dr37_thePagesRangeOfServingsStaysOnTheButton() {
        #expect(RecipeData.yieldRange("Serves 4-6") == 4...6)
        #expect(RecipeData.yieldRange("4 to 6 servings") == 4...6)
        #expect(RecipeData.yieldRange("Serves 4 – 6") == 4...6)
        #expect(RecipeData.yieldRange("Serves 4") == nil)
        #expect(RecipeData.yieldRange("Makes 12") == nil)
        #expect(RecipeData.yieldRange("") == nil)
        #expect(Words.serves(4, page: 4...6) == "Serves 4 · page 4 to 6")
        #expect(Words.serves(5, page: 4...6) == "Serves 5 · page 4 to 6")
        #expect(Words.serves(4, page: nil) == "Serves 4")
    }

    @Test func dr37_servingWords() {
        #expect(Words.servings(0.25) == "¼ serving")
        #expect(Words.servings(1) == "1 serving")
        #expect(Words.servings(2.75) == "2¾ servings")
        #expect(AmountField.servingShares == [0.5, 1, 1.5, 2])
    }
}

/// A made-up copy of BBC Good Food: pages by path. Nothing leaves the simulator.
final class FakeSite: Sendable {
    private let state = Mutex<(pages: [String: Result<String, DownloadProblem>], read: [String])>(([:], []))
    /// The pages asked for, by path, in order.
    var read: [String] { state.withLock { $0.read } }

    func set(_ path: String, _ result: Result<String, DownloadProblem>) { state.withLock { $0.pages[path] = result } }

    var page: @Sendable (URL) async -> Result<String, DownloadProblem> {
        { link in
            self.state.withLock { state in
                state.read.append(link.path())
                return state.pages[link.path()] ?? .failure(.notFound)
            }
        }
    }

    /// A list page that links to these made-up recipes.
    func list(_ name: String, _ recipes: [String]) {
        let links = recipes.map { "<a href=\"/recipes/\($0)\">\($0)</a>" }.joined()
        set("/recipes/collection/\(name)", .success("<html><body><a href=\"/recipes/collection\">Lists</a>\(links)</body></html>"))
    }

    func recipe(_ name: String, prep: Int, ingredients: [String] = ["200 g made-up rice", "1 onion"]) {
        let lines = ingredients.map { "\"\($0)\"" }.joined(separator: ",")
        set("/recipes/\(name)", .success(#"""
        <html><head><title>\#(name)</title><script type="application/ld+json">{"@type":"Recipe","name":"\#(name)",
        "prepTime":"PT\#(prep)M","recipeYield":"4","recipeIngredient":[\#(lines)],"recipeInstructions":"Cook it."}
        </script></head></html>
        """#))
    }

    static let lists = ["quick-and-easy-family-recipes", "one-pot-recipes", "quick-and-healthy-recipes"]
}

/// N17 (R1): BBC Good Food ideas, found by the phone, through the app. Every page is made up.
@MainActor
struct SiteIdeasFlowTests {
    let site = FakeSite()
    let service = FakeHuntService()

    /// Monday 14 December 2026: the hunt week began on Sunday 13 December, 16:00.
    func model(huntOn: Bool = false, sample: SampleData = .day) async -> AppModel {
        // BBC Good Food's pages come from the made-up site; the hunt's own sites from the made-up service.
        let (sitePage, huntPage) = (site.page, service.page)
        var hunt = HuntState(key: MemoryHuntKey(huntOn ? HuntFlowTests.key : nil), send: service.send,
                             page: { $0.host() == SiteIdeas.host ? await sitePage($0) : await huntPage($0) },
                             deployment: "depl_1")
        if huntOn { hunt.memory = HuntMemory(turnedOnAt: at("2026-12-09T12:00")) }
        hunt.readsSite = true
        let model = AppModel(launch: AppLaunch(sample: sample, screen: .today, clock: at("2026-12-14T09:00")),
                             calendar: london, hunt: hunt)
        await model.start()
        return model
    }

    /// Three lists of 6 made-up recipes each; a recipe's number is its preparation minutes.
    func fill() {
        for (index, list) in FakeSite.lists.enumerated() {
            let names = (1...6).map { "made-up-\(["a", "b", "c"][index])-\($0 * 5)" }
            site.list(list, names)
            for (at, name) in names.enumerated() { site.recipe(name, prep: (at + 1) * 5 + index) }
        }
    }

    @Test func n17_thePhoneKeepsTheEasiestThreeWithNoKeyAndNoAI() async throws {
        fill()
        let model = await model()
        #expect(model.newThisWeek == nil)
        await model.siteIdeasIfDue()

        // 3 lists, then 4 pages from each list, in the list's order.
        #expect(site.read.count == 15)
        #expect(Array(site.read.prefix(3)) == FakeSite.lists.map { "/recipes/collection/\($0)" })
        #expect(site.read.contains("/recipes/made-up-a-20") && !site.read.contains("/recipes/made-up-a-25"))
        let new = try #require(model.newThisWeek)
        // N18: the least preparation first.
        #expect(new.ideas.map(\.name) == ["made-up-a-5", "made-up-b-5", "made-up-c-5"])
        #expect(new.ideas.map(\.reason) == ["5 min prep", "6 min prep", "7 min prep"])
        #expect(new.ideas.allSatisfy { $0.link.hasPrefix("https://www.bbcgoodfood.com/recipes/made-up-") })
        #expect(!new.first && !new.nothingNew)
        // No key, no hunt service, no AI job; nothing copied (E19).
        #expect(service.sent.isEmpty)
        #expect(model.gateway.log.entries.isEmpty)
        #expect(model.recipes.isEmpty)
        #expect(model.siteRuns.map(\.runID) == [SiteIdeas.runID(week: HuntWeek.newest(now: model.now))])

        // Once a week: a second open reads nothing.
        await model.siteIdeasIfDue()
        #expect(site.read.count == 15)
        #expect(model.siteRuns.count == 1)
    }

    @Test func n17_theSitesTakeTurnsWithTheHuntAndTheHuntKeepsItsOwnTiming() async throws {
        fill()
        service.finished(HuntFlowTests.ideas(1...10), at: HuntFlowTests.sunday)
        let model = await model(huntOn: true)
        // The phone's ideas come first here; the hunt's Sunday is still read.
        await model.siteIdeasIfDue()
        #expect(model.newThisWeek?.ideas.count == 3)
        await model.huntIfDue()

        let new = try #require(model.newThisWeek)
        #expect(new.ideas.map(\.name) == ["Made-up dish 1", "made-up-a-5", "Made-up dish 2", "made-up-b-5",
                                          "Made-up dish 3", "made-up-c-5", "Made-up dish 4", "Made-up dish 5"])
        #expect(model.huntRuns.count == 1 && model.siteRuns.count == 1)
        // The hunt is told its own links, never the phone's BBC Good Food ideas.
        #expect(model.huntMessage.contains("https://www.nhs.uk/recipes/made-up-1"))
        #expect(!model.huntMessage.contains("bbcgoodfood"))
        // Both are seen: none comes twice.
        #expect(model.seenLinks.contains("https://www.bbcgoodfood.com/recipes/made-up-a-5"))
    }

    @Test func n17_e5_aFoodOnTheOwnersListsIsDroppedAndNotReadAgain() async throws {
        fill()
        site.recipe("made-up-a-5", prep: 5, ingredients: ["200 g made-up prawns", "1 onion"])
        let model = await model()
        model.addNever("prawns")
        await model.siteIdeasIfDue()
        let new = try #require(model.newThisWeek)
        #expect(!new.ideas.contains { $0.name == "made-up-a-5" })
        #expect(new.ideas.count == 3)
        #expect(model.hunt.site.skipped == ["https://www.bbcgoodfood.com/recipes/made-up-a-5"])
        // A word put on the list later hides a kept idea at once.
        model.addNever("onion")
        #expect(model.newThisWeek == nil)
    }

    @Test func n17_theSwitchStopsTheReadingAndHidesTheIdeas() async throws {
        fill()
        let model = await model()
        #expect(model.siteIdeasOn)
        model.setSiteIdeas(on: false)
        await model.siteIdeasIfDue()
        #expect(site.read.isEmpty)
        #expect(model.newThisWeek == nil)

        model.hunt.site.off = nil
        await model.siteIdeasIfDue()
        #expect(model.newThisWeek?.ideas.count == 3)
        model.setSiteIdeas(on: false)
        #expect(model.newThisWeek == nil)
        // DX15: nothing is deleted.
        #expect(model.siteRuns.count == 1)
    }

    @Test func n17_e17_aRefusedSiteIsTriedFourTimesAWeekAndNoSignalIsNotATry() async {
        for list in FakeSite.lists { site.set("/recipes/collection/\(list)", .failure(.noSignal)) }
        let model = await model()
        await model.siteIdeasIfDue()
        // N12: the first list had no signal: it stops there, and that is no try.
        #expect(site.read.count == 1)
        #expect(model.hunt.site.tries == 0)

        for list in FakeSite.lists { site.set("/recipes/collection/\(list)", .failure(.blocked)) }
        for _ in 1...6 { await model.siteIdeasIfDue() }
        #expect(model.hunt.site.tries == 4)
        // 1 with no signal, then 4 tries of 3 lists.
        #expect(site.read.count == 1 + 12)
        #expect(model.newThisWeek == nil)
        #expect(model.siteRuns.isEmpty)
    }

    @Test func n17_dr26_noTargetsNoReading() async {
        fill()
        let model = await model()
        model.editProfile { $0.sex = Sex.female.rawValue; $0.pregnant = true }
        await model.siteIdeasIfDue()
        #expect(site.read.isEmpty)
    }

    @Test func n17_sampleModeNeverReadsTheSite() async {
        let model = await sampleModel(.week)
        #expect(!model.hunt.readsSite)
        await model.siteIdeasIfDue()
        #expect(model.siteRuns.isEmpty)
        // The made-up hunt's ideas show as before.
        #expect(model.newThisWeek?.ideas.count == 5)
    }
}

/// DR-38 to DR-40 (R14 to R19): the moved screens and rows, as far as the model goes. The taps are in `UITests`.
@MainActor
struct MovedScreensTests {
    @Test func dr40_aPastDayHasItsOwnRingsAndTotals() async throws {
        let model = await sampleModel(.day, clock: "2026-12-08T12:30")
        let today = try #require(model.status)
        #expect(model.status(on: model.today) == today)

        let yesterday = model.today.adding(days: -1, calendar: london)
        let before = try #require(model.status(on: yesterday))
        // Nothing made-up was eaten yesterday: its rings are empty, with the same targets.
        #expect(before.numbers.map(\.eaten) == [0, 0, 0])
        #expect(before.numbers.map(\.target) == today.numbers.map(\.target))
        #expect(model.eatenTotals(yesterday).eatingTimes == 0)

        // A food logged on the past day counts there, not today.
        let food = try #require(model.ownFoods.first?.food)
        let was = today.numbers[0].eaten
        model.log(food, grams: 100, at: at("2026-12-07T13:00"), via: "check")
        #expect((model.status(on: yesterday)?.numbers[0].eaten ?? 0) > 0)
        #expect(model.status?.numbers[0].eaten == was)
        #expect(model.entries(on: yesterday).count == 1)
        #expect(DayStepper.furthest == 6)
    }

    @Test func dr40_dr39_theNewScreenWordsAreShort() {
        for line in ScreenLines.reviewLines + [ScreenLines.foodRules, ScreenLines.neverList, ScreenLines.siteIdeas] {
            #expect(ScreenWordsTests.count(line) <= 8, "\(line)")
        }
        #expect(ScreenLines.neverList == "Never")
    }
}
