import Foundation

/// N14: which shopping lines a fridge photo shows. A wrong tick means a food is not bought, so a line matches only when
/// it is the same food, or when its words and the seen food's words say the same thing ("Onions" and "onion", but not
/// "Red onion" and "onions", and not "Chopped tomatoes" and "tomatoes").
public enum ShoppingMatch {
    /// One food the photo shows: the plain name the AI gave it, and the food it was matched to (if any).
    public struct Seen: Sendable, Equatable {
        public var name: String
        public var food: FoodRef?

        public init(name: String, food: FoodRef?) {
            self.name = name
            self.food = food
        }
    }

    public static func seen(_ lines: [ShoppingItem], in foods: [Seen]) -> [ShoppingItem] {
        let keys = Set(foods.compactMap(\.food).map(ShoppingList.key))
        return lines.filter { line in
            keys.contains(line.id) || foods.contains { says(line.name, $0.name) && says($0.name, line.name) }
        }
    }

    /// Every naming word of `query` is in `name`. Describing words ("ripe", "free range") do not count.
    private static func says(_ query: String, _ name: String) -> Bool {
        let wanted = FoodQuery(query).terms.filter { !FoodQuery.describing.contains($0.word) }
        guard !wanted.isEmpty else { return false }
        let words = CoFIDTable.words(CoFIDTable.fold(name))
        return wanted.allSatisfy { term in
            // Only the word's own spellings: the recipe swaps ("natural" for "plain") are too loose for a tick.
            words.contains { word in FoodQuery.spellings(term.word).contains { FoodQuery.close(word, $0) } }
        }
    }
}
