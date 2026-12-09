import Foundation
import Testing
@testable import EZFeedRules

@Suite struct CoFIDTableTests {
    static let table: CoFIDTable = try! CoFIDTable.bundled()

    @Test func e46_bundledTableHoldsEveryCoFIDFood() {
        let extra = ["mix-", "usda-", "afcd-"]
        #expect(Self.table.foods.filter { food in !extra.contains(where: food.id.hasPrefix) }.count == 2887)
        #expect(Self.table.foods.count == 2887 + 4 + 3 + CoFIDTable.mixes.count)
        #expect(Self.table.edition == "CoFID 2021")
        #expect(Self.table.licence.contains("Open Government Licence v3.0"))
    }

    @Test func n2_fishAndOysterSauceComeFromTheUSTable() throws {
        // Owner's choice A (9 Dec 2026): foods CoFID lacks come from USDA FoodData Central, named "(USDA)".
        let fish = try #require(Self.table.food(id: "usda-174531"))
        #expect(fish.name == "Sauce, fish, ready-to-serve (USDA)")
        #expect(fish.per100g[.energyKcal] == 35)
        // N3: salt = sodium x 2.5; fish sauce is very salty.
        #expect(abs((fish.per100g[.saltG] ?? 0) - 7_851 * 2.5 / 1_000) < 0.001)
        // Not measured by USDA: unknown, never zero.
        #expect(fish.per100g[.iodineUg] == nil)
        let oyster = try #require(Self.table.food(id: "usda-174529"))
        #expect(oyster.name == "Sauce, oyster, ready-to-serve (USDA)")
        // Carbohydrate as CoFID counts it: USDA's "by difference" less fibre.
        #expect(abs((oyster.per100g[.carbohydrateG] ?? 0) - 10.62) < 0.001)
    }

    @Test func n2_thaiFoodsComeFromTheAustralianAndUSTables() throws {
        // Owner's choice C (9 Dec 2026): FSANZ's lab figures for foods CoFID lacks, named "(Australia)".
        let paste = try #require(Self.table.food(id: "afcd-F006469"))
        #expect(paste.name == "Paste, green curry, commercial (Australia)")
        #expect(abs((paste.per100g[.energyKcal] ?? 0) - 110.2) < 0.001)
        // N3: salt = sodium x 2.5.
        #expect(abs((paste.per100g[.saltG] ?? 0) - 1_807 * 2.5 / 1_000) < 0.001)
        let shrimp = try #require(Self.table.food(id: "afcd-F006476"))
        #expect(abs((shrimp.per100g[.saltG] ?? 0) - 15) < 0.001)
        // UK soured cream is about 18% fat, FSANZ's light sour cream; its omega-3 is not given: unknown.
        let cream = try #require(Self.table.food(id: "afcd-F003267"))
        #expect(cream.name == "Cream, soured, about 18% fat (Australia)")
        #expect(abs((cream.per100g[.fatG] ?? 0) - 19.7) < 0.001)
        #expect(cream.per100g[.omega3G] == nil)
        let lemongrass = try #require(Self.table.food(id: "usda-168573"))
        #expect(lemongrass.name == "Lemon grass (citronella), raw (USDA)")
        #expect(lemongrass.per100g[.energyKcal] == 99)
        // Sixth accuracy test: almond butter, so "nut butter (we used almond)" has a true food.
        let almond = try #require(Self.table.food(id: "usda-168588"))
        #expect(almond.name == "Nuts, almond butter, plain, without salt added (USDA)")
    }

    @Test func n2_mixedBerriesAreHalfRaspberriesAndHalfBlueberries() throws {
        // Owner's choice C (9 Dec 2026): CoFID has no mixed berries, so the app makes them from CoFID's own foods.
        let mix = try #require(Self.table.food(id: "mix-berries"))
        let raspberries = try #require(Self.table.food(id: "14-375"))
        let blueberries = try #require(Self.table.food(id: "14-325"))
        #expect(mix.name == "Berries, mixed, raspberries and blueberries, raw")
        #expect(mix.group == raspberries.group)
        for nutrient in Nutrient.allCases {
            if let first = raspberries.per100g[nutrient], let second = blueberries.per100g[nutrient] {
                #expect(abs((mix.per100g[nutrient] ?? -1) - (first + second) / 2) < 0.000_1, "\(nutrient)")
            } else {
                // Unknown in either part: unknown, never a low guess.
                #expect(mix.per100g[nutrient] == nil, "\(nutrient)")
            }
        }
    }

    @Test func e46_valuesArePer100gAndTraceIsZero() throws {
        let ackee = try #require(Self.table.food(id: "13-145"))
        #expect(ackee.name == "Ackee, canned, drained")
        #expect(ackee.group == "DG")
        #expect(ackee.per100g[.energyKcal] == 151)
        #expect(ackee.per100g[.proteinG] == 2.9)
        #expect(ackee.per100g[.iodineUg] == 0)  // "Tr" in CoFID
    }

    @Test func n3_unmeasuredValueIsUnknownNeverZero() throws {
        let ackee = try #require(Self.table.food(id: "13-145"))
        #expect(ackee.per100g[.saturatesG] == nil)  // "N" in CoFID
        #expect(ackee.per100g[.seleniumUg] == nil)
        #expect(ackee.per100g[.fibreG] == nil)  // no fibre figure of either kind
    }

    @Test func n16_omega3IsCoFIDsTotalN3AndUnknownWhenNotMeasured() throws {
        let mackerel = try #require(Self.table.food(id: "16-393"))
        #expect(mackerel.name == "Mackerel, flesh only, raw")
        #expect(mackerel.per100g[.omega3G] == 4.05)
        #expect(try #require(Self.table.food(id: "11-1144")).per100g[.omega3G] == nil)
        let cofid = Self.table.foods.filter { !$0.id.hasPrefix("usda-") && !$0.id.hasPrefix("mix-") }
        #expect(cofid.filter { $0.per100g[.omega3G] != nil }.count == 635)
    }

    @Test func n3_saltIsSodiumTimesTwoAndAHalf() throws {
        let ackee = try #require(Self.table.food(id: "13-145"))  // sodium 240 mg
        #expect(abs(try #require(ackee.per100g[.saltG]) - 0.6) < 0.000_001)
    }

    @Test func e46_fibreUsesAOACAndFallsBackToNSP() throws {
        let appleSauce = try #require(Self.table.food(id: "17-851"))  // AOAC 1.4, NSP 1.3
        #expect(appleSauce.per100g[.fibreG] == 1.4)
        let agar = try #require(Self.table.food(id: "13-146"))  // NSP only
        #expect(agar.per100g[.fibreG] == 81.1)
    }

    @Test func e46_repeatedCoFIDCodeGetsItsOwnID() throws {
        #expect(Self.table.food(id: "13-669")?.name == "Aubergine, flesh and skin, roasted in rapeseed oil")
        #expect(Self.table.food(id: "13-669#2")?.name == "Watercress, raw")
        #expect(Set(Self.table.foods.map(\.id)).count == Self.table.foods.count)
    }

    // N2: the owner finds a food from a few letters. (CoFID 2021 has no sumac, so the plan's example uses courgette.)
    @Test func n2_aFewLettersFindTheFood() throws {
        let results = Self.table.search("cour")
        #expect(results.count >= 4)
        #expect(results.prefix(4).allSatisfy { $0.name.hasPrefix("Courgette") })
        #expect(results.allSatisfy { $0.name.lowercased().contains("courgette") })
    }

    @Test func n2_searchNeedsEveryWordAndIgnoresCaseAndAccents() throws {
        let results = Self.table.search("PÂTÉ liv")
        #expect(results.map(\.name).contains("Pate, liver"))
        #expect(!results.map(\.name).contains("Pate, tuna"))
        #expect(Self.table.search("   ").isEmpty)
        #expect(Self.table.search("zzzz").isEmpty)
    }

    @Test func n2_namesStartingWithTheWordComeFirst() throws {
        let results = Self.table.search("onion", limit: 50)
        let first = try #require(results.first)
        #expect(first.name.hasPrefix("Onion"))
        let firstOther = results.firstIndex { !$0.name.lowercased().hasPrefix("onion") } ?? results.count
        #expect(results[firstOther...].allSatisfy { !$0.name.lowercased().hasPrefix("onion") })
    }

    @Test func e46_badFileIsRefused() {
        #expect(throws: CoFIDLoadError.notReadable) { try CoFIDTable.load(from: Data("not json".utf8)) }
        let missing = Data(#"{"fields": ["id", "name"], "foods": []}"#.utf8)
        #expect(throws: CoFIDLoadError.missingField("group")) { try CoFIDTable.load(from: missing) }
    }

    @Test func e2_nutrientsScaleByGramsAndKeepUnknowns() {
        let per100g = Nutrients([.energyKcal: 200, .saltG: 1.0])
        let portion = per100g.forGrams(30)
        #expect(portion[.energyKcal] == 60)
        #expect(abs(portion[.saltG]! - 0.3) < 0.000_001)
        #expect(portion[.fibreG] == nil)
    }
}
