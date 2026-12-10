import Foundation

/// Build step 6: the food table's own words for everyday UK food words, for the owner's search and for typed meals
/// (N2, E40). CoFID writes "houmous", "yogurt", "cola" and "chick peas", and lists prosecco as a sparkling wine. Only
/// near foods are here; a dish the table lacks ("paella") stays "No match", so the owner sees it (E39).
/// A recipe's short list keeps its own swaps (`FoodQuery.swaps`), which the accuracy test checks.
public enum EverydayWords {
    static let swaps: [String: String] = [
        "hummus": "houmous", "humous": "houmous", "yoghurt": "yogurt", "yoghurts": "yogurt",
        "chickpea": "chick peas", "chickpeas": "chick peas",
        "coke": "cola", "pepsi": "cola", "fries": "potato chips", "fishfingers": "fish fingers",
        "icecream": "ice cream", "donut": "doughnuts", "donuts": "doughnuts", "hotdog": "frankfurter bun",
        "ramen": "noodles", "wrap": "tortilla wheat", "wraps": "tortilla wheat", "bap": "bread rolls",
        "baps": "bread rolls", "sourdough": "bread white", "focaccia": "bread ciabatta", "ryvita": "crispbread",
        "granola": "muesli crunchy", "marmite": "yeast extract", "vegemite": "yeast extract",
        "nutella": "chocolate nut spread", "lurpak": "butter spreadable", "pepperoni": "salami",
        "espresso": "coffee infusion", "americano": "coffee infusion", "ale": "beer",
        "prosecco": "wine sparkling", "champagne": "wine sparkling", "cava": "wine sparkling",
        "whisky": "spirits", "whiskey": "spirits", "vodka": "spirits", "gin": "spirits", "rum": "spirits",
        "brandy": "spirits", "tequila": "spirits",
        "satsuma": "oranges", "satsumas": "oranges", "clementine": "oranges", "clementines": "oranges",
        "tangerine": "oranges", "tangerines": "oranges",
        "veggies": "vegetables", "eggplant": "aubergine", "zucchini": "courgette", "arugula": "rocket",
        "cilantro": "coriander leaves", "scallion": "spring onions", "scallions": "spring onions",
        "spud": "potatoes", "spuds": "potatoes", "jacket": "old baked skin", "roasties": "potatoes roasted",
    ]

    /// The text with each everyday word as the table writes it; nil when it has none.
    static func swapped(_ text: String) -> String? {
        let words = CoFIDTable.words(CoFIDTable.fold(text)).map(String.init)
        guard words.contains(where: { swaps[$0] != nil }) else { return nil }
        return words.map { swaps[$0] ?? $0 }.joined(separator: " ")
    }

    /// The words to search the table for.
    public static func tableWords(_ text: String) -> String { swapped(text) ?? text }
}

public extension CoFIDTable {
    /// The owner's search with everyday words: the swapped words' foods first ("gin" is a spirit before it is ginger),
    /// then the words as typed. When both find nothing, one plural is taken off ("cashews").
    func everydaySearch(_ text: String, limit: Int = 30) -> [CoFIDFood] {
        var found = EverydayWords.swapped(text).map { search($0, limit: limit) } ?? []
        for food in search(text, limit: limit) where !found.contains(where: { $0.id == food.id }) { found.append(food) }
        if found.isEmpty {
            let single = Self.words(Self.fold(text)).map { word in
                word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : String(word)
            }
            found = search(single.joined(separator: " "), limit: limit)
        }
        return Array(found.prefix(limit))
    }
}
