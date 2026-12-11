import Foundation

/// D14 and E5: foods that must never be eaten. A hard exclusion everywhere (Planner, "What do I eat now?", hunt,
/// recipe check, label "may contain" warnings). Logging still works.
public struct NeverList: Sendable, Equatable {
    public enum Verdict: Sendable, Equatable {
        case allowed
        /// The food's name or ingredients contain this word from the list.
        case blocked(String)
        /// E5: while the list has entries, a food whose ingredients are unknown is not suggested or planned;
        /// logging it shows "Ingredients unknown: check for [item]".
        case ingredientsUnknown
    }

    public var words: [String]

    public init(_ words: [String] = []) {
        self.words = words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    public var isEmpty: Bool { words.isEmpty }

    public func verdict(for food: Food) -> Verdict {
        guard !words.isEmpty else { return .allowed }
        // Both names count: a new name never hides what the pack says, and one that holds a "never" word is blocked too.
        let names = [food.name, food.packName].compactMap { $0 }.joined(separator: " ")
        let text = CoFIDTable.fold(names + " " + food.ingredientsText)
        for word in words where Self.holds(text, word) {
            return .blocked(word)
        }
        return food.ingredientsKnown ? .allowed : .ingredientsUnknown
    }

    /// E5: does this text hold a word from the list? For a hunt idea, which has a name but no ingredients yet.
    public func blocks(_ text: String) -> Bool {
        let folded = CoFIDTable.fold(text)
        return words.contains { Self.holds(folded, $0) }
    }

    public func allows(_ food: Food) -> Bool {
        verdict(for: food) == .allowed
    }

    /// Cautious matching: any part of a word counts ("nut" also blocks nutmeg), and a plural on the list also finds
    /// the singular ("peanuts" finds "peanut butter"). Blocking too much is safer than too little.
    private static func holds(_ folded: String, _ word: String) -> Bool {
        stems(word).contains { folded.contains($0) }
    }

    /// "tomatoes" also finds "tomato", and "strawberries" finds "strawberry".
    static func stems(_ word: String) -> [String] {
        let folded = CoFIDTable.fold(word)
        guard folded.count > 3, folded.hasSuffix("s") else { return [folded] }
        var stems = [String(folded.dropLast())]
        if folded.hasSuffix("oes") { stems.append(String(folded.dropLast(2))) }
        if folded.hasSuffix("ies") { stems.append(folded.dropLast(3) + "y") }
        return stems
    }
}
