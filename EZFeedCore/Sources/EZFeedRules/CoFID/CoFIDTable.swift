import Foundation

/// One food from the UK food table (McCance and Widdowson's CoFID 2021). Values are per 100 g.
public struct CoFIDFood: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    /// CoFID's food group code, for example "JC" (fatty fish). Used by the oily fish limit (N3) and the cautious
    /// stand-ins for unknown values (E8).
    public let group: String
    public let per100g: Nutrients
}

/// N2 (owner's choice C, 9 Dec 2026): a food recipes name that CoFID lacks, made from CoFID's own foods by weight.
/// Its ID starts "mix-". A value unknown in any part is unknown in the mix, never a low guess.
public struct FoodMix: Sendable {
    public struct Part: Sendable {
        public let id: String
        public let share: Double
    }
    public let id: String
    public let name: String
    public let parts: [Part]

    func food(from foods: [CoFIDFood]) -> CoFIDFood? {
        let found = parts.compactMap { part in foods.first { $0.id == part.id }.map { (food: $0, share: part.share) } }
        guard found.count == parts.count, let first = found.first else { return nil }
        var values: [Nutrient: Double] = [:]
        for nutrient in Nutrient.allCases {
            let amounts = found.compactMap { item in item.food.per100g[nutrient].map { $0 * item.share } }
            if amounts.count == found.count { values[nutrient] = amounts.reduce(0, +) }
        }
        return CoFIDFood(id: id, name: name, group: first.food.group, per100g: Nutrients(values))
    }
}

extension CoFIDTable {
    /// "Mixed berries": half raspberries, half blueberries (the accuracy test's hand-worked overnight oats).
    public static let mixes = [
        FoodMix(id: "mix-berries", name: "Berries, mixed, raspberries and blueberries, raw",
                parts: [.init(id: "14-375", share: 0.5), .init(id: "14-325", share: 0.5)]),
    ]
}

public enum CoFIDLoadError: Error, Equatable {
    case notReadable
    case missingField(String)
    case badRow(Int)
}

/// The UK food table, held in memory (E46). Made by `tools/make-cofid.swift` from the CoFID spreadsheet and loaded
/// once at launch, away from the screen's work. Released under the Open Government Licence v3.0 (see `licence`).
public final class CoFIDTable: Sendable {
    public let edition: String
    public let licence: String
    public let foods: [CoFIDFood]
    private let indexByID: [String: Int]
    /// The name index (E46): each food's name, folded (lower case, no accents), and its words.
    let foldedNames: [String]
    let nameWords: [[Substring]]
    /// The number of words before each name's first comma: the food itself ("Beef" in "Beef, mince, raw").
    let firstPartCounts: [Int]

    init(edition: String, licence: String, foods: [CoFIDFood]) {
        self.edition = edition
        self.licence = licence
        self.foods = foods
        var index: [String: Int] = [:]
        for (position, food) in foods.enumerated() { index[food.id] = position }
        indexByID = index
        let folded = foods.map { Self.fold($0.name) }
        foldedNames = folded
        nameWords = folded.map(Self.words)
        firstPartCounts = folded.map { Self.words(String($0.prefix { $0 != "," })).count }
    }

    /// The table bundled with the app: CoFID, then the few foods it lacks from USDA FoodData Central (IDs start
    /// "usda-", names end "(USDA)"; owner's choice A, 9 Dec 2026) and from the Australian Food Composition Database
    /// (IDs start "afcd-", names end "(Australia)"; owner's choice C), then the mixes made from them.
    public static func bundled() throws -> CoFIDTable {
        func data(_ name: String) throws -> Data {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url)
            else { throw CoFIDLoadError.notReadable }
            return data
        }
        let main = try load(from: data("cofid-2021"))
        // The UK table never fails because of the few extra foods; a core test checks they load.
        let extra = ["extra-foods", "afcd-foods"].flatMap { (try? load(from: data($0)))?.foods ?? [] }
        let foods = main.foods + extra
        return CoFIDTable(edition: main.edition, licence: main.licence,
                          foods: foods + mixes.compactMap { $0.food(from: foods) })
    }

    public static func load(from data: Data) throws -> CoFIDTable {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let fields = root["fields"] as? [String],
              let rows = root["foods"] as? [[Any]]
        else { throw CoFIDLoadError.notReadable }

        func position(_ field: String) throws -> Int {
            guard let at = fields.firstIndex(of: field) else { throw CoFIDLoadError.missingField(field) }
            return at
        }
        let id = try position("id"), name = try position("name"), group = try position("group")
        let sodium = try position("sodiumMg")
        let fibreAOAC = try position("fibreAOACG"), fibreNSP = try position("fibreNSPG")
        // Nutrients stored under their own name; salt and fibre are worked out below.
        var direct: [(Nutrient, Int)] = []
        for nutrient in Nutrient.allCases where nutrient != .saltG && nutrient != .fibreG {
            direct.append((nutrient, try position(nutrient.rawValue)))
        }

        var foods: [CoFIDFood] = []
        foods.reserveCapacity(rows.count)
        for (number, row) in rows.enumerated() {
            guard row.count == fields.count,
                  let foodID = row[id] as? String, !foodID.isEmpty,
                  let foodName = row[name] as? String, !foodName.isEmpty,
                  let foodGroup = row[group] as? String
            else { throw CoFIDLoadError.badRow(number) }
            var values: [Nutrient: Double] = [:]
            for (nutrient, at) in direct {
                if let amount = Self.number(row[at]) { values[nutrient] = amount }
            }
            // N3: salt = sodium x 2.5 (sodium in mg, salt in g).
            if let sodiumMg = Self.number(row[sodium]) { values[.saltG] = sodiumMg * 2.5 / 1000 }
            // UK labels and SACN's 30 g a day use AOAC fibre. CoFID has it for about half its foods; otherwise its
            // older NSP figure is used, which reads lower, so the app never over-counts fibre.
            if let fibre = Self.number(row[fibreAOAC]) ?? Self.number(row[fibreNSP]) { values[.fibreG] = fibre }
            foods.append(CoFIDFood(id: foodID, name: foodName, group: foodGroup, per100g: Nutrients(values)))
        }
        return CoFIDTable(
            edition: root["edition"] as? String ?? "",
            licence: root["licence"] as? String ?? "",
            foods: foods)
    }

    public func food(id: String) -> CoFIDFood? {
        indexByID[id].map { foods[$0] }
    }

    /// The owner's search: every word typed must start a word in the food's name ("cour" finds courgette).
    /// Names that start with the first word come first, then shorter (plainer) names.
    public func search(_ text: String, limit: Int = 30) -> [CoFIDFood] {
        let query = Self.words(Self.fold(text))
        guard !query.isEmpty else { return [] }
        var hits: [(rank: Int, length: Int, position: Int)] = []
        for position in foods.indices {
            let words = nameWords[position]
            guard query.allSatisfy({ part in words.contains { $0.hasPrefix(part) } }) else { continue }
            let rank = words.first.map { $0.hasPrefix(query[0]) } == true ? 0 : 1
            hits.append((rank, foldedNames[position].count, position))
        }
        hits.sort { ($0.rank, $0.length, $0.position) < ($1.rank, $1.length, $1.position) }
        return hits.prefix(limit).map { foods[$0.position] }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_GB"))
    }

    static func words(_ text: String) -> [Substring] {
        text.split { !$0.isLetter && !$0.isNumber }
    }

    /// JSON numbers come back as Int, Double or NSNumber depending on the platform; null is unknown.
    private static func number(_ value: Any) -> Double? {
        switch value {
        case let double as Double: return double
        case let int as Int: return Double(int)
        case let number as NSNumber: return number.doubleValue
        default: return nil
        }
    }
}
