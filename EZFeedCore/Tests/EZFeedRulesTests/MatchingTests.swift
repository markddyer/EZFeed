import Foundation
import Testing
@testable import EZFeedRules

@Suite struct MatchingTests {
    @Test func n2_linesSplitIntoAmountUnitAndFoodWords() {
        let oil = IngredientLine.parse("2 tbsp olive oil")
        #expect(oil.amount == 2)
        #expect(oil.unit == .tbsp)
        #expect(oil.foodWords == "olive oil")

        let onion = IngredientLine.parse("1 large onion, finely chopped")
        #expect(onion.amount == 1)
        #expect(onion.unit == nil)
        #expect(onion.foodWords == "onion")

        let beans = IngredientLine.parse("2 x 400g tins kidney beans, drained")
        #expect(beans.amount == 800)
        #expect(beans.unit == .g)
        #expect(beans.foodWords == "kidney beans")
        #expect(beans.state == .drained)

        let mince = IngredientLine.parse("250g/9oz lean beef mince")
        #expect(mince.amount == 250)
        #expect(mince.unit == .g)
        #expect(mince.foodWords == "lean beef mince")

        let salt = IngredientLine.parse("½ tsp salt")
        #expect(salt.amount == 0.5)
        #expect(salt.unit == .tsp)

        let chillies = IngredientLine.parse("1-2 red chillies (optional)")
        #expect(chillies.amount == 1.5)
        #expect(chillies.foodWords == "red chillies")

        let cumin = IngredientLine.parse("1½ tsp ground cumin")
        #expect(cumin.amount == 1.5)
        #expect(cumin.foodWords == "ground cumin")

        let pinch = IngredientLine.parse("pinch of sugar")
        #expect(pinch.unit == .pinch)
        #expect(pinch.foodWords == "sugar")

        let plain = IngredientLine.parse("salt and pepper")
        #expect(plain.amount == nil)
        #expect(plain.unit == nil)
    }

    @Test func e37_twoTablespoonsOfHoneyIs42Grams() {
        #expect(Measures.grams(IngredientLine.parse("2 tbsp honey")) == 42)
        #expect(Measures.grams(IngredientLine.parse("1 tbsp olive oil")) == 14)
        #expect(Measures.grams(IngredientLine.parse("3 tsp caster sugar")) == 13)
        // Not in the spoon table: the AI estimates it.
        #expect(Measures.grams(IngredientLine.parse("1 tbsp soy sauce")) == nil)
    }

    @Test func n2_fixedMeasuresGiveGramsOnThePhone() {
        #expect(Measures.grams(IngredientLine.parse("1 tin chopped tomatoes")) == 400)
        #expect(Measures.grams(IngredientLine.parse("400g can chopped tomatoes")) == 400)
        #expect(Measures.grams(IngredientLine.parse("1kg potatoes")) == 1_000)
        #expect(Measures.grams(IngredientLine.parse("500ml vegetable stock")) == 500)
        #expect(abs((Measures.grams(IngredientLine.parse("100ml olive oil")) ?? 0) - 92) < 0.01)
        #expect(Measures.grams(IngredientLine.parse("1 large onion")) == nil)
        #expect(Measures.grams(IngredientLine.parse("pinch of salt")) == nil)
    }

    @Test func e55_dryRiceVersusBoiledRice() {
        #expect(Yields.state(ofFoodNamed: "Rice, white, basmati, boiled") == .cooked)
        #expect(Yields.state(ofFoodNamed: "Rice, white, basmati, raw") == .dry)
        #expect(Yields.convert(200, from: .dry, to: .cooked, words: "basmati rice") == 500)
        #expect(Yields.convert(200, from: .dry, to: .dry, words: "basmati rice") == 200)
        // "200 g rice" as bought is dry rice.
        #expect(Yields.convert(200, from: .asBought, to: .cooked, words: "rice") == 500)
        #expect(Yields.convert(500, from: .cooked, to: .dry, words: "rice") == 200)
    }

    @Test func e55_drainedBeansAre60PercentOfTheTin() {
        #expect(Yields.state(ofFoodNamed: "Red kidney beans, canned, drained") == .drained)
        #expect(Yields.convert(800, from: .asBought, to: .drained, words: "kidney beans") == 480)
        #expect(Yields.convert(240, from: .drained, to: .drained, words: "kidney beans") == 240)
    }

    @Test func e55_wholeOnionCountsItsEdiblePart() {
        #expect(Yields.convert(180, from: .asBought, to: .raw, words: "onion") == 162)
        #expect(Yields.convert(180, from: .ediblePart, to: .raw, words: "onion") == 180)
    }

    @Test func e55_shortListPrefersFoodsInTheLinesState() {
        let names = ["Rice, white, basmati, boiled", "Rice, white, basmati, raw", "Rice pudding, canned"]
        #expect(Yields.preferring(.dry, names) { $0 }.first == "Rice, white, basmati, raw")
        #expect(Yields.preferring(.cooked, names) { $0 }.first == "Rice, white, basmati, boiled")
        #expect(Yields.preferring(nil, names) { $0 } == names)
    }

    private let foods: [String: Food] = [
        "cofid:onion": Food(id: .cofid("onion"), name: "Onions, raw",
                            per100g: Nutrients([.energyKcal: 36, .proteinG: 1.2, .fibreG: 2.2, .ironMg: 0.3])),
        "cofid:mince": Food(id: .cofid("mince"), name: "Beef, mince, raw",
                            per100g: Nutrients([.energyKcal: 200, .proteinG: 20, .saltG: 0.2, .ironMg: 2])),
        "cofid:cumin": Food(id: .cofid("cumin"), name: "Cumin, ground",
                            per100g: Nutrients([.energyKcal: 400, .proteinG: 18])),
    ]

    @Test func n2_missingLineMakesTheFiguresIncomplete() {
        let lines = [RecipeLine(text: "1 large onion", foodID: "cofid:onion", grams: 162),
                     RecipeLine(text: "500g beef mince", foodID: "cofid:mince", grams: 500),
                     RecipeLine(text: "1 tsp sumac", foodID: nil, grams: 3)]
        let totals = RecipeTotals(lines: lines) { foods[$0] }
        #expect(!totals.complete)
        #expect(totals.missing == ["sumac"])
        #expect(totals.batchGrams == 662)
        #expect(abs((totals.batch[.energyKcal] ?? 0) - (58.32 + 1_000)) < 0.01)
        #expect(abs((totals.perServing(2)[.proteinG] ?? 0) - (1.944 + 100) / 2) < 0.01)
    }

    @Test func n2_negligibleLineAddsNothingAndIsNotMissing() {
        let lines = [RecipeLine(text: "500g beef mince", foodID: "cofid:mince", grams: 500),
                     RecipeLine(text: "200ml water", negligible: true)]
        let totals = RecipeTotals(lines: lines) { foods[$0] }
        #expect(totals.complete)
        #expect(totals.batchGrams == 500)
    }

    @Test func n2_valueMissingFromASmallLineStaysKnown() {
        // Cumin has no iron figure, but weighs under 5% of the recipe, so iron stays known.
        let small = [RecipeLine(text: "500g beef mince", foodID: "cofid:mince", grams: 500),
                     RecipeLine(text: "2 tsp cumin", foodID: "cofid:cumin", grams: 6)]
        #expect(RecipeTotals(lines: small) { foods[$0] }.batch[.ironMg] == 10)
        // A heavy line with no salt figure makes salt unknown, never a low guess.
        let heavy = [RecipeLine(text: "500g beef mince", foodID: "cofid:mince", grams: 500),
                     RecipeLine(text: "1 large onion", foodID: "cofid:onion", grams: 162)]
        #expect(RecipeTotals(lines: heavy) { foods[$0] }.batch[.saltG] == nil)
    }

    @Test func e3_waitingLineIsNotCounted() {
        let lines = [RecipeLine(text: "1 large onion", foodID: "cofid:onion", grams: nil, unclear: true)]
        let totals = RecipeTotals(lines: lines) { foods[$0] }
        #expect(totals.waiting == 1)
        #expect(!totals.complete)
        #expect(totals.batch[.energyKcal] == nil)
    }

    @Test func e35_smallDifferencesNeverSayFiguresDisagree() {
        #expect(!FigureCompare.differs(worked: 0.4, page: 0.5, nutrient: .saltG))
        #expect(FigureCompare.differs(worked: 380, page: 450, nutrient: .energyKcal))
        #expect(!FigureCompare.differs(worked: 400, page: 450, nutrient: .energyKcal))
        #expect(!FigureCompare.differs(worked: 2, page: 4.5, nutrient: .proteinG))
    }

    @Test func n1_figuresDisagreeNamesTheLikelyCause() {
        let lines = [RecipeLine(text: "1 large onion", foodID: "cofid:onion", grams: 162),
                     RecipeLine(text: "500g beef mince", foodID: "cofid:mince", grams: 500)]
        let worked = RecipeTotals(lines: lines) { foods[$0] }.perServing(4)
        var page = PageFigures()
        page.perServing[.energyKcal] = 400
        page.perServing[.proteinG] = 26
        let differing = FigureCompare.disagreeing(worked: worked, page: page)
        #expect(differing == [.energyKcal])
        let cause = FigureCompare.likelyCause(differing, worked: worked, page: page, lines: lines) { foods[$0] }
        #expect(cause == "Beef weight?")
    }

    @Test func n1_usePageFiguresKeepsVitaminsWorkedOutAndNeverAnUnclearValue() {
        let worked = Nutrients([.energyKcal: 300, .saltG: 1, .ironMg: 3])
        var page = PageFigures()
        page.perServing[.energyKcal] = 412
        page.unclear = [.saltG]
        let used = FigureCompare.usingPage(worked, page: page)
        #expect(used[.energyKcal] == 412)
        #expect(used[.saltG] == 1)
        #expect(used[.ironMg] == 3)
    }
}
