import EZFeedRules
import Foundation
import SwiftData
import Testing
@testable import EZFeedDev

/// E50, ENG-T9: each stored type comes back equal, and the store only grows (E26). Made-up data only.
@MainActor
struct StoreRoundTripTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try StoreOpen.inMemory()
    }

    /// Every nutrient with its own value, so a swapped or dropped one shows.
    static let every = Nutrients(Dictionary(uniqueKeysWithValues: Nutrient.allCases.enumerated().map {
        ($1, Double($0) + 0.5)
    }))

    static let refs: [FoodRef] = [.cofid("13-145"), .packet(barcode: "5000000000000"), .own(UUID()), .recipe(UUID())]

    @Test func e50_aFoodComesBackEqualForEverySource() throws {
        for ref in Self.refs {
            let food = Food(id: ref, name: "Made-up oat bar", per100g: Self.every, portionGrams: 35, group: "AI",
                            kind: [.drink, .liver], ingredientsKnown: false, ingredientsText: "oats, honey",
                            packName: "Made-up bar no. 7")
            context.insert(FoodRecord(food))
        }
        try context.save()
        let back = try context.fetch(FetchDescriptor<FoodRecord>()).map(\.food)
        #expect(Set(back.map(\.id)) == Set(Self.refs))
        for food in back {
            #expect(food.per100g == Self.every)
            #expect(food.portionGrams == 35 && food.group == "AI" && food.kind == [.drink, .liver])
            #expect(food.ingredientsKnown == false && food.ingredientsText == "oats, honey")
            #expect(food.name == "Made-up oat bar" && food.packName == "Made-up bar no. 7")
        }
    }

    @Test func e50_aLogEntryComesBackEqual() throws {
        let entry = LogEntry(id: UUID(), eatenAt: at("2026-12-09T00:30"), foodDay: FoodDay(year: 2026, month: 12, day: 8),
                             name: "Made-up toast", grams: 62.5, nutrients: Self.every, food: .own(UUID()),
                             group: "AB", kind: .oilyFish, ingredientsKnown: false)
        context.insert(LogRecord(entry, via: "check", logSeconds: 7))
        try context.save()
        let record = try #require(try context.fetch(FetchDescriptor<LogRecord>()).first)
        #expect(record.entry == entry)
        #expect(record.logSeconds == 7 && record.via == "check")
    }

    /// A field added to a rules type must be added to its record too: this list fails until the round trips above
    /// cover it.
    @Test func e50_theRoundTripsCoverEveryField() {
        let food = Food(id: .own(UUID()), name: "", per100g: Nutrients([:]))
        #expect(Set(Mirror(reflecting: food).children.compactMap(\.label)) == [
            "id", "name", "per100g", "portionGrams", "group", "kind", "ingredientsKnown", "ingredientsText",
            "packName",
        ])
        let entry = LogWriter.entry(for: food, grams: 1, eatenAt: Date(), calendar: london)
        #expect(Set(Mirror(reflecting: entry).children.compactMap(\.label)) == [
            "id", "eatenAt", "foodDay", "name", "grams", "nutrients", "food", "group", "kind", "ingredientsKnown",
        ])
    }

    @Test func e26_anOlderBuildSkipsNutrientsItDoesNotKnow() {
        let data = Data(#"{"energyKcal":100,"vitaminZz":3}"#.utf8)
        #expect(NutrientsCoding.decode(data) == Nutrients([.energyKcal: 100]))
        #expect(NutrientsCoding.decode(NutrientsCoding.encode(Self.every)) == Self.every)
    }

    /// E26: every field in Schema/ezfeed-schema.json still exists, and every field in the app is listed there.
    @Test func e26_theStoreOnlyGrows() throws {
        struct File: Decodable { let entities: [String: [String]] }
        let data = try Data(contentsOf: projectRoot.appending(path: "Schema/ezfeed-schema.json"))
        let listed = try JSONDecoder().decode(File.self, from: data).entities
        var current: [String: Set<String>] = [:]
        for entity in Schema(StoreSchema.models).entities {
            current[entity.name] = Set(entity.attributes.map(\.name)).union(entity.relationships.map(\.name))
        }
        #expect(Set(listed.keys) == Set(current.keys))
        for (entity, fields) in listed {
            let lost = Set(fields).subtracting(current[entity] ?? [])
            #expect(lost.isEmpty, "E26: \(entity) lost \(lost.sorted()); never rename or remove a field")
        }
        for (entity, fields) in current {
            let unlisted = fields.subtracting(listed[entity] ?? [])
            #expect(unlisted.isEmpty, "E26: add \(unlisted.sorted()) to Schema/ezfeed-schema.json under \(entity)")
        }
    }

    /// N10, CEO-6: Health readings are read fresh and never saved in the synced profile.
    @Test func n10_theSyncedProfileHoldsNoHealthReadings() throws {
        let entity = try #require(Schema(StoreSchema.models).entities.first { $0.name == "ProfileRecord" })
        let names = entity.attributes.map { $0.name.lowercased() }
        for word in ["health", "resting", "active", "basal", "heart", "watch"] {
            #expect(!names.contains { $0.contains(word) }, "N10: ProfileRecord has a \(word) field")
        }
    }

    @Test func dr10_backupIsOffWithNoICloudAccount() {
        #expect(AppModel.backupOff(isSample: false, hasICloudAccount: false))
        #expect(!AppModel.backupOff(isSample: false, hasICloudAccount: true))
        #expect(!AppModel.backupOff(isSample: true, hasICloudAccount: false))
    }
}

/// DX-T5, DX15: a store that will not open is left exactly as it was.
struct StoreOpenTests {
    @Test func dxT5_aStoreThatWillNotOpenIsLeftExactlyAsItWas() throws {
        let folder = URL.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "EZFeed.store")
        let junk = Data("made-up bytes, not a database".utf8) + Data(repeating: 7, count: 8192)
        try junk.write(to: url)

        let outcome = StoreOpen.open(at: url, iCloud: false)

        guard case .failed = outcome else {
            Issue.record("the junk store opened")
            return
        }
        #expect(try Data(contentsOf: url) == junk)
    }
}
