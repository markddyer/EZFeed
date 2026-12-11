import Foundation

/// Owner, 11 December 2026: foods the owner is "not keen on". Softer than the "never" list (D14): the weekly hunt leaves
/// out a recipe only when one is a main ingredient, and nothing else in the app changes.
public struct DislikeList: Sendable, Equatable {
    public var words: [String]

    public init(_ words: [String] = []) {
        self.words = words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Does one of these texts name a food on the list? Whole words, one or many: "aubergines" finds "aubergine", and
    /// "peas" never finds "chickpeas" (the "never" list is cautious and would).
    public func names(_ texts: [String]) -> Bool {
        let lists = texts.map(Self.singulars)
        return words.map(Self.singulars).contains { wanted in
            !wanted.isEmpty && lists.contains { list in
                list.indices.contains { list[$0...].starts(with: wanted) }
            }
        }
    }

    /// Is a food on the list a main ingredient in these lines from the recipe's own page? The hunt's list of main
    /// ingredients can miss one; the page's cannot. "2 tbsp olive oil" is not olives, and "500 ml chicken stock" is not
    /// chicken.
    public func isMain(in lines: [String], servings: Double?) -> Bool {
        let wanted = words.map(Self.singulars).filter { !$0.isEmpty }
        return lines.contains { line in
            let list = Self.singulars(line)
            let named = wanted.contains { food in
                list.indices.contains { start in
                    let rest = list[start...]
                    guard rest.starts(with: food) else { return false }
                    return !(rest.dropFirst(food.count).first.map(Self.madeFrom.contains) ?? false)
                }
            }
            return named && Self.isMainAmount(line, servings: servings)
        }
    }

    /// A word after the food that makes it something else.
    private static let madeFrom: Set<String> = [
        "oil", "stock", "broth", "bouillon", "cube", "gravy", "vinegar", "powder", "granule", "extract", "essence",
        "seasoning",
    ]
    /// A line with no amount and one of these words is seasoning ("salt and pepper, to taste").
    private static let seasoning: Set<String> = [
        "taste", "season", "seasoning", "salt", "ground", "pinch", "dash", "splash", "drizzle", "sprinkle", "spray",
        "sprig",
    ]
    /// Grams for each serving from which an ingredient is a main one: 3 garlic cloves for 4 people is not, 1 onion is.
    static let mainGrams = 10.0

    /// Cautious: an amount the app cannot work out counts as a main one. Servings not given: 2.
    public static func isMainAmount(_ text: String, servings: Double?) -> Bool {
        // N2: a line only for serving is not part of the recipe.
        guard !IngredientLine.isToServe(text) else { return false }
        let line = IngredientLine.parse(text)
        let grams: Double? = switch line.unit {
        case .pinch: 0
        // A spoon of a food with no fixed weight: as heavy as water, which is more than most.
        case .tsp: Measures.grams(line) ?? line.amount.map { $0 * Measures.teaspoonML }
        case .tbsp: Measures.grams(line) ?? line.amount.map { $0 * Measures.tablespoonML }
        default: Measures.grams(line)
        }
        if let grams { return grams / max(servings ?? 2, 1) >= mainGrams }
        if line.amount != nil || text.contains(where: \.isNumber) { return true }
        return Set(singulars(text)).isDisjoint(with: seasoning)
    }

    private static func singulars(_ text: String) -> [String] {
        CoFIDTable.words(CoFIDTable.fold(text)).map { singular(String($0)) }
    }

    /// Only for comparing two words made the same way: "potatoes" -> "potato", "berries" -> "berry".
    static func singular(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
        if word.hasSuffix("ies") { return word.dropLast(3) + "y" }
        if ["oes", "ches", "shes", "xes", "sses"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }
}
