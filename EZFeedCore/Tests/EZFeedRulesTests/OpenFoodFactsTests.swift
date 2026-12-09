import Foundation
import Testing
@testable import EZFeedRules

// Made-up Open Food Facts answers in the API v2 shape (no real product).
private let found = """
{"code":"5000000000017","status":1,"status_verbose":"product found","product":{
 "product_name":"Made-up Oat Bar","brands":"Nobody","quantity":"5 x 40 g","product_quantity":"200",
 "serving_size":"40 g","serving_quantity":40,
 "ingredients_text_en":"Oats (55%), honey, sunflower oil.",
 "categories_tags":["en:snacks","en:sweet-snacks","en:cereal-bars","en:oat-bars"],
 "nutriments":{"energy-kcal_100g":441,"fat_100g":18,"saturated-fat_100g":"3.2","carbohydrates_100g":58,
  "sugars_100g":21,"proteins_100g":9.1,"salt_100g":0.45}}}
"""

@Suite struct OpenFoodFactsTests {
    @Test func part5_foundProductGivesItsLabelValues() throws {
        let packet = try OpenFoodFacts.parse(Data(found.utf8), barcode: "5000000000017").get()
        #expect(packet.name == "Made-up Oat Bar")
        #expect(packet.per100g[.energyKcal] == 441)
        #expect(packet.per100g[.saturatesG] == 3.2)
        #expect(packet.portionGrams == 40)
        #expect(packet.packGrams == 200)
        #expect(packet.foodType == "oat bars")
        #expect(!packet.isDrink)
    }

    @Test func n9_fibreNotGivenIsMissingNotZero() throws {
        let packet = try OpenFoodFacts.parse(Data(found.utf8), barcode: "5000000000017").get()
        #expect(packet.per100g[.fibreG] == nil)
        #expect(packet.missingLabelValues == [.fibreG])
    }

    @Test func part5_unknownBarcodeIsNotFound() {
        let data = Data(#"{"code":"5000000000024","status":0,"status_verbose":"product not found"}"#.utf8)
        #expect(OpenFoodFacts.parse(data, barcode: "5000000000024") == .failure(.notFound))
    }

    @Test func part5_productWithNoValuesIsPartial() {
        let data = Data(#"{"status":1,"product":{"product_name":"Mystery tin","nutriments":{}}}"#.utf8)
        #expect(OpenFoodFacts.parse(data, barcode: "5000000000031") == .failure(.partial))
    }

    @Test func part5_kilojoulesOnlyBecomeKcal() throws {
        let data = Data(#"{"status":1,"product":{"product_name":"Tin","nutriments":{"energy-kj_100g":1845}}}"#.utf8)
        #expect(try OpenFoodFacts.parse(data, barcode: "50000000").get().per100g[.energyKcal] == 441)
    }

    @Test func n9_missingLabelValueComesFromTheLinkMarkedEstimated() throws {
        let table = try CoFIDTable.bundled()
        let linked = try #require(table.search("oats", limit: 1).first)
        let packet = try OpenFoodFacts.parse(Data(found.utf8), barcode: "5000000000017").get()
        let merged = PacketNutrients.merge(name: packet.name, label: packet.per100g, isDrink: false, linked: linked)
        #expect(merged.per100g[.energyKcal] == 441)
        #expect(merged.per100g[.fibreG] == linked.per100g[.fibreG])
        #expect(merged.estimated == (linked.per100g[.fibreG] == nil ? [] : [.fibreG]))
        #expect(merged.per100g[.ironMg] == linked.per100g[.ironMg])
        #expect(merged.group == linked.group)
    }

    @Test func n9_noLinkLeavesVitaminsUnknown() throws {
        let packet = try OpenFoodFacts.parse(Data(found.utf8), barcode: "5000000000017").get()
        let merged = PacketNutrients.merge(name: packet.name, label: packet.per100g, isDrink: false, linked: nil)
        #expect(merged.per100g[.fibreG] == nil)
        #expect(merged.per100g[.ironMg] == nil)
        #expect(merged.estimated.isEmpty)
    }

    @Test func n16_packOmega3WinsOverTheLinkAndTheLinkFillsItOtherwise() throws {
        let mackerel = try #require(try CoFIDTable.bundled().food(id: "16-393"))  // 4.05 g omega-3
        let tin = Data(#"{"status":1,"product":{"product_name":"Made-up Mackerel in Water","nutriments":{"energy-kcal_100g":200,"omega-3-fat_100g":2.25}}}"#.utf8)
        let packet = try OpenFoodFacts.parse(tin, barcode: "5000000000048").get()
        #expect(packet.per100g[.omega3G] == 2.25)
        let fromPack = PacketNutrients.merge(name: packet.name, label: packet.per100g, isDrink: false, linked: mackerel)
        #expect(fromPack.per100g[.omega3G] == 2.25)
        #expect(fromPack.kind.contains(.oilyFish))
        let fromLink = PacketNutrients.merge(name: packet.name, label: Nutrients([.energyKcal: 200]), isDrink: false,
                                             linked: mackerel)
        #expect(fromLink.per100g[.omega3G] == 4.05)
        #expect(!fromLink.estimated.contains(.omega3G))
        let noLink = PacketNutrients.merge(name: packet.name, label: Nutrients([.energyKcal: 200]), isDrink: false,
                                           linked: nil)
        #expect(noLink.per100g[.omega3G] == nil)
    }

    @Test func n3_unlinkedLiverPatePacketStillCountsAsLiver() {
        let merged = PacketNutrients.merge(name: "Brussels Pâté", label: Nutrients([.energyKcal: 300]), isDrink: false,
                                           linked: nil)
        #expect(merged.kind.contains(.liver))
    }

    @Test func n10_onlyTheBarcodeIsSent() {
        let url = OpenFoodFacts.url(barcode: "5000000000017")
        #expect(url?.host == "world.openfoodfacts.org")
        #expect(url?.path == "/api/v2/product/5000000000017.json")
        #expect(OpenFoodFacts.url(barcode: "50000abc") == nil)
        #expect(OpenFoodFacts.url(barcode: "1234") == nil)
    }
}

// Made-up answer in the shape of search.openfoodfacts.org (no real product).
private let searchAnswer = """
{"count":4,"page":1,"hits":[
 {"code":"5000000000024","product_name":"Made-up Green Curry Paste","brands":["xx:Nobody Foods"],
  "nutriments":{"energy-kcal_100g":110,"salt_100g":4.5}},
 {"code":"5000000000024","product_name":"Made-up Green Curry Paste","brands":["xx:Nobody Foods"],
  "nutriments":{"energy-kcal_100g":110}},
 {"code":"5000000000031","product_name":"","product_name_en":"Made-up Paste, kJ only","brands":"Somebody",
  "nutriments":{"energy-kj_100g":418.4}},
 {"code":"5000000000048","product_name":"No figures","nutriments":{}},
 {"code":"not-a-barcode","product_name":"Bad code","nutriments":{"energy-kcal_100g":90}}
]}
"""

struct OpenFoodFactsSearchTests {
    @Test func n2_aNameSearchAsksForUKPacketsWithPlainWordsOnly() throws {
        // Owner's choice C (9 Dec 2026): only the food's words leave the phone (N10), as plain words.
        let url = try #require(OpenFoodFacts.searchURL(words: "Thai green curry paste: \"red\" (AND) OR"))
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.host == "search.openfoodfacts.org")
        let query = parts.queryItems?.first { $0.name == "q" }?.value
        #expect(query == "thai green curry paste red and or countries:\"en:united-kingdom\"")
        #expect(OpenFoodFacts.searchURL(words: " ,; ") == nil)
    }

    @Test func n2_aNameSearchListsPacketsWithABarcodeANameAndEnergy() throws {
        let hits = try #require(OpenFoodFacts.parseSearch(Data(searchAnswer.utf8)))
        #expect(hits.map(\.barcode) == ["5000000000024", "5000000000031"])
        #expect(hits[0] == PacketHit(barcode: "5000000000024", name: "Made-up Green Curry Paste",
                                     brand: "Nobody Foods", energyKcal: 110))
        // Energy in kJ only: worked out in kcal. A brand given as text is kept.
        #expect(hits[1].energyKcal == 100)
        #expect(hits[1].brand == "Somebody")
        #expect(OpenFoodFacts.parseSearch(Data("not json".utf8)) == nil)
    }
}
