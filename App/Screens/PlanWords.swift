import EZFeedRules
import Foundation

/// The week plan's lines (build step 5), in the plan's words. DR-30: one line, never more than 8 words.
extension Words {
    private static let british = Locale(identifier: "en_GB")

    /// The first words of a short name, so a line stays inside 8 words: "Made-up red lentil soup" -> "Made-up red lentil".
    static func few(_ name: String, _ count: Int = 3) -> String {
        short(name).split(separator: " ").prefix(count).joined(separator: " ")
    }

    static func slot(_ slot: PlanSlot) -> String {
        switch slot {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .snack: "Snack"
        case .eveningMeal: "Dinner"
        }
    }

    static func weekday(_ day: FoodDay, calendar: Calendar) -> String {
        day.start(calendar: calendar).formatted(.dateTime.weekday(.wide).locale(british))
    }

    private static func dayAndMonth(_ day: FoodDay, calendar: Calendar) -> String {
        day.start(calendar: calendar).formatted(.dateTime.day().month(.wide).locale(british))
    }

    /// E59: the week by its name: "This week · 7 to 13 December".
    static func week(_ monday: FoodDay, today: FoodDay, calendar: Calendar) -> String {
        let sunday = monday.adding(days: 6, calendar: calendar)
        let start = monday.month == sunday.month ? String(monday.day) : dayAndMonth(monday, calendar: calendar)
        return "\(weekName(monday, today: today)) · \(start) to \(dayAndMonth(sunday, calendar: calendar))"
    }

    static func weekName(_ monday: FoodDay, today: FoodDay) -> String { monday > today ? "Next week" : "This week" }

    /// The Plan tab's line: "7 to 13 December"; from Sunday evening "Next week · 14 to 20 December" (E59).
    static func planWeek(_ monday: FoodDay, today: FoodDay, calendar: Calendar) -> String {
        let line = week(monday, today: today, calendar: calendar)
        return monday > today ? line : line.replacing("\(weekName(monday, today: today)) · ", with: "")
    }

    // MARK: Eat (DR-31)

    /// What stands after a name's first comma: "Yogurt, Greek style, plain" -> "Greek style, plain".
    static func restOfName(_ name: String) -> String? {
        let parts = name.split(separator: ",", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        return parts[1].trimmingCharacters(in: .whitespaces)
    }

    /// The rest of a planned meal: "300 g with 60 g wholemeal roll".
    static func with(_ grams: Double, _ others: [(name: String, grams: Double)]) -> String {
        Self.grams(grams) + " with "
            + others.map { "\(Self.grams($0.grams)) \(few($0.name).lowercased())" }.joined(separator: ", ")
    }

    /// "2 of 4 · from the fridge", "cook for 4".
    static func portionFrom(_ source: PortionSource) -> String? {
        switch source {
        case .fridge(let portion, let count, _), .frozen(let portion, let count, _):
            from(source).map { "\(portion) of \(count) · \($0)" }
        case .cook, .single, .waiting: from(source)
        }
    }

    /// "150 g · 180 kcal · 10 g protein".
    static func gives(grams: Double?, kcal: Double?, protein: Double?) -> String {
        [grams.map { Self.grams($0) }, kcal.map { "\(number($0)) kcal" }, protein.map { "\(number($0)) g protein" }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func gives(_ pick: NowCandidate) -> String {
        let eaten = pick.food.per100g.forGrams(pick.grams)
        return gives(grams: pick.grams, kcal: eaten[.energyKcal], protein: eaten[.proteinG])
    }

    // MARK: The plan against the targets (DR-3, N15)

    static func meets(_ report: PlanReport) -> String { "Meets \(report.met) of \(report.targets.count) targets" }

    static func percent(_ share: Double) -> String { "\(number((share * 100).rounded(.down)))%" }

    /// N15, E58: "Under 1,400 kcal: too few low-salt foods" only when it is proved.
    static func planNote(_ note: PlanNote) -> String {
        guard case .tooFewFoods(let limit) = note.kind else { return ScreenLines.bestSoFar }
        let foods = switch limit {
        case nil, .energy: "foods"
        case .salt: "low-salt foods"
        case .saturates: "low-saturates foods"
        case .sugars: "low-sugar foods"
        case .vitaminA: "low-retinol foods"
        case .iodine: "low-iodine foods"
        case .protein: "low-protein foods"
        case .liver, .oilyFish: "other foods"
        }
        return "Under \(number(note.neededKcal)) kcal: too few \(foods)"
    }

    /// A meal's foods in one line, the main one first: "Red lentil soup, wholemeal roll".
    static func foods(_ names: [String]) -> String {
        let rest = names.dropFirst().map { few($0, 2).lowercased() }
        return ([names.first.map(short) ?? ""] + rest).joined(separator: ", ")
    }

    // MARK: Portions (N6)

    /// "Chilli con carne, 2 of 4".
    static func portion(_ name: String, _ source: PortionSource) -> String {
        switch source {
        case .cook(let count): "\(name), 1 of \(count)"
        case .fridge(let portion, let count, _), .frozen(let portion, let count, _): "\(name), \(portion) of \(count)"
        case .single, .waiting: name
        }
    }

    /// The second part of a plan row's detail line.
    static func from(_ source: PortionSource) -> String? {
        switch source {
        case .cook(let count): "cook for \(count)"
        case .fridge: "from the fridge"
        case .frozen: "from the freezer"
        case .single, .waiting: nil
        }
    }

    static func portions(_ numbers: [Int]) -> String {
        guard let last = numbers.last, numbers.count > 1 else { return "portion \(numbers.first ?? 1)" }
        return numbers.count == 2 ? "portions \(numbers[0]) and \(last)" : "portions \(numbers[0]) to \(last)"
    }

    /// N6: "Freeze chilli portions 3 and 4".
    static func freeze(_ freeze: PlanPortions.Freeze) -> String {
        "Freeze \(few(freeze.name).lowercased()) \(portions(freeze.portions))"
    }

    /// N6: "Move chilli portion 3 to the fridge".
    static func move(name: String, portion: Int) -> String {
        "Move \(few(name, 2).lowercased()) portion \(portion) to fridge"
    }

    /// E1: "Too old, bin: chilli 3 and 4".
    static func pastSafeTime(name: String, numbers: [Int]) -> String {
        let last = numbers.last ?? 1
        let which = numbers.count < 2 ? "\(last)" : "\(numbers[0]) \(numbers.count == 2 ? "and" : "to") \(last)"
        return "Too old, bin: \(few(name, 2).lowercased()) \(which)"
    }

    /// E1: "Cooked chilli con carne?"
    static func cookedQuestion(_ name: String) -> String { "Cooked \(few(name, 5).lowercased())?" }

    static func cookedAnswer(_ answer: CookedWhen.Answer, planned: FoodDay, calendar: Calendar) -> String {
        switch answer.kind {
        case .plannedDay: weekday(planned, calendar: calendar)
        case .yesterdayEvening: "Yesterday evening"
        case .earlierToday: "Earlier today"
        }
    }

    // MARK: Changes (DR-24, E54)

    /// "Dinner now: Chilli, 2 of 4"; with more than one meal changed: "3 meals changed". nil: nothing to say.
    static func planChange(old: [PlanRow], new: [PlanRow], today: FoodDay, calendar: Calendar,
                           label: (PlanRow) -> String) -> String? {
        let meals = Set((old + new).map { PlanMeal(day: $0.day, slot: $0.slot) })
        guard let meal = meals.first else { return nil }
        guard meals.count == 1 else { return "\(meals.count) meals changed" }
        let name = (meal.day == today ? "" : weekday(meal.day, calendar: calendar) + " ") + slot(meal.slot)
        guard let first = new.first else { return "\(sentence(name)): less food" }
        if new.count == 1 { return "\(sentence(name)) now: \(label(first))" }
        return "\(sentence(name)) now: \(few(first.name, 2)) + \(new.count - 1) more"
    }

    /// "Thursday Dinner" -> "Thursday dinner".
    private static func sentence(_ text: String) -> String { text.prefix(1) + text.dropFirst().lowercased() }

    /// E54: "Thursday's salmon swapped: oily fish limit".
    static func swapped(_ swap: PlanSwap, today: FoodDay, calendar: Calendar) -> String {
        let day = swap.old.day == today ? "Today" : weekday(swap.old.day, calendar: calendar)
        let reason = switch swap.reason {
        case .limit(let kind): limitName(kind)
        case .never: "never list"
        case .ingredientsUnknown: "ingredients unknown"
        case .foodGone: "food removed"
        }
        let done = swap.new == nil ? "taken off" : "swapped"
        return "\(day)'s \(few(swap.old.name, 2).lowercased()) \(done): \(reason)"
    }

    static func limitName(_ kind: LimitKind) -> String {
        switch kind {
        case .energy: "calorie limit"
        case .salt: "salt limit"
        case .saturates: "saturated fat limit"
        case .sugars: "sugars limit"
        case .vitaminA: "vitamin A limit"
        case .iodine: "iodine limit"
        case .liver: "liver limit"
        case .oilyFish: "oily fish limit"
        case .protein: "protein limit"
        }
    }

    /// "Pick from my foods": why a food cannot go here.
    static func blocked(_ reason: PlanBreak) -> String {
        switch reason {
        case .limit(let kind): "Over the \(limitName(kind))"
        case .never: "On your never list"
        case .ingredientsUnknown: "Ingredients unknown"
        case .foodGone: "Removed"
        }
    }

    /// "Tuesday dinner: Chilli con carne".
    static func added(_ name: String, meal: PlanMeal, today: FoodDay, calendar: Calendar) -> String {
        let day = meal.day == today ? "Today" : weekday(meal.day, calendar: calendar)
        return "\(day), \(slot(meal.slot).lowercased()): \(few(name, 4))"
    }

    // MARK: Shopping (N14)

    /// The Shopping tab's line: "11 to buy".
    static func toBuy(_ count: Int) -> String { "\(count) to buy" }

    static func aisle(_ aisle: Aisle) -> String {
        switch aisle {
        case .fruitVeg: "Fruit and veg"
        case .bread: "Bread"
        case .dairyEggs: "Dairy and eggs"
        case .meatFish: "Meat and fish"
        case .cupboard: "Cupboard"
        case .snacks: "Snacks"
        case .drinks: "Drinks"
        case .other: "Other"
        }
    }

    /// The recipe's own words when one line needs the food ("2 onions"), otherwise the name and the total.
    static func shopping(_ item: ShoppingItem) -> String {
        if let line = item.line { return line }
        guard item.grams > 0 else { return short(item.name) }
        return "\(short(item.name)) \(grams(item.grams))" + (item.isCooked ? " cooked" : "")
    }

    /// The same in two parts for a row: the food, then its amount at the end of the line.
    static func shoppingRow(_ item: ShoppingItem) -> (name: String, amount: String) {
        if let line = item.line { return (line, "") }
        return (short(item.name), item.grams > 0 ? grams(item.grams) + (item.isCooked ? " cooked" : "") : "")
    }

    static func addedToReminders(_ count: Int) -> String {
        count == 0 ? "Already in Reminders." : "\(count) added to Reminders."
    }

    /// For `WordsTests`.
    static var planLinesForTests: [String] {
        let day = FoodDay(year: 2026, month: 12, day: 10), thursday = FoodDay(year: 2026, month: 12, day: 17)
        let calendar = Calendar(identifier: .gregorian)
        let long = "Made-up red lentil and tomato soup"
        func row(_ slot: PlanSlot = .eveningMeal) -> PlanRow {
            PlanRow(day: thursday, slot: slot, food: .cofid("1"), name: long, grams: 100)
        }
        var lines = [week(FoodDay(year: 2026, month: 12, day: 28), today: day, calendar: calendar)]
        lines += (LimitKind.allCases.map(Optional.some) + [nil]).map {
            planNote(PlanNote(day: day, kind: .tooFewFoods($0), neededKcal: 2_375))
        }
        lines += LimitKind.allCases.flatMap { kind in
            [swapped(PlanSwap(old: row(), new: row(), reason: .limit(kind)), today: day, calendar: calendar),
             swapped(PlanSwap(old: row(), new: nil, reason: .limit(kind)), today: day, calendar: calendar),
             blocked(.limit(kind))]
        }
        lines += [freeze(.init(batch: UUID(), name: long, portions: [2, 3, 4])),
                  move(name: long, portion: 3), pastSafeTime(name: long, numbers: [3, 4]), cookedQuestion(long),
                  added(long, meal: PlanMeal(day: thursday, slot: .eveningMeal), today: day, calendar: calendar)]
        lines += [planChange(old: [row()], new: [row(), row()], today: day, calendar: calendar) { $0.name } ?? "",
                  planChange(old: [row()], new: [row(.lunch)], today: day, calendar: calendar) { $0.name } ?? ""]
        lines += Aisle.allCases.map(aisle) + [addedToReminders(0), addedToReminders(3)]
        return lines
    }
}

extension ScreenLines {
    static let makePlan = "Make this week's plan"
    static let newPlan = "New plan"
    static let planning = "Planning..."
    static let bestSoFar = "Best plan so far"
    static let someMissing = "Some data missing"
    static let pickFromMine = "Pick from my foods"
    static let swap = "Swap"
    static let nothingToSwap = "Nothing else fits."
    static let noMealFits = "No meal fits it."
    static let nothingPlanned = "Nothing planned."
    static let cookedIt = "Cooked it"
    static let notCooked = "Not cooked"
    static let frozeThem = "Froze it"
    static let movedIt = "Moved it"
    static let binnedIt = "Done"
    static let addToWeek = "Add to this week"
    static let cookToday = "Cook today"
    static let nothingToBuy = "Nothing to buy: no plan."
    static let gotEverything = "You have everything."
    static let staple = "Staple"
    static let staples = "Staples"
    static let toReminders = "Add to Reminders"
    static let share = "Share"
    static let lastWeek = "Last week"
    static let wouldHelp = "These would help:"
    static let remindersOff = "Reminders off. Use Share."

    static let planLines = [makePlan, newPlan, planning, bestSoFar, someMissing, pickFromMine, swap, nothingToSwap,
                            noMealFits, nothingPlanned, cookedIt, notCooked, frozeThem, movedIt, binnedIt, addToWeek,
                            cookToday, nothingToBuy, gotEverything, staple, staples, toReminders, share,
                            lastWeek, wouldHelp, remindersOff]
}
