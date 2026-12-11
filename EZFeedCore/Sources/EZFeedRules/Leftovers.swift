import Foundation

/// N6 and E1: when a batch dish stops being safe. Times count from the owner's real taps, never from the planned day.
public enum LeftoverClock {
    /// FSA: cooked leftovers in the fridge, eaten within 48 hours of cooking.
    public static let fridgeHours: Double = 48
    /// FSA: cooked rice, within 24 hours.
    public static let riceHours: Double = 24
    /// FSA: food defrosted in the fridge, eaten within 24 hours of moving it there.
    public static let defrostedHours: Double = 24

    /// Does this dish hold cooked rice (24 hours, not 48)? Rice noodles, flour, vinegar and wine do not count.
    /// - Parameter group: the CoFID group of a line's food ("AC" is rice).
    public static func hasRice(_ lines: [RecipeLine], group: (String) -> String?) -> Bool {
        let notRice: Set<String> = ["vinegar", "wine", "flour", "paper", "noodle", "noodles", "bran", "milk", "cakes"]
        return lines.contains { line in
            guard !line.toServe else { return false }
            let words = CoFIDTable.words(CoFIDTable.fold(line.text)).map(String.init)
            for (index, word) in words.enumerated() where word == "rice" {
                if index + 1 == words.count || !notRice.contains(words[index + 1]) { return true }
            }
            return !Set(words).isDisjoint(with: ["risotto", "arborio", "basmati"])
                || (line.foodID.flatMap(group)?.hasPrefix("AC") ?? false)
        }
    }

    /// Real elapsed time (clock changes do not stretch it).
    public static func fridgeDeadline(cookedAt: Date, hasRice: Bool) -> Date {
        cookedAt.addingTimeInterval((hasRice ? riceHours : fridgeHours) * 3600)
    }

    public static func defrostedDeadline(movedAt: Date) -> Date {
        movedAt.addingTimeInterval(defrostedHours * 3600)
    }
}

/// Where one portion of a cooked batch is now. Raw values are stored (E26): add cases, never rename.
public enum PortionPlace: String, Codable, Sendable {
    case fridge, frozen, defrosting, eaten
    /// "Froze it" came after the deadline: never planned, whatever happens later.
    case pastSafeTime
}

public struct BatchPortion: Codable, Sendable, Equatable {
    /// 1 for the first portion ("Move chilli portion 3 to the fridge").
    public var number: Int
    public var place: PortionPlace
    /// The "Moved to fridge" tap.
    public var movedAt: Date?
    /// The log entry that ate it. The app treats the portion as eaten only while that entry exists, so Undo puts the
    /// portion back where it was.
    public var entryID: UUID?

    public init(number: Int, place: PortionPlace = .fridge, movedAt: Date? = nil, entryID: UUID? = nil) {
        self.number = number
        self.place = place
        self.movedAt = movedAt
        self.entryID = entryID
    }
}

/// One cooked batch dish and its portions (N6). `cookedAt` is the owner's "Cooked it" tap or their answer to
/// "Cooked when?".
public struct Batch: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var recipe: FoodRef
    public var name: String
    public var cookedAt: Date
    public var hasRice: Bool
    public var freezesWell: Bool
    public var portions: [BatchPortion]

    public init(id: UUID, recipe: FoodRef, name: String, cookedAt: Date, hasRice: Bool, freezesWell: Bool,
                portions: [BatchPortion]) {
        self.id = id
        self.recipe = recipe
        self.name = name
        self.cookedAt = cookedAt
        self.hasRice = hasRice
        self.freezesWell = freezesWell
        self.portions = portions
    }

    public init(id: UUID = UUID(), recipe: FoodRef, name: String, cookedAt: Date, hasRice: Bool, freezesWell: Bool,
                servings: Int) {
        self.init(id: id, recipe: recipe, name: name, cookedAt: cookedAt, hasRice: hasRice, freezesWell: freezesWell,
                  portions: (1...max(1, servings)).map { BatchPortion(number: $0) })
    }

    public var fridgeDeadline: Date { LeftoverClock.fridgeDeadline(cookedAt: cookedAt, hasRice: hasRice) }

    /// The last moment this portion may be eaten. nil: no end (frozen), or never (eaten, past its safe time).
    public func deadline(of portion: BatchPortion) -> Date? {
        switch portion.place {
        case .fridge: fridgeDeadline
        case .defrosting: portion.movedAt.map(LeftoverClock.defrostedDeadline)
        case .frozen, .eaten, .pastSafeTime: nil
        }
    }

    /// May this portion be eaten at `date`? A frozen portion must be moved to the fridge first.
    public func isSafe(_ portion: BatchPortion, at date: Date) -> Bool {
        guard portion.place == .fridge || portion.place == .defrosting, date >= cookedAt,
              let deadline = deadline(of: portion) else { return false }
        return date <= deadline
    }

    /// Portions ready to eat at `date`, the soonest to expire first.
    public func ready(at date: Date) -> [BatchPortion] {
        portions.filter { isSafe($0, at: date) }
            .sorted { (deadline(of: $0)!, $0.number) < (deadline(of: $1)!, $1.number) }
    }

    /// Fridge or defrosted portions whose time has run out at `date`.
    public func expired(at date: Date) -> [BatchPortion] {
        portions.filter { portion in deadline(of: portion).map { $0 < date } ?? false }
    }

    /// "Froze it": a fridge portion inside its time is frozen. After the deadline it is past its safe time, and a
    /// freezer never brings it back (E1). A defrosted portion is never frozen again.
    public mutating func froze(_ numbers: Set<Int>, at date: Date) {
        for index in portions.indices where numbers.contains(portions[index].number) {
            switch portions[index].place {
            case .fridge: portions[index].place = date <= fridgeDeadline ? .frozen : .pastSafeTime
            case .defrosting: portions[index].place = .pastSafeTime
            case .frozen, .eaten, .pastSafeTime: break
            }
        }
    }

    /// "Moved to fridge": only a frozen portion starts its 24 hours; a second tap does not start them again.
    public mutating func movedToFridge(_ number: Int, at date: Date) {
        guard let index = portions.firstIndex(where: { $0.number == number && $0.place == .frozen }) else { return }
        portions[index].place = .defrosting
        portions[index].movedAt = date
    }

    /// "Ate it": takes the portion that expires first. Returns its number, for Undo.
    @discardableResult
    public mutating func ate(at date: Date) -> Int? {
        guard let portion = ready(at: date).first,
              let index = portions.firstIndex(where: { $0.number == portion.number }) else { return nil }
        portions[index].place = .eaten
        return portion.number
    }
}

/// E1: "Cooked it" is tapped. The same food day: cooked now. A later food day: the app asks "Cooked when?".
public enum CookedWhen: Sendable, Equatable {
    case now
    case ask([Answer])

    public struct Answer: Sendable, Equatable {
        public enum Kind: String, Sendable {
            /// The day the plan said, when it was before yesterday.
            case plannedDay
            case yesterdayEvening, earlierToday
        }
        public let kind: Kind
        /// The time the clock counts from. It is the earliest time the answer can mean, so the deadline is never
        /// later than the real one.
        public let cookedAt: Date
    }

    /// - Parameter planned: when the plan said to cook it.
    public static func tapped(at now: Date, planned: FoodDay, mealTimes: MealTimes, calendar: Calendar) -> CookedWhen {
        let today = FoodDay(containing: now, calendar: calendar)
        guard planned < today else { return .now }
        let yesterday = today.adding(days: -1, calendar: calendar)
        // An evening starts when lunch ends; "earlier today" starts with the food day (04:00).
        func evening(_ day: FoodDay) -> Date {
            calendar.date(bySettingHour: mealTimes.lunchEnds / 60, minute: mealTimes.lunchEnds % 60, second: 0,
                          of: day.start(calendar: calendar)) ?? day.start(calendar: calendar)
        }
        var answers = [
            Answer(kind: .yesterdayEvening, cookedAt: evening(yesterday)),
            Answer(kind: .earlierToday, cookedAt: today.start(calendar: calendar)),
        ]
        // Asked two or more days later: without this, the nearest answer would be later than the real cooking.
        if planned < yesterday {
            answers.insert(Answer(kind: .plannedDay, cookedAt: planned.start(calendar: calendar)), at: 0)
        }
        return .ask(answers)
    }

    /// E1: with no "Cooked it" tap the app asks the next morning. True once the cooking day is over.
    public static func shouldAsk(planned: FoodDay, cooked: Bool, now: Date, calendar: Calendar) -> Bool {
        !cooked && planned < FoodDay(containing: now, calendar: calendar)
    }
}
