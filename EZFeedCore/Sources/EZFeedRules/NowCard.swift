import Foundation

/// N18 (owner's choice B, 14 December 2026): the lazy score, 1 to 10. 10 is food eaten straight from the pack; it is
/// lower for more hands-on minutes, more washing up and more ingredients, and one point higher when one cook gives
/// several meals.
public enum LazyScore {
    /// - handsOnMinutes: 1 off for each 6 minutes, 5 at most.
    /// - washingUpItems: the first 2 are free; ¾ off for each one more, 3 at most.
    /// - ingredients: the first 6 are free; 1 off for each 5 more, 2 at most (the caller leaves out a pinch of spice
    ///   and "to serve" lines).
    /// - freezesWell and servings: 1 on when it freezes well and serves 3 or more.
    public static func score(handsOnMinutes: Double, washingUpItems: Int, ingredients: Int = 0,
                             freezesWell: Bool = false, servings: Double = 0) -> Double {
        let work = min(5, max(0, handsOnMinutes) / 6)
        let washing = min(3, Double(max(0, washingUpItems - 2)) * 0.75)
        let many = min(2, Double(max(0, ingredients - 6)) / 5)
        let batch: Double = freezesWell && servings >= 3 ? 1 : 0
        return min(10, max(1, (10 - work - washing - many + batch).rounded()))
    }
}

/// N7: the owner's eating window (set in Me; default 07:00 to 21:00). Pacing spreads each target across it.
public struct EatingWindow: Sendable, Equatable, Codable {
    /// Minutes after midnight.
    public var firstMeal: Int = 7 * 60
    public var lastMeal: Int = 21 * 60

    public init() {}

    /// The share of the window gone (0 to 1). Between midnight and 04:00 the food day is nearly over: 1.
    public func shareGone(at date: Date, calendar: Calendar) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if minute < FoodDay.startHour * 60 { return 1 }
        guard lastMeal > firstMeal else { return 1 }
        return min(1, max(0, Double(minute - firstMeal) / Double(lastMeal - firstMeal)))
    }
}

/// A food the card may suggest, with its default amount (N8) and what N7's score adjusts for.
public struct NowCandidate: Sendable, Equatable {
    public var food: Food
    public var grams: Double
    public var liked: Bool
    /// 1 to 10 (`LazyScore`, N18).
    public var lazyScore: Double
    /// A batch portion that must be eaten soon (N6).
    public var mustEatSoon: Bool
    /// On today's plan, or ticked "Already got it" (N14).
    public var onPlanOrGot: Bool

    public init(food: Food, grams: Double, liked: Bool = false, lazyScore: Double = 10, mustEatSoon: Bool = false,
                onPlanOrGot: Bool = false) {
        self.food = food
        self.grams = grams
        self.liked = liked
        self.lazyScore = lazyScore
        self.mustEatSoon = mustEatSoon
        self.onPlanOrGot = onPlanOrGot
    }
}

public struct NowCard: Sendable, Equatable {
    public enum State: Sendable, Equatable {
        /// The best answers, best first: "Ate it" logs the first; "Something else" lists the others (up to 3, DR-31).
        case suggest([NowCandidate])
        /// E33: every gap is zero: "On track." then "If hungry:" and the lightest liked food that fits.
        case onTrack(ifHungry: NowCandidate?)
        /// E34: "Salt limit reached." and the choice lowest in that value. At the weight-loss ceiling: "Calorie limit
        /// reached." and nothing is offered.
        case limitReached(LimitKind, offer: NowCandidate?)
        /// E34: in other goals past 110%: "Calories done for today." with the lightest choice.
        case caloriesDone(lightest: NowCandidate?)
        /// Adults only, or pregnant or breastfeeding: no card.
        case off
        /// D2 and DR-11: until the library holds 10 of the owner's own foods: "Add foods you have."
        case addFoods
    }

    public let state: State
    /// E30: "1 meal not read yet."
    public let mealsNotRead: Int

    public init(state: State, mealsNotRead: Int = 0) {
        self.state = state
        self.mealsNotRead = mealsNotRead
    }

    /// N7: the nutrients the card chases, and their weight in the score.
    public static let chased: [(Nutrient, Double)] = [
        (.energyKcal, 1), (.proteinG, 1), (.fibreG, 1),
        (.vitaminCMg, 0.5), (.folateUg, 0.5), (.vitaminB12Ug, 0.5), (.ironMg, 0.5), (.calciumMg, 0.5),
        (.potassiumMg, 0.5),
    ]

    public static func daily(_ nutrient: Nutrient, _ targets: DayTargets) -> Double? {
        switch nutrient {
        case .energyKcal: targets.energyKcal
        case .proteinG: targets.proteinG
        case .fibreG: targets.fibreG
        default: targets.references[nutrient]
        }
    }

    /// N7: for each chased nutrient with enough data, (expected-by-now - eaten) / daily target, never below zero.
    public static func gaps(targets: DayTargets, today: DayTotals, mealsNotRead: Int, shareGone: Double)
        -> [Nutrient: Double] {
        var gaps: [Nutrient: Double] = [:]
        for (nutrient, _) in chased {
            guard let target = daily(nutrient, targets), target > 0 else { continue }
            guard nutrient == .energyKcal || today.hasEnoughData(nutrient) else { continue }
            var eaten = today.known[nutrient] ?? 0
            // E30: a typed meal waiting to be read counts as a quarter of the day's energy target, nothing else.
            if nutrient == .energyKcal { eaten += Double(mealsNotRead) * targets.energyKcal / 4 }
            gaps[nutrient] = max(0, (target * shareGone - eaten) / target)
        }
        return gaps
    }

    /// N7's score: the gap filled, then small adjustments. "Swap" ranks its choices with it too (DR-24).
    static func score(_ candidate: NowCandidate, gaps: [Nutrient: Double], targets: DayTargets, eatenEnergy: Double,
                      eatenInLastDay: Set<FoodRef>) -> Double {
        var total = 0.0
        for (nutrient, weight) in chased {
            guard let gap = gaps[nutrient], let target = daily(nutrient, targets), target > 0 else { continue }
            let share = candidate.food.per100g[nutrient].map { $0 * candidate.grams / 100 / target } ?? 0
            total += weight * min(gap, share)
        }
        // The score drops once the day passes 100% of the energy target.
        let energy = candidate.food.per100g[.energyKcal].map { $0 * candidate.grams / 100 } ?? .infinity
        let over = eatenEnergy + energy - targets.energyKcal
        if over > 0 { total -= over / targets.energyKcal }
        total += 0.02 * candidate.lazyScore / 10
        if candidate.liked { total += 0.02 }
        if candidate.mustEatSoon { total += 0.05 }
        if candidate.onPlanOrGot { total += 0.02 }
        if eatenInLastDay.contains(candidate.food.id) { total -= 0.02 }
        return total
    }

    public static func make(targets: DayTargets, limits: LimitCheck, candidates: [NowCandidate], never: NeverList,
                            eatenInLastDay: Set<FoodRef>, mealsNotRead: Int, window: EatingWindow, now: Date,
                            calendar: Calendar) -> NowCard {
        let today = DayTotals(day: limits.todayDay, entries: limits.today, standIns: limits.standIns)
        let gaps = gaps(targets: targets, today: today, mealsNotRead: mealsNotRead,
                        shareGone: window.shareGone(at: now, calendar: calendar))
        let allowed = candidates.filter { never.allows($0.food) && $0.grams > 0 }

        func entry(_ candidate: NowCandidate) -> LogEntry {
            LogWriter.entry(for: candidate.food, grams: candidate.grams, eatenAt: now, calendar: calendar,
                            id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!)
        }
        func energy(_ candidate: NowCandidate) -> Double {
            candidate.food.per100g[.energyKcal].map { $0 * candidate.grams / 100 } ?? .infinity
        }
        func amount(_ nutrient: Nutrient, _ candidate: NowCandidate) -> Double {
            candidate.food.per100g[nutrient].map { $0 * candidate.grams / 100 } ?? .infinity
        }
        func lightest(_ list: [NowCandidate]) -> NowCandidate? {
            list.min { (energy($0), $0.food.name) < (energy($1), $1.food.name) }
        }

        // N4 "more energy": no eating time over 40% of the day's energy.
        let sized = allowed.filter {
            targets.goal != .moreEnergy || energy($0) <= targets.energyKcal * 0.4
        }
        // A limit already passed today blocks only foods that add to it: once oily fish is over for the week, an
        // apple still fits; once salt is over, only salt-free foods do (N3 never gives way).
        let alreadyPassed = Set(limits.breaches())
        func adds(_ candidate: NowCandidate, to kind: LimitKind) -> Bool {
            switch kind {
            case .energy: energy(candidate) > 0
            case .salt: amount(.saltG, candidate) > 0
            case .saturates: amount(.saturatesG, candidate) > 0
            case .sugars: amount(.sugarsG, candidate) > 0
            case .vitaminA: amount(.retinolUg, candidate) > 0
            // E9: unknown iodine is not guessed.
            case .iodine: (candidate.food.per100g[.iodineUg] ?? 0) > 0
            case .liver: candidate.food.kind.contains(.liver)
            case .oilyFish: candidate.food.kind.contains(.oilyFish)
            case .protein: amount(.proteinG, candidate) > 0
            }
        }
        var breaches: [Int: [LimitKind]] = [:]
        for (index, candidate) in sized.enumerated() {
            breaches[index] = limits.breaches(adding: [entry(candidate)]).filter {
                !alreadyPassed.contains($0) || adds(candidate, to: $0)
            }
        }
        let fits = sized.indices.filter { breaches[$0]?.isEmpty == true }.map { sized[$0] }

        if gaps.values.allSatisfy({ $0 <= 0.000_001 }) {
            return NowCard(state: .onTrack(ifHungry: lightest(fits.filter(\.liked)) ?? lightest(fits)),
                           mealsNotRead: mealsNotRead)
        }

        guard !fits.isEmpty else {
            // E34: name the first limit reached (energy, salt, saturated fat, sugars, vitamin A); otherwise the one
            // most foods would break.
            let reached = limits.reached()
            let mostCommon = LimitKind.allCases.max { kind, other in
                breaches.values.filter { $0.first == kind }.count < breaches.values.filter { $0.first == other }.count
            }
            guard let kind = reached.first ?? mostCommon, !sized.isEmpty else {
                return NowCard(state: .suggest([]), mealsNotRead: mealsNotRead)
            }
            if kind == .energy {
                if targets.goal == .loseWeight {
                    return NowCard(state: .limitReached(.energy, offer: nil), mealsNotRead: mealsNotRead)
                }
                // The only thing allowed over 110%: the lightest choice that breaks no other limit.
                let otherwiseFine = sized.indices.filter { breaches[$0]?.allSatisfy { $0 == .energy } == true }
                return NowCard(state: .caloriesDone(lightest: lightest(otherwiseFine.map { sized[$0] })),
                               mealsNotRead: mealsNotRead)
            }
            let nutrient: Nutrient? = switch kind {
            case .salt: .saltG
            case .saturates: .saturatesG
            case .sugars: .sugarsG
            case .vitaminA: .retinolUg
            case .iodine: .iodineUg
            case .protein: .proteinG
            default: nil
            }
            let offer = nutrient.flatMap { nutrient in
                sized.min { (amount(nutrient, $0), energy($0)) < (amount(nutrient, $1), energy($1)) }
            }
            return NowCard(state: .limitReached(kind, offer: offer), mealsNotRead: mealsNotRead)
        }

        let eatenEnergy = (today.forLimits[.energyKcal] ?? 0) + Double(mealsNotRead) * targets.energyKcal / 4
        func score(_ candidate: NowCandidate) -> Double {
            Self.score(candidate, gaps: gaps, targets: targets, eatenEnergy: eatenEnergy,
                       eatenInLastDay: eatenInLastDay)
        }
        let ranked = fits.map { ($0, score($0)) }.sorted {
            ($1.1, energy($0.0), $0.0.food.name) < ($0.1, energy($1.0), $1.0.food.name)
        }
        return NowCard(state: .suggest(Array(ranked.prefix(4).map(\.0))), mealsNotRead: mealsNotRead)
    }
}
