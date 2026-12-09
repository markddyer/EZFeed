import Foundation

/// A packet read from Open Food Facts (Part 5): the label values per 100 g, the portion and pack size (N8), the
/// ingredients and a food type for the CoFID link (N9). Only the barcode number is sent (N10).
public struct PacketInfo: Sendable, Equatable {
    public var barcode: String
    public var name: String
    /// The 8 label values the product gives (N9). A value it does not give is unknown, never zero.
    public var per100g: Nutrients
    public var portionGrams: Double?
    public var packGrams: Double?
    public var ingredients: String
    /// For the N9 short list: the most specific English category, for example "oat bars".
    public var foodType: String
    public var isDrink: Bool

    public init(barcode: String, name: String, per100g: Nutrients, portionGrams: Double? = nil, packGrams: Double? = nil,
                ingredients: String = "", foodType: String = "", isDrink: Bool = false) {
        self.barcode = barcode
        self.name = name
        self.per100g = per100g
        self.portionGrams = portionGrams
        self.packGrams = packGrams
        self.ingredients = ingredients
        self.foodType = foodType
        self.isDrink = isDrink
    }

    /// N9: the label values the product does not give.
    public var missingLabelValues: [Nutrient] { Nutrient.label.filter { per100g[$0] == nil } }
}

/// N2 (owner's choice C, 9 Dec 2026): one UK packet from a name search, enough to list it. Picking it reads the whole
/// product by its barcode (`OpenFoodFacts.url(barcode:)`), as a scan does.
public struct PacketHit: Sendable, Equatable, Identifiable {
    public var barcode: String
    public var name: String
    public var brand: String
    public var energyKcal: Double

    public var id: String { barcode }

    public init(barcode: String, name: String, brand: String, energyKcal: Double) {
        self.barcode = barcode
        self.name = name
        self.brand = brand
        self.energyKcal = energyKcal
    }
}

public enum OpenFoodFacts {
    public enum Failure: Error, Equatable {
        /// Not in Open Food Facts: the app offers a label photo.
        case notFound
        /// Found, but with no name or no label values: also a label photo.
        case partial
        case unreadable
    }

    /// The lookup address: product API v2 with only the fields used. Barcodes are digits only.
    public static func url(barcode: String) -> URL? {
        guard isBarcode(barcode) else { return nil }
        let fields = "product_name,product_name_en,brands,quantity,product_quantity,serving_size,serving_quantity,"
            + "nutriments,ingredients_text_en,ingredients_text,categories_tags"
        return URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=\(fields)")
    }

    /// EAN-8, UPC-A, EAN-13 and GTIN-14 are 8 to 14 digits.
    public static func isBarcode(_ text: String) -> Bool {
        (8...14).contains(text.count) && text.allSatisfy { $0.isASCII && $0.isNumber }
    }

    public static func parse(_ data: Data, barcode: String) -> Result<PacketInfo, Failure> {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(.unreadable)
        }
        guard number(root["status"]) == 1, let product = root["product"] as? [String: Any] else {
            return .failure(.notFound)
        }
        let nutriments = product["nutriments"] as? [String: Any] ?? [:]
        let keys: [(Nutrient, String)] = [
            (.energyKcal, "energy-kcal_100g"), (.fatG, "fat_100g"), (.saturatesG, "saturated-fat_100g"),
            (.carbohydrateG, "carbohydrates_100g"), (.sugarsG, "sugars_100g"), (.fibreG, "fiber_100g"),
            (.proteinG, "proteins_100g"), (.saltG, "salt_100g"),
            // N16: some packs give omega-3; it then wins over the CoFID link's figure.
            (.omega3G, "omega-3-fat_100g"),
        ]
        var values = Nutrients()
        for (nutrient, key) in keys {
            values[nutrient] = number(nutriments[key])
        }
        if values[.energyKcal] == nil, let kilojoules = number(nutriments["energy-kj_100g"]) {
            values[.energyKcal] = (kilojoules / 4.184).rounded()
        }
        let name = [product["product_name_en"], product["product_name"]]
            .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        guard !name.isEmpty, !values.values.isEmpty else { return .failure(.partial) }
        let ingredients = [product["ingredients_text_en"], product["ingredients_text"]]
            .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        let categories = (product["categories_tags"] as? [String]) ?? []
        let english = categories.filter { $0.hasPrefix("en:") }.map { String($0.dropFirst(3)).replacingOccurrences(of: "-", with: " ") }
        let isDrink = categories.contains("en:beverages") && !categories.contains("en:dried-products-to-be-rehydrated")
        return .success(PacketInfo(
            barcode: barcode, name: String(name.prefix(60)), per100g: values,
            portionGrams: grams(product["serving_quantity"]).flatMap { (1...3_000).contains($0) ? $0 : nil },
            packGrams: grams(product["product_quantity"]).flatMap { (1...10_000).contains($0) ? $0 : nil },
            ingredients: ingredients, foodType: english.last ?? "", isDrink: isDrink
        ))
    }

    /// N2 (owner's choice C, 9 Dec 2026): a name search for a food no table has, UK packets only. Only the food's
    /// words are sent (N10), as plain lower-case words, so they cannot change the search's own rules.
    public static func searchURL(words: String) -> URL? {
        let plain = String(words.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " })
        let query = plain.split(separator: " ").prefix(8).joined(separator: " ")
        guard !query.isEmpty, var parts = URLComponents(string: "https://search.openfoodfacts.org/search") else {
            return nil
        }
        parts.queryItems = [
            URLQueryItem(name: "q", value: query + " countries:\"en:united-kingdom\""),
            URLQueryItem(name: "page_size", value: "20"),
            URLQueryItem(name: "langs", value: "en"),
            URLQueryItem(name: "fields", value: "code,product_name,product_name_en,brands,nutriments"),
        ]
        return parts.url
    }

    /// The search's packets with a barcode, a name and an energy figure, in its order; nil when unreadable.
    public static func parseSearch(_ data: Data) -> [PacketHit]? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let hits = root["hits"] as? [[String: Any]] else { return nil }
        var found: [PacketHit] = []
        for hit in hits {
            guard let code = hit["code"] as? String, isBarcode(code), !found.contains(where: { $0.barcode == code }) else {
                continue
            }
            let name = [hit["product_name_en"], hit["product_name"]]
                .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""
            let nutriments = hit["nutriments"] as? [String: Any] ?? [:]
            let kcal = number(nutriments["energy-kcal_100g"])
                ?? number(nutriments["energy-kj_100g"]).map { ($0 / 4.184).rounded() }
            guard !name.isEmpty, let kcal, kcal.isFinite, (0...900).contains(kcal) else { continue }
            // Brands come as a list or as text; tags look like "xx:mae-ploy".
            let brands = (hit["brands"] as? [String]) ?? ((hit["brands"] as? String).map { [$0] } ?? [])
            let brand = brands.first.map { $0.replacingOccurrences(of: "^[a-z]{2}:", with: "", options: .regularExpression) }
            found.append(PacketHit(barcode: code, name: String(name.prefix(60)), brand: String((brand ?? "").prefix(30)),
                                   energyKcal: kcal))
        }
        return found
    }

    /// Open Food Facts gives numbers as numbers or as text, depending on the product.
    static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let int = value as? Int { return Double(int) }
        if let double = value as? Double { return double }
        if let text = value as? String { return Double(text.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }

    static func grams(_ value: Any?) -> Double? {
        guard let grams = number(value), grams.isFinite, grams > 0 else { return nil }
        return grams
    }
}
