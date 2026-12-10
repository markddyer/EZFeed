import Foundation

/// N15 and E58: an honest line for a day that stays under its energy aim. Stored with the plan as JSON.
public struct PlanNote: Codable, Sendable, Equatable {
    public enum Kind: Codable, Sendable, Equatable {
        /// Proved: no plan from this library reaches the energy with this limit. "Under 1,400 kcal: too few low-salt
        /// foods"; nil: too few foods at all.
        case tooFewFoods(LimitKind?)
        /// Not proved: "Best plan so far · Try again".
        case bestSoFar
    }

    public let day: FoodDay
    public let kind: Kind
    /// The least energy the day should have: N5's floor, or 95% of the target.
    public let neededKcal: Double

    public init(day: FoodDay, kind: Kind, neededKcal: Double) {
        self.day = day
        self.kind = kind
        self.neededKcal = neededKcal
    }

    static func make(search: PlanSearch, days: [FoodDay]) -> [PlanNote] {
        let needed = search.targets.energyAimKcal.lowerBound
        let slots = PlanSlot.allCases.count
        return days.indices.compactMap { day in
            let open = (day * slots..<(day + 1) * slots).filter { search.isOpen[$0] }
            guard !open.isEmpty else { return nil }
            var energy = search.fixedTarget[day].energy
            for cell in open {
                for item in search.cells[cell] { energy += search.choices[item.food].target[item.portions - 1].energy }
            }
            guard energy < needed - 1 else { return nil }
            return PlanNote(day: days[day], kind: blame(search, day: day, open: open, needed: needed),
                            neededKcal: needed)
        }
    }

    /// The quick proof: the most energy this day could have if only one limit counted. It allows part portions and
    /// ignores how many foods a meal holds, so it is never below the real best: when even it falls short, no plan fits.
    private static func blame(_ search: PlanSearch, day: Int, open: [Int], needed: Double) -> Kind {
        let slots = PlanSlot.allCases.count
        let usable = Set(open.flatMap { search.bySlot[$0 % slots] }).subtracting(search.fixedItems[day])
        let loads = usable.map { food in
            (energy: search.choices[food].target.last!.energy, limit: search.choices[food].limit.last!)
        }
        let have = search.fixedTarget[day].energy
        if have + loads.reduce(0, { $0 + $1.energy }) < needed { return .tooFewFoods(nil) }

        let position = search.firstPosition + day
        let fixedDay = search.ledger.loads[position]
        var fixedWeek = LimitLoad()
        for at in max(0, position - 6)...position { fixedWeek += search.ledger.loads[at] }
        let limits = search.targets.limits
        func most(_ use: (LimitLoad) -> Double, room: Double) -> Double {
            var left = max(0, room)
            var energy = have
            for food in loads.sorted(by: { use($0.limit) * $1.energy < use($1.limit) * $0.energy }) {
                let used = use(food.limit)
                if used <= left {
                    left -= used
                    energy += food.energy
                } else {
                    energy += food.energy * left / used
                    left = 0
                }
            }
            return energy
        }
        for kind in LimitKind.allCases {
            let best: Double? = switch kind {
            case .energy: nil
            case .salt: most({ $0.saltG }, room: limits.saltG - fixedDay.saltG)
            case .saturates: most({ $0.saturatesG }, room: limits.saturatesG - fixedDay.saturatesG)
            case .sugars: most({ $0.sugarsG }, room: limits.sugarsG - fixedDay.sugarsG)
            case .iodine: most({ $0.iodineUg }, room: limits.iodineUg - fixedDay.iodineUg)
            case .vitaminA: most({ $0.retinolUg }, room: limits.retinolDailyAverageUg * 7 - fixedWeek.retinolUg)
            case .liver: most({ Double($0.liver) }, room: Double(limits.liverPerWeek - fixedWeek.liver))
            case .oilyFish: most({ Double($0.oilyFish) }, room: Double(limits.oilyFishPerWeek - fixedWeek.oilyFish))
            // In "lose some weight" the protein cap gives way to the floor (E36), so it is never the reason there.
            case .protein: search.targets.goal == .loseWeight ? nil
                : most({ $0.proteinG }, room: search.targets.proteinCapG - fixedDay.proteinG)
            }
            if let best, best < needed { return .tooFewFoods(kind) }
        }
        return .bestSoFar
    }
}
