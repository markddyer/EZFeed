import Foundation

/// N14: the shop's aisles, in the order the list shows them. Raw values are stable.
public enum Aisle: String, Sendable, CaseIterable, Codable {
    case fruitVeg, bread, dairyEggs, meatFish, cupboard, snacks, drinks, other

    /// From the food's CoFID group (a packet has its linked food's group).
    public static func of(group: String) -> Aisle {
        switch group.prefix(1) {
        case "D" where group.hasPrefix("DR"): .other
        case "D" where group.hasPrefix("DB"): .cupboard
        case "G", "H": .cupboard
        case "S" where !group.hasPrefix("SE") && !group.hasPrefix("SN"): .cupboard
        case "D", "F": group.hasPrefix("FC") ? .drinks : .fruitVeg
        case "A": ["AF", "AG", "AB", "AP"].contains { group.hasPrefix($0) } ? .bread
            : ["AM", "AN", "AS"].contains { group.hasPrefix($0) } ? .snacks : .cupboard
        case "B", "C": .dairyEggs
        case "J", "M": .meatFish
        case "O": group.hasPrefix("OA") ? .dairyEggs : .cupboard
        case "W": .cupboard
        case "S": .snacks
        case "P", "Q": .drinks
        default: .other
        }
    }
}

/// One line of the shopping list.
public struct ShoppingItem: Sendable, Equatable, Identifiable {
    /// The food ("cofid:13-669", "packet:500…"), or "text:" and the words of a line with no food. "Already got it" and
    /// "staple" are remembered by it.
    public let id: String
    public let name: String
    /// 0 when no amount is known (a pinch of a spice).
    public let grams: Double
    /// The recipe's own words ("2 onions", "400g tin chopped tomatoes") when only one line needs this food.
    public let line: String?
    public let aisle: Aisle
    /// The weight is the cooked weight (meat, fish, porridge): the list says so.
    public var isCooked = false
}

/// N14: everything the plan needs. A dish cooked once for 4 meals is bought once; leftovers need nothing.
public enum ShoppingList {
    /// A recipe cooked from scratch in the plan, with all its lines (the whole batch).
    public struct Cooking: Sendable {
        public let lines: [RecipeLine]

        public init(lines: [RecipeLine]) { self.lines = lines }
    }

    public static func make(foods: [(food: Food, grams: Double)], cookings: [Cooking], food: (String) -> Food?)
        -> [ShoppingItem] {
        struct Need {
            var name: String
            var grams: Double
            var lines: [String]
            var aisle: Aisle
            var isCooked: Bool
        }
        var needs: [String: Need] = [:]
        func add(_ id: String, name: String, grams: Double, line: String?, aisle: Aisle, isCooked: Bool = false) {
            var need = needs[id] ?? Need(name: name, grams: 0, lines: [], aisle: aisle, isCooked: isCooked)
            need.grams += grams
            need.isCooked = need.isCooked && isCooked
            // A food eaten as it is has no recipe words, so the merged line shows its name and total.
            need.lines.append(line ?? "")
            needs[id] = need
        }
        for item in foods {
            let aisle = Aisle.of(group: item.food.group)
            let buy = weightToBuy(item.food, grams: item.grams, aisle: aisle)
            add(key(item.food.id), name: item.food.name, grams: buy.grams, line: nil, aisle: aisle,
                isCooked: buy.isCooked)
        }
        for line in cookings.flatMap(\.lines) where !line.toServe {
            let parsed = IngredientLine.parse(line.text)
            let words = parsed.foodWords.isEmpty ? line.text : parsed.foodWords
            guard !isWater(words) else { continue }
            // What the recipe says to buy ("150g rice"), not the cooked weight the figures use (E55).
            let grams = Measures.grams(parsed) ?? line.grams ?? 0
            let name = words.prefix(1).uppercased() + words.dropFirst()
            if let id = line.foodID, !line.negligible {
                add(id, name: name, grams: grams, line: line.text, aisle: .of(group: food(id)?.group ?? ""))
            } else {
                add("text:" + CoFIDTable.fold(words), name: name, grams: 0, line: line.text, aisle: .cupboard)
            }
        }
        let order = Aisle.allCases
        return needs.map { id, need in
            let own = need.lines.count == 1 && !need.lines[0].isEmpty ? need.lines[0] : nil
            // From 100 g, up to the next 10 g: a shop has no "833 g".
            let grams = need.grams < 100 ? need.grams : (need.grams / 10).rounded(.up) * 10
            return ShoppingItem(id: id, name: need.name, grams: grams, line: own, aisle: need.aisle,
                                isCooked: need.isCooked)
        }.sorted {
            (order.firstIndex(of: $0.aisle)!, $0.name.lowercased(), $0.id)
                < (order.firstIndex(of: $1.aisle)!, $1.name.lowercased(), $1.id)
        }
    }

    /// E55: boiled rice, pasta and lentils are bought dry ("Pasta 400 g" for 960 g boiled). Meat, fish and porridge
    /// have no such figure, so their weight is marked as cooked. Tins are bought as they are.
    static func weightToBuy(_ food: Food, grams: Double, aisle: Aisle) -> (grams: Double, isCooked: Bool) {
        let words = Set(CoFIDTable.words(CoFIDTable.fold(food.name)).map(String.init))
        guard case .cofid = food.id, words.isDisjoint(with: ["canned", "tinned"]),
              Yields.state(ofFoodNamed: food.name) == .cooked else { return (grams, false) }
        if words.contains("boiled"), !Set(Yields.dryGoods.keys).isDisjoint(with: words) {
            return (Yields.convert(grams, from: .cooked, to: .dry, words: food.name, saysTin: false), false)
        }
        return (grams, aisle == .meatFish || words.contains("porridge"))
    }

    /// The same form as a recipe line's food ID, so a food bought for a recipe and for a snack is one line.
    public static func key(_ ref: FoodRef) -> String {
        switch ref {
        case .cofid(let id): "cofid:\(id)"
        case .packet(let barcode): "packet:\(barcode)"
        case .own(let id): "own:\(id.uuidString)"
        case .recipe(let id): "recipe:\(id.uuidString)"
        }
    }

    private static func isWater(_ words: String) -> Bool {
        CoFIDTable.words(CoFIDTable.fold(words)).last == "water"
    }
}
