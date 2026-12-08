import Foundation

/// DR-14: a food day runs from 04:00 to 04:00 in the phone's local time. Anything eaten from midnight to 04:00
/// counts for the day before. On clock-change days the food day is 23 or 25 hours long. Totals, the logged-day count,
/// reminders and the Planner all use it.
public struct FoodDay: Hashable, Comparable, Codable, Identifiable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public var id: Self { self }

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// DR-14: the hour the food day starts.
    public static let startHour = 4

    /// Reads "2026-12-08" (the stored form, `description`).
    public init?(string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    /// The food day a moment belongs to.
    public init(containing date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        var year = parts.year ?? 0, month = parts.month ?? 1, day = parts.day ?? 1
        if (parts.hour ?? 0) < Self.startHour,
           let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
           let before = calendar.date(byAdding: .day, value: -1, to: noon) {
            let earlier = calendar.dateComponents([.year, .month, .day], from: before)
            year = earlier.year ?? year
            month = earlier.month ?? month
            day = earlier.day ?? day
        }
        self.init(year: year, month: month, day: day)
    }

    /// When this food day starts (04:00 local time).
    public func start(calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: Self.startHour))
            ?? Date.distantPast
    }

    /// When this food day ends: the next day's start.
    public func end(calendar: Calendar) -> Date {
        adding(days: 1, calendar: calendar).start(calendar: calendar)
    }

    public func adding(days: Int, calendar: Calendar) -> FoodDay {
        guard let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
              let moved = calendar.date(byAdding: .day, value: days, to: noon)
        else { return self }
        let parts = calendar.dateComponents([.year, .month, .day], from: moved)
        return FoodDay(year: parts.year ?? year, month: parts.month ?? month, day: parts.day ?? day)
    }

    public static func < (lhs: FoodDay, rhs: FoodDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}
