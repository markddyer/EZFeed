import EZFeedRules
import Foundation

/// One item of a read meal, as the owner sees it before "Log all" (E39). Stored with a waiting meal until it is logged.
public struct MealItem: Sendable, Hashable, Identifiable, Codable {
    public var id: UUID
    /// The owner's words it came from ("a bowl of my chilli").
    public var words: String
    /// The plain food name the AI gave it.
    public var name: String
    /// `FoodRef.choiceID`; nil means "none": the owner picks a food or removes the item, as with a recipe's missing
    /// line.
    public var foodID: String?
    /// nil means unclear (CEO-8 (3)): the owner sets it.
    public var grams: Double?
    /// The short list the AI picked from, for the owner's own choice.
    public var choices: [String]

    public init(id: UUID = UUID(), words: String, name: String, foodID: String?, grams: Double?, choices: [String]) {
        self.id = id
        self.words = words
        self.name = name
        self.foodID = foodID
        self.grams = grams
        self.choices = choices
    }
}

/// Type it (N2): the phone's part between the two requests, and the items the owner confirms. The requests themselves
/// are `TypedWordsRequest` (split the words) and `FoodPickRequest` (pick one food for each item, or "none").
public enum TypedMeal {
    public static let limit = 8
    static let ownLimit = 3

    /// E40: the owner's own foods first (packets, own foods, recipe portions), then the UK food table. Foods nobody eats
    /// raw go after their cooked forms.
    public static func shortlist(for item: CheckedTypedItem, own: [Food], table: CoFIDTable?) -> [Food] {
        var found: [Food] = []
        func add(_ foods: [Food], upTo most: Int) {
            for food in foods where found.count < most && !found.contains(where: { $0.id == food.id }) {
                found.append(food)
            }
        }
        add(mine(item, own), upTo: ownLimit)
        guard let table else { return found }
        let whole = EatenForm.eatenFirst(table.everydaySearch(item.name, limit: 40).map(\.asFood))
        let query = FoodQuery(EverydayWords.tableWords(item.name))
        let close = EatenForm.eatenFirst(table.ranked(query, state: .cooked, limit: 20).map(\.asFood))
        // At most half from the exact words, so a near name ("Tuna, canned in brine") is there too.
        add(whole, upTo: found.count + (limit - found.count + 1) / 2)
        add(close, upTo: limit)
        add(whole, upTo: limit)
        return found
    }

    /// The owner's own foods whose names hold the item's main word, the best fit first. The typed words count too: the
    /// AI's plain name can lose the owner's own word for a food.
    private static func mine(_ item: CheckedTypedItem, _ own: [Food]) -> [Food] {
        let queries = [FoodQuery(item.name), FoodQuery(item.words)].map { query in
            var query = query
            query.terms.removeAll { notAFood.contains($0.word) }
            return query
        }
        let scored: [(food: Food, score: Int, extra: Int)] = own.compactMap { food in
            let words = fold([food.name, food.packName].compactMap { $0 }.joined(separator: " "))
                .split { !$0.isLetter && !$0.isNumber }
            let fits = queries.map { $0.fit(words) }.filter(\.main)
            guard let best = fits.max(by: { $0.score < $1.score }) else { return nil }
            return (food, best.score, words.count - best.matched.count)
        }
        return scored.sorted { ($1.score, $0.extra, $0.food.name) < ($0.score, $1.extra, $1.food.name) }.map(\.food)
    }

    /// Words that say how a food is, never which food it is: "apples, raw" must not bring the owner's raw carrots.
    private static let notAFood: Set<String> = [
        "raw", "cooked", "boiled", "baked", "fried", "grilled", "roast", "roasted", "steamed", "stewed", "poached",
        "toasted", "canned", "tinned", "dried", "frozen", "fresh", "chilled", "drained", "plain", "whole", "average",
        "style", "type", "retail", "homemade", "old", "new", "white", "brown", "red", "green", "black", "flesh", "skin",
        "only", "unsalted", "salted", "sliced", "chopped", "my", "our", "bowl", "plate", "cup", "glass", "mug", "slice",
        "slices", "piece", "pieces", "portion", "tin", "can", "pot", "packet", "bag", "bar", "handful", "spoon", "half",
        "one", "two", "three", "four", "some", "bit", "small", "large", "big",
    ]

    /// The second request. Each item shows its typed words beside its plain name, and a recipe says whose it is.
    public static func pickRequest(_ items: [CheckedTypedItem], _ lists: [[Food]]) -> FoodPickRequest {
        FoodPickRequest(items: zip(items, lists).map { item, list in
            let same = fold(item.words) == fold(item.name) || item.words.isEmpty
            return FoodPickRequest.Item(name: same ? item.name : "\(item.name) (typed: \(item.words))",
                                        choices: list.map { AIChoice(id: $0.id.choiceID, name: choiceName($0)) })
        })
    }

    private static func choiceName(_ food: Food) -> String {
        if case .recipe = food.id { return food.name + " (own recipe)" }
        return food.name
    }

    /// What the owner confirms: every item, also the ones with no food (E39).
    public static func items(_ items: [CheckedTypedItem], lists: [[Food]], picks: [CheckedPick]) -> [MealItem] {
        items.indices.map { index in
            let item = items[index], list = lists[index]
            let food = picks[index].choiceID.flatMap { id in list.first { $0.id.choiceID == id } }
            return MealItem(words: item.words, name: item.name, foodID: food?.id.choiceID,
                            grams: food.map { grams(item, $0) } ?? item.grams, choices: list.map(\.id.choiceID))
        }
    }

    /// N8: the AI's usual amount. E40: an own recipe, packet or food counts as one of its portions, unless the owner
    /// typed an amount ("half a bar", "200 g of my chilli").
    static func grams(_ item: CheckedTypedItem, _ food: Food) -> Double? {
        if case .cofid = food.id { return item.grams }
        guard let portion = food.portionGrams, portion > 0, !saysAmount(item.words) else { return item.grams }
        return portion
    }

    static func saysAmount(_ words: String) -> Bool {
        let amounts: Set<String> = ["half", "quarter", "third", "two", "three", "four", "five", "six", "couple", "few",
                                    "double", "small", "large", "big", "little", "bit", "some"]
        let folded = fold(words)
        return folded.contains(where: { $0.isNumber || "½¼¾⅓⅔".contains($0) })
            || !amounts.isDisjoint(with: folded.split { !$0.isLetter }.map(String.init))
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_GB"))
    }
}
