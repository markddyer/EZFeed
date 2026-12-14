import Foundation

/// The units an ingredient line can state (N2).
public enum MeasureUnit: String, Sendable, Codable, CaseIterable {
    case g, kg, oz, lb, ml, l, tsp, tbsp, tin, pinch
}

/// N2 step 1: plain code on the phone splits each ingredient line into amount, unit and food words.
/// "2 x 400g tins kidney beans, drained" gives 800, g, "kidney beans", state drained.
public struct IngredientLine: Sendable, Equatable {
    public var text: String
    /// A count or a quantity in `unit`; nil when the line states none ("salt and pepper").
    public var amount: Double?
    public var unit: MeasureUnit?
    /// The words that name the food, without sizes, preparation or containers: what the short list searches for.
    public var foodWords: String
    /// E55: the state the line states, when it says so ("drained", "cooked").
    public var state: WeightState?
    /// N21 (R7): the line itself says tin, can or jar. Only then is its weight drained.
    public var saysTin = false

    public static func parse(_ text: String) -> IngredientLine {
        let clean = normalise(text)
        // The part after the first comma is how to prepare it ("finely chopped"); brackets are notes ("(9oz)").
        let parts = clean.split(separator: ",", maxSplits: 1).map(String.init)
        let head = removeBrackets(parts.first ?? "")
        let note = parts.count > 1 ? parts[1] : ""
        let words = head.split(whereSeparator: \.isWhitespace).map { String($0).lowercased() }
        var amount: Double?
        var unit: MeasureUnit?
        // "a pinch of salt", "a 400g tin": "a" is not part of the food.
        var index = words.first == "a" || words.first == "an" ? 1 : 0

        if index < words.count, let value = number(words[index]) {
            amount = value
            index += 1
            if index < words.count, let fraction = number(words[index]), words[index].contains("/") {
                amount = value + fraction
                index += 1
            }
            if index + 1 < words.count, words[index] == "-" || words[index] == "to", let upper = number(words[index + 1]) {
                amount = (value + upper) / 2
                index += 2
            }
            if index + 1 < words.count, words[index] == "x", let each = number(words[index + 1]) {
                amount = value * each
                index += 2
            }
        }
        while index < words.count, sizeWords.contains(words[index]) {
            index += 1
        }
        if index < words.count, let found = Self.unit(words[index]) {
            unit = found
            index += 1
            if found == .pinch, amount == nil { amount = 1 }
            // "250g/9oz" and "250 g / 9 oz": the second measure repeats the first. A tin after a weight is the
            // container, not a measure ("400g tin chickpeas": the tin's state is read below).
            // "600ml/1 pint" and "250ml/9fl oz": a pint or "fl" after "/" is part of the repeat too; so is a number
            // before another measure ("1kg/2lb 4oz").
            while index < words.count, words[index].hasPrefix("/")
                    || Self.unit(words[index]).map({ $0 != .tin && $0 != .pinch }) == true
                    || (index > 0 && words[index - 1].hasPrefix("/")
                        && (number(words[index]) != nil || ["pint", "pints", "fl"].contains(words[index])))
                    || (number(words[index]) != nil && index + 1 < words.count
                        && Self.unit(words[index + 1]).map({ $0 != .tin && $0 != .pinch }) == true) {
                index += 1
            }
            // "1 rounded tbsp or 4 tsp Thai green curry paste": the same amount measured another way.
            if index + 2 < words.count, words[index] == "or", number(words[index + 1]) != nil {
                var next = index + 2
                while next < words.count, sizeWords.contains(words[next]) { next += 1 }
                if next < words.count, Self.unit(words[next]).map({ $0 != .tin }) == true { index = next + 1 }
            }
        }
        // "400g tin of chopped tomatoes": a weight then a container: the weight is the tin's, as bought, even when the
        // line says "drained" ("400g tin chickpeas, drained": about 240 g of drained chickpeas, E55).
        var state = stateWord(in: words + note.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        if state == nil, saysUnpeeled(clean) { state = .ediblePart }
        if index < words.count, containerWords.contains(words[index]), unit != nil {
            state = .asBought
        }
        if unit == .tin { state = .asBought }
        let food = words[min(index, words.count)...].filter { !fillerWords.contains($0) }
        let saysTin = unit == .tin || words.contains(where: containerWords.contains)
        return IngredientLine(text: text, amount: amount, unit: unit, foodWords: food.joined(separator: " "),
                              state: state, saysTin: saysTin)
    }

    /// N21: a tin, can or jar: its weight is as bought, with its liquid.
    static let containerWords: Set<String> = ["tin", "tins", "can", "cans", "jar", "jars", "tinned", "canned"]

    /// Words for the size of a spoon or pinch, before its unit ("1 heaped tsp").
    static let sizeWords: Set<String> = ["heaped", "level", "rounded", "generous", "good"]

    /// Unicode fractions and dashes, "400g" split into "400 g", "2x400g" into "2 x 400 g".
    static func normalise(_ text: String) -> String {
        var out = ""
        let fractions: [Character: String] = ["½": ".5", "¼": ".25", "¾": ".75", "⅓": ".333", "⅔": ".667", "⅛": ".125"]
        for character in text {
            if let decimal = fractions[character] {
                // "1½" -> "1.5"; "½" alone -> "0.5".
                if let last = out.last, last.isNumber { out += decimal } else { out += "0" + decimal }
            } else if character == "–" || character == "—" {
                out += " - "
            } else {
                out.append(character)
            }
        }
        let rules: [(String, String)] = [
            ("(\\d)\\s*[xX×]\\s*(\\d)", "$1 x $2"),     // "2x400g" -> "2 x 400g"
            ("(\\d)([A-Za-z])", "$1 $2"),                // "400g" -> "400 g"
            ("(\\d)\\s*-\\s*(\\d)", "$1 - $2"),         // "1-2" -> "1 - 2"
            ("([A-Za-z])\\s*/\\s*", "$1 /"),            // "g/9 oz" -> "g /9 oz"
        ]
        var spaced = out
        for (pattern, template) in rules {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            spaced = regex.stringByReplacingMatches(in: spaced, range: NSRange(spaced.startIndex..., in: spaced),
                                                    withTemplate: template)
        }
        return spaced
    }

    private static func removeBrackets(_ text: String) -> String {
        var out = ""
        var depth = 0
        for character in text {
            if character == "(" { depth += 1; continue }
            if character == ")" { depth = max(0, depth - 1); continue }
            if depth == 0 { out.append(character) }
        }
        return out
    }

    static func number(_ word: String) -> Double? {
        if word.contains("/") {
            let parts = word.split(separator: "/")
            guard parts.count == 2, let top = Double(parts[0]), let bottom = Double(parts[1]), bottom > 0 else {
                return nil
            }
            return top / bottom
        }
        return Double(word).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    static func unit(_ word: String) -> MeasureUnit? {
        let word = word.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
        switch word {
        case "g", "gram", "grams", "gr", "grammes": return .g
        case "kg", "kgs", "kilo", "kilos", "kilogram", "kilograms": return .kg
        case "oz", "ounce", "ounces": return .oz
        case "lb", "lbs", "pound", "pounds": return .lb
        case "ml", "millilitre", "millilitres", "milliliter", "milliliters": return .ml
        case "l", "litre", "litres", "liter", "liters": return .l
        case "tsp", "tsps", "teaspoon", "teaspoons": return .tsp
        case "tbsp", "tbsps", "tbs", "tablespoon", "tablespoons": return .tbsp
        case "tin", "tins", "can", "cans": return .tin
        case "pinch", "pinches": return .pinch
        default: return nil
        }
    }

    /// N2 (owner, 9 Dec 2026, option A): a line only for serving ("rice, to serve", "lime wedges, to garnish") is
    /// not part of the recipe's figures, as on the recipe sites' own figures; the owner logs it on its own. A line
    /// that adds extra for serving ("2 tbsp olive oil, plus extra to serve") still counts its amount.
    public static func isToServe(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let phrases = [["to", "serve"], ["for", "serving"], ["to", "garnish"], ["for", "garnish"], ["serve", "with"],
                       ["to", "decorate"]]
        guard let start = words.indices.first(where: { index in
            phrases.contains { phrase in Array(words[index...].prefix(phrase.count)) == phrase }
        }) else { return false }
        return !words[..<start].contains { $0 == "plus" || $0 == "extra" }
    }

    /// E55: words that state the weight's state.
    static func stateWord(in words: [String]) -> WeightState? {
        if words.contains("drained") { return .drained }
        if words.contains(where: ["cooked", "boiled", "leftover", "roasted", "steamed"].contains) { return .cooked }
        if words.contains(where: ["uncooked", "dry", "dried"].contains),
           words.contains(where: Yields.dryGoods.keys.contains) {
            return .dry
        }
        return nil
    }

    /// E55 (second accuracy test, 9 Dec 2026): "no need to peel", "unpeeled", "skin on", in brackets too: nothing
    /// is peeled away, so all of the weight is eaten.
    static func saysUnpeeled(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let phrases = [["unpeeled"], ["no", "need", "to", "peel"], ["don", "t", "peel"], ["do", "not", "peel"],
                       ["not", "peeled"], ["skin", "on"], ["skins", "on"]]
        return phrases.contains { phrase in
            words.indices.contains { Array(words[$0...].prefix(phrase.count)) == phrase }
        }
    }

    /// Sizes, preparation and containers: not part of the food's name.
    static let fillerWords: Set<String> = [
        "of", "a", "an", "the", "x", "-", "small", "medium", "large", "big", "extra", "few", "handful", "handfuls",
        "bunch", "bunches", "sprig", "sprigs", "clove", "cloves", "chopped", "finely", "roughly", "sliced", "diced",
        "grated", "crushed", "peeled", "fresh", "freshly", "thinly", "thickly", "halved", "quartered", "trimmed",
        "tin", "tins", "can", "cans", "tinned", "canned", "pack", "packs", "packet", "jar", "jars", "bag", "tub", "pot",
        "drained",
        "rinsed", "about", "approx", "plus", "extra", "for", "to", "serve", "serving", "optional", "good", "splash",
        "drizzle", "knob", "cooked", "uncooked", "boiled", "leftover", "heaped", "level",
    ]
}
