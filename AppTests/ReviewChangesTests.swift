import EZFeedRules
import Foundation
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
