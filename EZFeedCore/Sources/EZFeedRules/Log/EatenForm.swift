import Foundation

/// Type it and the fridge photo name food as it is eaten ("chicken breast", "rice"), so a raw or dry food that people
/// always cook (meat, fish, eggs, potatoes, pulses, pasta, rice, flour) goes after its cooked forms in a short list.
public enum EatenForm {
    /// The same foods, with the ones nobody eats as they are at the end. The order within each part is kept.
    public static func eatenFirst(_ foods: [Food]) -> [Food] {
        foods.filter { !needsCooking($0) } + foods.filter(needsCooking)
    }

    public static func needsCooking(_ food: Food) -> Bool {
        guard case .cofid = food.id else { return false }
        let words = Set(CoFIDTable.words(CoFIDTable.fold(food.ruleName)).map(String.init))
        let uncooked = words.contains("raw") || words.contains("uncooked")
            || (!words.isDisjoint(with: ["dried", "dry", "flour"])
                && words.isDisjoint(with: ["boiled", "cooked", "served", "roasted", "grilled", "baked"]))
        guard uncooked else { return false }
        // Cereals, eggs, potatoes, pulses, fish and meat. Fruit, salad and nuts are eaten raw.
        return ["A", "C", "DA", "DB", "J", "M"].contains { food.group.hasPrefix($0) }
    }
}
