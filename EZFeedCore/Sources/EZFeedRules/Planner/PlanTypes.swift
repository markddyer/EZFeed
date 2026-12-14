import Foundation

/// The four places in a planned day (Part 3), in time order. Raw values are stored: add cases, never rename (E26).
public enum PlanSlot: String, Codable, Sendable, CaseIterable, Comparable {
    case breakfast, lunch, snack, eveningMeal

    var order: Int { Self.allCases.firstIndex(of: self)! }

    public static func < (a: PlanSlot, b: PlanSlot) -> Bool { a.order < b.order }

    public init(_ meal: MealTime) {
        self = switch meal {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .eveningMeal: .eveningMeal
        }
    }

    public var isMainMeal: Bool { self != .snack }
}

public extension MealTimes {
    /// DR-31: the meal the Eat tab is about. Breakfast until it ends, lunch until it ends, then the snack, then dinner
    /// until the food day is over. The snack turns into dinner halfway between their usual times.
    func slot(at date: Date, calendar: Calendar) -> PlanSlot {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if minute < FoodDay.startHour * 60 { return .eveningMeal }
        if minute < breakfastEnds { return .breakfast }
        if minute < lunchEnds { return .lunch }
        return minute < (lunchEnds + eveningMealEnds) / 2 ? .snack : .eveningMeal
    }

    /// The moment the Planner takes a meal to be eaten, from the meal ends set in Me (DR-12).
    func usualTime(_ slot: PlanSlot, on day: FoodDay, calendar: Calendar) -> Date {
        let minute = switch slot {
        case .breakfast: breakfastEnds - 120
        case .lunch: lunchEnds - 90
        case .snack: lunchEnds + 90
        case .eveningMeal: eveningMealEnds - 90
        }
        return Self.time(minute, on: day, calendar: calendar)
    }

    /// When a meal's time is over: its uneaten rows are no longer re-planned (DR-24).
    func ends(_ slot: PlanSlot, on day: FoodDay, calendar: Calendar) -> Date {
        let minute = switch slot {
        case .breakfast: breakfastEnds
        case .lunch: lunchEnds
        case .snack, .eveningMeal: eveningMealEnds
        }
        return Self.time(minute, on: day, calendar: calendar)
    }

    private static func time(_ minute: Int, on day: FoodDay, calendar: Calendar) -> Date {
        let minute = min(24 * 60 - 1, max(FoodDay.startHour * 60, minute))
        let start = day.start(calendar: calendar)
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: start) ?? start
    }
}

/// A library food the Planner may use, with what decides where and how it is planned.
public struct PlanFood: Sendable, Equatable {
    /// Part 2: "a chilli for 4 becomes 4 portions in the plan."
    public struct Dish: Sendable, Equatable {
        public var servings: Int
        public var hasRice: Bool
        public var freezesWell: Bool

        public init(servings: Int, hasRice: Bool, freezesWell: Bool) {
            self.servings = max(1, servings)
            self.hasRice = hasRice
            self.freezesWell = freezesWell
        }
    }

    public var food: Food
    /// One portion (N8).
    public var grams: Double
    public var slots: Set<PlanSlot>
    public var liked: Bool
    /// 1 to 10 (`LazyScore`, N18).
    public var lazyScore: Double
    /// Set for a recipe; nil for a food eaten as it is.
    public var dish: Dish?

    public init(food: Food, grams: Double, slots: Set<PlanSlot>, liked: Bool = false, lazyScore: Double = 10,
                dish: Dish? = nil) {
        self.food = food
        self.grams = grams
        self.slots = slots
        self.liked = liked
        self.lazyScore = lazyScore
        self.dish = dish
    }

    /// A recipe is planned one serving at a time; other foods once or twice their portion.
    var maxPortions: Int { dish == nil ? 2 : 1 }
}

/// One line of the plan: a food at one meal. Stored as JSON; a field added later must be optional (E26).
public struct PlanRow: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var day: FoodDay
    public var slot: PlanSlot
    public var food: FoodRef
    /// The name when planned, so a row still reads well if the food is renamed or removed.
    public var name: String
    public var grams: Double
    /// The log entry that ticked this row. Undo deletes the entry, so the row counts as eaten only while it exists.
    public var entryID: UUID?
    /// The owner chose this food here: a re-plan leaves it, unless it breaks a "never give way" rule (DR-24, E54).
    public var pinned: Bool
    /// N6: this meal cooks the batch. Kept up to date while the row is still to come, so the app can ask
    /// "Cooked it?" the next morning (E1).
    public var cooks: Bool
    /// The owner put this row back after a limit swapped it (E54's Undo), so the app leaves it. nil: no.
    public var putBack: Bool?

    public init(id: UUID = UUID(), day: FoodDay, slot: PlanSlot, food: FoodRef, name: String, grams: Double,
                entryID: UUID? = nil, pinned: Bool = false, cooks: Bool = false) {
        self.id = id
        self.day = day
        self.slot = slot
        self.food = food
        self.name = name
        self.grams = grams
        self.entryID = entryID
        self.pinned = pinned
        self.cooks = cooks
    }
}

/// E18: the search is random but repeatable: the same seed gives the same plan (SplitMix64).
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// Quicker than `Int.random(in:using:)` in a debug build; the tiny bias does not matter here.
    mutating func below(_ bound: Int) -> Int { bound <= 1 ? 0 : Int(next() % UInt64(bound)) }

    mutating func share() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
