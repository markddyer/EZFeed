import Foundation

/// N1: the page's own nutrition figures per serving, in the app's units (kcal; grams; salt, not sodium). They are
/// shown beside the worked-out figures, labelled "From the page"; they count only after "Use page figures".
public struct PageFigures: Sendable, Equatable, Codable {
    public var perServing: Nutrients
    /// Printed but impossible (out of range): shown as "unclear", never compared and never used.
    public var unclear: [Nutrient]
    /// N1, spike 0d: the page's sodium figure was really salt, because its own text prints "Salt" with that number
    /// (Jamie Oliver, Waitrose; BBC Good Food's "1.03 milligram of sodium").
    public var sodiumWasSalt: Bool

    public init(perServing: Nutrients = Nutrients(), unclear: [Nutrient] = [], sodiumWasSalt: Bool = false) {
        self.perServing = perServing
        self.unclear = unclear
        self.sodiumWasSalt = sodiumWasSalt
    }

    public var isEmpty: Bool { perServing.values.isEmpty && unclear.isEmpty }

    /// schema.org names for the 8 label values. `saltContent` is not schema.org, but some sites print it.
    static let names: [(String, Nutrient)] = [
        ("calories", .energyKcal), ("fatContent", .fatG), ("saturatedFatContent", .saturatesG),
        ("carbohydrateContent", .carbohydrateG), ("sugarContent", .sugarsG), ("fiberContent", .fibreG),
        ("proteinContent", .proteinG), ("saltContent", .saltG),
    ]

    /// Per serving: at most 3,000 kcal and 500 g of any value.
    static let kcalRange: ClosedRange<Double> = 0...3_000
    static let gramsRange: ClosedRange<Double> = 0...500

    public static func read(_ nutrition: [String: String], pageText: String) -> PageFigures {
        var figures = PageFigures()
        for (name, nutrient) in names {
            guard let text = nutrition[name] else { continue }
            figures.set(nutrient, amount(text, nutrient: nutrient))
        }
        if figures.perServing[.saltG] == nil, !figures.unclear.contains(.saltG),
           let text = nutrition["sodiumContent"], let printed = NumberParse.first(in: text) {
            if saltPrinted(printed, in: pageText) {
                // The page's text says "Salt 2.3g": the value is salt in grams and is not multiplied.
                figures.sodiumWasSalt = true
                figures.set(.saltG, printed)
            } else {
                figures.set(.saltG, amount(text, nutrient: .saltG).map { $0 * 2.5 })
            }
        }
        return figures
    }

    private mutating func set(_ nutrient: Nutrient, _ value: Double?) {
        let range = nutrient == .energyKcal ? Self.kcalRange : Self.gramsRange
        if let value, value.isFinite, range.contains(value) {
            perServing[nutrient] = value
        } else {
            unclear.append(nutrient)
        }
    }

    /// "412 kcal", "412 calories", "1724 kJ", "31 g", "31 grams", "310 mg", "1.03 milligram of sodium".
    static func amount(_ text: String, nutrient: Nutrient) -> Double? {
        guard let value = NumberParse.first(in: text) else { return nil }
        let words = text.lowercased()
        if nutrient == .energyKcal {
            return words.contains("kj") && !words.contains("kcal") ? value / 4.184 : value
        }
        if words.contains("mg") || words.contains("milligram") { return value / 1_000 }
        if words.contains("µg") || words.contains("mcg") || words.contains("microgram") { return value / 1_000_000 }
        return value
    }

    /// The page's own text prints "Salt" followed closely by this number.
    static func saltPrinted(_ value: Double, in pageText: String) -> Bool {
        let text = pageText.lowercased()
        var search = text.startIndex
        while let found = text.range(of: "salt", range: search..<text.endIndex) {
            search = found.upperBound
            let after = String(text[found.upperBound...].prefix(25))
            if let number = NumberParse.first(in: after), abs(number - value) < 0.005 { return true }
        }
        return false
    }
}

/// Numbers in recipe text.
public enum NumberParse {
    /// The first number in a text: "1,234 kcal" gives 1234; "1.03 milligram" gives 1.03.
    public static func first(in text: String) -> Double? {
        var digits = ""
        var started = false
        for character in text {
            if character.isASCII, character.isNumber {
                digits.append(character)
                started = true
            } else if started, character == "." || character == "," {
                digits.append(character == "," ? "," : ".")
            } else if started {
                break
            }
        }
        // A thousands comma ("1,234") is dropped; a trailing dot or comma is not part of the number.
        let cleaned = digits.replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return Double(cleaned)
    }
}
