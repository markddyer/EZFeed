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

    /// The line's grams from a fixed measure, or nil when only the AI can estimate it ("1 large onion").
    public static func grams(_ line: IngredientLine) -> Double? {
        guard let unit = line.unit else { return herbGrams(line) }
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
