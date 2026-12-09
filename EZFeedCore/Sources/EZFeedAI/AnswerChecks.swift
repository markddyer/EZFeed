import EZFeedRules
import Foundation

// CEO-8, E47: the answers' raw shapes exist only here; the app's gateway copies the model's typed answer into them and
// the rest of the app sees only the checked types below. Before any answer is used:
// (1) an answer cut off at its limit, not readable in the expected shape, or refused counts as failed (AI_BAD_ANSWER);
// (2) every item, line or label value asked for must come back answered, or the whole answer fails (AI_CHECK_FAILED);
// (3) a number outside a sensible range is "unclear" on its line, shown for the owner to fix and never counted.

/// How the answer ended, from the gateway (CEO-8 (1)).
public enum AnswerEnd: Sendable, Equatable {
    case complete
    case cutOff
    case refused
    case unreadable
}

/// Why an answer cannot be used.
public struct AICheckFailure: Error, Sendable, Equatable {
    public var code: AIErrorCode
    public var reason: String

    public init(_ code: AIErrorCode, _ reason: String) {
        self.code = code
        self.reason = reason
    }

    static func ended(_ end: AnswerEnd) -> AICheckFailure? {
        switch end {
        case .complete: nil
        case .cutOff: AICheckFailure(.badAnswer, "cut off")
        case .refused: AICheckFailure(.badAnswer, "refused")
        case .unreadable: AICheckFailure(.badAnswer, "unreadable")
        }
    }
}

/// CEO-8 (3): the sensible ranges (build step 3's choice; the plan leaves them to the build).
public enum SensibleRange {
    /// Any gram nutrient, per 100 g: at most 100 g.
    public static let gramsPer100g: ClosedRange<Double> = 0...100
    /// Energy per 100 g: pure fat is about 900 kcal.
    public static let kcalPer100g: ClosedRange<Double> = 0...900
    /// One ingredient line, typed item or portion: at most 3 kg (the plan's example: a 5 kg onion is unclear).
    public static let portionGrams: ClosedRange<Double> = 1...3_000
    /// One recipe line: as a portion, but from 0.1 g, so "a pinch of salt" (about 0.5 g) counts (salt is never
    /// negligible, N2). Build step 4, after the first accuracy test.
    public static let lineGrams: ClosedRange<Double> = 0.1...3_000
    /// A pack: at most 10 kg.
    public static let packGrams: ClosedRange<Double> = 1...10_000
}

// MARK: - Label photo

/// One value from the label: printed or not (CEO-8 (2): every value must be answered either way).
public struct LabelFigure: Sendable, Equatable, Codable {
    public var shown: Bool
    public var amount: Double

    public init(shown: Bool, amount: Double = 0) {
        self.shown = shown
        self.amount = amount
    }
}

/// The label photo's raw answer.
public struct LabelAnswer: Sendable, Equatable, Codable {
    public var name: String
    public var foodType: String
    public var energyKcal: LabelFigure
    public var fat: LabelFigure
    public var saturates: LabelFigure
    public var carbohydrate: LabelFigure
    public var sugars: LabelFigure
    public var fibre: LabelFigure
    public var protein: LabelFigure
    public var salt: LabelFigure
    public var portionGrams: LabelFigure
    public var packGrams: LabelFigure
    public var ingredients: String
    public var isDrink: Bool

    public init(name: String, foodType: String, energyKcal: LabelFigure, fat: LabelFigure, saturates: LabelFigure,
                carbohydrate: LabelFigure, sugars: LabelFigure, fibre: LabelFigure, protein: LabelFigure,
                salt: LabelFigure, portionGrams: LabelFigure, packGrams: LabelFigure, ingredients: String,
                isDrink: Bool) {
        self.name = name
        self.foodType = foodType
        self.energyKcal = energyKcal
        self.fat = fat
        self.saturates = saturates
        self.carbohydrate = carbohydrate
        self.sugars = sugars
        self.fibre = fibre
        self.protein = protein
        self.salt = salt
        self.portionGrams = portionGrams
        self.packGrams = packGrams
        self.ingredients = ingredients
        self.isDrink = isDrink
    }

    var figures: [(Nutrient, LabelFigure)] {
        [(.energyKcal, energyKcal), (.fatG, fat), (.saturatesG, saturates), (.carbohydrateG, carbohydrate),
         (.sugarsG, sugars), (.fibreG, fibre), (.proteinG, protein), (.saltG, salt)]
    }
}

/// A checked label: what the app may use.
public struct CheckedLabel: Sendable, Equatable {
    public var name: String
    public var foodType: String
    /// Printed values in range only. A value not printed is unknown (N9), never zero.
    public var per100g: Nutrients
    /// CEO-8 (3): printed but out of range or impossible; shown for the owner to fix, never counted.
    public var unclear: [Nutrient]
    public var portionGrams: Double?
    public var packGrams: Double?
    public var ingredients: String
    public var isDrink: Bool

    /// E5: a packet with no ingredients photo has unknown ingredients.
    public var ingredientsKnown: Bool { !ingredients.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

public enum LabelCheck {
    public static func check(_ answer: LabelAnswer, end: AnswerEnd) -> Result<CheckedLabel, AICheckFailure> {
        if let failure = AICheckFailure.ended(end) { return .failure(failure) }
        let name = answer.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .failure(AICheckFailure(.checkFailed, "no name")) }
        guard answer.figures.contains(where: { $0.1.shown }) else {
            return .failure(AICheckFailure(.checkFailed, "no label values"))
        }
        var values = Nutrients()
        var unclear: [Nutrient] = []
        for (nutrient, figure) in answer.figures where figure.shown {
            let range = nutrient == .energyKcal ? SensibleRange.kcalPer100g : SensibleRange.gramsPer100g
            if figure.amount.isFinite, range.contains(figure.amount) {
                values[nutrient] = figure.amount
            } else {
                unclear.append(nutrient)
            }
        }
        // A part can never be more than its whole: sugars within carbohydrate, saturates within fat.
        for (part, whole) in [(Nutrient.sugarsG, Nutrient.carbohydrateG), (.saturatesG, .fatG)] {
            if let partValue = values[part], let wholeValue = values[whole], partValue > wholeValue + 0.5 {
                values[part] = nil
                unclear.append(part)
            }
        }
        let weights = [Nutrient.fatG, .carbohydrateG, .fibreG, .proteinG, .saltG].compactMap { values[$0] }
        if weights.reduce(0, +) > 105 {
            for nutrient in [Nutrient.fatG, .carbohydrateG, .fibreG, .proteinG, .saltG] where values[nutrient] != nil {
                values[nutrient] = nil
                unclear.append(nutrient)
            }
        }
        func grams(_ figure: LabelFigure, _ range: ClosedRange<Double>) -> Double? {
            figure.shown && figure.amount.isFinite && range.contains(figure.amount) ? figure.amount : nil
        }
        return .success(CheckedLabel(
            name: String(name.prefix(60)), foodType: answer.foodType.trimmingCharacters(in: .whitespacesAndNewlines),
            per100g: values, unclear: Nutrient.allCases.filter(unclear.contains),
            portionGrams: grams(answer.portionGrams, SensibleRange.portionGrams),
            packGrams: grams(answer.packGrams, SensibleRange.packGrams),
            ingredients: answer.ingredients.trimmingCharacters(in: .whitespacesAndNewlines), isDrink: answer.isDrink
        ))
    }
}

// MARK: - Typed words (Type it, kitchen list)

public struct TypedItemsAnswer: Sendable, Equatable, Codable {
    public struct Item: Sendable, Equatable, Codable {
        public var words: String
        public var name: String
        public var grams: Double

        public init(words: String, name: String, grams: Double) {
            self.words = words
            self.name = name
            self.grams = grams
        }
    }

    public var items: [Item]

    public init(items: [Item]) {
        self.items = items
    }
}

/// A checked typed item. `grams` nil means unclear (CEO-8 (3)): the owner sets the amount.
public struct CheckedTypedItem: Sendable, Equatable {
    public var words: String
    public var name: String
    public var grams: Double?
}

public enum TypedItemsCheck {
    public static func check(_ answer: TypedItemsAnswer, end: AnswerEnd) -> Result<[CheckedTypedItem], AICheckFailure> {
        if let failure = AICheckFailure.ended(end) { return .failure(failure) }
        var items: [CheckedTypedItem] = []
        for item in answer.items {
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return .failure(AICheckFailure(.checkFailed, "an item with no name")) }
            let grams = item.grams.isFinite && SensibleRange.portionGrams.contains(item.grams) ? item.grams : nil
            items.append(CheckedTypedItem(words: item.words, name: String(name.prefix(60)), grams: grams))
        }
        return .success(items)
    }
}

// MARK: - Food picks (step 2) and packet matches (N9)

public struct FoodPickAnswer: Sendable, Equatable, Codable {
    public struct Pick: Sendable, Equatable, Codable {
        public var item: Int
        public var choiceID: String

        public init(item: Int, choiceID: String) {
            self.item = item
            self.choiceID = choiceID
        }
    }

    public var picks: [Pick]

    public init(picks: [Pick]) {
        self.picks = picks
    }
}

/// One item's pick: a choice ID from its list, or nil for "none". `unclear` when the answer named an ID that was
/// not on the item's list (treated as none and shown for the owner to pick).
public struct CheckedPick: Sendable, Equatable {
    public var choiceID: String?
    public var unclear: Bool
}

public enum FoodPickCheck {
    public static let none = "none"

    public static func check(_ answer: FoodPickAnswer, request: FoodPickRequest,
                             end: AnswerEnd) -> Result<[CheckedPick], AICheckFailure> {
        if let failure = AICheckFailure.ended(end) { return .failure(failure) }
        var picks: [Int: String] = [:]
        for pick in answer.picks where request.items.indices.contains(pick.item) {
            picks[pick.item] = pick.choiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // CEO-8 (2): every item sent must come back answered.
        guard picks.count == request.items.count else {
            return .failure(AICheckFailure(.checkFailed, "\(request.items.count - picks.count) items not answered"))
        }
        return .success(request.items.indices.map { index in
            let id = picks[index] ?? none
            if id.lowercased() == none { return CheckedPick(choiceID: nil, unclear: false) }
            let known = request.items[index].choices.contains { $0.id == id }
            return CheckedPick(choiceID: known ? id : nil, unclear: !known)
        })
    }
}

public struct PacketMatchAnswer: Sendable, Equatable, Codable {
    public var choiceID: String

    public init(choiceID: String) {
        self.choiceID = choiceID
    }
}

public enum PacketMatchCheck {
    /// A CoFID ID, or nil for "none". An ID not on the list fails the check: vitamins stay unknown (N9).
    public static func check(_ answer: PacketMatchAnswer, request: PacketMatchRequest,
                             end: AnswerEnd) -> Result<String?, AICheckFailure> {
        if let failure = AICheckFailure.ended(end) { return .failure(failure) }
        let id = answer.choiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        if id.lowercased() == FoodPickCheck.none { return .success(nil) }
        guard request.choices.contains(where: { $0.id == id }) else {
            return .failure(AICheckFailure(.checkFailed, "a choice not on the list"))
        }
        return .success(id)
    }
}
