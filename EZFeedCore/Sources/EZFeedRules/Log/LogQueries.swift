import Foundation

/// DR-12: the three meal times. Each ends at a time set in Me (defaults: breakfast 10:30, lunch 14:30, evening meal
/// 20:30). Food after the evening meal's end, and before 04:00, belongs to no meal time.
public enum MealTime: String, Codable, Sendable, CaseIterable {
    case breakfast, lunch, eveningMeal
}

public struct MealTimes: Sendable, Equatable, Codable {
    /// Minutes after midnight.
    public var breakfastEnds: Int = 10 * 60 + 30
    public var lunchEnds: Int = 14 * 60 + 30
    public var eveningMealEnds: Int = 20 * 60 + 30

    public init() {}

    public func meal(at date: Date, calendar: Calendar) -> MealTime? {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        guard minute >= FoodDay.startHour * 60 else { return nil }
        if minute < breakfastEnds { return .breakfast }
        if minute < lunchEnds { return .lunch }
        if minute < eveningMealEnds { return .eveningMeal }
        return nil
    }
}

public enum LogQueries {
    /// CEO-4: foods logged in the last 7 days, newest first, one row per food, with the amount last eaten.
    public static func recent(_ entries: [LogEntry], now: Date, calendar: Calendar) -> [LogEntry] {
        guard let since = calendar.date(byAdding: .day, value: -7, to: now) else { return [] }
        var seen = Set<FoodRef>()
        var rows: [LogEntry] = []
        for entry in entries.sorted(by: { $0.eatenAt > $1.eatenAt })
        where entry.eatenAt >= since && entry.eatenAt <= now && !seen.contains(entry.food) {
            seen.insert(entry.food)
            rows.append(entry)
        }
        return rows
    }

    /// CEO-4 and DR-12: "Same as yesterday's [meal]": that meal's items from yesterday's food day, or, if it is
    /// empty, from the last food day before today with that meal logged. Empty when there is none.
    public static func sameAsYesterday(_ meal: MealTime, entries: [LogEntry], today: FoodDay, mealTimes: MealTimes,
                                       calendar: Calendar) -> [LogEntry] {
        let earlier = entries.filter { $0.foodDay < today && mealTimes.meal(at: $0.eatenAt, calendar: calendar) == meal }
        guard let lastDay = earlier.map(\.foodDay).max() else { return [] }
        return earlier.filter { $0.foodDay == lastDay }.sorted { $0.eatenAt < $1.eatenAt }
    }

    /// CEO-11: a food day counts as logged when it has at least 3 separate eating times.
    public static func isLoggedDay(_ day: FoodDay, entries: [LogEntry]) -> Bool {
        EatingTimes.count(entries.filter { $0.foodDay == day }.map(\.eatenAt)) >= 3
    }

    /// Me: "Logged days: 9 of 10" over the given days.
    public static func loggedDays(_ days: [FoodDay], entries: [LogEntry]) -> Int {
        let byDay = Dictionary(grouping: entries, by: \.foodDay)
        return days.filter { EatingTimes.count((byDay[$0] ?? []).map(\.eatenAt)) >= 3 }.count
    }
}
