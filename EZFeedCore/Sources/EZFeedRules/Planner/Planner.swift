import Foundation

/// One meal of one day.
public struct PlanMeal: Hashable, Sendable, Comparable {
    public var day: FoodDay
    public var slot: PlanSlot

    public init(day: FoodDay, slot: PlanSlot) {
        self.day = day
        self.slot = slot
    }

    public static func < (a: PlanMeal, b: PlanMeal) -> Bool { (a.day, a.slot) < (b.day, b.slot) }
}

/// What every planning question needs to know (Part 3).
public struct PlanContext: Sendable {
    public var targets: DayTargets
    public var standIns: StandIns?
    /// The library, as the Planner sees it. A recipe joins only once it is checked and complete (N2, E29).
    public var foods: [PlanFood]
    public var never: NeverList
    /// Everything eaten from 6 food days before the first planned day (E38).
    public var logged: [LogEntry]
    /// Uneaten planned rows that count: for `plan`, the rows that stay; otherwise the whole plan from today.
    public var rows: [PlanRow]
    public var stock: [Batch]
    public var mealTimes: MealTimes
    public var now: Date
    public var calendar: Calendar

    public init(targets: DayTargets, standIns: StandIns?, foods: [PlanFood], never: NeverList = NeverList(),
                logged: [LogEntry] = [], rows: [PlanRow] = [], stock: [Batch] = [], mealTimes: MealTimes = MealTimes(),
                now: Date, calendar: Calendar) {
        self.targets = targets
        self.standIns = standIns
        self.foods = foods
        self.never = never
        self.logged = logged
        self.rows = rows
        self.stock = stock
        self.mealTimes = mealTimes
        self.now = now
        self.calendar = calendar
    }

    func food(_ ref: FoodRef) -> PlanFood? { foods.first { $0.food.id == ref } }
}

/// Why a planned row can no longer stay (E54).
public enum PlanBreak: Sendable, Equatable {
    case limit(LimitKind)
    /// D14: this word is on the "never" list.
    case never(String)
    case ingredientsUnknown
    /// Removed from the library, or a recipe that is no longer complete (N2).
    case foodGone
}

/// E54: "Thursday's salmon swapped: oily fish limit · Undo".
public struct PlanSwap: Sendable, Equatable {
    public let old: PlanRow
    /// nil: nothing else fits; the meal is left open (N15).
    public let new: PlanRow?
    public let reason: PlanBreak

    public init(old: PlanRow, new: PlanRow?, reason: PlanBreak) {
        self.old = old
        self.new = new
        self.reason = reason
    }
}

public struct PlanOutcome: Sendable, Equatable {
    /// The rows for the meals asked for; the rows that stay are not repeated.
    public var rows: [PlanRow]
    public var notes: [PlanNote]
    public var steps: Int

    public init(rows: [PlanRow] = [], notes: [PlanNote] = [], steps: Int = 0) {
        self.rows = rows
        self.notes = notes
        self.steps = steps
    }
}

/// Part 3, N15, E18: plain maths on the phone, no AI.
public enum Planner {
    /// E18: the time limits.
    public static let secondsForToday: Double = 2
    public static let secondsForWeek: Double = 8
    static let stepsForToday = 12_000
    static let stepsForWeek = 80_000

    /// A food as a planned item: only its amounts matter, not its time.
    static func entry(_ food: Food, grams: Double, day: FoodDay = FoodDay(year: 2000, month: 1, day: 1)) -> LogEntry {
        LogEntry(id: noID, eatenAt: .distantPast, foodDay: day, name: food.name, grams: grams,
                 nutrients: food.per100g.forGrams(grams), food: food.id, group: food.group, kind: food.kind,
                 ingredientsKnown: food.ingredientsKnown)
    }

    private static let noID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// Planned rows as entries, for the day totals and the limits check (E38, E49).
    public static func entries(_ rows: [PlanRow], in context: PlanContext) -> [LogEntry] {
        let foods = Dictionary(context.foods.map { ($0.food.id, $0.food) }, uniquingKeysWith: { first, _ in first })
        return rows.compactMap { row in
            guard let food = foods[row.food] else { return nil }
            var entry = entry(food, grams: row.grams, day: row.day)
            entry.eatenAt = context.mealTimes.usualTime(row.slot, on: row.day, calendar: context.calendar)
            return entry
        }
    }

    // MARK: Plan

    /// Plans the given meals around what is logged and the rows that stay.
    /// - Parameters:
    ///   - current: the rows being replaced; a re-plan changes them only when it helps (DR-24).
    ///   - seconds: stops with the best plan found so far (E18); nil in tests, so they always repeat.
    public static func plan(_ context: PlanContext, meals: [PlanMeal], current: [PlanRow] = [], seed: UInt64 = 1,
                            steps: Int? = nil, seconds: Double? = nil) -> PlanOutcome {
        guard let (search, days, foods) = run(context, meals: meals, current: current, seed: seed, steps: steps,
                                              seconds: seconds) else {
            return PlanOutcome(rows: [], notes: [], steps: 0)
        }
        // A row that did not change keeps its identity, so the screen does not jump.
        let slots = PlanSlot.allCases.count
        var spare = current
        var rows: [PlanRow] = []
        for cell in search.openCells {
            let day = days[cell / slots], slot = PlanSlot.allCases[cell % slots]
            for item in search.cells[cell] {
                let food = foods[item.food]
                let grams = food.grams * Double(item.portions)
                var row = PlanRow(day: day, slot: slot, food: food.food.id, name: food.food.name, grams: grams)
                if let at = spare.firstIndex(where: { $0.day == day && $0.slot == slot && $0.food == row.food }) {
                    row.id = spare.remove(at: at).id
                }
                rows.append(row)
            }
        }
        return PlanOutcome(rows: rows, notes: PlanNote.make(search: search, days: days), steps: search.steps)
    }

    /// The finished search, for the tests.
    static func solve(_ context: PlanContext, meals: [PlanMeal], steps: Int) -> PlanSearch? {
        run(context, meals: meals, current: [], seed: 1, steps: steps, seconds: nil)?.search
    }

    private static func run(_ context: PlanContext, meals: [PlanMeal], current: [PlanRow], seed: UInt64, steps: Int?,
                            seconds: Double?) -> (search: PlanSearch, days: [FoodDay], foods: [PlanFood])? {
        guard let (empty, days, foods) = search(context, meals: meals, current: current) else { return nil }
        var search = empty
        let clock = ContinuousClock()
        let deadline = seconds.map { clock.now.advanced(by: .seconds($0)) }
        var count = 0
        func stop() -> Bool {
            guard let deadline else { return false }
            count += 1
            return count % 16 == 0 && clock.now >= deadline
        }
        if let before = search.current { search.fill(from: before) }
        search.fillFromBest(stop: stop)
        search.improve(steps: steps ?? (days.count > 1 ? stepsForWeek : stepsForToday), seed: seed, stop: stop)
        search.polish(stop: stop)
        return (search, days, foods)
    }

    /// The empty plan and everything around it.
    static func search(_ context: PlanContext, meals: [PlanMeal], current: [PlanRow])
        -> (search: PlanSearch, days: [FoodDay], foods: [PlanFood])? {
        guard let first = meals.map(\.day).min(), let last = meals.map(\.day).max() else { return nil }
        let calendar = context.calendar
        var days: [FoodDay] = []
        var day = first
        while day <= last {
            days.append(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        let dayIndex = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($0.element, $0.offset) })
        // D14, E5: the "never" list comes first; nothing on it reaches the search.
        let foods = context.foods.filter { context.never.allows($0.food) && $0.grams > 0 && !$0.slots.isEmpty }
        let foodIndex = Dictionary(foods.enumerated().map { ($0.element.food.id, $0.offset) },
                                   uniquingKeysWith: { first, _ in first })

        let slots = PlanSlot.allCases.count
        var ledger = LimitLedger(targets: context.targets, standIns: context.standIns, first: first, last: last,
                                 calendar: calendar)
        var fixedTarget = Array(repeating: TargetLoad(), count: days.count)
        var fixedItems = Array(repeating: [Int](), count: days.count)
        var fixedSlotEnergy = Array(repeating: 0.0, count: days.count * slots)
        var fixedCount = Array(repeating: 0, count: days.count * slots)
        var fixedTimes: [Int: [Date]] = [:]
        for entry in context.logged {
            ledger.add(entry)
            guard let day = dayIndex[entry.foodDay] else { continue }
            fixedTarget[day] += TargetLoad(entry.nutrients)
            if let food = foodIndex[entry.food] { fixedItems[day].append(food) }
            let slot = context.mealTimes.meal(at: entry.eatenAt, calendar: calendar).map(PlanSlot.init) ?? .eveningMeal
            fixedSlotEnergy[day * slots + slot.order] += entry.nutrients[.energyKcal] ?? 0
        }
        for (row, entry) in context.rows.compactMap({ row in
            entries([row], in: context).first.map { (row, $0) }
        }) {
            ledger.add(entry)
            let food = foodIndex[row.food]
            if let food {
                fixedTimes[food, default: []]
                    .append(context.mealTimes.usualTime(row.slot, on: row.day, calendar: calendar))
            }
            guard let day = dayIndex[row.day] else { continue }
            fixedTarget[day] += TargetLoad(entry.nutrients)
            if let food { fixedItems[day].append(food) }
            fixedSlotEnergy[day * slots + row.slot.order] += entry.nutrients[.energyKcal] ?? 0
            fixedCount[day * slots + row.slot.order] += 1
        }
        let open = Set(meals.compactMap { meal in dayIndex[meal.day].map { $0 * slots + meal.slot.order } })
        let times = days.flatMap { day in
            PlanSlot.allCases.map { context.mealTimes.usualTime($0, on: day, calendar: calendar) }
        }
        var stock: [Int: [Batch]] = [:]
        for batch in context.stock {
            if let food = foodIndex[batch.recipe] { stock[food, default: []].append(batch) }
        }
        var before: PlanSearch.Cells?
        if !current.isEmpty {
            var cells = PlanSearch.Cells(repeating: [], count: days.count * slots)
            for row in current {
                guard let day = dayIndex[row.day], let food = foodIndex[row.food],
                      open.contains(day * slots + row.slot.order) else { continue }
                let portions = Int((row.grams / foods[food].grams).rounded())
                cells[day * slots + row.slot.order]
                    .append(.init(food: food, portions: min(foods[food].maxPortions, max(1, portions))))
            }
            before = cells
        }

        let search = PlanSearch(targets: context.targets, foods: foods, standIns: context.standIns,
                                dayCount: days.count, open: open, fixedTarget: fixedTarget,
                                fixedSlotEnergy: fixedSlotEnergy, fixedItems: fixedItems, fixedCount: fixedCount,
                                ledger: ledger, firstPosition: ledger.position(first) ?? 6, stock: stock, times: times,
                                fixedTimes: fixedTimes, current: before, now: context.now)
        return (search, days, foods)
    }

    // MARK: Swap (DR-24)

    /// "Swap": up to 3 foods for that meal time that fit the limits, ranked as in N7. `row` is one of
    /// `context.rows`, or a new row for an open meal.
    /// - Parameter replanned: rows that re-plan themselves after the swap (the rest of today), so they do not stand
    ///   in the way of a choice.
    public static func swapChoices(for row: PlanRow, in context: PlanContext, replanned: Set<UUID> = [],
                                   got: Set<FoodRef> = [], most: Int = 3) -> [PlanFood] {
        let others = context.rows.filter { $0.id != row.id && !replanned.contains($0.id) }
        let entries = context.logged + entries(others, in: context)
        var ledger = LimitLedger(targets: context.targets, standIns: context.standIns, first: row.day, last: row.day,
                                 calendar: context.calendar)
        for entry in entries { ledger.add(entry) }
        return choices(for: row, in: context, others: others, entries: entries, ledger: ledger, got: got, most: most)
    }

    /// "Pick from my foods": the limit each food would break in this row's place; a food not listed fits.
    public static func blocked(for row: PlanRow, in context: PlanContext, replanned: Set<UUID> = [])
        -> [FoodRef: PlanBreak] {
        let others = context.rows.filter { $0.id != row.id && !replanned.contains($0.id) }
        let entries = context.logged + entries(others, in: context)
        var ledger = LimitLedger(targets: context.targets, standIns: context.standIns, first: row.day, last: row.day,
                                 calendar: context.calendar)
        for entry in entries { ledger.add(entry) }
        var blocked: [FoodRef: PlanBreak] = [:]
        for food in context.foods {
            if let reason = problem(food, grams: food.grams, day: row.day, in: context, ledger: ledger) {
                blocked[food.food.id] = reason
            }
        }
        return blocked
    }

    /// - Parameter isPlanned: the row is already in the plan. In "lose some weight" the Planner may pass the protein
    ///   cap to reach the N5 floor (E36), so that alone never swaps a planned row.
    private static func problem(_ food: PlanFood, grams: Double, day: FoodDay, in context: PlanContext,
                                ledger: LimitLedger, isPlanned: Bool = false) -> PlanBreak? {
        switch context.never.verdict(for: food.food) {
        case .blocked(let word): return .never(word)
        case .ingredientsUnknown: return .ingredientsUnknown
        case .allowed: break
        }
        guard let position = ledger.position(day) else { return nil }
        let load = LimitLoad(entry(food.food, grams: grams), standIns: context.standIns)
        var broken = ledger.blocks(load, at: position)
        if isPlanned, context.targets.goal == .loseWeight { broken.remove(.protein) }
        return broken.kinds.first.map(PlanBreak.limit)
    }

    private static func choices(for row: PlanRow, in context: PlanContext, others: [PlanRow], entries: [LogEntry],
                                ledger: LimitLedger, got: Set<FoodRef>, most: Int) -> [PlanFood] {
        let targets = context.targets
        let totals = DayTotals(day: row.day, entries: entries, standIns: context.standIns)
        let gaps = NowCard.gaps(targets: targets, today: totals, mealsNotRead: 0, shareGone: 1)
        let dayBefore = row.day.adding(days: -1, calendar: context.calendar)
        let recent = Set(entries.filter { $0.foodDay == dayBefore }.map(\.food))
        let sameDay = Set(entries.filter { $0.foodDay == row.day }.map(\.food))
        // Nor a food this meal already has, even when the rest of the day plans itself again.
        let sameMeal = Set(context.rows.filter { $0.day == row.day && $0.slot == row.slot }.map(\.food))
        let at = max(context.now, context.mealTimes.usualTime(row.slot, on: row.day, calendar: context.calendar))
        let ranked: [(food: PlanFood, score: Double)] = context.foods.compactMap { food in
            guard food.slots.contains(row.slot), food.food.id != row.food, !sameDay.contains(food.food.id),
                  !sameMeal.contains(food.food.id), food.grams > 0,
                  problem(food, grams: food.grams, day: row.day, in: context, ledger: ledger) == nil else { return nil }
            let energy = (food.food.per100g[.energyKcal] ?? .infinity) * food.grams / 100
            // N4 "more energy": no eating time over 40% of the day's energy.
            if targets.goal == .moreEnergy, energy > targets.energyKcal * 0.4 { return nil }
            let ready = context.stock.contains { $0.recipe == food.food.id && !$0.ready(at: at).isEmpty }
            let candidate = NowCandidate(food: food.food, grams: food.grams, liked: food.liked,
                                         lazyScore: food.lazyScore, mustEatSoon: ready,
                                         onPlanOrGot: got.contains(food.food.id))
            return (food, NowCard.score(candidate, gaps: gaps, targets: targets,
                                        eatenEnergy: totals.forLimits[.energyKcal] ?? 0, eatenInLastDay: recent))
        }
        return ranked.sorted { ($1.score, $0.food.food.name) < ($0.score, $1.food.food.name) }
            .prefix(most).map(\.food)
    }

    // MARK: Re-check (E54)

    /// After any log, "never" list or goal change: the rows from `from` on that now break a "never give way" rule,
    /// each with the best food that fits in its place. Every other row stays as it was.
    public static func recheck(_ context: PlanContext, from: FoodDay) -> [PlanSwap] {
        let later = context.rows.filter { $0.day >= from }.sorted { ($0.day, $0.slot) < ($1.day, $1.slot) }
        guard let last = later.last else { return [] }
        let earlier = context.rows.filter { $0.day < from }
        var kept = context.logged + entries(earlier, in: context)
        var ledger = LimitLedger(targets: context.targets, standIns: context.standIns, first: from, last: last.day,
                                 calendar: context.calendar)
        for entry in kept { ledger.add(entry) }
        var keptRows = earlier
        var broken: [(row: PlanRow, reason: PlanBreak)] = []
        for row in later {
            guard let food = context.food(row.food) else {
                broken.append((row, .foodGone))
                continue
            }
            if let reason = problem(food, grams: row.grams, day: row.day, in: context, ledger: ledger,
                                    isPlanned: true), !isPutBack(row, reason) {
                broken.append((row, reason))
                continue
            }
            let entry = entries([row], in: context)[0]
            ledger.add(entry)
            kept.append(entry)
            keptRows.append(row)
        }
        /// E54's Undo holds for a limit; a "never" word always wins (D14).
        func isPutBack(_ row: PlanRow, _ reason: PlanBreak) -> Bool {
            if case .limit = reason { return row.putBack == true }
            return false
        }
        return broken.map { row, reason in
            guard let food = choices(for: row, in: context, others: keptRows, entries: kept, ledger: ledger, got: [],
                                     most: 1).first else { return PlanSwap(old: row, new: nil, reason: reason) }
            let new = PlanRow(day: row.day, slot: row.slot, food: food.food.id, name: food.food.name,
                              grams: food.grams)
            let entry = entries([new], in: context)[0]
            ledger.add(entry)
            kept.append(entry)
            keptRows.append(new)
            return PlanSwap(old: row, new: new, reason: reason)
        }
    }
}
