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
        }
    }

    static func unit(_ nutrient: Nutrient) -> String {
        switch nutrient {
        case .energyKcal: "kcal"
        case .proteinG, .fatG, .saturatesG, .carbohydrateG, .sugarsG, .fibreG, .saltG: "g"
        case .seleniumUg, .iodineUg, .retinolUg, .vitaminAUg, .vitaminDUg, .vitaminB12Ug, .folateUg: "µg"
        default: "mg"
        }
    }

    static func amount(_ value: Double, _ nutrient: Nutrient) -> String {
        let digits = value < 10 && Self.unit(nutrient) != "kcal" ? 1 : 0
        let unit = Self.unit(nutrient)
        return number(value, digits: digits) + (unit == "kcal" ? " kcal" : " \(unit)")
    }

    static func source(_ ref: FoodRef) -> String {
        switch ref {
        case .cofid: "UK food table"
        case .packet: "Packet"
        case .own: "My foods"
        case .recipe: "Recipe"
        }
    }

    static func greeting(at date: Date, calendar: Calendar) -> String {
        let hour = calendar.component(.hour, from: date)
        let part = hour < 12 && hour >= 4 ? "Good morning" : hour < 18 && hour >= 4 ? "Good afternoon" : "Good evening"
        let day = date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_GB")))
        return "\(part) · \(day)"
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

    /// "Low today: fibre, vitamin C" (DR-1).
    static func low(_ nutrients: [Nutrient]) -> String? {
        guard !nutrients.isEmpty else { return nil }
        let names = nutrients.map { nutrient in
            let name = name(nutrient)
            return name.prefix(1).lowercased() + name.dropFirst()
        }
        return "Low today: " + names.joined(separator: ", ")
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

    /// The lines on screen that come from this file, for `WordsTests`.
    static var allFixedLines: [String] {
        var lines = [TargetsOff.underEighteen, .pregnant, .breastfeeding].map(targetsOff)
        let blocks: [WeightLossBlock] = [.underEighteen, .pregnant, .breastfeeding, .bmiUnder18_5, .needTooLow]
        lines += blocks.map(weightLossBlock) + blocks.map(switchedToEatBetter)
        lines += LimitKind.allCases.flatMap { [limitReached($0, goal: .eatBetter), limitReached($0, goal: .loseWeight)] }
        lines += [.liver, .oilyFish, .vitaminA].map(weekly)
        lines += LimitKind.allCases.map(overIfLogged)
        lines += ScreenLines.all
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

    static let all = [nothingLogged, noPlan, noFoods, addFoods, onTrack, ifHungry, nothingFits, storeFailed, backupOff,
                      vitaminD, bmiHealthy, weightNeeded, noResults]
}
