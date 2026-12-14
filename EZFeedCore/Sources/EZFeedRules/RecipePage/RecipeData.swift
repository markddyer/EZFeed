import Foundation

/// One recipe from a page's `Recipe` data (schema.org, in `<script type="application/ld+json">`), as the page gives
/// it, in plain text (Part 6). Spike 0d: BBC Good Food, BBC Food, Jamie Oliver, Waitrose and Mob all give it.
public struct PageRecipe: Sendable, Equatable, Codable {
    public var name: String
    public var yieldText: String
    /// The first number in the yield ("Serves 4-6" gives 4); nil when the page gives none.
    public var servings: Double?
    public var ingredients: [String]
    public var method: [String]
    public var imageLinks: [String]
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var totalMinutes: Int?
    /// schema.org nutrition names and the page's text: "calories" -> "412 kcal" (N1 reads them).
    public var nutrition: [String: String]

    public init(name: String, yieldText: String = "", servings: Double? = nil, ingredients: [String] = [],
                method: [String] = [], imageLinks: [String] = [], prepMinutes: Int? = nil, cookMinutes: Int? = nil,
                totalMinutes: Int? = nil, nutrition: [String: String] = [:]) {
        self.name = name
        self.yieldText = yieldText
        self.servings = servings
        self.ingredients = ingredients
        self.method = method
        self.imageLinks = imageLinks
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.totalMinutes = totalMinutes
        self.nutrition = nutrition
    }

    /// E62 (R3): a list page, not a recipe: no method, and fewer than 2 ingredient lines or more than 40. (A BBC Good
    /// Food list page names itself one `Recipe` with every ingredient of every recipe on it: 77 lines and no method,
    /// 14 December 2026.)
    public var isListPage: Bool { method.isEmpty && (ingredients.count < 2 || ingredients.count > 40) }

    /// The `Recipe` data as the check reads it (N11): plain lines, fewer tokens than the page's JSON. The ingredient
    /// lines are sent separately, numbered, with their short lists.
    public var checkText: String {
        var lines = ["Name: \(name)"]
        if !yieldText.isEmpty { lines.append("Yield: \(yieldText)") }
        let times = [("prep", prepMinutes), ("cook", cookMinutes), ("total", totalMinutes)]
            .compactMap { label, minutes in minutes.map { "\(label) \($0) min" } }
        if !times.isEmpty { lines.append("Times: " + times.joined(separator: ", ")) }
        if !nutrition.isEmpty {
            let figures = nutrition.keys.sorted().map { "\($0) \(nutrition[$0] ?? "")" }
            lines.append("Nutrition per serving as printed: " + figures.joined(separator: "; "))
        }
        if !method.isEmpty {
            lines.append("Method:")
            lines += method.enumerated().map { "\($0.offset + 1). \($0.element)" }
        }
        return lines.joined(separator: "\n")
    }
}

public enum RecipeData {
    /// Every `Recipe` on the page, in page order.
    public static func recipes(inHTML html: String) -> [PageRecipe] {
        var objects: [[String: Any]] = []
        for case .raw(let name, let attributes, let content) in HTML.tokens(html) where name == "script" {
            guard (HTML.attribute("type", in: attributes) ?? "").lowercased().contains("ld+json") else { continue }
            guard let json = parse(content) else { continue }
            collect(json, into: &objects)
        }
        return objects.compactMap(recipe)
    }

    /// The page's title: `og:title`, else `<title>`, else the first `<h1>`.
    public static func pageTitle(inHTML html: String) -> String {
        var title = ""
        var heading = ""
        var inHeading = false
        for token in HTML.tokens(html) {
            switch token {
            case .open("meta", let attributes, _):
                if HTML.attribute("property", in: attributes) == "og:title",
                   let content = HTML.attribute("content", in: attributes), !content.isEmpty {
                    return HTML.plain(content)
                }
            case .raw("title", _, let content):
                if title.isEmpty { title = HTML.plain(content) }
            case .open("h1", _, _):
                if heading.isEmpty { inHeading = true }
            case .close("h1"):
                inHeading = false
            case .text(let text):
                if inHeading { heading += text }
            default:
                break
            }
        }
        return title.isEmpty ? HTML.plain(heading) : title
    }

    // MARK: JSON

    private static func parse(_ content: String) -> Any? {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        // Some pages wrap the data: //<![CDATA[ ... //]]>
        for wrapper in ["//<![CDATA[", "<![CDATA[", "//]]>", "]]>"] {
            text = text.replacingOccurrences(of: wrapper, with: "")
        }
        // Raw line breaks inside strings make the JSON invalid; outside strings they are only spacing.
        text = text.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    /// Finds `Recipe` objects at any depth: top level, arrays, `@graph`, `mainEntity` and the like.
    private static func collect(_ value: Any, into objects: inout [[String: Any]]) {
        if let array = value as? [Any] {
            for item in array { collect(item, into: &objects) }
        } else if let object = value as? [String: Any] {
            if isRecipe(object) {
                objects.append(object)
                return
            }
            for (key, child) in object where key != "recipeIngredient" && key != "recipeInstructions" {
                collect(child, into: &objects)
            }
        }
    }

    private static func isRecipe(_ object: [String: Any]) -> Bool {
        let types: [String] = (object["@type"] as? [Any])?.compactMap { $0 as? String }
            ?? (object["@type"] as? String).map { [$0] } ?? []
        // Some pages write "recipe".
        return types.map { $0.lowercased() }.contains { $0 == "recipe" || $0.hasSuffix("/recipe") || $0.hasSuffix(":recipe") }
    }

    private static func recipe(from object: [String: Any]) -> PageRecipe? {
        let name = string(object["name"]) ?? string(object["headline"]) ?? ""
        let ingredients = strings(object["recipeIngredient"] ?? object["ingredients"])
        guard !name.isEmpty || !ingredients.isEmpty else { return nil }
        let yields = strings(object["recipeYield"]) + (number(object["recipeYield"]).map { [NumberText.number($0)] } ?? [])
        let yieldText = yields.first { $0.lowercased().contains("serv") } ?? yields.first ?? ""
        let servings = yields.lazy.compactMap(firstNumber).first
        var nutrition: [String: String] = [:]
        if let facts = object["nutrition"] as? [String: Any] {
            for (key, value) in facts where !key.hasPrefix("@") {
                if let text = string(value) ?? number(value).map({ NumberText.number($0) }), !text.isEmpty {
                    nutrition[key] = text
                }
            }
        }
        return PageRecipe(
            name: name, yieldText: yieldText, servings: servings, ingredients: ingredients,
            method: steps(object["recipeInstructions"]), imageLinks: images(object["image"]),
            prepMinutes: minutes(string(object["prepTime"])), cookMinutes: minutes(string(object["cookTime"])),
            totalMinutes: minutes(string(object["totalTime"])), nutrition: nutrition)
    }

    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let plain = HTML.plain(text)
        return plain.isEmpty ? nil : plain
    }

    /// JSON numbers come back as Int, Double or NSNumber depending on the platform.
    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let double as Double: double
        case let int as Int: Double(int)
        case let number as NSNumber: number.doubleValue
        default: nil
        }
    }

    private static func strings(_ value: Any?) -> [String] {
        if let text = string(value) { return [text] }
        guard let array = value as? [Any] else { return [] }
        return array.compactMap { string($0) ?? number($0).map { NumberText.number($0) } }
    }

    /// recipeInstructions: one text, a list of texts, HowToStep objects, or HowToSection objects holding steps.
    private static func steps(_ value: Any?) -> [String] {
        if let text = value as? String {
            let lines = text.replacingOccurrences(of: "<br", with: "\n<br").replacingOccurrences(of: "</p>", with: "\n")
                .replacingOccurrences(of: "</li>", with: "\n").split(separator: "\n")
            return lines.map { HTML.plain(String($0)) }.filter { !$0.isEmpty }
        }
        if let array = value as? [Any] { return array.flatMap(steps) }
        guard let object = value as? [String: Any] else { return [] }
        if let items = object["itemListElement"] { return steps(items) }
        return (string(object["text"]) ?? string(object["name"])).map { [$0] } ?? []
    }

    private static func images(_ value: Any?) -> [String] {
        if let text = value as? String { return text.hasPrefix("http") ? [text] : [] }
        if let array = value as? [Any] { return array.flatMap(images) }
        guard let object = value as? [String: Any] else { return [] }
        return images(object["url"] ?? object["contentUrl"])
    }

    /// ISO 8601 durations: "PT1H30M", "PT90M", "P0DT0H20M".
    static func minutes(_ text: String?) -> Int? {
        guard let text = text?.uppercased(), text.hasPrefix("P") else { return nil }
        var total = 0.0
        var digits = ""
        var inTime = false
        for character in text.dropFirst() {
            if character.isNumber || character == "." {
                digits.append(character)
                continue
            }
            let value = Double(digits) ?? 0
            digits = ""
            switch character {
            case "T": inTime = true
            case "D": total += value * 24 * 60
            case "H": total += value * 60
            case "M": total += inTime ? value : value * 30 * 24 * 60
            case "S": total += value / 60
            default: return nil
            }
        }
        return total > 0 ? Int(total.rounded()) : nil
    }

    /// DR-37 (R9): a range of servings in the page's words: "Serves 4-6" and "4 to 6 servings" give 4...6. Nil when
    /// the page gives one number, or none.
    public static func yieldRange(_ text: String) -> ClosedRange<Double>? {
        let pattern = #/(\d+(?:\.\d+)?)\s*(?:-|–|—|to)\s*(\d+(?:\.\d+)?)/#
        guard let match = text.firstMatch(of: pattern), let low = Double(match.1), let high = Double(match.2),
              low > 0, high > low else { return nil }
        return low...high
    }

    /// The first number in a text: "Serves 4-6" gives 4; "Makes 12" gives 12.
    static func firstNumber(_ text: String) -> Double? {
        var digits = ""
        for character in text {
            if character.isNumber || (character == "." && !digits.isEmpty) {
                digits.append(character)
            } else if !digits.isEmpty {
                break
            }
        }
        return Double(digits).flatMap { $0 > 0 ? $0 : nil }
    }
}

/// E15: a page with several recipes. The one whose name best matches the page title is copied; when two match
/// equally well, the copy says "This page has 3 recipes" with a list to switch.
public enum RecipePick {
    public static func pick(_ recipes: [PageRecipe], title: String) -> (index: Int, unsure: Bool) {
        guard recipes.count > 1 else { return (0, false) }
        let titleWords = Set(words(title.components(separatedBy: " | ").first ?? title))
        let scores = recipes.map { recipe -> Double in
            let nameWords = words(recipe.name)
            guard !nameWords.isEmpty else { return 0 }
            let matched = nameWords.filter(titleWords.contains).count
            // A recipe with no ingredient lines is never the main one.
            return recipe.ingredients.isEmpty ? -1 : Double(matched) / Double(nameWords.count)
        }
        let order = scores.indices.sorted { scores[$0] > scores[$1] || (scores[$0] == scores[$1] && $0 < $1) }
        let best = order[0]
        let unsure = scores[order[1]] == scores[best]
        return (best, unsure)
    }

    static func words(_ text: String) -> [String] {
        let skipped: Set = ["recipe", "recipes", "the", "and", "with", "easy", "best", "how", "make"]
        return CoFIDTable.fold(text).split { !$0.isLetter }.map(String.init)
            .filter { $0.count >= 3 && !skipped.contains($0) }
    }
}

/// Number formatting the core can use without the app.
enum NumberText {
    static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}
