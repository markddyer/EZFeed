import EZFeedRules
import Foundation
import SwiftData

// The stored records (ENG-T9, E28): SwiftData with its built-in iCloud sync. iCloud data only grows (E26): add
// fields with defaults; never rename or delete one. Every field has a default, as iCloud sync needs.
// `Schema/ezfeed-schema.json` lists every field; `SchemaTests` fails if one goes missing.
//
// Health readings are never stored here (CEO-6, N10): only weight and height the owner typed.

@Model final class ProfileRecord {
    var createdAt: Date = Date()
    /// 0 until set.
    var birthYear: Int = 0
    var birthMonth: Int = 0
    var sex: String = ""
    /// Typed by the owner; used only when Apple Health has none (CEO-6).
    var typedHeightCm: Double = 0
    var typedWeightKg: Double = 0
    var typedWeightAt: Date?
    var activity: String = ActivityLevel.typical.rawValue
    var goal: String = Goal.eatBetter.rawValue
    var pregnant: Bool = false
    var breastfeeding: Bool = false
    /// N7: the eating window, minutes after midnight.
    var firstMealMinute: Int = 7 * 60
    var lastMealMinute: Int = 21 * 60
    /// DR-12: when each meal time ends.
    var breakfastEnds: Int = 10 * 60 + 30
    var lunchEnds: Int = 14 * 60 + 30
    var eveningMealEnds: Int = 20 * 60 + 30
    /// D14: the "never" list.
    var neverWords: [String] = []
    /// Owner, 11 Dec 2026: foods the owner is "not keen on"; only the weekly hunt uses them.
    var dislikedWords: [String] = []
    var mealReminders: Bool = true
    /// N5: "BMI already healthy." is shown once.
    var bmiNoteShown: Bool = false
    /// The first food day of use, for "Logged days: 9 of 10" (CEO-11).
    var startedOn: String = ""
    /// DR-11: the first run's kitchen list and scan steps are done or skipped (build step 3).
    var kitchenStepDone: Bool = false
    /// N14: shopping list foods marked "staple" once, then hidden (`ShoppingItem.id`; build step 5).
    var stapleKeys: [String] = []

    init() {}
}

@Model final class FoodRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    /// `FoodRef`: own, cofid, packet or recipe, and its value.
    var refKind: String = "own"
    var refValue: String = ""
    var name: String = ""
    /// Per 100 g, as JSON (`NutrientsCoding`), so new nutrients need no new field.
    var per100gJSON: Data = Data()
    /// 0 when unknown (N8).
    var portionGrams: Double = 0
    var group: String = ""
    var kindRaw: Int = 0
    var ingredientsKnown: Bool = true
    var ingredientsText: String = ""
    var liked: Bool = false
    var handsOnMinutes: Double = 0
    var washingUpItems: Int = 0

    // Build step 3: packets and label photos (Part 5, N8, N9, N12). Added fields only (E26).
    /// Part 2: where the food came from: "" (CoFID or own), "barcode", "labelPhoto", "kitchenList".
    var source: String = ""
    /// N9: the pack's own label values per 100 g, as JSON. `per100gJSON` holds them merged with the CoFID link.
    var labelJSON: Data = Data()
    /// N9: the linked CoFID food's ID; "" not matched yet; "none" when no CoFID food is close.
    var vitaminsFrom: String = ""
    /// N9: label values filled from the CoFID link ("estimated").
    var estimatedNutrients: [String] = []
    /// CEO-8 (3): label values read but out of range, for the owner to fix; never counted.
    var unclearNutrients: [String] = []
    /// N9: the food type for the CoFID short list ("oat bars").
    var foodType: String = ""
    var isDrink: Bool = false
    /// N8: the pack size in grams; 0 when unknown.
    var packGrams: Double = 0
    /// N12: label photos saved and waiting to be read ("Reading later"). DR-34: `labelTries` counts the tries that
    /// failed with signal; at `labelTryLimit` the label is given up ("Can't read the label.").
    var readingLater: Bool = false
    /// N12: label reads tried; automatic tries stop after 3.
    var labelTries: Int = 0
    /// N12: the nutrition table photo, kept until it is read (resized, N11).
    @Attribute(.externalStorage) var labelPhoto: Data?
    @Attribute(.externalStorage) var ingredientsPhoto: Data?

    /// Owner, 10 December 2026: the owner's own name for a scanned food; "" when there is none. `name` stays the
    /// pack's, because rules read it (N3, N9, D14). Nothing but the owner's edit changes this (E3).
    var ownName: String = ""

    init() {}
}

@Model final class LogRecord {
    var id: UUID = UUID()
    var eatenAt: Date = Date()
    /// DR-14: "2026-12-08".
    var foodDay: String = ""
    var name: String = ""
    var grams: Double = 0
    /// For `grams`, as JSON (`NutrientsCoding`). E2: the entry's own copy.
    var nutrientsJSON: Data = Data()
    var refKind: String = ""
    var refValue: String = ""
    var group: String = ""
    var kindRaw: Int = 0
    var ingredientsKnown: Bool = true
    var loggedAt: Date = Date()
    /// ENG-T21: seconds from starting to log to saving; -1 when not measured.
    var logSeconds: Double = -1
    /// How it was logged: card, recent, sameAsYesterday, typeIt, fridge, food.
    var via: String = ""

    init() {}
}

/// Part 6: a copied recipe (build step 4). Its library food (portion = one serving) is a `FoodRecord` with
/// `refKind` "recipe" and this record's ID, kept in step by `AppModel.syncRecipeFood`.
@Model final class RecipeRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    /// E16, E61: the page's public link, tidied (https, no "?" or "#" part).
    var link: String = ""
    var name: String = ""
    /// 0 when unknown.
    var servings: Double = 0
    /// E3: "page", "ai" or "owner".
    var servingsSetBy: String = "page"
    var yieldText: String = ""
    var prepMinutes: Int = 0
    var cookMinutes: Int = 0
    /// The lazy score's inputs (Part 2), from the check.
    var handsOnMinutes: Double = 0
    var washingUpItems: Int = 0
    var freezesWell: Bool = false
    var method: [String] = []
    /// N2: the ingredient lines, as JSON of `[RecipeLine]` (read and written whole).
    var linesJSON: Data = Data()
    /// DR-25: the check's fixes with their before and after values, as JSON of `[RecipeFix]`.
    var fixesJSON: Data = Data()
    /// N1: the page's own figures per serving, as JSON of `PageFigures`, before any correction.
    var pageFiguresJSON: Data = Data()
    /// N12, E13, E29: "notChecked", "checked", "notRead" (no `Recipe` data, not read yet) or "noRecipe".
    var checkState: String = "notChecked"
    /// N12: automatic tries, up to 3 in 24 hours, then "Check failed · Retry".
    var checkTries: Int = 0
    var firstTryAt: Date?
    var checkedAt: Date?
    /// CEO Section 8: the model that checked it.
    var checkModel: String = ""
    /// The check's quality verdict (premise 4); the reason in a few words when not good.
    var verdictGood: Bool = true
    var verdictReason: String = ""
    /// N1 "Use page figures", saved on the recipe and undoable.
    var usePageFigures: Bool = false
    /// E10: false for a page with no `Recipe` data.
    var hasRecipeData: Bool = true
    /// N11: the cut-down page text kept for a retry; never more than the 24,000-character cap.
    var pageText: String = ""
    var cutShort: Bool = false
    /// E15: every recipe on the page, as JSON of `[PageRecipe]`, and the one copied.
    var pageRecipesJSON: Data = Data()
    var chosenIndex: Int = 0
    var pickUnsure: Bool = false
    /// E52: the page's photo, long edge at most 1,600 pixels; kept privately with the source link.
    @Attribute(.externalStorage) var photo: Data?
    var photoLink: String = ""

    init() {}
}

/// Part 3: one week's plan (build step 5). A new plan for the same week replaces its rows.
@Model final class PlanRecord {
    var id: UUID = UUID()
    /// The week's Monday, "2026-12-14".
    var weekStart: String = ""
    var madeAt: Date = Date()
    /// "sunday" (by itself, E59) or "owner".
    var madeBy: String = ""
    /// JSON of `[PlanRow]`.
    var rowsJSON: Data = Data()
    /// N15, E58: JSON of `[PlanNote]`.
    var notesJSON: Data = Data()
    /// N14: "Already got it" (`ShoppingItem.id`).
    var gotKeys: [String] = []

    init() {}
}

/// N6, E1: one cooked batch dish and where each portion is, from the owner's own taps.
@Model final class BatchRecord {
    var id: UUID = UUID()
    /// The recipe's `FoodRef`.
    var refKind: String = ""
    var refValue: String = ""
    var name: String = ""
    var cookedAt: Date = Date()
    var hasRice: Bool = false
    var freezesWell: Bool = false
    /// JSON of `[BatchPortion]`.
    var portionsJSON: Data = Data()

    init() {}
}

/// N12, E4: a typed meal not logged yet: the owner's words and the time, then what the AI read. It goes when the owner
/// logs or deletes it (build step 6).
@Model final class MealRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var words: String = ""
    var eatenAt: Date = Date()
    /// "waiting" (not read yet) or "read" (the owner confirms it).
    var state: String = "waiting"
    /// Answers the checks refused; automatic tries stop after 3. No signal does not count.
    var tries: Int = 0
    /// JSON of `[MealItem]`: what was read, with the owner's changes.
    var itemsJSON: Data = Data()

    init() {}
}

/// Part 9, N13: one weekly hunt's ideas (build step 7). Every link here counts as seen, so it is never suggested again.
@Model final class HuntRecord {
    /// The service's ID for the run, so two phones never keep one run twice.
    var runID: String = ""
    var startedAt: Date = Date()
    /// JSON of `[HuntIdea]`.
    var ideasJSON: Data = Data()

    init() {}
}

enum StoreSchema {
    static let models: [any PersistentModel.Type] = [ProfileRecord.self, FoodRecord.self, LogRecord.self,
                                                     RecipeRecord.self, PlanRecord.self, BatchRecord.self,
                                                     MealRecord.self, HuntRecord.self]
}

/// Nutrients as a JSON object of nutrient name to amount. Names a build does not know are skipped, so an older
/// build can still read what a newer one wrote (DX-T10).
enum NutrientsCoding {
    static func encode(_ nutrients: Nutrients) -> Data {
        let object = Dictionary(uniqueKeysWithValues: nutrients.values.map { ($0.key.rawValue, $0.value) })
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    static func decode(_ data: Data) -> Nutrients {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return Nutrients() }
        var values: [Nutrient: Double] = [:]
        for (key, value) in object {
            guard let nutrient = Nutrient(rawValue: key) else { continue }
            if let number = value as? NSNumber { values[nutrient] = number.doubleValue }
        }
        return Nutrients(values)
    }
}

extension FoodRef {
    var stored: (kind: String, value: String) {
        switch self {
        case .cofid(let id): ("cofid", id)
        case .packet(let barcode): ("packet", barcode)
        case .own(let id): ("own", id.uuidString)
        case .recipe(let id): ("recipe", id.uuidString)
        }
    }

    init(kind: String, value: String) {
        switch kind {
        case "cofid": self = .cofid(value)
        case "packet": self = .packet(barcode: value)
        case "recipe": self = .recipe(UUID(uuidString: value) ?? UUID())
        default: self = .own(UUID(uuidString: value) ?? UUID())
        }
    }
}

extension FoodRecord {
    var ref: FoodRef { FoodRef(kind: refKind, value: refValue) }

    /// The name on screen.
    var shownName: String { ownName.isEmpty ? name : ownName }

    /// Only a scanned or photographed packet: the UK food table's names and a recipe's are used elsewhere too.
    var canRename: Bool { refKind == "packet" || refKind == "own" }

    var food: Food {
        Food(id: ref, name: shownName, per100g: NutrientsCoding.decode(per100gJSON),
             portionGrams: portionGrams > 0 ? portionGrams : nil, group: group, kind: FoodKind(rawValue: kindRaw),
             ingredientsKnown: ingredientsKnown, ingredientsText: ingredientsText,
             packName: ownName.isEmpty ? nil : name)
    }

    convenience init(_ food: Food) {
        self.init()
        update(from: food)
    }

    func update(from food: Food) {
        let ref = food.id.stored
        refKind = ref.kind
        refValue = ref.value
        name = food.ruleName
        ownName = food.packName == nil ? "" : food.name
        per100gJSON = NutrientsCoding.encode(food.per100g)
        portionGrams = food.portionGrams ?? 0
        group = food.group
        kindRaw = food.kind.rawValue
        ingredientsKnown = food.ingredientsKnown
        ingredientsText = food.ingredientsText
    }

    /// N18, for a food that is not a recipe; a recipe's own score counts more (`AppModel.lazyScore(of:)`).
    var lazyScore: Double {
        LazyScore.score(handsOnMinutes: handsOnMinutes, washingUpItems: washingUpItems)
    }
}

extension LogRecord {
    var entry: LogEntry {
        LogEntry(id: id, eatenAt: eatenAt, foodDay: FoodDay(string: foodDay) ?? FoodDay(year: 1970, month: 1, day: 1),
                 name: name, grams: grams, nutrients: NutrientsCoding.decode(nutrientsJSON),
                 food: FoodRef(kind: refKind, value: refValue), group: group, kind: FoodKind(rawValue: kindRaw),
                 ingredientsKnown: ingredientsKnown)
    }

    convenience init(_ entry: LogEntry, via: String, logSeconds: Double? = nil) {
        self.init()
        id = entry.id
        update(from: entry)
        self.via = via
        self.logSeconds = logSeconds ?? -1
    }

    func update(from entry: LogEntry) {
        eatenAt = entry.eatenAt
        foodDay = entry.foodDay.description
        name = entry.name
        grams = entry.grams
        nutrientsJSON = NutrientsCoding.encode(entry.nutrients)
        let ref = entry.food.stored
        refKind = ref.kind
        refValue = ref.value
        group = entry.group
        kindRaw = entry.kind.rawValue
        ingredientsKnown = entry.ingredientsKnown
    }
}

// DR-34: not stored; worked out from `readingLater` and `labelTries`.
extension FoodRecord {
    static let labelTryLimit = 3

    /// A label photo the app has stopped reading: "Can't read the label.", with "Photograph again".
    var labelGivenUp: Bool { readingLater && labelTries >= Self.labelTryLimit }
}
