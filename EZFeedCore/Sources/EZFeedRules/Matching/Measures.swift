import Foundation

/// N2, E37: fixed measures bundled in the app. A line in one of these gets its grams on the phone; any other line
/// gets the AI's estimate, shown on the line like any other weight.
public enum Measures {
    public static let teaspoonML = 5.0
    public static let tablespoonML = 15.0
    /// N2: a standard tin.
    public static let tinGrams = 400.0

    /// E37: grams in one level tablespoon of common spoon foods (a teaspoon is a third).
    /// Salt: NHS, a level teaspoon is 6 g.
    public static let spoonGrams: [(word: String, grams: Double)] = [
        ("oil", 14), ("butter", 14), ("flour", 8), ("sugar", 13), ("honey", 21), ("salt", 18),
    ]
    /// N2 (owner's choice C, 9 Dec 2026): a pinch of salt is a sixteenth of a level teaspoon (6 g, NHS). Only salt:
    /// a pinch of a spice is negligible or the AI's estimate.
    public static let saltPinchGrams = 6.0 / 16

    /// Grams per millilitre for the few liquids measured by volume that are not close to water.
    static let density: [(word: String, gramsPerML: Double)] = [("oil", 0.92), ("honey", 1.4)]

    /// N2 (owner's choice A, 9 Dec 2026): vague amounts of fresh herbs, so the same line always gives the same
    /// figure. UK herb packs are about 30 g. Longer phrases first.
    public static let herbAmounts: [(words: [String], grams: Double)] = [
        (["large", "handful"], 20), (["small", "bunch"], 15), (["large", "bunch"], 45), (["handful"], 10),
        (["bunch"], 30),
    ]
    static let freshHerbs: Set<String> = [
        "parsley", "coriander", "basil", "mint", "dill", "chives", "rosemary", "thyme", "tarragon", "sage", "oregano",
        "chervil", "herbs",
    ]

    /// N2 (owner's choice A, 9 Dec 2026, after the seventh accuracy test guessed 2 sweet potatoes at 400 g and the
    /// four before at 500 g): one typical whole item, as bought, so the same line always gives the same figure. Only
    /// items with a published weight (December 2026):
    /// - sweet potato 250 g: the middle of three UK shops' loose sweet potatoes (Tesco about 250 g, priced £0.75 at
    ///   £3.00 a kg; Waitrose "typical weight 294g"; M&S "typically 150 g");
    /// - pepper 160 g: British Dietetic Association, half a pepper is an 80 g portion;
    /// - garlic clove 3 g: USDA SR Legacy and FSANZ AUSNUT 2023 measures both give 3 g.
    /// Onions, carrots and parsnips stay the AI's estimate: no UK weight found, and the AI gave the same figure in
    /// every test.
    public static let wholeItems: [(name: String, grams: Double)] = [
        ("sweet potato", 250), ("pepper", 160), ("garlic clove", 3),
    ]
    /// A size other than medium is the AI's estimate ("1 large sweet potato").
    static let otherSizes: Set<String> = [
        "small", "large", "big", "extra", "giant", "jumbo", "fat", "baby", "mini", "huge", "little",
    ]
    /// Pepper words that mean the spice, a chilli or a jar, never a fresh sweet pepper.
    static let notFreshPepper: Set<String> = [
        "black", "white", "ground", "cayenne", "flakes", "flake", "powder", "chilli", "chillies", "chili", "chilies",
        "jalapeno", "jalapeño", "roasted", "jar", "jarred", "pickled", "peppadew", "piquante", "sauce", "dried",
        "frozen", "peppercorns", "peppercorn",
    ]

    /// The line's grams from a fixed measure, or nil when only the AI can estimate it ("1 large onion").
    public static func grams(_ line: IngredientLine) -> Double? {
        guard let unit = line.unit else { return herbGrams(line) ?? wholeGrams(line) }
        let words = Set(line.foodWords.lowercased().split { !$0.isLetter }.map(String.init))
        switch unit {
        case .g: return line.amount
        case .kg: return line.amount.map { $0 * 1_000 }
        case .oz: return line.amount.map { $0 * 28.35 }
        case .lb: return line.amount.map { $0 * 453.6 }
        case .ml, .l:
            guard let amount = line.amount else { return nil }
            let ml = unit == .l ? amount * 1_000 : amount
            let perML = density.first { words.contains($0.word) }?.gramsPerML ?? 1
            return ml * perML
        case .tsp, .tbsp:
            guard let amount = line.amount, let spoon = spoonGrams.first(where: { words.contains($0.word) }) else {
                return nil
            }
            return amount * spoon.grams / (unit == .tsp ? 3 : 1)
        case .tin:
            return (line.amount ?? 1) * tinGrams
        case .pinch:
            return words.contains("salt") ? (line.amount ?? 1) * saltPinchGrams : nil
        }
    }

    /// "2 sweet potatoes": 500 g. A count with no unit, of a whole item in `wholeItems`, at medium size; never when
    /// the line gives its own weight ("2 sweet potatoes (about 600g)": the AI reads the 600 g).
    static func wholeGrams(_ line: IngredientLine) -> Double? {
        guard let count = line.amount, count > 0 else { return nil }
        let text = line.text.lowercased()
        let words = text.split { !$0.isLetter }.map(String.init)
        guard !words.contains(where: otherSizes.contains),
              text.range(of: #"\d\s*(g|kg|gram|grams|oz|lb)\b"#, options: .regularExpression) == nil
        else { return nil }
        let has = { (word: String) in words.contains(word) || words.contains(word + "s") || words.contains(word + "es") }
        let item: String?
        if words.indices.contains(where: { words[$0] == "sweet" && words.indices.contains($0 + 1)
            && ["potato", "potatoes"].contains(words[$0 + 1]) }) {
            item = "sweet potato"
        } else if has("pepper"), !words.contains(where: notFreshPepper.contains),
                  words.contains(where: ["red", "green", "yellow", "orange", "bell", "sweet"].contains) {
            item = "pepper"
        } else if words.contains("garlic"), has("clove"),
                  !words.contains(where: ["paste", "powder", "granules", "puree", "purée", "black", "wild", "head",
                                          "heads", "bulb", "bulbs"].contains) {
            item = "garlic clove"
        } else {
            item = nil
        }
        return item.flatMap { name in wholeItems.first { $0.name == name }.map { count * $0.grams } }
    }

    /// "large handful chopped parsley": 20 g. Never for dried herbs, and never when the line gives its own weight
    /// ("½ a bunch of rosemary (10g)": the AI reads the 10 g).
    static func herbGrams(_ line: IngredientLine) -> Double? {
        let text = line.text.lowercased()
        let words = text.split { !$0.isLetter }.map { String($0) }
        guard words.contains(where: freshHerbs.contains), !words.contains("dried"),
              text.range(of: #"\d\s*(g|kg|gram|grams)\b"#, options: .regularExpression) == nil
        else { return nil }
        // "handfuls" and "bunches" are the same measure.
        let singular = words.map { $0 == "handfuls" ? "handful" : $0 == "bunches" ? "bunch" : $0 }
        for amount in herbAmounts {
            let found = singular.indices.contains { Array(singular[$0...].prefix(amount.words.count)) == amount.words }
            if found { return (line.amount ?? 1) * amount.grams }
        }
        return nil
    }
}
