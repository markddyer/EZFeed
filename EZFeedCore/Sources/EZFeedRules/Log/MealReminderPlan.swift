import Foundation

/// DR-12, Design T9: one reminder when a meal time ends with nothing logged in it. The app schedules these at each
/// meal's end and plans again after every log and every launch, so a logged meal's reminder is taken away.
public enum MealReminderPlan {
    public struct Reminder: Sendable, Equatable {
        public let meal: MealTime
        public let day: FoodDay
        public let fireAt: Date
        /// A time inside the meal, for "Same as yesterday's lunch" tapped later (it logs into that meal).
        public let logAt: Date
    }

    /// The reminders still to come from `now`, over `days` food days from today: one per meal time that has ended
    /// nothing logged yet and ends after `now`. A typed meal not logged yet (`typedAt`, N12) counts: the owner did their
    /// part.
    public static func due(now: Date, entries: [LogEntry], typedAt: [Date] = [], mealTimes: MealTimes,
                           calendar: Calendar, days: Int = 2) -> [Reminder] {
        let today = FoodDay(containing: now, calendar: calendar)
        var reminders: [Reminder] = []
        for offset in 0..<days {
            let day = today.adding(days: offset, calendar: calendar)
            let times = entries.filter { $0.foodDay == day }.map(\.eatenAt)
                + typedAt.filter { FoodDay(containing: $0, calendar: calendar) == day }
            for meal in MealTime.allCases {
                let end = switch meal {
                case .breakfast: mealTimes.breakfastEnds
                case .lunch: mealTimes.lunchEnds
                case .eveningMeal: mealTimes.eveningMealEnds
                }
                guard let fireAt = calendar.date(bySettingHour: end / 60, minute: end % 60, second: 0,
                                                 of: day.start(calendar: calendar)),
                      fireAt > now,
                      !times.contains(where: { mealTimes.meal(at: $0, calendar: calendar) == meal })
                else { continue }
                reminders.append(Reminder(meal: meal, day: day, fireAt: fireAt,
                                          logAt: fireAt.addingTimeInterval(-30 * 60)))
            }
        }
        return reminders
    }
}
