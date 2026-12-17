import Foundation

/// E55: what a weight is a weight of. A line's grams and its food's figures must be in the same state, or a short
/// yield table converts them ("200 g basmati rice" is dry rice; CoFID's boiled rice is 2.5 times heavier).
public enum WeightState: String, Sendable, Codable, CaseIterable {
    /// Whole, as bought: with skin, stones or a tin's liquid.
    case asBought
    case raw
    /// Uncooked dried goods: rice, pasta, lentils.
    case dry
    case cooked
    case drained
    /// Peeled or trimmed, or eaten with its skin ("no need to peel"): all of the weight is eaten.
    case ediblePart
}

/// DR-36 (R4): why a counted weight differs from the line's own weight, in one word: "246 g drained".
public enum CountedAs: String, Sendable, Equatable, CaseIterable {
    case drained, peeled, trimmed, cooked, dry, cube
}

public enum Yields {
    /// E55: cooked weight from 1 g of the dry food. Build step 4's figures (rice from E55; pasta, couscous and
    /// pulses from usual cooking yields).
    public static let dryGoods: [String: Double] = [
        "rice": 2.5, "pasta": 2.4, "spaghetti": 2.4, "penne": 2.4, "fusilli": 2.4, "macaroni": 2.4, "noodles": 2.4,
        "tagliatelle": 2.4, "linguine": 2.4, "couscous": 2.5, "lentils": 2.5, "chickpeas": 2.5, "beans": 2.5,
        "quinoa": 2.5, "rigatoni": 2.4, "farfalle": 2.4, "conchiglie": 2.4, "orzo": 2.4, "pappardelle": 2.4,
        "fettuccine": 2.4,
    ]

    /// Beans that are a fresh vegetable, not a dried pulse. Accuracy test, 14 December 2026: "100g green beans" with
    /// the food "Beans, green, boiled" was counted as 250 g.
    static let freshBeans: Set<String> = ["green", "runner", "french", "broad", "fine", "string", "dwarf", "flat",
                                          "edamame", "sprouts", "beansprouts", "baked"]

    /// E55: the cooked weight from 1 g of a dried food named in these words; nil for any other food. Never for fresh
    /// beans, and never for a food called fresh ("fresh egg noodles").
    public static func dryYield(_ names: Set<String>) -> Double? {
        guard !names.contains("fresh") else { return nil }
        if names.contains("beans"), !names.isDisjoint(with: freshBeans) { return nil }
        return dryGoods.filter { names.contains($0.key) }.min { $0.key < $1.key }?.value
    }

    /// E55: a tin's drained weight, as a share of the tin (beans, pulses and vegetables in water).
    public static let drainedShare = 0.6
    /// Tins that drain to more than beans do (second accuracy test, 9 Dec 2026: a 160 g tin of tuna gives about
    /// 112 g; a 330 g tin of sweetcorn about 260 g).
    public static let drainedShares: [String: Double] = ["tuna": 0.7, "sweetcorn": 0.8]
    /// E55, build step 4: made-up stock counts as its cube or powder, 10 g a litre (the water adds nothing).
    public static let stockCubePerLitre = 10.0

    /// A liquid amount of stock ("1 l vegetable stock") matched to a dry stock cube food: the cube's grams.
    public static func stockCubeGrams(line: IngredientLine, stated: Double, foodName: String) -> Double? {
        let food = CoFIDTable.fold(foodName)
        guard food.hasPrefix("stock cubes"), !food.contains("made up"), line.unit == .ml || line.unit == .l,
              !CoFIDTable.words(CoFIDTable.fold(line.foodWords)).contains(where: { $0.hasPrefix("cube") })
        else { return nil }
        return stated / 1000 * stockCubePerLitre
    }

    /// Foods usually bought in tins of water, so "as bought" means a tin with its liquid.
    static let tinnedGoods = ["beans", "chickpeas", "lentils", "sweetcorn", "peas"]

    /// The edible share of foods often stated whole ("1 large onion"). Build step 4's figures, kept short on
    /// purpose; any other food counts whole.
    public static let edibleShare: [String: Double] = [
        "onion": 0.9, "onions": 0.9, "garlic": 0.9, "carrot": 0.9, "carrots": 0.9, "potato": 0.85, "potatoes": 0.85,
        "banana": 0.65, "bananas": 0.65, "avocado": 0.7, "avocados": 0.7, "apple": 0.9, "apples": 0.9,
        "pepper": 0.85, "peppers": 0.85, "squash": 0.75, "mango": 0.7, "pineapple": 0.55, "leek": 0.8, "leeks": 0.8,
    ]

    /// The state a CoFID food's figures are for, read from its name ("Rice, white, basmati, boiled" is cooked;
    /// "Rice, white, basmati, raw" is dry, because CoFID calls uncooked rice raw).
    public static func state(ofFoodNamed name: String) -> WeightState {
        let words = Set(CoFIDTable.fold(name).split { !$0.isLetter }.map(String.init))
        if words.contains("drained") { return .drained }
        let cookedWords = ["boiled", "cooked", "baked", "fried", "grilled", "roasted", "roast", "stewed", "steamed",
                           "microwaved", "poached", "braised", "casseroled", "toasted", "stir"]
        if cookedWords.contains(where: words.contains) { return .cooked }
        let isDryGood = dryYield(words) != nil
        if words.contains("dried") || words.contains("dry") || (isDryGood && words.contains("raw")) { return .dry }
        if words.contains("canned") || words.contains("tinned") { return .asBought }
        return .raw
    }

    /// Foods whose inedible part is cut off, not peeled off (DR-36's word).
    static let trimmedNotPeeled: Set<String> = ["pepper", "peppers", "leek", "leeks", "apple", "apples"]

    /// E55: grams stated in one state, as grams of a food whose figures are for another state.
    /// N21 (R7): `saysTin` is true only when the line itself says tin, can or jar; only then is a weight drained.
    public static func convert(_ grams: Double, from line: WeightState, to food: WeightState,
                               words: String, saysTin: Bool) -> Double {
        grams * route(from: line, to: food, words: words, saysTin: saysTin).factor
    }

    /// E55, N21: the line's grams as the chosen food counts them, and DR-36's word for why they differ. Made-up
    /// stock counts as its cube.
    public static func counted(_ grams: Double, line: IngredientLine, state: WeightState,
                               foodName: String) -> (grams: Double, how: CountedAs?) {
        if let cube = stockCubeGrams(line: line, stated: grams, foodName: foodName) { return (cube, .cube) }
        // The line's food words leave out "fresh"; the dried-goods rule needs it ("250g fresh egg noodles").
        let fresh = CoFIDTable.fold(line.text).split { !$0.isLetter }.contains("fresh")
        let route = route(from: state, to: Self.state(ofFoodNamed: foodName),
                          words: line.foodWords + (fresh ? " fresh" : ""), saysTin: line.saysTin, foodName: foodName)
        return (grams * route.factor, route.how)
    }

    /// `foodName`: the chosen food. A peel or a stalk comes off only when the chosen food is that item: "salt and
    /// freshly ground black pepper" with the food "Salt" is not a pepper to trim (accuracy test, 14 December 2026:
    /// the pinch of salt lost 15%).
    private static func route(from line: WeightState, to food: WeightState, words: String,
                              saysTin: Bool, foodName: String? = nil) -> (factor: Double, how: CountedAs?) {
        let names = Set(CoFIDTable.fold(words).split { !$0.isLetter }.map(String.init))
        let foodWords = foodName.map { CoFIDTable.fold($0).split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 } }
        let yield = dryYield(names)
        let part = edibleShare.filter { item in
            names.contains(item.key)
                && (foodWords?.contains { $0.hasPrefix(item.key) || item.key.hasPrefix($0) } ?? true)
        }.min { $0.key < $1.key }
        let edible = part?.value ?? 1
        let tinned = tinnedGoods.contains(where: names.contains)
        let drained = drainedShares.first { names.contains($0.key) }?.value ?? drainedShare
        // For dried goods CoFID's "raw" is the dry food, and rice or pasta "as bought" is dry.
        var from = line
        if yield != nil, line == .raw || (line == .asBought && !tinned) { from = .dry }
        let to = food == .raw && yield != nil ? .dry : food
        switch (from, to) {
        case _ where from == to: return (1, nil)
        case (.dry, .cooked): return yield.map { ($0, .cooked) } ?? (1, nil)
        case (.cooked, .dry): return yield.map { (1 / $0, .dry) } ?? (1, nil)
        // A tin's drained contents are cooked already. N21: never on the AI's word "as bought" alone.
        case (.asBought, .drained), (.asBought, .cooked): return saysTin ? (drained, .drained) : (1, nil)
        case (.drained, .cooked), (.cooked, .drained): return (1, nil)
        case (.drained, .asBought): return (1 / drained, nil)
        case (.asBought, .raw), (.asBought, .ediblePart):
            guard let part, part.value != 1 else { return (1, nil) }
            return (part.value, trimmedNotPeeled.contains(part.key) ? .trimmed : .peeled)
        case (.raw, .asBought), (.ediblePart, .asBought): return (1 / edible, nil)
        default: return (1, nil)
        }
    }

    /// E55: the short list prefers foods in the line's state; the others keep their order after them.
    public static func preferring<T>(_ state: WeightState?, _ items: [T], name: (T) -> String) -> [T] {
        guard let state else { return items }
        let same = items.filter { Self.matches(state, Self.state(ofFoodNamed: name($0))) }
        let others = items.filter { !Self.matches(state, Self.state(ofFoodNamed: name($0))) }
        return same + others
    }

    static func matches(_ line: WeightState, _ food: WeightState) -> Bool {
        line == food || (line == .dry && food == .raw) || (line == .raw && food == .dry)
            || (line == .asBought && food == .raw) || (line == .ediblePart && food == .raw)
    }
}
