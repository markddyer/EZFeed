import EZFeedAI
import EZFeedRules
import Foundation
import SwiftData

#if EZFEED_DEV
/// Made-up data for EZFeedDev's sample mode (DX5): a made-up adult, foods from the public CoFID table, and meals.
/// Nothing here is anyone's real data. The real EZFeed never fills a store (sample mode is EZFeedDev only).
enum SampleStore {
    /// CoFID search words for the made-up library, with a usual portion in grams.
    static let foods: [(search: String, grams: Double, liked: Bool)] = [
        ("yogurt greek", 150, true), ("oatcakes", 30, false), ("apples eating raw", 120, true),
        ("cheese cheddar", 30, true), ("tuna canned in brine", 100, false), ("bananas", 100, false),
        ("hummus", 50, false), ("carrots old raw", 80, false), ("bread wholemeal", 80, false),
        ("chicken breast grilled", 120, false), ("peanut butter smooth", 20, false), ("nuts mixed", 30, false),
    ]

    /// The made-up week also has foods for a whole plan (build step 5).
    static let weekFoods: [(search: String, grams: Double, liked: Bool)] = [
        ("porridge semi-skimmed milk", 250, true), ("eggs chicken whole boiled", 100, true), ("salmon grilled", 120, true),
        ("potatoes old boiled", 180, false), ("broccoli green boiled", 90, true), ("baked beans canned", 200, true),
        ("rice brown boiled", 180, false), ("peas frozen boiled", 80, false), ("orange juice", 150, false),
        ("pasta wholewheat boiled", 200, false), ("milk semi-skimmed pasteurised average", 200, false),
        ("kiwi fruit", 80, false), ("lentils green boiled", 150, false),
        ("spinach boiled", 90, false), ("muesli swiss", 60, false),
    ]

    @MainActor
    static func fill(_ context: ModelContext, with sample: SampleData, table: CoFIDTable, now: Date,
                     calendar: Calendar) {
        let today = FoodDay(containing: now, calendar: calendar)
        let profile = ProfileRecord()
        profile.birthYear = 1986
        profile.birthMonth = 5
        profile.sex = Sex.male.rawValue
        profile.typedHeightCm = 178
        profile.typedWeightKg = 80
        profile.typedWeightAt = now
        profile.startedOn = today.adding(days: sample == .week ? -10 : 0, calendar: calendar).description
        profile.kitchenStepDone = sample != .kitchen
        context.insert(profile)
        guard sample != .empty, sample != .kitchen else { return }

        var library: [Food] = []
        for item in foods + (sample == .week ? weekFoods : []) {
            guard var food = table.search(item.search).first?.asFood else { continue }
            food.portionGrams = item.grams
            let record = FoodRecord(food)
            record.liked = item.liked
            context.insert(record)
            library.append(food)
        }
        guard library.count >= 10 else { return }
        // A scanned packet whose name says little, for "Edit name". Not in the week: its plan would change.
        if sample == .day { context.insert(packet) }

        // Meals: (hour, minute, library index, grams); only those before `now` on today are logged.
        let meals: [(Int, Int, Int, Double)] = [
            (8, 0, 0, 150), (8, 5, 1, 30), (12, 45, 8, 80), (12, 50, 4, 100), (15, 30, 2, 120), (19, 0, 9, 120),
            (19, 5, 7, 80),
        ]
        let days = sample == .week ? (0...6).map { -$0 } : [0]
        for offset in days {
            let day = today.adding(days: offset, calendar: calendar)
            for meal in meals {
                guard let time = calendar.date(byAdding: DateComponents(hour: meal.0 - FoodDay.startHour,
                                                                        minute: meal.1),
                                               to: day.start(calendar: calendar)),
                      time <= now
                else { continue }
                // A missed lunch two days ago, so the week has a gap.
                if offset == -2, meal.0 == 12 { continue }
                let entry = LogWriter.entry(for: library[meal.2], grams: meal.3, eatenAt: time, calendar: calendar)
                context.insert(LogRecord(entry, via: "sample"))
            }
        }
        try? context.save()
    }

    @MainActor
    static var packet: FoodRecord {
        let record = FoodRecord()
        record.refKind = "packet"
        record.refValue = "5000000000093"
        record.source = "barcode"
        record.name = "Made-up Kitchen No. 7 400g"
        record.labelJSON = NutrientsCoding.encode(Nutrients([
            .energyKcal: 115, .fatG: 3.4, .saturatesG: 1.2, .carbohydrateG: 12.8, .sugarsG: 2.6, .fibreG: 1.4,
            .proteinG: 7.6, .saltG: 0.6]))
        record.per100gJSON = record.labelJSON
        record.portionGrams = 400
        record.packGrams = 400
        record.ingredientsText = "Pasta, tomatoes, beef, milk, onions, salt"
        record.vitaminsFrom = "none"
        return record
    }

    /// Step 4's screens (`-sampleData week`, `-openScreen recipe`): three made-up recipes on example.com: one checked
    /// with 2 fixes and page figures, one still waiting for its check (E29), and one whose check failed 3 times (N12).
    @MainActor
    static func recipes(table: CoFIDTable, now: Date) -> [RecipeRecord] {
        func line(_ text: String, _ search: String, _ grams: Double, reason: String = "") -> RecipeLine {
            let food = table.search(search).first?.asFood
            return RecipeLine(text: text, foodID: food?.id.choiceID, grams: grams, state: .raw,
                              reason: reason, setBy: .ai)
        }
        func page(_ kcal: Double, _ protein: Double, _ fibre: Double, _ salt: Double) -> PageFigures {
            PageFigures(perServing: Nutrients([.energyKcal: kcal, .proteinG: protein, .fibreG: fibre, .saltG: salt,
                                               .fatG: 7, .saturatesG: 1, .carbohydrateG: 38, .sugarsG: 8]))
        }

        let soup = RecipeRecord()
        soup.createdAt = now
        soup.link = "https://example.com/recipes/made-up-lentil-soup"
        soup.name = "Made-up red lentil soup"
        soup.photo = SamplePhotos.dish(soup.name)
        soup.servings = 4
        soup.servingsSetBy = LineSetBy.ai.rawValue
        soup.method = ["Soften the onion in the oil for 5 minutes.", "Add the lentils, tomatoes and stock.",
                       "Simmer for 20 minutes, then blend."]
        let onions = line("2 onions", "onions raw", 300, reason: "2 onions: about 150 g each")
        soup.lines = [
            line("200g red lentils", "lentils red split dried raw", 200),
            onions,
            line("2 tbsp olive oil", "olive oil", 28),
            line("400g tin chopped tomatoes", "tomatoes canned", 400),
            RecipeLine(text: "1 tsp ground cumin", negligible: true, reason: "spice under 5 g", setBy: .ai),
        ]
        soup.fixes = [
            RecipeFix(kind: .lineText, lineID: onions.id, before: "1 onion", after: "2 onions",
                      reason: "the method uses 2", gramsBefore: 150, gramsAfter: 300),
            RecipeFix(kind: .figure, before: "0.4 g", after: "1.0 g", reason: "page text says Salt 1.0g",
                      nutrient: .saltG, pageValue: 0.4, correctedValue: 1.0),
        ]
        soup.pageFigures = page(260, 14, 7, 0.4)
        soup.checkState = RecipeState.checked.rawValue
        soup.checkTries = 1
        soup.checkedAt = now
        soup.handsOnMinutes = 10
        soup.washingUpItems = 2
        soup.freezesWell = true
        soup.prepMinutes = 10
        soup.cookMinutes = 25

        let bake = RecipeRecord()
        bake.createdAt = now.addingTimeInterval(-1_800)
        bake.link = "https://example.com/recipes/made-up-tuna-pasta-bake"
        bake.name = "Made-up tuna pasta bake"
        bake.servings = 2
        bake.lines = ["150g pasta", "1 tin tuna in spring water", "100g sweetcorn", "50g cheddar"]
            .map { RecipeLine(text: $0, setBy: .page) }
        bake.method = ["Boil the pasta.", "Mix everything and bake for 15 minutes."]
        bake.pageFigures = page(540, 38, 5, 1.2)
        bake.checkTries = 1
        bake.firstTryAt = now

        let salad = RecipeRecord()
        salad.createdAt = now.addingTimeInterval(-3_600)
        salad.link = "https://example.com/recipes/made-up-bean-salad"
        salad.name = "Made-up three bean salad"
        salad.servings = 2
        salad.lines = ["400g tin mixed beans", "1 red onion", "1 tbsp olive oil"].map { RecipeLine(text: $0, setBy: .page) }
        salad.checkTries = 3
        salad.firstTryAt = now.addingTimeInterval(-7_200)
        return [soup, bake, salad]
    }

    /// Design T15's check (`-openScreen aiUse`): a made-up month of AI use, ending with a budget error, so the page
    /// shows the paused line at the top. Token counts are typical sizes from N11, not real use.
    @MainActor
    static func aiLog(now: Date, calendar: Calendar) -> [AIJobLogEntry] {
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? now
        func day(_ number: Int, _ hour: Int) -> Date {
            calendar.date(byAdding: DateComponents(day: number - 1, hour: hour), to: month) ?? now
        }
        var log: [AIJobLogEntry] = []
        for number in 1...5 {
            log.append(AIJobLogEntry(job: .labelPhoto, model: AIModels.model(for: .careful).id, tokensIn: 2_400,
                                     tokensOut: 300, at: day(number, 9)))
            log.append(AIJobLogEntry(job: .packetMatch, model: AIModels.model(for: .quick).id, tokensIn: 800,
                                     tokensOut: 100, at: day(number, 9)))
            log.append(AIJobLogEntry(job: .typedMeal, model: AIModels.model(for: .quick).id, tokensIn: 1_500,
                                     tokensOut: 400, at: day(number, 13)))
        }
        let next = calendar.date(byAdding: .month, value: 1, to: month) ?? now
        log.append(AIJobLogEntry(job: .typedMeal, model: AIModels.model(for: .quick).id,
                                 failure: AIFailure(code: .budget, status: 400, pausedUntil: next), at: day(6, 13)))
        return log
    }
}
#endif
