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
        for word in words where text.contains(Self.stem(word)) {
            return .blocked(word)
        }
        return food.ingredientsKnown ? .allowed : .ingredientsUnknown
    }

    public func allows(_ food: Food) -> Bool {
        verdict(for: food) == .allowed
    }

    /// Cautious matching: any part of a word counts ("nut" also blocks nutmeg), and a plural on the list also finds
    /// the singular ("peanuts" finds "peanut butter"). Blocking too much is safer than too little.
    static func stem(_ word: String) -> String {
        let folded = CoFIDTable.fold(word)
        if folded.count > 3, folded.hasSuffix("s") { return String(folded.dropLast()) }
        return folded
    }
}
