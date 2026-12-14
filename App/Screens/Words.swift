import EZFeedAI
import EZFeedRules
import Foundation

/// Every line the rules can put on screen, in the plan's words. DR-30: one line, never more than 8 words, no
/// explainer text. `WordsTests` checks the limit.
enum Words {
    static func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_GB")))
    }

    static func targetsOff(_ reason: TargetsOff) -> String {
        switch reason {
        case .underEighteen: "Targets: adults only."
        case .pregnant: "Targets off while pregnant. Ask your midwife."
        case .breastfeeding: "Targets off while breastfeeding. Ask your health visitor."
        }
    }

    static func nhsAdvice(_ reason: TargetsOff) -> URL? {
        switch reason {
        case .underEighteen: nil
        case .pregnant: URL(string: "https://www.nhs.uk/pregnancy/keeping-well/have-a-healthy-diet/")
        case .breastfeeding: URL(string: "https://www.nhs.uk/baby/breastfeeding-and-bottle-feeding/breastfeeding-and-lifestyle/diet/")
        }
    }

    /// N5: "Not available: BMI under 18.5."
    static func weightLossBlock(_ block: WeightLossBlock) -> String {
        switch block {
        case .underEighteen: "Not available: under 18."
        case .pregnant: "Not available while pregnant."
        case .breastfeeding: "Not available while breastfeeding."
        case .bmiUnder18_5: "Not available: BMI under 18.5."
        case .needTooLow: "Not available: no safe cut fits."
        }
    }

    static func switchedToEatBetter(_ block: WeightLossBlock) -> String {
        switch block {
        case .bmiUnder18_5: "Switched to Eat better: BMI under 18.5."
        case .needTooLow: "Switched to Eat better: no safe cut."
        case .underEighteen: "Switched to Eat better: under 18."
        case .pregnant, .breastfeeding: "Switched to Eat better."
        }
    }

    /// E34: the card's line when a limit is reached.
    static func limitReached(_ kind: LimitKind, goal: Goal) -> String {
        switch kind {
        case .energy: goal == .loseWeight ? "Calorie limit reached." : "Calories done for today."
        case .salt: "Salt limit reached."
        case .saturates: "Saturated fat limit reached."
        case .sugars: "Sugars limit reached."
        case .vitaminA: "Vitamin A limit reached."
        case .iodine: "Iodine limit reached."
        case .liver: "Liver: once a week."
        case .oilyFish: "Oily fish limit reached."
        case .protein: "Protein limit reached."
        }
    }

    static func goal(_ goal: Goal) -> String {
        switch goal {
        case .eatBetter: "Eat better"
        case .loseWeight: "Lose some weight"
        case .moreProtein: "More protein"
        case .moreEnergy: "More energy"
        }
    }

    static func activity(_ level: ActivityLevel) -> String {
        switch level {
        case .lessActive: "Less active"
        case .typical: "Typical"
        case .moreActive: "More active"
        }
    }

    static func meal(_ meal: MealTime) -> String {
        switch meal {
        case .breakfast: "breakfast"
        case .lunch: "lunch"
        case .eveningMeal: "evening meal"
        }
    }

    /// Nutrient names on screen.
    static func name(_ nutrient: Nutrient) -> String {
        switch nutrient {
        case .energyKcal: "Energy"
        case .proteinG: "Protein"
        case .fatG: "Fat"
        case .saturatesG: "Saturated fat"
        case .carbohydrateG: "Carbohydrate"
        case .sugarsG: "Sugars"
        case .fibreG: "Fibre"
        case .saltG: "Salt"
        case .potassiumMg: "Potassium"
        case .calciumMg: "Calcium"
        case .magnesiumMg: "Magnesium"
        case .phosphorusMg: "Phosphorus"
        case .ironMg: "Iron"
        case .copperMg: "Copper"
        case .zincMg: "Zinc"
        case .seleniumUg: "Selenium"
        case .iodineUg: "Iodine"
        case .retinolUg: "Retinol"
        case .vitaminAUg: "Vitamin A"
        case .vitaminDUg: "Vitamin D"
        case .vitaminEMg: "Vitamin E"
        case .thiaminMg: "Thiamin"
        case .riboflavinMg: "Riboflavin"
        case .niacinMg: "Niacin"
        case .vitaminB6Mg: "Vitamin B6"
        case .vitaminB12Ug: "Vitamin B12"
        case .folateUg: "Folate"
        case .vitaminCMg: "Vitamin C"
        case .omega3G: "Omega-3"
        }
    }

    static func unit(_ nutrient: Nutrient) -> String {
        switch nutrient {
        case .energyKcal: "kcal"
        case .proteinG, .fatG, .saturatesG, .carbohydrateG, .sugarsG, .fibreG, .saltG, .omega3G: "g"
        case .seleniumUg, .iodineUg, .retinolUg, .vitaminAUg, .vitaminDUg, .vitaminB12Ug, .folateUg: "µg"
        default: "mg"
        }
    }

    static func amount(_ value: Double, _ nutrient: Nutrient) -> String {
        let digits = value < 10 && Self.unit(nutrient) != "kcal" ? 1 : 0
        let unit = Self.unit(nutrient)
        return number(value, digits: digits) + (unit == "kcal" ? " kcal" : " \(unit)")
    }

    /// The name a label photo has until it is read (N12).
    static let labelWaiting = "Label photo"

    /// Part 2: where a saved food came from.
    static func source(_ record: FoodRecord) -> String {
        if record.readingLater { return record.labelGivenUp ? "Can't read the label" : "Reading later" }
        switch record.source {
        case "barcode", "search": return "Open Food Facts"
        case "labelPhoto": return "Label photo"
        default: return source(FoodRef(kind: record.refKind, value: record.refValue))
        }
    }

    /// DR-11: "14 foods found".
    static func foodsFound(_ count: Int) -> String {
        count == 1 ? "1 food found" : "\(count) foods found"
    }

    /// DR-11: the scan loop's running count.
    static func scanned(_ count: Int) -> String {
        "\(count) scanned"
    }

    /// DR-11, step 3: "20 foods. Ideas ready." (fewer than 10: the card asks for more).
    static func libraryReady(_ count: Int) -> String {
        count >= 10 ? "\(count) foods. Ideas ready." : "\(count) foods. Add \(10 - count) more."
    }

    /// N9: "Vitamins from: Cereal bars".
    static func vitaminsFrom(_ name: String) -> String {
        "Vitamins from: \(name)"
    }

    /// N9: values taken from the linked food, not the pack.
    static func estimated(_ nutrients: [Nutrient]) -> String {
        "Estimated: " + nutrients.map { name($0).lowercased() }.joined(separator: ", ")
    }

    /// N12: label values the AI could not read clearly.
    static func unclear(_ nutrients: [Nutrient]) -> String {
        "Unclear: " + nutrients.map { name($0).lowercased() }.joined(separator: ", ")
    }

    /// N8: the common pack sizes offered once when a packet gives none.
    static let packSizes: [Double] = [25, 30, 40, 50, 100, 150, 200, 250, 330, 400, 500, 1000]

    /// DR-28: "AI this month: about US$1.84 of US$10".
    static func aiThisMonth(_ dollars: Double) -> String {
        "AI this month: about US$\(number(dollars, digits: 2)) of US$10"
    }

    /// N12, DR-29: "AI paused until 1 January: budget used."
    static func aiPaused(until date: Date) -> String {
        let day = date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_GB")))
        return "AI paused until \(day): budget used."
    }

    static func aiGroup(_ group: AIUseGroup) -> String {
        switch group {
        case .recipeChecks: "Recipe checks"
        case .typedMeals: "Typed meals"
        case .photos: "Photos"
        case .packetMatches: "Packet matches"
        case .hunt: "Weekly hunt"
        }
    }

    static func source(_ ref: FoodRef) -> String {
        switch ref {
        case .cofid: "UK food table"
        case .packet: "Packet"
        case .own: "My foods"
        case .recipe: "Recipe"
        }
    }

    /// Today's line: "Wednesday 9 December".
    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_GB")))
    }

    /// My foods' line: "1 food", "11 foods".
    static func foodCount(_ count: Int) -> String {
        count == 1 ? "1 food" : "\(count) foods"
    }

    /// DR-12, CEO-11: "2 of 3 eating times". A fourth snack still reads "3 of 3", never "4 of 3".
    static func eatingTimes(_ count: Int) -> String {
        "\(min(count, 3)) of 3 eating times"
    }

    /// DR-9's lines at the top of Today.
    static func warning(_ warning: TodayStatus.Warning) -> String {
        switch warning {
        case .energyReached(let eaten, let target): "Target reached: \(number(eaten)) / \(number(target)) kcal."
        case .overCeiling(let by): "\(number(by)) kcal over limit."
        case .dailyLimit(_, let nutrient, let value): "\(name(nutrient)) \(amount(value, nutrient)): over limit."
        case .weeklyLimit(let kind): weekly(kind)
        }
    }

    /// N16: the Week line, "Oily fish: 0 · aim 1–4" (the last 7 food days).
    static func oilyFishWeek(_ portions: Int, aim: Int, limit: Int) -> String {
        "Oily fish: \(portions) · aim \(aim)–\(limit)"
    }

    static func weekly(_ kind: LimitKind) -> String {
        switch kind {
        case .liver: "Liver: more than once this week."
        case .oilyFish: "Oily fish: over weekly limit."
        default: "Vitamin A: over weekly limit."
        }
    }

    /// The Check and log sheet's line when logging would pass a limit (logging is never blocked, E49).
    static func overIfLogged(_ kind: LimitKind) -> String {
        switch kind {
        case .energy: "Goes over calorie limit."
        case .salt: "Goes over salt limit."
        case .saturates: "Goes over saturated fat limit."
        case .sugars: "Goes over sugars limit."
        case .vitaminA: "Goes over vitamin A limit."
        case .iodine: "Goes over iodine limit."
        case .liver: "Liver: more than once this week."
        case .oilyFish: "Oily fish: over weekly limit."
        case .protein: "Goes over protein limit."
        }
    }

    /// "fibre, vitamin C", after "Low:" (DR-31).
    static func low(_ nutrients: [Nutrient]) -> String? {
        guard !nutrients.isEmpty else { return nil }
        let names = nutrients.map { nutrient in
            let name = name(nutrient)
            return name.prefix(1).lowercased() + name.dropFirst()
        }
        return names.joined(separator: ", ")
    }

    /// "Adds 180 kcal · 10 g protein · 4 g fibre" (DR-7).
    static func adds(_ nutrients: Nutrients) -> String {
        let parts: [String] = [
            nutrients[.energyKcal].map { "\(number($0)) kcal" },
            nutrients[.proteinG].map { "\(number($0)) g protein" },
            nutrients[.fibreG].map { "\(number($0, digits: $0 < 10 ? 1 : 0)) g fibre" },
        ].compactMap { $0 }
        return parts.isEmpty ? "Values unknown" : "Adds " + parts.joined(separator: " · ")
    }

    static func grams(_ grams: Double) -> String { "\(number(grams)) g" }

    /// A short name for chips and one-line lists: the UK food table's name up to its first comma
    /// ("Apples, eating, raw" -> "Apples").
    static func short(_ name: String) -> String {
        name.split(separator: ",", maxSplits: 1).first.map(String.init) ?? name
    }

    // MARK: Recipes (build step 4)

    /// The Recipes tab's line: "3 saved".
    static func recipesSaved(_ count: Int) -> String { "\(count) saved" }

    /// DR-10: the four copy steps.
    static func copyStep(_ step: CopyStep) -> String {
        switch step {
        case .downloading: "Downloading"
        case .reading: "Reading"
        case .checking: "Checking"
        case .matching: "Matching"
        }
    }

    /// DR-10, E13: why a copy made no recipe.
    static func copyProblem(_ problem: CopyProblem) -> String {
        switch problem {
        case .blocked: "Site blocked the copy."
        case .notFound: "Page not found."
        case .noRecipe: "No recipe on this page."
        case .noSignal: "No signal."
        case .notALink: "Not a web link."
        }
    }

    /// DR-25: "Checked · 2 fixes".
    static func checked(fixes: Int) -> String {
        switch fixes {
        case 0: "Checked"
        case 1: "Checked · 1 fix"
        default: "Checked · \(fixes) fixes"
        }
    }

    /// E15: "This page has 3 recipes".
    static func pageRecipes(_ count: Int) -> String { "This page has \(count) recipes" }

    /// Owner's choice C (9 Dec 2026): "Nobody Foods · 110 kcal per 100 g".
    static func packetHit(_ hit: PacketHit) -> String {
        let energy = "\(number(hit.energyKcal)) kcal per 100 g"
        return hit.brand.isEmpty ? energy : hit.brand + " · " + energy
    }

    /// N2: "Missing: 1 ingredient (sumac)"; with more than one, the count only (DR-30).
    static func missing(_ words: [String]) -> String? {
        guard let first = words.first else { return nil }
        return words.count == 1 ? "Missing: 1 ingredient (\(first.prefix(24)))" : "Missing: \(words.count) ingredients"
    }

    /// CEO-8: lines that wait for the owner.
    static func unclearLines(_ count: Int) -> String { count == 1 ? "Unclear: 1 line" : "Unclear: \(count) lines" }

    /// N1, E35 (owner, 11 Dec 2026: plain words, not "Figures disagree"): "More salt than the page says". The table
    /// marks the rows, so with more than one the line only counts them.
    static func figuresDiffer(_ nutrients: [Nutrient], more: Bool) -> String {
        guard nutrients.count == 1, let nutrient = nutrients.first else {
            return "\(nutrients.count) amounts differ from the page"
        }
        if nutrient == .energyKcal { return (more ? "More" : "Fewer") + " calories than the page says" }
        return (more ? "More " : "Less ") + name(nutrient).lowercased() + " than the page says"
    }

    /// N1: why, in plain words: "Recipe gives no exact amount of salt". A long food name is left out (DR-30).
    static func figureCause(_ cause: FigureCause) -> String {
        let bare = short(cause.food).replacingOccurrences(of: #"\s*\(.*?\)"#, with: "", options: .regularExpression)
        let food = bare.prefix(1).lowercased() + bare.dropFirst()
        let fits = food.split(separator: " ").count <= 2
        switch cause.why {
        case .noAmount: return "Recipe gives no exact amount" + (fits ? " of \(food)" : "")
        case .guess: return grams(cause.grams) + (fits ? " of \(food)" : "") + " is a guess"
        case .otherKind: return "Page may use another kind" + (fits ? " of \(food)" : "")
        }
    }

    static func serves(_ servings: Double) -> String {
        "Serves \(number(servings, digits: servings == servings.rounded() ? 0 : 1))"
    }

    /// DR-37 (R9): the page's own range stays on the button: "Serves 4 · page 4 to 6".
    static func serves(_ servings: Double, page: ClosedRange<Double>?) -> String {
        guard let page else { return serves(servings) }
        return "\(serves(servings)) · page \(number(page.lowerBound)) to \(number(page.upperBound))"
    }

    /// DR-37 (R8): a recipe's amount: "½ serving", "1 serving", "1½ servings".
    static func servings(_ count: Double) -> String {
        "\(servingCount(count)) \(count > 1 ? "servings" : "serving")"
    }

    static func servingCount(_ count: Double) -> String {
        let whole = count.rounded(.down)
        let fraction: String? = switch count - whole {
        case 0: ""
        case 0.25: "¼"
        case 0.5: "½"
        case 0.75: "¾"
        default: nil
        }
        guard let fraction else { return number(count, digits: 1) }
        return whole == 0 ? fraction : "\(number(whole))\(fraction)"
    }

    static func handsOn(_ minutes: Double) -> String { "Hands-on \(number(minutes)) min" }

    static func lazyScore(_ score: Double) -> String { "Lazy score \(number(score)) of 10" }
    /// The same in a row, beside the minutes.
    static func lazy(_ score: Double) -> String { "Lazy \(number(score)) of 10" }

    /// DR-36 (R4): a counted weight and why it differs from the page's: "246 g drained", "17 g cube".
    static func counted(_ grams: Double, _ how: CountedAs?) -> String {
        how.map { "\(Self.grams(grams)) \($0.rawValue)" } ?? Self.grams(grams)
    }

    /// DR-35 (R12): what the score counts: "15 min · 5 to wash · 8 ingredients".
    static func lazyParts(minutes: Double, toWash: Int, ingredients: Int) -> String {
        "\(number(minutes)) min · \(toWash) to wash · \(ingredients) ingredients"
    }

    /// The page's host, "bbcgoodfood.com".
    static func site(_ link: String) -> String {
        let host = URL(string: link)?.host() ?? link
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The lines on screen that come from this file, for `WordsTests`.
    static var allFixedLines: [String] {
        var lines = [TargetsOff.underEighteen, .pregnant, .breastfeeding].map(targetsOff)
        let blocks: [WeightLossBlock] = [.underEighteen, .pregnant, .breastfeeding, .bmiUnder18_5, .needTooLow]
        lines += blocks.map(weightLossBlock) + blocks.map(switchedToEatBetter)
        lines += LimitKind.allCases.flatMap { [limitReached($0, goal: .eatBetter), limitReached($0, goal: .loseWeight)] }
        lines += [.liver, .oilyFish, .vitaminA].map(weekly)
        lines += LimitKind.allCases.map(overIfLogged)
        lines += CopyStep.allCases.map(copyStep)
        lines += [CopyProblem.blocked, .notFound, .noRecipe, .noSignal, .notALink].map(copyProblem)
        lines += [checked(fixes: 2), pageRecipes(3), missing(["sumac"]) ?? "", unclearLines(2)]
        lines += ScreenLines.all + ScreenLines.planLines + planLinesForTests + ScreenLines.mealLines + mealLinesForTests
        lines += huntLinesForTests
        lines += ScreenLines.reviewLines + [lazyParts(minutes: 15, toWash: 5, ingredients: 8)]
        lines += CountedAs.allCases.map { counted(246, $0) }
        lines += [serves(4, page: 4...6), servings(0.5), servings(1.5), "Logged: Made-up soup " + servings(1)]
        lines += Nutrient.label.flatMap { [figuresDiffer([$0], more: true), figuresDiffer([$0], more: false)] }
        lines.append(figuresDiffer([.fatG, .saltG], more: true))
        lines += ["Salt", "Stock cubes, beef", "Thai green curry paste (Australia)"].flatMap { food in
            [FigureCause.Why.noAmount, .guess, .otherKind].map {
                figureCause(FigureCause(lineID: UUID(), food: food, grams: 162, why: $0))
            }
        }
        return lines
    }
}

/// Fixed screen lines used by the views (DR-9, DR-10, DR-30).
enum ScreenLines {
    static let nothingLogged = "Nothing logged today."
    static let noPlan = "No plan yet."
    static let noFoods = "No foods yet."
    static let addFoods = "Add foods you have."
    static let onTrack = "On track."
    static let ifHungry = "If hungry:"
    static let nothingFits = "Nothing fits today."
    static let storeFailed = "Can't open your data. Nothing deleted."
    static let backupOff = "Backup off: this phone only."
    static let vitaminD = "Vitamin D: 10 µg daily (NHS)."
    static let bmiHealthy = "BMI already healthy."
    static let weightNeeded = "Weight needed."
    static let noResults = "No foods found."
    // DR-31: the five tabs.
    static let eatNow = "Eat now"
    static let today = "Today"
    static let plan = "Plan"
    static let shoppingTab = "Shopping"
    static let me = "Me"
    static let logFood = "Log food"
    static let somethingElse = "Something else"
    static let eaten = "Eaten"
    static let vitaminsAndSalt = "Vitamins and salt"
    static let weekTargets = "Week's targets"
    static let dayNutrients = "Day's nutrients"
    static let myRecipes = "My recipes"
    static let search = "Search"
    static let myFoods = "My foods"
    static let goal = "Goal"
    static let dailyTargets = "Daily targets"
    static let aboutMe = "About me"
    static let eatingTimes = "Eating times"
    static let settings = "Settings"
    static let appearance = "Appearance"  // DR-46
    // Build step 3: scanning, label photos, the kitchen list and AI use (DR-10, DR-11, DR-28, N12).
    static let notFound = "Not found."
    static let photographLabel = "Photograph the label"
    static let readingLater = "Reading later."
    static let cantReadLabel = "Can't read the label."
    static let cameraOff = "Camera off."
    static let packSize = "Pack size?"
    static let nutritionTable = "Nutrition table"
    static let ingredients = "Ingredients"
    static let kitchen = "What's in your kitchen?"
    static let scanPackets = "Scan packets"
    static let waits = "Waits"
    static let aiUse = "AI use"
    static let reading = "Reading..."
    // Owner, 9 Dec 2026: a scan saves and stops; logging is its own tap.
    static let saved = "Saved to My foods."
    static let alreadySaved = "Already in My foods."
    // Owner, 10 Dec 2026: a scanned food's own name.
    static let editName = "Edit name"
    static let usePackName = "Use pack name"
    // Build step 4: recipe copy (DR-10, DR-25, N1, N2, N12, E13, E29).
    static let pasteLink = "Paste a link"
    static let copyRecipe = "Copy recipe"
    static let tryAgain = "Try again"
    static let recipes = "Recipes"
    static let noRecipes = "No recipes yet."
    static let notChecked = "Not checked yet"
    static let notRead = "Not read yet"
    static let checkFailed = "Check failed · Retry"
    static let fromPage = "From the page, not checked"
    static let perServing = "Per serving"
    static let workedOut = "Worked out"
    static let pageSays = "Page says"
    static let usePageFigures = "Use page figures"
    static let useWorkedOut = "Use worked-out figures"
    static let method = "Method"
    static let fixes = "Fixes"
    static let negligible = "Negligible"
    static let toServe = "To serve"
    static let noMatch = "No match"
    static let unclear = "Unclear"
    static let corrected = "corrected"
    static let freezesWell = "Freezes well"
    static let openPage = "Open page"
    // Owner's choice C (9 Dec 2026): UK packets by name, for a food no table has.
    static let searchPackets = "Search UK packets"
    static let noPackets = "No packets found."
    static let searchFailed = "Search failed. Try again."

    // 14 December 2026, the owner's review (N17, DR-35 to DR-40).
    static let sortRecipes = "Sort"
    // DR-40: the search box of "Log food"; the arrows beside Today's date (VoiceOver names; they show no words).
    static let searchFoods = "Search foods"
    static let dayBefore = "Day before"
    static let dayAfter = "Day after"
    static let reviewLines = [sortRecipes, searchFoods, dayBefore, dayAfter, appearance]
        + RecipeSort.allCases.map(\.name) + Appearance.allCases.map(\.name)

    static let all = [nothingLogged, noPlan, noFoods, addFoods, onTrack, ifHungry, nothingFits, storeFailed, backupOff,
                      vitaminD, bmiHealthy, weightNeeded, noResults, eatNow, today, plan,
                      shoppingTab, me, logFood, somethingElse, eaten, vitaminsAndSalt, weekTargets, dayNutrients,
                      myRecipes, search, myFoods, goal, dailyTargets, aboutMe, eatingTimes, settings, notFound, photographLabel, readingLater, cantReadLabel,
                      cameraOff,
                      packSize, nutritionTable, ingredients, kitchen, scanPackets, waits, aiUse, reading, saved,
                      alreadySaved, editName, usePackName, pasteLink, copyRecipe, tryAgain, recipes, noRecipes, notChecked, notRead,
                      checkFailed, fromPage, perServing, workedOut, pageSays, usePageFigures,
                      useWorkedOut, method, fixes, negligible, toServe, noMatch, unclear, corrected, freezesWell,
                      openPage, searchPackets, noPackets, searchFailed]
}
