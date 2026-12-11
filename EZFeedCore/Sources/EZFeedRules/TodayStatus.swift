import Foundation

/// What the top of Today says (DR-9, DR-26, DR-27): the slim numbers line, "Low today" and the warning lines.
/// The words themselves live in the app (`Words`); this works out which lines show and their numbers.
public struct TodayStatus: Sendable, Equatable {
    public struct Number: Sendable, Equatable {
        public let nutrient: Nutrient
        public let eaten: Double
        /// Nil when targets are off (DR-26: amounts eaten only).
        public let target: Double?

        public init(nutrient: Nutrient, eaten: Double, target: Double?) {
            self.nutrient = nutrient
            self.eaten = eaten
            self.target = target
        }
    }

    public enum Warning: Sendable, Equatable {
        /// DR-9: "Target reached: 2,510 / 2,500 kcal."
        case energyReached(eaten: Double, target: Double)
        /// N5, DR-9: "lose some weight" above the day's ceiling: "120 kcal over limit."
        case overCeiling(byKcal: Double)
        /// DR-9: "Salt 6.4 g: over limit." For the daily limits (salt, saturated fat, sugars, iodine, protein).
        case dailyLimit(LimitKind, Nutrient, value: Double)
        /// E38: a 7-day limit passed (vitamin A, liver, oily fish).
        case weeklyLimit(LimitKind)
    }

    /// The three numbers on the closed screen (DR-27): energy, protein, fibre.
    public let numbers: [Number]
    /// "Eaten today: ... · 4.1 g salt" when targets are off (DR-26).
    public let saltEaten: Double
    /// "Low today: fibre, vitamin C": at most 2, biggest gap first. Never energy.
    public let low: [Nutrient]
    public let warnings: [Warning]

    /// A nutrient counts as low when it is this share of its daily target behind where the day should be by now.
    public static let lowGap = 0.2
    public static let lowShown = 2

    public static let shown: [Nutrient] = [.energyKcal, .proteinG, .fibreG]

    /// Targets off (DR-26): amounts only, no "Low today", no warnings.
    public static func totalsOnly(_ today: DayTotals) -> TodayStatus {
        TodayStatus(numbers: shown.map { Number(nutrient: $0, eaten: today.known[$0] ?? 0, target: nil) },
                    saltEaten: today.known[.saltG] ?? 0, low: [], warnings: [])
    }

    public static func make(targets: DayTargets, limits: LimitCheck, shareGone: Double) -> TodayStatus {
        let today = DayTotals(day: limits.todayDay, entries: limits.today, standIns: limits.standIns)
        let numbers = shown.map { Number(nutrient: $0, eaten: today.known[$0] ?? 0, target: NowCard.daily($0, targets)) }

        // N7's gaps. A typed meal not logged yet counts in energy only (E30), and "Low today" never shows energy.
        let gaps = NowCard.gaps(targets: targets, today: today, mealsNotRead: 0, shareGone: shareGone)
        let low = gaps.filter { $0.key != .energyKcal && $0.value >= lowGap }
            .sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
            .prefix(lowShown).map(\.key)

        var warnings: [Warning] = []
        let energy = today.forLimits[.energyKcal] ?? 0
        if targets.goal == .loseWeight, energy > targets.energyMaxKcal + 0.5 {
            warnings.append(.overCeiling(byKcal: energy - targets.energyMaxKcal))
        } else if energy >= targets.energyKcal - 0.5 {
            warnings.append(.energyReached(eaten: energy, target: targets.energyKcal))
        }
        // Passed, not reached: a limit is a line not to cross (DR-9 "over limit").
        for kind in limits.breaches() where kind != .energy {
            switch kind {
            case .salt: warnings.append(.dailyLimit(.salt, .saltG, value: today.forLimits[.saltG] ?? 0))
            case .saturates:
                warnings.append(.dailyLimit(.saturates, .saturatesG, value: today.forLimits[.saturatesG] ?? 0))
            case .sugars: warnings.append(.dailyLimit(.sugars, .sugarsG, value: today.forLimits[.sugarsG] ?? 0))
            case .iodine: warnings.append(.dailyLimit(.iodine, .iodineUg, value: today.known[.iodineUg] ?? 0))
            case .protein: warnings.append(.dailyLimit(.protein, .proteinG, value: today.known[.proteinG] ?? 0))
            case .vitaminA, .liver, .oilyFish: warnings.append(.weeklyLimit(kind))
            case .energy: break
            }
        }
        return TodayStatus(numbers: numbers, saltEaten: today.known[.saltG] ?? 0, low: Array(low),
                           warnings: warnings)
    }
}
