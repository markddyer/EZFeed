import Foundation

/// N2: what a recipe line's short list looks for in the food table, and how well a food's name fits it.
///
/// Build step 4: the first accuracy test (ENG-T20, 9 Dec 2026) found that "every word must match" missed the main
/// foods: "lean minced beef" never found "Beef, mince, raw", and "sweet potatoes" filled the list with plain
/// potatoes. So a line's short list ranks names by how many of the line's words they hold. The owner's own search
/// (`CoFIDTable.search`) is unchanged.
public struct FoodQuery: Sendable, Equatable {
    /// One word of the line and the ways the food table may say it. Each way is a list of words that must all start
    /// a word of the name; each word has its spellings ("potatoes", "potato").
    public struct Term: Sendable, Equatable {
        public var word: String
        public var ways: [[[String]]]
        /// 2 for the food itself; 1 for what it comes in ("tuna in olive oil": olive and oil count 1); 0 for a
        /// describing word ("lean", "skinless"), which only breaks ties.
        public var weight: Int
    }

    public var terms: [Term]

    public init(_ foodWords: String) {
        var terms: [Term] = []
        var weight = 2
        for word in CoFIDTable.words(CoFIDTable.fold(foodWords)).map(String.init) {
            if Self.after.contains(word) { weight = 1 }
            guard !Self.joining.contains(word), word.count >= 2, word.contains(where: \.isLetter),
                  !terms.contains(where: { $0.word == word }) else {
                continue
            }
            let spellings = Self.spellings(word)
            var ways: [[[String]]] = [[spellings]]
            for spelling in spellings {
                for swap in Self.swaps[spelling] ?? [] { ways.append(swap.map { [$0] }) }
            }
            terms.append(Term(word: word, ways: ways, weight: Self.describing.contains(word) ? 0 : weight))
        }
        self.terms = terms
    }

    /// How well a food name (folded words) fits: the weights of the terms it holds, whether it holds the food itself
    /// (a weight-2 term), and which of its words were matched.
    public func fit(_ name: [Substring]) -> (score: Int, main: Bool, matched: Set<Int>) {
        var score = 0
        var main = false
        var matched = Set<Int>()
        for term in terms {
            for way in term.ways {
                var hits: [Int] = []
                for spellings in way {
                    guard let at = name.indices.first(where: { index in
                        !hits.contains(index) && spellings.contains { Self.close(name[index], $0) }
                    }) else { break }
                    hits.append(at)
                }
                guard hits.count == way.count else { continue }
                score += term.weight
                if term.weight == 2 { main = true }
                matched.formUnion(hits)
                break
            }
        }
        return (score, main, matched)
    }

    /// A name word fits a spelling when it starts with it and adds at most an ending ("onion": "onions"; "mince":
    /// "minced"), never another word ("mince" is not "mincemeat"; "butter" is not "buttermilk").
    static func close(_ nameWord: Substring, _ spelling: String) -> Bool {
        nameWord.hasPrefix(spelling) && nameWord.count - spelling.count <= 3
    }

    /// Words that join or point, never a food.
    static let joining: Set<String> = [
        "in", "and", "or", "with", "each", "some", "into", "from", "on", "if", "you", "like", "we", "used", "is",
        "fine", "your", "any", "eg", "such", "as", "a", "an", "the", "of", "to", "for", "use", "prefer", "can",
    ]
    /// After these words the line names what the food comes in ("tuna in olive oil", "beans with chilli").
    static let after: Set<String> = ["in", "with"]
    /// Words that describe the food, never name it ("500 g lean chicken mince, 5% fat").
    static let describing: Set<String> = [
        "lean", "fat", "reduced", "free", "range", "skinless", "boneless", "slower", "reared", "outdoor", "organic",
        "british", "hot", "cold", "ripe", "mature", "strong", "mild", "mixed", "quality", "best", "thin", "fine",
        "coarse", "ready",
    ]

    /// Build step 4's word swaps: the food table's own words for common recipe words. CoFID has no raw "chicken
    /// breast" or "thigh" (its raw cuts are "light meat" and "dark meat"), no passata or "mixed berries", writes
    /// "chick peas" and "yogurt", and lists pasta shapes as pasta.
    static let swaps: [String: [[String]]] = {
        var swaps: [String: [[String]]] = [
            "chickpea": [["chick", "pea"]],
            "breast": [["light", "meat"]],
            "thigh": [["dark", "meat"]],
            "drumstick": [["dark", "meat"]],
            "yoghurt": [["yogurt"]],
            "passata": [["tomatoes", "canned"]],
            "berry": [["blueberries"], ["raspberries"], ["strawberries"], ["blackberries"]],
        ]
        for shape in ["rigatoni", "penne", "fusilli", "farfalle", "conchiglie", "orzo", "linguine", "tagliatelle",
                      "pappardelle", "fettuccine", "macaroni", "spaghetti"] {
            swaps[shape] = [["pasta"]]
        }
        return swaps
    }()

    /// A word's plain spellings: plurals and "-ed" ("chillies": chilli; "potatoes": potato; "minced": mince).
    static func spellings(_ word: String) -> [String] {
        var out = [word]
        func add(_ cut: Int, _ end: String = "") {
            let stem = String(word.dropLast(cut)) + end
            if stem.count >= 3, !out.contains(stem) { out.append(stem) }
        }
        if word.hasSuffix("ies") { add(3, "y"); add(2) }
        if word.hasSuffix("oes") || word.hasSuffix("shes") || word.hasSuffix("ches") { add(2) }
        if word.hasSuffix("s"), !word.hasSuffix("ss") { add(1) }
        if word.hasSuffix("ed") { add(1); add(2) }
        return out
    }
}

public extension CoFIDTable {
    /// N2, E55: a recipe line's best foods. Each name must hold the food itself. Order: more of the line's words;
    /// a name whose first part is only the food ("Carrots, old, raw" before "Carrot juice"), then one that starts
    /// with it ("Butter, salted" before "Cocoa butter"); a plain food before a dish ("homemade", "takeaway"); the
    /// line's state (no state word means raw, E55); then plainer names.
    func ranked(_ query: FoodQuery, state: WeightState? = nil, limit: Int = 8) -> [CoFIDFood] {
        guard !query.terms.isEmpty else { return [] }
        let lineState = state ?? .raw
        var hits: [(score: Int, starts: Int, plain: Int, state: Int, extra: Int, length: Int, position: Int)] = []
        for position in foods.indices {
            let words = nameWords[position]
            let fit = query.fit(words)
            // Breast milk is in the table but never in a recipe.
            guard fit.main, !words.contains("human") else { continue }
            let dish = words.contains { $0 == "homemade" || $0 == "takeaway" || $0 == "away" }
            let firstPart = 0..<firstPartCounts[position]
            let starts = firstPart.allSatisfy(fit.matched.contains) ? 2 : fit.matched.contains(0) ? 1 : 0
            hits.append((fit.score, starts, dish ? 0 : 1,
                         Self.stateFit(lineState, words: words, name: foods[position].name),
                         words.count - fit.matched.count, foldedNames[position].count, position))
        }
        hits.sort { first, second in
            if first.score != second.score { return first.score > second.score }
            return (second.starts, second.plain, second.state, first.extra, first.length, first.position)
                < (first.starts, first.plain, first.state, second.extra, second.length, second.position)
        }
        return hits.prefix(limit).map { foods[$0.position] }
    }

    /// E55: 2 when the food's figures are in the line's state, 1 when the yield table can convert them (a tin as
    /// bought to a drained canned food), 0 otherwise. Fresh pasta is not dry pasta.
    private static func stateFit(_ line: WeightState, words: [Substring], name: String) -> Int {
        let food = Yields.state(ofFoodNamed: name)
        if food == line { return line == .dry && words.contains("fresh") ? 1 : 2 }
        return Yields.matches(line, food) || (line == .asBought && food == .drained) ? 1 : 0
    }
}
