import Foundation

/// Which week is planned, and when (DR-24, E59).
public enum PlanWeek {
    /// Every Sunday at 18:00 next week's plan is made.
    public static let hour = 18

    /// The Monday of a day's week.
    public static func monday(of day: FoodDay, calendar: Calendar) -> FoodDay {
        let noon = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? .now
        // Gregorian weekday: 1 is Sunday, 2 is Monday.
        let weekday = calendar.component(.weekday, from: noon)
        return day.adding(days: -((weekday + 5) % 7), calendar: calendar)
    }

    public static func days(from monday: FoodDay, calendar: Calendar) -> [FoodDay] {
        (0..<7).map { monday.adding(days: $0, calendar: calendar) }
    }

    /// Sunday 18:00, when the plan for the week starting on `monday` is made.
    public static func madeAt(_ monday: FoodDay, calendar: Calendar) -> Date {
        let sunday = monday.adding(days: -1, calendar: calendar).start(calendar: calendar)
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: sunday) ?? sunday
    }

    /// The Monday of the week that should have a plan now: this week's, and next week's from Sunday 18:00.
    public static func target(now: Date, calendar: Calendar) -> FoodDay {
        let this = monday(of: FoodDay(containing: now, calendar: calendar), calendar: calendar)
        let next = this.adding(days: 7, calendar: calendar)
        return now >= madeAt(next, calendar: calendar) ? next : this
    }

    /// The next Sunday 18:00 after `now`, for the background task.
    public static func nextRun(after now: Date, calendar: Calendar) -> Date {
        let this = monday(of: FoodDay(containing: now, calendar: calendar), calendar: calendar)
        let coming = madeAt(this.adding(days: 7, calendar: calendar), calendar: calendar)
        return coming > now ? coming : madeAt(this.adding(days: 14, calendar: calendar), calendar: calendar)
    }

    /// E59: the week to plan by itself now, at Sunday 18:00 or at the first open after it; nil when it has a plan, or
    /// when the app was first used after that Sunday (then the owner taps "Make this week's plan").
    public static func due(now: Date, planned: Set<FoodDay>, startedOn: FoodDay, calendar: Calendar) -> FoodDay? {
        let week = target(now: now, calendar: calendar)
        guard !planned.contains(week), startedOn.start(calendar: calendar) < madeAt(week, calendar: calendar)
        else { return nil }
        return week
    }
}

/// Which meals are still to come, and which rows stay when the rest of a day re-plans (DR-24).
public enum PlanDay {
    /// Unplanned food of this share of the day's energy target takes a meal's place; less is only extra.
    static let mealShare = 0.15
    static let snackShare = 0.05

    /// The meal a logged item belongs to: the one whose usual time is nearest.
    static func slot(at date: Date, on day: FoodDay, mealTimes: MealTimes, calendar: Calendar) -> PlanSlot {
        PlanSlot.allCases.min {
            abs(mealTimes.usualTime($0, on: day, calendar: calendar).timeIntervalSince(date))
                < abs(mealTimes.usualTime($1, on: day, calendar: calendar).timeIntervalSince(date))
        }!
    }

    /// The meals already eaten as something else: unplanned food was logged there.
    public static func replaced(on day: FoodDay, logged: [LogEntry], rows: [PlanRow], targets: DayTargets,
                                mealTimes: MealTimes, calendar: Calendar) -> Set<PlanSlot> {
        let ticked = Set(rows.compactMap(\.entryID))
        var energy: [PlanSlot: Double] = [:]
        for entry in logged where entry.foodDay == day && !ticked.contains(entry.id) {
            energy[slot(at: entry.eatenAt, on: day, mealTimes: mealTimes, calendar: calendar), default: 0]
                += entry.nutrients[.energyKcal] ?? 0
        }
        return Set(energy.filter { slot, kcal in
            kcal >= targets.energyKcal * (slot == .snack ? snackShare : mealShare)
        }.keys)
    }

    /// The meals of `days` that can still be planned at `now`.
    public static func open(_ days: [FoodDay], now: Date, mealTimes: MealTimes, calendar: Calendar) -> [PlanMeal] {
        days.flatMap { day in
            PlanSlot.allCases.filter { mealTimes.ends($0, on: day, calendar: calendar) > now }
                .map { PlanMeal(day: day, slot: $0) }
        }
    }

    /// E1 and DR-24: ticks a planned row when the same food is logged that day by another way (Recent, the card).
    /// Returns the row to tick: the one whose meal is nearest in time.
    public static func row(for entry: LogEntry, in rows: [PlanRow], eaten: Set<UUID>, mealTimes: MealTimes,
                           calendar: Calendar) -> PlanRow? {
        rows.filter { $0.day == entry.foodDay && $0.food == entry.food && !($0.entryID.map(eaten.contains) ?? false) }
            .min {
                abs(mealTimes.usualTime($0.slot, on: $0.day, calendar: calendar).timeIntervalSince(entry.eatenAt))
                    < abs(mealTimes.usualTime($1.slot, on: $1.day, calendar: calendar).timeIntervalSince(entry.eatenAt))
            }
    }
}
