import Foundation

/// Where a food comes from (Part 2). Stored in log entries as their link to the food (E2); cases are only ever added
/// (E26).
public enum FoodRef: Hashable, Codable, Sendable {
    case cofid(String)
    case packet(barcode: String)
    case own(UUID)
    case recipe(UUID)
}

/// What the limits need to know about a food beyond its nutrients (N3).
public struct FoodKind: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// N3: liver or liver pâté, at most once a week.
    public static let liver = FoodKind(rawValue: 1 << 0)
    /// N3: oily fish, at most 4 (or 2) portions a week.
    public static let oilyFish = FoodKind(rawValue: 1 << 1)
    /// R3-14: drinks use the drink sugar line (11.25 g per 100 ml).
    public static let drink = FoodKind(rawValue: 1 << 2)
}

/// A food in the library (Part 2): CoFID, a packet, an own grab food or a recipe portion.
public struct Food: Hashable, Sendable, Identifiable {
    public var id: FoodRef
    /// The name on screen: the owner's own name for a scanned food when there is one.
    public var name: String
    public var per100g: Nutrients
    /// The usual portion (N8). nil when unknown.
    public var portionGrams: Double?
    /// CoFID food group, used for cautious stand-ins (E8). Empty when there is none.
    public var group: String
    public var kind: FoodKind
    /// E5: false when the ingredients are not known (for example a packet with no ingredient list).
    public var ingredientsKnown: Bool
    /// Ingredient words, for the "never" list (D14). CoFID foods use their name.
    public var ingredientsText: String
    /// The pack's own name, when the owner gave the food another (owner, 10 December 2026); otherwise nil.
    public var packName: String?

    /// The name the rules read. A new name changes the words on screen, never what the food is.
    public var ruleName: String { packName ?? name }

    public init(id: FoodRef, name: String, per100g: Nutrients, portionGrams: Double? = nil, group: String = "",
                kind: FoodKind = [], ingredientsKnown: Bool = true, ingredientsText: String? = nil,
                packName: String? = nil) {
        self.id = id
        self.name = name
        self.per100g = per100g
        self.portionGrams = portionGrams
        self.group = group
        self.kind = kind
        self.ingredientsKnown = ingredientsKnown
        self.ingredientsText = ingredientsText ?? name
        self.packName = packName
    }
}

public extension CoFIDFood {
    /// The library form of a CoFID food. CoFID foods always have known ingredients: the food is its own ingredient.
    var asFood: Food {
        Food(id: .cofid(id), name: name, per100g: per100g, group: group, kind: Self.kind(name: name, group: group))
    }

    /// N3: liver foods are those with "liver" or "pâté" in the name; oily fish is CoFID's fatty fish group (JC),
    /// except tuna (NHS, checked 8 December 2026: "Fresh and canned tuna do not count as oily fish."); drinks are
    /// CoFID's drink groups (P and Q), except powders and concentrates.
    static func kind(name: String, group: String) -> FoodKind {
        var kind: FoodKind = []
        let words = CoFIDTable.fold(name)
        if words.contains("liver") || words.contains("pate") { kind.insert(.liver) }
        if group.hasPrefix("JC"), !words.contains("tuna") { kind.insert(.oilyFish) }
        let notDrunk = ["powder", "concentrate", "undiluted", "granules", "leaves"]
        if group.hasPrefix("P") || group.hasPrefix("Q"), !notDrunk.contains(where: { words.contains($0) }) {
            kind.insert(.drink)
        }
        return kind
    }
}
