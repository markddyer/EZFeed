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
    ///
    /// N20 (R6, 14 December 2026): more counted foods, each with a published weight (pages read on 14 December 2026).
    /// "Parent Club" is the Scottish Government's recipe site, `parentclub.scot/recipe/<name>`: it prints a weight in
    /// each ingredient line.
    /// - onion 150 g, small 60 g, large 240 g: Parent Club, "1 Medium Sized (150g) Onion" (vegetable-broth), "1 Small
    ///   Sized (60g) Onion" (lentil-dahl), "1 Large (240g) Onion" (stovies); its red onions are the same;
    /// - baking potato 180 g: British Dietetic Association, Portion sizes: "Baked potato (with skin) | 180g | One
    ///   medium"; Parent Club agrees ("4 Medium (720g) Baking Potatoes");
    /// - tomato 85 g: Parent Club, "1 Medium Sized (85g) Tomato"; the NHS counts 1 medium tomato as an 80 g portion;
    /// - celery stick 30 g: Parent Club, "1 Stick (30g) Celery"; the NHS counts 3 sticks as an 80 g portion;
    /// - spring onion 10 g: Parent Club, "4 (40g) Spring Onions"; the NHS 5 A Day guide counts 8 as an 80 g portion;
    /// - egg 50 g, without its shell: Parent Club, "4 (200g) Free Range Eggs"; a UK medium egg is 53 g to under 63 g
    ///   with its shell (Regulation 589/2008, article 4);
    /// - stock cube 10 g: Knorr, "8x 10 g stock cubes" (Morrisons' page); an Oxo cube 5.9 g: "Each cube (5.9g) makes
    ///   190ml" (Ocado's page);
    /// - chicken breast 160 g, raw: British Nutrition Foundation, Find your balance: "Chicken breast - raw 160g";
    /// - bread slice 36 g: British Dietetic Association, Portion sizes: "Bread | 34g-36g | One medium slice".
    /// Left to the AI, because the pages found do not agree or give no weight: carrot, potato, parsnip, leek,
    /// courgette, lemon, lime, chilli, shallot, mushroom, banana, apple, cucumber, bacon, a piece of ginger.
    public static let wholeItems: [(name: String, grams: Double)] = [
        ("sweet potato", 250), ("pepper", 160), ("garlic clove", 3),
        ("onion", 150), ("baking potato", 180), ("tomato", 85), ("celery stick", 30), ("spring onion", 10),
        ("egg", 50), ("stock cube", 10), ("oxo cube", 5.9), ("chicken breast", 160), ("bread slice", 36),
    ]
    /// N20: the only item with a published small and large weight.
    public static let sizedItems: [String: (small: Double, large: Double)] = ["onion": (60, 240)]
    /// N20: items whose published weight is the item as bought, so its peel is taken off (E55). The others are
    /// weighed as eaten.
    static let boughtWhole: Set<String> = ["sweet potato", "onion"]
    /// A size other than medium is the AI's estimate ("1 large sweet potato"), but for `sizedItems`.
    static let otherSizes: Set<String> = [
        "small", "large", "big", "extra", "giant", "jumbo", "fat", "baby", "mini", "huge", "little",
    ]
    /// N20: a count of these is not a count of whole items ("1 bunch spring onions").
    static let packWords: Set<String> = [
        "bunch", "bunches", "pack", "packs", "packet", "packets", "bag", "bags", "punnet", "punnets", "box", "boxes",
        "jar", "jars", "tub", "tubs", "handful", "handfuls", "head", "heads", "bulb", "bulbs", "net", "tray", "loaf",
        "loaves", "dozen",
    ]
    static let notFreshOnion: Set<String> = [
        "powder", "granules", "pickled", "salt", "fried", "crispy", "rings", "chutney", "marmalade", "gravy", "soup",
        "seed", "seeds", "bhaji", "bhajis", "dried", "frozen", "flakes", "pearl", "silverskin", "shallot", "shallots",
        "relish", "jam", "puree", "purée", "stock",
    ]
    static let notWholeTomato: Set<String> = [
        "cherry", "plum", "sun", "sundried", "dried", "semi", "puree", "purée", "paste", "ketchup", "sauce", "passata",
        "beef", "beefsteak", "soup", "juice", "chutney", "relish", "salsa", "tinned", "canned",
    ]
    static let notWholeEgg: Set<String> = [
        "yolk", "yolks", "white", "whites", "noodle", "noodles", "quail", "quails", "duck", "goose", "powder",
        "replacer", "mayonnaise", "mayo", "pasta", "tagliatelle", "scotch", "chocolate", "easter", "rice", "pickled",
    ]
    static let notRawBreast: Set<String> = [
        "cooked", "roast", "roasted", "leftover", "smoked", "mini", "strip", "strips", "sliced", "slices", "thigh",
        "thighs", "breaded", "battered", "kiev", "goujons", "diced", "minced", "mince", "bone", "tikka", "duck",
        "turkey", "pigeon",
    ]
    static let notPlainBread: Set<String> = [
        "thick", "thin", "baguette", "ciabatta", "sourdough", "soda", "garlic", "naan", "pitta", "flatbread", "banana",
        "malt", "fruit", "brioche", "rye", "focaccia", "ham", "cheese", "bacon",
    ]
    /// Pepper words that mean the spice, a chilli or a jar, never a fresh sweet pepper.
    static let notFreshPepper: Set<String> = [
        "black", "white", "ground", "cayenne", "flakes", "flake", "powder", "chilli", "chillies", "chili", "chilies",
        "jalapeno", "jalapeño", "roasted", "jar", "jarred", "pickled", "peppadew", "piquante", "sauce", "dried",
        "frozen", "peppercorns", "peppercorn",
    ]

    /// The line's grams from a fixed measure, or nil when only the AI can estimate it ("1 large carrot").
    public static func grams(_ line: IngredientLine) -> Double? {
        guard let unit = line.unit else { return herbGrams(line) ?? wholeGrams(line) ?? noAmountGrams(line) }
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

    /// N19 (R5): a line with no amount and no measure ("olive oil", "salt and pepper"): the phone's own amount, so
    /// each try gives the same figure. Oil is 1 tablespoon (E37) and salt is a pinch (N2). Never a "to serve" line,
    /// a spray, or a line with a number of its own.
    static func noAmountGrams(_ line: IngredientLine) -> Double? {
        guard line.amount == nil, !IngredientLine.isToServe(line.text),
              line.text.rangeOfCharacter(from: .decimalDigits) == nil else { return nil }
        let words = Set(line.text.lowercased().split { !$0.isLetter }.map(String.init))
        if words.contains("oil"), words.isDisjoint(with: ["spray", "sprays", "oiled", "tuna", "sardines", "anchovies"]) {
            return spoonGrams.first { $0.word == "oil" }?.grams
        }
        if words.contains("salt") { return saltPinchGrams }
        return nil
    }

    /// "2 sweet potatoes": 500 g. A count with no unit, of a whole item in `wholeItems`, at medium size; never when
    /// the line gives its own weight ("2 sweet potatoes (about 600g)": the AI reads the 600 g).
    static func wholeGrams(_ line: IngredientLine) -> Double? {
        guard let count = line.amount, count > 0 else { return nil }
        let text = line.text.lowercased()
        let words = text.split { !$0.isLetter }.map(String.init)
        guard text.range(of: #"\d\s*(g|kg|gram|grams|oz|lb)\b"#, options: .regularExpression) == nil,
              let name = wholeItem(words) else { return nil }
        if let size = words.first(where: otherSizes.contains) {
            guard let sized = sizedItems[name] else { return nil }
            switch size {
            case "small": return count * sized.small
            case "large": return count * sized.large
            default: return nil
            }
        }
        return wholeItems.first { $0.name == name }.map { count * $0.grams }
    }

    /// N20: the state of a counted whole item's weight, so the phone, not the AI, says whether its peel comes off
    /// (E55). Nil when the line is not such an item.
    public static func wholeState(_ line: IngredientLine) -> WeightState? {
        guard wholeGrams(line) != nil,
              let name = wholeItem(line.text.lowercased().split { !$0.isLetter }.map(String.init)) else { return nil }
        return boughtWhole.contains(name) ? .asBought : .ediblePart
    }

    /// The whole item a counted line names (`wholeItems`), or nil.
    static func wholeItem(_ words: [String]) -> String? {
        let has = { (word: String) in words.contains(word) || words.contains(word + "s") || words.contains(word + "es") }
        let any = { (list: Set<String>) in words.contains(where: list.contains) }
        let pair = { (first: Set<String>, second: Set<String>) in
            words.indices.contains { first.contains(words[$0]) && words.indices.contains($0 + 1)
                && second.contains(words[$0 + 1]) }
        }
        let potatoes: Set<String> = ["potato", "potatoes"]
        if any(packWords) { return nil }
        if pair(["sweet"], potatoes) { return "sweet potato" }
        if pair(["baking", "jacket"], potatoes) { return "baking potato" }
        if pair(["spring", "salad"], ["onion", "onions"]) || has("scallion") { return "spring onion" }
        if has("pepper"), !any(notFreshPepper), any(["red", "green", "yellow", "orange", "bell", "sweet"]) {
            return "pepper"
        }
        if words.contains("garlic"), has("clove"), !any(["paste", "powder", "granules", "puree", "purée", "black", "wild"]) {
            return "garlic clove"
        }
        if has("onion"), !any(notFreshOnion) { return "onion" }
        if has("tomato"), !any(notWholeTomato) { return "tomato" }
        if words.contains("celery"), has("stick") || has("stalk"), !any(["salt", "seed", "seeds"]) { return "celery stick" }
        if has("egg"), !any(notWholeEgg) { return "egg" }
        if has("cube"), words.contains("stock") || words.contains("oxo") || words.contains("bouillon") {
            return words.contains("oxo") ? "oxo cube" : "stock cube"
        }
        if words.contains("chicken"), has("breast"), !any(notRawBreast) { return "chicken breast" }
        if has("slice"), any(["bread", "toast"]), !any(notPlainBread) { return "bread slice" }
        return nil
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
