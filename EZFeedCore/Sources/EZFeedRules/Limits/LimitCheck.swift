import Foundation

/// E49: the one limits check, used by the Planner and the "What do I eat now?" card. Logging is never blocked.
public enum LimitKind: String, Codable, Sendable, Equatable, CaseIterable {
    // E34: when several limits are reached, the card names the first of energy, salt, saturated fat, sugars,
    // vitamin A. The others follow.
    case energy, salt, saturates, sugars, vitaminA, iodine, liver, oilyFish, protein
}

public struct LimitCheck: Sendable {
    public let targets: DayTargets
    public let standIns: StandIns?
    /// Today's items: logged, plus planned when the Planner checks a plan (E38).
    public let today: [LogEntry]
    /// E38: logged food from the 6 food days before today.
    public let previousSixDays: [LogEntry]
    public let todayDay: FoodDay

    /// - Parameters:
    ///   - entries: every entry that might fall in the window; only today and the 6 food days before it are used.
    public init(targets: DayTargets, standIns: StandIns?, today: FoodDay, entries: [LogEntry], calendar: Calendar) {
        self.targets = targets
        self.standIns = standIns
        todayDay = today
        let firstDay = today.adding(days: -6, calendar: calendar)
        self.today = entries.filter { $0.foodDay == today }
        previousSixDays = entries.filter { $0.foodDay >= firstDay && $0.foodDay < today }
    }

    /// The limits today would break if `adding` were eaten, in E34's order. Empty means it fits.
    public func breaches(adding: [LogEntry] = []) -> [LimitKind] {
        let day = (today + adding).reduce(LimitLoad()) { $0 + LimitLoad($1, standIns: standIns) }
        let week = previousSixDays.reduce(day) { $0 + LimitLoad($1, standIns: standIns) }
        return Self.over(day: day, targets: targets).union(Self.over(week: week, targets: targets)).kinds
    }

    /// The daily limits a day's load passes (N3, E9, E36). The Planner's search and `breaches` both use this, so
    /// there is one copy of each rule (E49).
    static func over(day: LimitLoad, targets: DayTargets) -> LimitSet {
        let slack = 0.000_001
        let limits = targets.limits
        var broken: LimitSet = []
        if day.energyKcal > targets.energyMaxKcal + slack { broken.insert(.energy) }
        if day.saltG > limits.saltG + slack { broken.insert(.salt) }
        if day.saturatesG > limits.saturatesG + slack { broken.insert(.saturates) }
        if day.sugarsG > limits.sugarsG + slack { broken.insert(.sugars) }
        // E9: unknown iodine is not guessed, so only known iodine counts.
        if day.iodineUg > limits.iodineUg + slack { broken.insert(.iodine) }
        // E36: the protein cap; known protein only.
        if day.proteinG > targets.proteinCapG + slack { broken.insert(.protein) }
        return broken
    }

    /// The 7-day limits a window's load passes (E38): vitamin A as retinol on average, liver and oily fish portions.
    static func over(week: LimitLoad, targets: DayTargets) -> LimitSet {
        let limits = targets.limits
        var broken: LimitSet = []
        if week.retinolUg > limits.retinolDailyAverageUg * 7 + 0.000_001 { broken.insert(.vitaminA) }
        if week.liver > limits.liverPerWeek { broken.insert(.liver) }
        if week.oilyFish > limits.oilyFishPerWeek { broken.insert(.oilyFish) }
        return broken
    }

    /// N16: oily fish portions logged today and in the 6 food days before (E38's window), for the Week line.
    public var oilyFishPortions: Int {
        (previousSixDays + today).filter { $0.kind.contains(.oilyFish) }.count
    }

    /// The limits today has already reached or passed (for the limit bars and N7's "Salt limit reached.").
    public func reached() -> [LimitKind] {
        let day = DayTotals(day: todayDay, entries: today, standIns: standIns)
        let limits = targets.limits
        var hit: [LimitKind] = []
        func atLeast(_ nutrient: Nutrient, _ limit: Double) -> Bool {
            (day.forLimits[nutrient] ?? 0) >= limit - 0.000_001
        }
        if atLeast(.energyKcal, targets.energyMaxKcal) { hit.append(.energy) }
        if atLeast(.saltG, limits.saltG) { hit.append(.salt) }
        if atLeast(.saturatesG, limits.saturatesG) { hit.append(.saturates) }
        if atLeast(.sugarsG, limits.sugarsG) { hit.append(.sugars) }
        let weekRetinol = DayTotals.retinolForLimits(previousSixDays + today, standIns: standIns)
        if weekRetinol >= limits.retinolDailyAverageUg * 7 - 0.000_001 { hit.append(.vitaminA) }
        return hit
    }
}

extension DayTotals {
    static func retinolForLimits(_ entries: [LogEntry], standIns: StandIns?) -> Double {
        entries.reduce(0) { sum, item in
            sum + (item.nutrients[.retinolUg]
                ?? standIns?.per100g(.retinolUg, group: item.group).map { $0 * item.grams / 100 }
                ?? 0)
        }
    }
}

/// R3-14: the UK traffic-light "high" line for sugars. The Planner prefers foods that are not high.
public enum Sugars {
    public static let highForFoodPer100g: Double = 22.5
    /// Drinks use 11.25 g per 100 ml. CoFID gives values per 100 g; for drinks the app takes 100 g as 100 ml.
    public static let highForDrinkPer100ml: Double = 11.25

    public static func isHigh(_ food: Food) -> Bool {
        guard let sugars = food.per100g[.sugarsG] else { return false }
        return sugars > (food.kind.contains(.drink) ? highForDrinkPer100ml : highForFoodPer100g)
    }
}
