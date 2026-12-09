import Foundation

/// N2 (owner's choice C, 9 Dec 2026): salt that only the method names with an amount ("stir in your oats with a
/// pinch of salt") is added as one extra line, so the recipe's salt counts it. Only pinches: a teaspoon in a method
/// is often for cooking water, which is poured away.
public enum MethodSalt {
    /// Marks the added line, so the owner sees where it came from.
    public static let note = "(in the method)"

    /// The extra line ("Pinch of salt (in the method)"), or nil when an ingredient line already names salt or the
    /// method names no pinch of salt. The first pinch named counts.
    public static func line(method: [String], ingredients: [String]) -> String? {
        guard !ingredients.contains(where: { words(in: $0).contains("salt") }) else { return nil }
        for step in method {
            let stepWords = words(in: IngredientLine.normalise(step))
            for (index, word) in stepWords.enumerated() where word == "salt" {
                // Back over "of" and kinds of salt to the measure: "a pinch of sea salt".
                var at = index - 1
                let kinds = ["of", "sea", "fine", "flaky", "table", "rock", "kosher"]
                while at >= 0, kinds.contains(stepWords[at]) { at -= 1 }
                guard at >= 0, IngredientLine.unit(stepWords[at]) == .pinch else { continue }
                let count = at > 0 ? IngredientLine.number(stepWords[at - 1]) ?? 1 : 1
                if count == 1 { return "Pinch of salt \(note)" }
                let shown = count == count.rounded() ? String(Int(count)) : String(count)
                return "\(shown) pinches of salt \(note)"
            }
        }
        return nil
    }

    /// Lower-case words, without punctuation ("salt." is "salt"); numbers keep their decimal point.
    private static func words(in text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "." }
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty }
    }
}
