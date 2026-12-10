import Foundation

/// Where a planned portion of a dish comes from (N6).
public enum PortionSource: Sendable, Equatable {
    /// Eaten as it is, or cooked for one meal.
    case single
    /// This meal cooks the batch and eats portion 1.
    case cook(of: Int)
    /// From the fridge, inside its safe time. `batch` is nil while the cooking is still only planned.
    case fridge(portion: Int, of: Int, batch: UUID?)
    /// Frozen in time; moved to the fridge the evening before.
    case frozen(portion: Int, of: Int, batch: UUID?)
    /// E1: its cooking was planned for an earlier day and "Cooked it" was not tapped. The app asks first; nothing is
    /// called a leftover until the owner answers.
    case waiting
}

/// N6: works out, for one recipe's meals in time order, which meals cook and which eat a leftover. Every answer is
/// safe: when no portion is inside its safe time, that meal cooks again. The Planner, the screens, the shopping list
/// and the freezer reminders all use it.
public struct LeftoverPlan: Sendable, Equatable {
    /// A real meal can run later than its usual time, so a fridge portion is planned only when it has this long left.
    public static let margin: TimeInterval = 2 * 3600

    public struct Meal: Sendable, Equatable {
        public var at: Date

        public init(at: Date) { self.at = at }
    }

    /// One answer per meal, in the meals' order.
    public private(set) var sources: [PortionSource] = []
    public private(set) var cookings = 0
    /// Portions of planned cookings and of food in the fridge that no meal uses and no freezer can keep.
    public private(set) var wasted = 0
    /// Portions of real batches, in the fridge now, that should be frozen: they are planned for later, or not at all.
    public private(set) var toFreeze: [UUID: [Int]] = [:]

    /// - Parameters:
    ///   - meals: this recipe's uneaten meals, soonest first.
    ///   - stock: this recipe's real batches.
    public init(meals: [Meal], dish: PlanFood.Dish, stock: [Batch], now: Date) {
        struct Cooking {
            let at: Date
            var used = 1
        }
        struct Stock {
            let batch: Batch
            let portion: BatchPortion
            /// The last safe moment in the fridge; nil for a frozen portion.
            let deadline: Date?
            var used = false
        }
        var shelf: [Stock] = []
        for batch in stock {
            for portion in batch.portions {
                switch portion.place {
                case .fridge, .defrosting:
                    if batch.isSafe(portion, at: max(now, batch.cookedAt)) {
                        shelf.append(Stock(batch: batch, portion: portion, deadline: batch.deadline(of: portion)))
                    }
                case .frozen: shelf.append(Stock(batch: batch, portion: portion, deadline: nil))
                case .eaten, .pastSafeTime: break
                }
            }
        }
        shelf.sort {
            ($0.deadline ?? .distantFuture, $0.batch.cookedAt, $0.portion.number)
                < ($1.deadline ?? .distantFuture, $1.batch.cookedAt, $1.portion.number)
        }
        let window = (dish.hasRice ? LeftoverClock.riceHours : LeftoverClock.fridgeHours) * 3600 - Self.margin
        var planned: [Cooking] = []

        for meal in meals {
            let at = max(meal.at, now)
            // A meal already due is eaten now, so it needs no margin.
            let safeUntil = meal.at > now ? meal.at.addingTimeInterval(Self.margin) : now
            // 1. In the fridge now and still safe at this meal: the soonest to expire.
            if let index = shelf.firstIndex(where: {
                !$0.used && $0.deadline.map { $0 >= safeUntil } ?? false
            }) {
                shelf[index].used = true
                sources.append(.fridge(portion: shelf[index].portion.number, of: shelf[index].batch.portions.count,
                                       batch: shelf[index].batch.id))
                continue
            }
            // 2. The last planned cooking, inside its fridge time.
            if let last = planned.indices.last, planned[last].used < dish.servings,
               at.timeIntervalSince(planned[last].at) <= window {
                planned[last].used += 1
                sources.append(.fridge(portion: planned[last].used, of: dish.servings, batch: nil))
                continue
            }
            // 3. In the freezer, or in the fridge now and frozen in time.
            if let index = shelf.firstIndex(where: {
                !$0.used && ($0.portion.place == .frozen || ($0.portion.place == .fridge && $0.batch.freezesWell))
            }) {
                shelf[index].used = true
                let stock = shelf[index]
                if stock.portion.place == .fridge { toFreeze[stock.batch.id, default: []].append(stock.portion.number) }
                sources.append(.frozen(portion: stock.portion.number, of: stock.batch.portions.count,
                                       batch: stock.batch.id))
                continue
            }
            // 4. A planned cooking's frozen portion, the oldest first.
            if dish.freezesWell, let index = planned.firstIndex(where: { $0.used < dish.servings }) {
                planned[index].used += 1
                sources.append(.frozen(portion: planned[index].used, of: dish.servings, batch: nil))
                continue
            }
            // 5. Cook.
            planned.append(Cooking(at: at))
            sources.append(dish.servings > 1 ? .cook(of: dish.servings) : .single)
        }

        cookings = planned.count
        if !dish.freezesWell { wasted = planned.reduce(0) { $0 + dish.servings - $1.used } }
        for stock in shelf where !stock.used && stock.portion.place == .fridge {
            if stock.batch.freezesWell {
                toFreeze[stock.batch.id, default: []].append(stock.portion.number)
            } else {
                wasted += 1
            }
        }
        toFreeze = toFreeze.mapValues { $0.sorted() }
    }
}

/// The sources of every row still to come, and the tasks N6 asks of the owner.
public struct PlanPortions: Sendable, Equatable {
    /// "Move chilli portion 3 to the fridge": a frozen portion planned for the next day.
    public struct Move: Sendable, Hashable {
        public let batch: UUID
        public let name: String
        public let portion: Int
        /// The day it is eaten.
        public let day: FoodDay
        /// When to move it: the evening before, and never so early that its 24 hours (E1) end before the meal.
        public let moveAt: Date
    }

    /// "Freeze portions 3 and 4 tonight".
    public struct Freeze: Sendable, Equatable {
        public let batch: UUID
        public let name: String
        public let portions: [Int]

        public init(batch: UUID, name: String, portions: [Int]) {
            self.batch = batch
            self.name = name
            self.portions = portions
        }
    }

    public private(set) var sources: [UUID: PortionSource] = [:]
    public private(set) var freezes: [Freeze] = []
    public private(set) var moves: [Move] = []

    /// - Parameters:
    ///   - rows: the plan's uneaten rows from today on.
    ///   - dishes: the recipe facts for each planned recipe.
    ///   - unanswered: recipes whose planned cooking day has passed with no "Cooked it" tap (E1).
    public init(rows: [PlanRow], dishes: [FoodRef: PlanFood.Dish], stock: [Batch], unanswered: Set<FoodRef> = [],
                mealTimes: MealTimes, now: Date, calendar: Calendar) {
        let byRecipe = Dictionary(grouping: rows.filter { dishes[$0.food] != nil }, by: \.food)
        for row in rows where dishes[row.food] == nil { sources[row.id] = .single }
        let recipes = Set(byRecipe.keys).union(stock.map(\.recipe))
        for recipe in recipes {
            let batches = stock.filter { $0.recipe == recipe }
            let dish = dishes[recipe] ?? batches.first.map {
                PlanFood.Dish(servings: $0.portions.count, hasRice: $0.hasRice, freezesWell: $0.freezesWell)
            }
            guard let dish else { continue }
            let timed = (byRecipe[recipe] ?? [])
                .map { (row: $0, at: mealTimes.usualTime($0.slot, on: $0.day, calendar: calendar)) }
                .sorted { ($0.at, $0.row.id.uuidString) < ($1.at, $1.row.id.uuidString) }
            let plan = LeftoverPlan(meals: timed.map { .init(at: $0.at) }, dish: dish, stock: batches, now: now)
            for (meal, source) in zip(timed, plan.sources) {
                if unanswered.contains(recipe) {
                    switch source {
                    case .single, .cook, .fridge(_, _, nil), .frozen(_, _, nil):
                        sources[meal.row.id] = .waiting
                        continue
                    case .fridge, .frozen, .waiting: break
                    }
                }
                sources[meal.row.id] = source
                guard case .frozen(let portion, _, let batch?) = source,
                      let real = batches.first(where: { $0.id == batch }),
                      real.portions.contains(where: { $0.number == portion && $0.place == .frozen }) else { continue }
                let eveningBefore = mealTimes.usualTime(.eveningMeal, on: meal.row.day.adding(days: -1, calendar: calendar),
                                                        calendar: calendar)
                let earliest = meal.at.addingTimeInterval(LeftoverPlan.margin - LeftoverClock.defrostedHours * 3600)
                moves.append(Move(batch: batch, name: real.name, portion: portion, day: meal.row.day,
                                  moveAt: max(eveningBefore, earliest)))
            }
            for batch in batches {
                if let portions = plan.toFreeze[batch.id] {
                    freezes.append(Freeze(batch: batch.id, name: batch.name, portions: portions))
                }
            }
        }
        moves.sort { ($0.day, $0.name, $0.portion) < ($1.day, $1.name, $1.portion) }
        freezes.sort { ($0.name, $0.batch.uuidString) < ($1.name, $1.batch.uuidString) }
    }

    /// The rows with `cooks` brought up to date, for storing.
    public func labelled(_ rows: [PlanRow]) -> [PlanRow] {
        rows.map { row in
            guard let source = sources[row.id] else { return row }
            var row = row
            if case .cook = source { row.cooks = true } else { row.cooks = false }
            return row
        }
    }
}
