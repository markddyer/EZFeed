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
        /// 2 for the food itself; 1 for what it comes in ("tuna in olive oil": olive and oil count 1) and for a
        /// describing word ("lean" puts "Beef, mince, raw, extra lean" first). Only a weight-2 word names the food.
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
            terms.append(Term(word: word, ways: ways, weight: Self.describing.contains(word) ? 1 : weight))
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

    /// A name word fits a spelling when it is the same word or adds a plural or "-ed" ending ("onion": "onions";
    /// "mince": "minced"; "berry": "berries"), never another word ("mince" is not "mincemeat"; "nut" is not
    /// "nutmeg").
    static func close(_ nameWord: Substring, _ spelling: String) -> Bool {
        guard nameWord.hasPrefix(spelling) else {
            return spelling.hasSuffix("y") && String(nameWord) == String(spelling.dropLast()) + "ies"
        }
        return ["", "s", "es", "d", "ed"].contains(String(nameWord.dropFirst(spelling.count)))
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
        "coarse", "ready", "natural",
        // "Thai green curry paste" is a curry paste, not Thai rice (owner's choice C, 9 Dec 2026).
        "thai",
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
            // CoFID has peanut butter and almonds, but no "nut butter" or almond butter.
            "nut": [["peanut"], ["almonds"]],
            "berry": [["blueberries"], ["raspberries"], ["strawberries"], ["blackberries"]],
            // UK labels say "natural yogurt"; CoFID says "plain".
            "natural": [["plain"]],
            // Owner's choice C (9 Dec 2026), Thai recipes: the nearest food in the table. USDA writes "lemon grass";
            // galangal is a ginger; palm sugar is an unrefined brown sugar; baby corn is CoFID's baby sweetcorn.
            "lemongrass": [["lemon", "grass"]],
            "galangal": [["ginger"]],
            "palm": [["brown"]],
            "corn": [["sweetcorn"]],
        ]
        // Third accuracy test (9 Dec 2026): CoFID's "Spirits, 40% volume" is any 40% spirit.
        for spirit in ["brandy", "cognac", "whisky", "whiskey", "rum", "vodka", "gin"] { swaps[spirit] = [["spirits"]] }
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
    /// N2, E55: a recipe line's best foods. Each name must hold the food itself. Order: a plain food before a dish
    /// ("homemade", "takeaway"); more of the line's words; the line's state (no state word means raw, E55; a tin
    /// finds "canned, drained"); a name whose first part is only the food ("Carrots, old, raw" before "Carrot
    /// juice"), then one that starts with it ("Butter, salted" before "Cocoa butter"); then plainer names.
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
        // Owner's choice A (9 Dec 2026): "lean" means a lean food ("lean beef mince" is CoFID's extra lean, as UK
        // shops' 5% fat mince), so when lean foods fit, the others leave the list and the AI cannot pick them.
        if query.terms.contains(where: { $0.word == "lean" }),
           hits.contains(where: { nameWords[$0.position].contains("lean") }) {
            hits.removeAll { !nameWords[$0.position].contains("lean") }
        }
        hits.sort { first, second in
            if first.plain != second.plain { return first.plain > second.plain }
            if first.score != second.score { return first.score > second.score }
            return (second.state, second.starts, first.extra, first.length, first.position)
                < (first.state, first.starts, second.extra, second.length, second.position)
        }
        var list = hits.prefix(limit).map { foods[$0.position] }
        // Plain words with a UK default ("125ml milk", "2 tbsp natural yoghurt") put the default first.
        let key = query.terms.map { $0.word == "yoghurt" ? "yogurt" : $0.word }.joined(separator: " ")
        if let name = Self.ukDefaults[key], let food = foods.first(where: { $0.name == name }) {
            list.removeAll { $0.name == name }
            list = Array(([food] + list).prefix(limit))
        }
        return list
    }

    /// N2, accuracy tests 2 and 3 (9 Dec 2026): plain milk in a UK recipe is semi-skimmed, the milk most bought;
    /// natural or plain yogurt is whole milk yogurt (the low-fat kind says so).
    static let ukDefaults = [
        "milk": "Milk, semi-skimmed, pasteurised, average",
        "yogurt": "Yogurt, whole milk, plain", "natural yogurt": "Yogurt, whole milk, plain",
        "plain yogurt": "Yogurt, whole milk, plain",
    ]

    /// E55: 2 when the food's figures are in the line's state (a tin as bought fits a canned food, drained or
    /// not), 1 when the yield table can convert them, 0 otherwise. Fresh pasta is not dry pasta.
    private static func stateFit(_ line: WeightState, words: [Substring], name: String) -> Int {
        let food = Yields.state(ofFoodNamed: name)
        if food == line { return line == .dry && words.contains("fresh") ? 1 : 2 }
        if line == .asBought, food == .drained, words.contains("canned") { return 2 }
        return Yields.matches(line, food) ? 1 : 0
    }
}
