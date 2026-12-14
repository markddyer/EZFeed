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
        // The 800 g are the tins as bought; "drained" says what is used (E55; second accuracy test, 9 Dec 2026).
        #expect(beans.state == .asBought)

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

    @Test func e55_aTinAfterAWeightIsTheContainer() {
        // The first accuracy test (9 Dec 2026): "tin" was read as a second measure, so the line lost its state.
        let chickpeas = IngredientLine.parse("1 x 400g tin chickpeas")
        #expect(chickpeas.amount == 400)
        #expect(chickpeas.unit == .g)
        #expect(chickpeas.state == .asBought)
        #expect(chickpeas.foodWords == "chickpeas")
        #expect(IngredientLine.parse("410g can red kidney beans").state == .asBought)
        #expect(IngredientLine.parse("250g/9oz lean beef mince").state == nil)
    }

    @Test func e55_aLineThatSaysNoPeelingCountsTheWholeWeight() {
        // The second accuracy test (9 Dec 2026): 600 g of unpeeled carrots counted as 540 g.
        let carrots = IngredientLine.parse("600g carrots washed and coarsely grated (no need to peel)")
        #expect(carrots.state == .ediblePart)
        #expect(Yields.convert(600, from: .ediblePart, to: .raw, words: carrots.foodWords, saysTin: true) == 600)
        #expect(IngredientLine.parse("500g new potatoes, skin on").state == .ediblePart)
        #expect(IngredientLine.parse("2 unpeeled carrots").state == .ediblePart)
        // A peeled weight is not read as unpeeled, and a plain line has no state.
        #expect(IngredientLine.parse("600g carrots, peeled").state == nil)
        #expect(Yields.convert(600, from: .asBought, to: .raw, words: "carrots", saysTin: true) == 540)
    }

    @Test func n2_aPinchOrSpoonOfSaltIsAFixedMeasure() {
        // NHS: a level teaspoon of salt is 6 g; a pinch is a sixteenth of a teaspoon (owner's choice C, 9 Dec 2026).
        let pinch = IngredientLine.parse("a pinch of salt")
        #expect(pinch.unit == .pinch)
        #expect(pinch.foodWords == "salt")
        #expect(Measures.grams(pinch) == 0.375)
        #expect(Measures.grams(IngredientLine.parse("2 pinches of sea salt")) == 0.75)
        #expect(Measures.grams(IngredientLine.parse("1 tsp salt")) == 6)
        // Only salt: a pinch of a spice still gets the AI's estimate.
        #expect(Measures.grams(IngredientLine.parse("pinch of chilli flakes")) == nil)
        // "a" before a weight is not part of the food ("a 400g tin").
        #expect(IngredientLine.parse("a 400g tin chopped tomatoes").amount == 400)
    }

    @Test func n2_vagueAmountsOfFreshHerbsHaveFixedWeights() {
        // Owner's choice A (9 Dec 2026): the same line always gives the same figure.
        #expect(Measures.grams(IngredientLine.parse("large handful chopped parsley")) == 20)
        #expect(Measures.grams(IngredientLine.parse("a handful of basil leaves")) == 10)
        #expect(Measures.grams(IngredientLine.parse("2 handfuls fresh mint")) == 20)
        #expect(Measures.grams(IngredientLine.parse("small bunch of dill")) == 15)
        #expect(Measures.grams(IngredientLine.parse("1 bunch coriander, chopped")) == 30)
        #expect(Measures.grams(IngredientLine.parse("1 large bunch fresh coriander leaves, roughly chopped")) == 45)
        // A line with its own weight, dried herbs, a few sprigs or a handful of a vegetable: not this rule.
        #expect(Measures.grams(IngredientLine.parse("½ a bunch of rosemary (10g)")) == nil)
        #expect(Measures.grams(IngredientLine.parse("a handful of dried oregano")) == nil)
        #expect(Measures.grams(IngredientLine.parse("a few sprigs of fresh coriander")) == nil)
        #expect(Measures.grams(IngredientLine.parse("a handful of spinach")) == nil)
    }

    @Test func n2_commonWholeItemsHaveFixedWeights() {
        // Owner's choice A (9 Dec 2026): sweet potato 250 g, pepper 160 g, garlic clove 3 g.
        #expect(Measures.grams(IngredientLine.parse("2 sweet potatoes, scrubbed and cut into 2cm/¾in cubes")) == 500)
        #expect(Measures.grams(IngredientLine.parse("1 medium sweet potato")) == 250)
        #expect(Measures.grams(IngredientLine.parse("1 red pepper, seeds removed and cut into 2cm/¾in chunks")) == 160)
        #expect(Measures.grams(IngredientLine.parse("2 green peppers, sliced")) == 320)
        #expect(Measures.grams(IngredientLine.parse("2 garlic cloves, crushed")) == 6)
        #expect(Measures.grams(IngredientLine.parse("8 Garlic Clove")) == 24)
        #expect(Measures.grams(IngredientLine.parse("2 clove/s garlic, finely chopped")) == 6)
        // Another size, the line's own weight, the spice, a chilli, a jar, garlic paste or a whole head: not this rule.
        #expect(Measures.grams(IngredientLine.parse("1 large sweet potato")) == nil)
        #expect(Measures.grams(IngredientLine.parse("2 sweet potatoes (about 600g)")) == nil)
        // N19: salt with no amount is a pinch.
        #expect(Measures.grams(IngredientLine.parse("salt and freshly ground black pepper")) == Measures.saltPinchGrams)
        #expect(Measures.grams(IngredientLine.parse("1 red chilli pepper")) == nil)
        #expect(Measures.grams(IngredientLine.parse("2 roasted red peppers from a jar")) == nil)
        #expect(Measures.grams(IngredientLine.parse("1 head garlic, cloves separated")) == nil)
        #expect(Measures.grams(IngredientLine.parse("1 large carrot")) == nil)
    }

    @Test func n2_aPinchOfSaltNamedOnlyInTheMethodIsAdded() {
        // Owner's choice C (9 Dec 2026): the overnight oats name their salt only in the method.
        let oats = ["The night before serving, stir the cinnamon and 100ml water (or milk) into your oats with a pinch "
                    + "of salt.", "The next day, top with the yogurt."]
        #expect(MethodSalt.line(method: oats, ingredients: ["50g porridge oats", "drizzle of honey"])
            == "Pinch of salt (in the method)")
        #expect(MethodSalt.line(method: ["Add 2 pinches of sea salt."], ingredients: [])
            == "2 pinches of salt (in the method)")
        // A line that already names salt adds nothing; "salted butter" does not name salt.
        #expect(MethodSalt.line(method: oats, ingredients: ["salt and pepper"]) == nil)
        #expect(MethodSalt.line(method: oats, ingredients: ["50g salted butter"]) != nil)
        // No amount, salted water, or teaspoons (often for cooking water) add nothing.
        #expect(MethodSalt.line(method: ["Season with salt and pepper."], ingredients: []) == nil)
        #expect(MethodSalt.line(method: ["Cook in a large pan of salted water."], ingredients: []) == nil)
        #expect(MethodSalt.line(method: ["Add 1 tsp salt to the pasta water."], ingredients: []) == nil)
        // The added line counts as a fixed pinch.
        #expect(Measures.grams(IngredientLine.parse("Pinch of salt (in the method)")) == 0.375)
    }

    @Test func n2_aPintOrFluidOunceAfterAWeightRepeatsIt() {
        // "600ml/1 pint milk" and "250ml/9fl oz red wine": the second measure is not part of the food's name.
        let milk = IngredientLine.parse("600ml/1 pint milk")
        #expect(milk.amount == 600)
        #expect(milk.unit == .ml)
        #expect(milk.foodWords == "milk")
        #expect(IngredientLine.parse("250ml/9fl oz red wine").foodWords == "red wine")
        let mince = IngredientLine.parse("1kg/2lb 4oz lean beef mince")
        #expect(mince.amount == 1)
        #expect(mince.unit == .kg)
        #expect(mince.foodWords == "lean beef mince")
    }

    @Test func n2_aSecondMeasureAfterOrIsNotPartOfTheFood() {
        // BBC Good Food's Thai green chicken curry: "or 4 tsp" had been searched as part of the food's name.
        let paste = IngredientLine.parse(
            "1 rounded tbsp or 4 tsp Thai green curry paste (you can't fit the tablespoon into some of the jars)")
        #expect(paste.amount == 1)
        #expect(paste.unit == .tbsp)
        #expect(paste.foodWords == "thai green curry paste")
        #expect(IngredientLine.parse("2 tbsp or 1 heaped tsp sugar").foodWords == "sugar")
        // "or" before a food, not a measure, stays: the line names two foods.
        #expect(IngredientLine.parse("1 tbsp vegetable or sunflower oil").foodWords == "vegetable or sunflower oil")
    }

    @Test func n2_aLineIsScoredByItsWordsNotEveryWord() {
        // Plurals and "-ed" fit; a longer word does not ("mince" is not "mincemeat").
        let mince = FoodQuery("lean minced beef")
        #expect(mince.fit(["beef", "mince", "raw"]).score == 4)
        #expect(mince.fit(["mincemeat"]).score == 0)
        #expect(FoodQuery("sweet potatoes").fit(["sweet", "potato", "raw"]).score == 4)
        // "Lean" only describes: it never makes a food fit on its own.
        #expect(!mince.fit(["lean"]).main)
        // After "in", a word counts less than the food itself.
        let tuna = FoodQuery("tuna in olive oil")
        #expect(tuna.fit(["tuna", "canned", "in", "sunflower", "oil"]).score == 3)
        #expect(!tuna.fit(["oil", "olive"]).main)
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
        #expect(Measures.grams(IngredientLine.parse("1 large carrot")) == nil)
        // A pinch of a spice has no fixed weight; a pinch of salt does (owner's choice C, 9 Dec 2026).
        #expect(Measures.grams(IngredientLine.parse("pinch of cumin")) == nil)
        #expect(Measures.grams(IngredientLine.parse("pinch of salt")) == Measures.saltPinchGrams)
    }

    @Test func e55_dryRiceVersusBoiledRice() {
        #expect(Yields.state(ofFoodNamed: "Rice, white, basmati, boiled") == .cooked)
        #expect(Yields.state(ofFoodNamed: "Rice, white, basmati, raw") == .dry)
        #expect(Yields.convert(200, from: .dry, to: .cooked, words: "basmati rice", saysTin: true) == 500)
        #expect(Yields.convert(200, from: .dry, to: .dry, words: "basmati rice", saysTin: true) == 200)
        // "200 g rice" as bought is dry rice.
        #expect(Yields.convert(200, from: .asBought, to: .cooked, words: "rice", saysTin: true) == 500)
        #expect(Yields.convert(500, from: .cooked, to: .dry, words: "rice", saysTin: true) == 200)
    }

    @Test func e55_drainedBeansAre60PercentOfTheTin() {
        #expect(Yields.state(ofFoodNamed: "Red kidney beans, canned, drained") == .drained)
        #expect(Yields.convert(800, from: .asBought, to: .drained, words: "kidney beans", saysTin: true) == 480)
        #expect(Yields.convert(240, from: .drained, to: .drained, words: "kidney beans", saysTin: true) == 240)
    }

    @Test func e55_tunaAndSweetcornDrainToMoreThanBeans() {
        #expect(abs(Yields.convert(320, from: .asBought, to: .drained, words: "tuna steak in spring water", saysTin: true) - 224) < 0.001)
        #expect(abs(Yields.convert(330, from: .asBought, to: .drained, words: "sweetcorn", saysTin: true) - 264) < 0.001)
        #expect(abs(Yields.convert(400, from: .asBought, to: .drained, words: "chickpeas", saysTin: true) - 240) < 0.001)
    }

    @Test func e55_madeUpStockCountsAsItsCube() {
        let stock = IngredientLine.parse("1.7 litres/3 pints vegetable stock")
        #expect(Yields.stockCubeGrams(line: stock, stated: 1_700, foodName: "Stock cubes, vegetable") == 17)
        // A cube line, or a made-up stock food, is counted as it is.
        let cube = IngredientLine.parse("1 beef stock cube")
        #expect(Yields.stockCubeGrams(line: cube, stated: 10, foodName: "Stock cubes, beef") == nil)
        #expect(Yields.stockCubeGrams(line: stock, stated: 1_700,
                                      foodName: "Stock cubes, chicken, made up with water") == nil)
    }

    @Test func e55_wholeOnionCountsItsEdiblePart() {
        #expect(Yields.convert(180, from: .asBought, to: .raw, words: "onion", saysTin: true) == 162)
        #expect(Yields.convert(180, from: .ediblePart, to: .raw, words: "onion", saysTin: true) == 180)
    }

    /// Accuracy test, 14 December 2026: "100g green beans" with a boiled food was counted as 250 g, as dried beans.
    @Test func e55_freshBeansAreNotDriedBeans() {
        func counted(_ text: String, _ state: WeightState, _ food: String) -> Double {
            let line = IngredientLine.parse(text)
            return Yields.counted(Measures.grams(line) ?? 0, line: line, state: state, foodName: food).grams
        }
        for state in [WeightState.raw, .asBought, .ediblePart] {
            #expect(counted("100g green beans trimmed and halved", state, "Beans, green, boiled in unsalted water") == 100)
            #expect(counted("200g runner beans", state, "Beans, runner, boiled in unsalted water") == 200)
            #expect(counted("150g frozen broad beans", state, "Beans, broad, frozen, boiled in unsalted water") == 150)
            #expect(counted("300g beansprouts", state, "Beansprouts, mung, stir-fried in rapeseed oil") == 300)
        }
        #expect(Yields.state(ofFoodNamed: "Beans, green, raw") == .raw)
        #expect(counted("100g cooked green beans", .cooked, "Beans, green, raw") == 100)
        // Fresh noodles and pasta are not dry goods.
        #expect(counted("250g fresh egg noodles", .raw, "Noodles, egg, fine, boiled in unsalted water") == 250)
        #expect(Yields.state(ofFoodNamed: "Pasta, egg, fresh, raw") == .raw)
        // Dried beans, rice and pasta are as before.
        #expect(counted("100g dried kidney beans", .dry, "Beans, red kidney, dried, boiled in unsalted water") == 250)
        #expect(counted("100g black beans", .raw, "Beans, black, dried, boiled in unsalted water") == 250)
        #expect(Yields.state(ofFoodNamed: "Beans, red kidney, dried, raw") == .dry)
        #expect(counted("200g basmati rice", .raw, "Rice, white, basmati, boiled") == 500)
        #expect(counted("300g penne", .asBought, "Pasta, white, dried, boiled in unsalted water") == 720)
        let beans = IngredientLine.parse("100g green beans")
        #expect(Yields.counted(100, line: beans, state: .raw, foodName: "Beans, green, boiled in unsalted water").how == nil)
    }

    /// Accuracy test, 14 December 2026: "salt and freshly ground black pepper" with the food "Salt" lost 15% as a
    /// trimmed pepper. A peel or a stalk comes off only when the chosen food is that item.
    @Test func e55_onlyTheChosenFoodIsPeeledOrTrimmed() {
        func how(_ text: String, _ state: WeightState, _ food: String) -> CountedAs? {
            Yields.counted(1, line: IngredientLine.parse(text), state: state, foodName: food).how
        }
        let salt = IngredientLine.parse("salt and freshly ground black pepper")
        let pinch = Yields.counted(Measures.saltPinchGrams, line: salt, state: .asBought, foodName: "Salt")
        #expect(pinch.grams == Measures.saltPinchGrams && pinch.how == nil)
        let stew = IngredientLine.parse("400g beef with onions")
        #expect(Yields.counted(400, line: stew, state: .asBought, foodName: "Beef, braising steak, raw").grams == 400)
        // The item itself is as before: a pepper is trimmed, an onion and a potato are peeled, a mango too.
        #expect(how("1 red pepper", .asBought, "Pepper, capsicum, red, raw") == .trimmed)
        #expect(how("2 onions", .asBought, "Onions, raw") == .peeled)
        #expect(how("500g potatoes", .asBought, "Potatoes, old, raw, flesh only") == .peeled)
        #expect(how("1 mango", .asBought, "Mangoes, ripe, raw, flesh only") == .peeled)
        let onion = IngredientLine.parse("1 large onion")
        #expect(Yields.counted(240, line: onion, state: .asBought, foodName: "Onions, raw").grams == 216)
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

    @Test func n2_aLineOnlyForServingIsLeftOutOfTheFigures() {
        // Owner, 9 Dec 2026 (option A): as the recipe sites' own figures.
        #expect(IngredientLine.isToServe("plain boiled long grain rice to serve"))
        #expect(IngredientLine.isToServe("plain yogurt and naan bread, to serve"))
        #expect(IngredientLine.isToServe("squeeze of lime and Thai basil leaves, to garnish (optional)"))
        #expect(IngredientLine.isToServe("Crusty bread, for serving"))
        #expect(!IngredientLine.isToServe("2 tbsp olive oil, plus extra to serve"))
        #expect(!IngredientLine.isToServe("salt and freshly ground black pepper"))
        #expect(!IngredientLine.isToServe("1 tsp dessert sugar"))

        let rice = RecipeLine(text: "300g cooked rice, to serve", foodID: "cofid:onion", grams: 300)
        let sourCream = RecipeLine(text: "soured cream, to serve", foodID: nil)
        let lines = [RecipeLine(text: "500g beef mince", foodID: "cofid:mince", grams: 500), rice, sourCream]
        let totals = RecipeTotals(lines: lines) { foods[$0] }
        #expect(totals.complete)
        #expect(totals.missing.isEmpty)
        #expect(totals.batch[.energyKcal] == 1_000)
        #expect(!rice.counts && !sourCream.missing && !sourCream.waits)
    }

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
        #expect(cause == FigureCause(lineID: lines[1].id, food: foods["cofid:mince"]?.name ?? "", grams: 500,
                                     why: .otherKind))
        // A line the owner set needs no reason.
        var owned = lines
        owned[1].setBy = .owner
        #expect(FigureCompare.likelyCause(differing, worked: worked, page: page, lines: owned) { foods[$0] } == nil)
        // No one line explains a page with far more: no reason, never a wrong one.
        page.perServing[.energyKcal] = 2_000
        #expect(FigureCompare.likelyCause([.energyKcal], worked: worked, page: page, lines: lines) { foods[$0] } == nil)
    }

    @Test(arguments: [
        ("Salt and pepper (to taste)", FigureCause.Why.noAmount), ("Drizzle of olive oil", .noAmount),
        ("2 small red onions (peeled and cut into wedges)", .guess), ("Pinch of salt (in the method)", .guess),
        ("1 tsp salt, or to taste", .guess), ("500 g sweet potato", .otherKind), ("3 tablespoons olive oil", .otherKind),
        ("4 skinless chicken breasts (roughly 150g / 5oz each)", .otherKind), ("1 x 400g tin chopped tomatoes", .otherKind),
    ])
    func n1_whyAFigureIsNotSure(text: String, why: FigureCause.Why) {
        #expect(FigureCompare.why(text) == why)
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

/// The owner's review, 14 December 2026: amounts that are the same on each try (N19, N20, N21) and the word that says
/// why a counted weight differs (DR-36).
@Suite struct FixedAmountTests {
    private func grams(_ text: String) -> Double? { Measures.grams(IngredientLine.parse(text)) }

    @Test func n19_oilWithNoAmountIsATablespoonAndSaltIsAPinch() {
        #expect(grams("olive oil") == 14)
        #expect(grams("a drizzle of olive oil") == 14)
        #expect(grams("vegetable oil, for frying") == 14)
        #expect(grams("salt") == Measures.saltPinchGrams)
        #expect(grams("sea salt and black pepper") == Measures.saltPinchGrams)
    }

    @Test func n19_otherLinesWithNoAmountStayTheAIsEstimate() {
        #expect(grams("butter, for greasing") == nil)
        #expect(grams("black pepper") == nil)
        #expect(grams("crusty bread") == nil)
        // A "to serve" line is not counted (N2), a spray is not a spoon, and a number is the line's own amount.
        #expect(grams("olive oil, to serve") == nil)
        #expect(grams("oil spray") == nil)
        #expect(grams("olive oil (about 2 tbsp)") == nil)
        #expect(grams("salted butter") == nil)
    }

    @Test func n20_countedFoodsWithAPublishedWeight() {
        #expect(grams("1 onion, finely chopped") == 150)
        #expect(grams("2 red onions") == 300)
        #expect(grams("½ medium onion") == 75)
        #expect(grams("1 small onion") == 60)
        #expect(grams("1 large onion, sliced") == 240)
        #expect(grams("2 baking potatoes") == 360)
        #expect(grams("4 jacket potatoes") == 720)
        #expect(grams("3 ripe tomatoes, roughly chopped") == 255)
        #expect(grams("2 celery sticks, finely chopped") == 60)
        #expect(grams("1 stick of celery") == 30)
        #expect(grams("4 spring onions, sliced") == 40)
        #expect(grams("3 eggs") == 150)
        #expect(grams("2 medium free-range eggs, beaten") == 100)
        #expect(grams("1 vegetable stock cube") == 10)
        #expect(grams("2 chicken stock cubes") == 20)
        #expect(grams("1 Oxo cube") == 5.9)
        #expect(grams("2 skinless, boneless chicken breasts") == 320)
        #expect(grams("2 slices wholemeal bread") == 72)
    }

    @Test func n20_anythingElseStaysTheAIsEstimate() {
        // Another size with no published weight, a pack, another kind, or the line's own weight.
        #expect(grams("2 large eggs") == nil)
        #expect(grams("1 extra large onion") == nil)
        #expect(grams("1 bunch spring onions") == nil)
        #expect(grams("1 bag sweet potatoes") == nil)
        #expect(grams("2 egg yolks") == nil)
        #expect(grams("6 cherry tomatoes") == nil)
        #expect(grams("4 plum tomatoes") == nil)
        #expect(grams("2 shallots") == nil)
        #expect(grams("1 onion or 2 shallots") == nil)
        #expect(grams("2 cooked chicken breasts, shredded") == nil)
        #expect(grams("2 chicken breasts (about 300g)") == nil)
        #expect(grams("2 thick slices sourdough bread") == nil)
        #expect(grams("2 slices of ham") == nil)
        #expect(grams("1 chicken stock pot") == nil)
        #expect(grams("2 carrots") == nil)
        #expect(grams("1 lemon") == nil)
        // A tin and a spoon keep their own measures.
        #expect(grams("1 tin chopped tomatoes") == 400)
        #expect(grams("1 tbsp tomato purée") == nil)
    }

    @Test func n20_thePhoneSaysWhetherAWholeItemsPeelComesOff() {
        let state = { (text: String) in Measures.wholeState(IngredientLine.parse(text)) }
        #expect(state("2 onions") == .asBought)
        #expect(state("2 sweet potatoes") == .asBought)
        #expect(state("3 eggs") == .ediblePart)
        #expect(state("1 red pepper") == .ediblePart)
        #expect(state("2 chicken breasts") == .ediblePart)
        #expect(state("2 carrots") == nil)
        #expect(state("200g onions") == nil)
        // An onion as bought loses its skin (E55); an egg weighed without its shell loses nothing.
        let onion = Yields.counted(150, line: IngredientLine.parse("1 onion"), state: .asBought, foodName: "Onions, raw")
        #expect(onion.grams == 135)
        #expect(onion.how == .peeled)
        let egg = Yields.counted(150, line: IngredientLine.parse("3 eggs"), state: .ediblePart,
                                 foodName: "Eggs, chicken, whole, raw")
        #expect(egg.grams == 150)
        #expect(egg.how == nil)
    }

    @Test func n21_aWeightIsDrainedOnlyWhenTheLineSaysTinCanOrJar() {
        #expect(IngredientLine.parse("400g tin chickpeas, drained").saysTin)
        #expect(IngredientLine.parse("410g can red kidney beans").saysTin)
        #expect(IngredientLine.parse("1 tin tuna in spring water").saysTin)
        #expect(IngredientLine.parse("290g jar roasted peppers, drained").saysTin)
        #expect(IngredientLine.parse("400g tinned chickpeas").state == .asBought)
        #expect(IngredientLine.parse("290g jar roasted peppers").state == .asBought)
        #expect(!IngredientLine.parse("100g Kalamata olives").saysTin)
        #expect(!IngredientLine.parse("400g chickpeas").saysTin)
        // The fourth accuracy test: the AI said "as bought", and the phone drained 100 g of olives to 60 g.
        let olives = Yields.counted(100, line: IngredientLine.parse("100g Kalamata olives"), state: .asBought,
                                    foodName: "Olives, green, in brine, bottled, drained")
        #expect(olives.grams == 100)
        #expect(olives.how == nil)
        let tin = Yields.counted(400, line: IngredientLine.parse("400g tin chickpeas, drained"), state: .asBought,
                                 foodName: "Chick peas, canned, re-heated, drained")
        #expect(abs(tin.grams - 240) < 0.001)
        #expect(tin.how == .drained)
        #expect(Yields.convert(400, from: .asBought, to: .drained, words: "chickpeas", saysTin: false) == 400)
    }

    @Test func dr36_theWordSaysWhyACountedWeightDiffers() {
        let how = { (text: String, state: WeightState, food: String) in
            Yields.counted(100, line: IngredientLine.parse(text), state: state, foodName: food).how
        }
        #expect(how("410g can red kidney beans", .asBought, "Red kidney beans, canned, re-heated, drained") == .drained)
        #expect(how("1kg carrots", .asBought, "Carrots, old, raw") == .peeled)
        #expect(how("2 leeks", .asBought, "Leeks, raw") == .trimmed)
        #expect(how("1.7 litres vegetable stock", .raw, "Stock cubes, vegetable") == .cube)
        #expect(how("200g basmati rice", .dry, "Rice, white, basmati, boiled") == .cooked)
        #expect(how("500g cooked rice", .cooked, "Rice, white, basmati, raw") == .dry)
        // No change, no word.
        #expect(how("250g beef mince", .raw, "Beef, mince, raw") == nil)
        #expect(how("600g carrots (no need to peel)", .ediblePart, "Carrots, old, raw") == nil)
        #expect(how("240g drained chickpeas", .drained, "Chick peas, canned, re-heated, drained") == nil)
    }
}
