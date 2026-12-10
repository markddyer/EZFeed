import Foundation

/// Which meals a library food may be planned for (Part 3). Plain ingredients (flour, oil, raw meat, spices), sauces
/// and alcohol are never planned on their own. "Swap" can still put any food anywhere. First version: a build choice
/// from CoFID's food groups; the plan leaves it open.
public enum MealFit {
    public static func slots(for food: Food, isRecipe: Bool, portionGrams: Double) -> Set<PlanSlot> {
        let name = CoFIDTable.fold(food.ruleName)
        let words = Set(CoFIDTable.words(name).map(String.init))
        if isRecipe { return recipe(words) }
        if food.group.isEmpty {
            let energy = (food.per100g[.energyKcal] ?? 0) * portionGrams / 100
            return packet(words, isDrink: food.kind.contains(.drink), energy: energy)
        }
        return cofid(group: food.group, name: name, words: words)
    }

    private static let mains: Set<PlanSlot> = [.lunch, .eveningMeal]
    private static let breakfastWords: Set<String> = ["porridge", "oats", "granola", "muesli", "pancake", "pancakes",
                                                      "breakfast", "cereal", "smoothie", "weetabix", "shreddies"]
    private static let sweetWords: Set<String> = ["cake", "cakes", "cookie", "cookies", "biscuit", "biscuits",
                                                  "brownie", "brownies", "flapjack", "flapjacks", "muffin", "muffins",
                                                  "pudding", "crumble", "cheesecake", "tart", "fudge"]
    private static let sideWords: Set<String> = ["sauce", "dressing", "stock", "pesto", "gravy", "marinade",
                                                 "chutney", "jam", "seasoning", "ketchup", "mayonnaise", "mustard"]

    private static func recipe(_ words: Set<String>) -> Set<PlanSlot> {
        if !words.isDisjoint(with: breakfastWords) { return [.breakfast] }
        if !words.isDisjoint(with: sweetWords) { return [.snack] }
        // "Chicken in white wine sauce" is a meal; "Pasta sauce" is not.
        if !words.isDisjoint(with: sideWords), words.isDisjoint(with: ["with", "in", "and"]) { return [] }
        return mains
    }

    /// A packet or own food with no CoFID group: its name, then its size.
    private static func packet(_ words: Set<String>, isDrink: Bool, energy: Double) -> Set<PlanSlot> {
        func has(_ any: Set<String>) -> Bool { !words.isDisjoint(with: any) }
        if isDrink { return has(["milk", "juice", "smoothie"]) ? [.breakfast] : [] }
        if has(["oil", "flour", "sugar", "salt", "spice"]) || has(sideWords) { return [] }
        if has(["bar", "bars", "crisps", "chocolate", "nuts", "popcorn", "cracker", "crackers", "oatcakes"])
            || has(sweetWords) { return [.snack] }
        if has(breakfastWords) { return [.breakfast] }
        if has(["yogurt", "yoghurt", "skyr", "banana", "bananas", "apple", "apples", "fruit"]) {
            return [.breakfast, .snack]
        }
        if has(["sandwich", "wrap", "sushi", "baguette"]) { return [.lunch] }
        if has(["bread", "toast", "bagel", "bagels"]) { return [.breakfast, .lunch] }
        return energy >= 300 ? mains : [.lunch, .snack]
    }

    private static func cofid(group: String, name: String, words: Set<String>) -> Set<PlanSlot> {
        func has(_ any: Set<String>) -> Bool { !words.isDisjoint(with: any) }
        func inGroup(_ prefixes: String...) -> Bool { prefixes.contains { group.hasPrefix($0) } }
        if has(["human"]) { return [] }
        let uncooked = has(["raw", "uncooked", "powder", "mix", "concentrate", "undiluted"])
            || (has(["dried", "dry"]) && !has(["boiled", "cooked", "served", "roasted"]))

        // Cereals.
        if inGroup("AI") || has(["porridge", "oats", "oatmeal"]) && inGroup("A") { return [.breakfast] }
        if inGroup("AB") { return [.lunch] }
        if inGroup("AF", "AG") { return has(["garlic"]) ? mains : [.breakfast, .lunch] }
        if inGroup("AC", "AD", "AE", "AT") { return uncooked ? [] : mains }
        if inGroup("AP") { return has(["bagels", "muffins"]) ? [.breakfast] : [.snack] }
        if inGroup("AM", "AN", "AS", "AK") { return [.snack] }
        if group == "A" { return uncooked ? [] : mains }
        if inGroup("A") { return [] }

        // Milk, cheese, yogurt, eggs.
        if inGroup("BN") { return [.breakfast, .snack] }
        if inGroup("BAR", "BJ", "BTM", "BH") { return [] }
        if inGroup("BA", "BC") { return uncooked ? [] : [.breakfast, .snack] }
        if inGroup("BL") { return [.lunch, .snack] }
        if inGroup("BP", "BR") { return uncooked ? [] : [.snack] }
        if inGroup("BV") { return uncooked || has(sideWords) ? [] : mains }
        if inGroup("CA") { return uncooked ? [] : [.breakfast, .lunch] }
        if inGroup("CDH") { return [.snack] }
        if inGroup("C") { return mains }

        // Vegetables and fruit: most are fine raw; onions, garlic and the like are ingredients.
        if inGroup("DA", "DB") { return uncooked ? [] : mains }
        if inGroup("DI") { return [] }
        if inGroup("D") {
            let ingredient: Set<String> = ["garlic", "onion", "onions", "shallots", "chilli", "chillies", "ginger",
                                           "horseradish", "agar", "seaweed", "lemongrass"]
            if uncooked, has(ingredient) || has(["dried"]) { return [] }
            return mains
        }
        if inGroup("FC") { return has(["lemon", "lime"]) ? [] : [.breakfast] }
        if inGroup("F") { return has(["cooking", "lemons", "limes", "rhubarb"]) ? [] : [.breakfast, .lunch, .snack] }
        if inGroup("G") { return has(["ground", "flour", "milk", "cream", "paste"]) ? [] : [.breakfast, .snack] }

        // Fish and meat.
        if inGroup("J") { return uncooked ? [] : mains }
        if inGroup("M") {
            if uncooked || name.contains("fat only") || name.contains("skin, dry") || name.contains("skin, roast") {
                return []
            }
            return has(["bacon", "sausages"]) ? [.breakfast, .lunch, .eveningMeal] : mains
        }

        // Juice with breakfast; other drinks, alcohol, fats, sugar, spreads, sauces and herbs are not planned.
        if inGroup("PE") { return uncooked || has(["drink"]) ? [] : [.breakfast] }
        if inGroup("SEA", "SEC", "SN") { return [.snack] }
        if inGroup("WA") { return uncooked ? [] : mains }
        return []
    }
}
