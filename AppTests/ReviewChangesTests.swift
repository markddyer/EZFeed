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
