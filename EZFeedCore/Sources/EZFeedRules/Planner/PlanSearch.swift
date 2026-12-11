import Foundation

/// What food gives towards the targets the Planner chases (N3, N7). Unknown values count as nothing (N15).
struct TargetLoad: Sendable, Equatable {
    var energy = 0.0, protein = 0.0, fibre = 0.0, vitaminC = 0.0, folate = 0.0, b12 = 0.0, iron = 0.0, calcium = 0.0
    var potassium = 0.0

    init() {}

    init(_ nutrients: Nutrients) {
        energy = nutrients[.energyKcal] ?? 0
        protein = nutrients[.proteinG] ?? 0
        fibre = nutrients[.fibreG] ?? 0
        vitaminC = nutrients[.vitaminCMg] ?? 0
        folate = nutrients[.folateUg] ?? 0
        b12 = nutrients[.vitaminB12Ug] ?? 0
        iron = nutrients[.ironMg] ?? 0
        calcium = nutrients[.calciumMg] ?? 0
        potassium = nutrients[.potassiumMg] ?? 0
    }

    static func += (a: inout TargetLoad, b: TargetLoad) {
        a.energy += b.energy
        a.protein += b.protein
        a.fibre += b.fibre
        a.vitaminC += b.vitaminC
        a.folate += b.folate
        a.b12 += b.b12
        a.iron += b.iron
        a.calcium += b.calcium
        a.potassium += b.potassium
    }

    static func -= (a: inout TargetLoad, b: TargetLoad) {
        a.energy -= b.energy
        a.protein -= b.protein
        a.fibre -= b.fibre
        a.vitaminC -= b.vitaminC
        a.folate -= b.folate
        a.b12 -= b.b12
        a.iron -= b.iron
        a.calcium -= b.calcium
        a.potassium -= b.potassium
    }
}

/// E18: the step-by-step search: fill each meal from the best-scoring foods, then improve by swapping. Every step is
/// checked against the "never give way" rules, so the plan is valid whenever the search stops.
struct PlanSearch {
    struct Item: Equatable {
        var food: Int
        var portions: Int
    }

    /// One library food, with its loads for 1 and 2 portions worked out once.
    struct Choice {
        let food: PlanFood
        let limit: [LimitLoad]
        let target: [TargetLoad]
        let sugary: Bool
        let tieBreak: Double
    }

    /// The meals to fill: `cells[day * 4 + slot]`.
    typealias Cells = [[Item]]

    static let slotCount = PlanSlot.allCases.count
    static let mostItems = [3, 3, 2, 3]

    let targets: DayTargets
    let choices: [Choice]
    /// The foods each slot may use.
    let bySlot: [[Int]]
    let dayCount: Int
    let openCells: [Int]
    let isOpen: [Bool]
    /// Logged food and rows that stay, by planned day.
    let fixedTarget: [TargetLoad]
    let fixedSlotEnergy: [Double]
    let fixedItems: [[Int]]
    let fixedCount: [Int]
    let ledger: LimitLedger
    /// The ledger position of planned day 0.
    let firstPosition: Int
    let stock: [Int: [Batch]]
    /// The usual time of each cell.
    let times: [Date]
    /// Times of rows that stay, by food.
    let fixedTimes: [Int: [Date]]
    /// The plan before this one; changing a meal costs a little, so a re-plan does not shuffle the day (DR-24).
    let current: Cells?
    let now: Date
    let perDay: TargetLoad

    private(set) var cells: Cells
    private var dayTarget: [TargetLoad]
    private var dayLimit: [LimitLoad]
    private var dayCost: [Double]
    private var foodCost: [Double]
    private var weekTarget = TargetLoad()
    private(set) var cost = 0.0
    private(set) var steps = 0

    init(targets: DayTargets, foods: [PlanFood], standIns: StandIns?, dayCount: Int, open: Set<Int>,
         fixedTarget: [TargetLoad], fixedSlotEnergy: [Double], fixedItems: [[Int]], fixedCount: [Int],
         ledger: LimitLedger, firstPosition: Int, stock: [Int: [Batch]], times: [Date], fixedTimes: [Int: [Date]],
         current: Cells?, now: Date) {
        self.targets = targets
        choices = foods.map { food in
            let portions = (1...food.maxPortions).map { food.grams * Double($0) }
            return Choice(
                food: food,
                limit: portions.map { LimitLoad(Planner.entry(food.food, grams: $0), standIns: standIns) },
                target: portions.map { TargetLoad(food.food.per100g.forGrams($0)) },
                sugary: Sugars.isHigh(food.food),
                // E41: likes and the lazy score only break ties.
                tieBreak: 0.004 + 0.01 * (1 - food.lazyScore / 10) - (food.liked ? 0.008 : 0))
        }
        bySlot = PlanSlot.allCases.map { slot in foods.indices.filter { foods[$0].slots.contains(slot) } }
        self.dayCount = dayCount
        openCells = open.sorted()
        isOpen = (0..<dayCount * Self.slotCount).map(open.contains)
        self.fixedTarget = fixedTarget
        self.fixedSlotEnergy = fixedSlotEnergy
        self.fixedItems = fixedItems
        self.fixedCount = fixedCount
        self.ledger = ledger
        self.firstPosition = firstPosition
        self.stock = stock
        self.times = times
        self.fixedTimes = fixedTimes
        self.current = current
        self.now = now
        var need = TargetLoad()
        need.energy = targets.energyKcal
        need.protein = targets.proteinG
        need.fibre = targets.fibreG
        need.vitaminC = targets.references[.vitaminCMg] ?? 0
        need.folate = targets.references[.folateUg] ?? 0
        need.b12 = targets.references[.vitaminB12Ug] ?? 0
        need.iron = targets.references[.ironMg] ?? 0
        need.calcium = targets.references[.calciumMg] ?? 0
        need.potassium = targets.references[.potassiumMg] ?? 0
        perDay = need

        cells = Array(repeating: [], count: dayCount * Self.slotCount)
        dayTarget = fixedTarget
        dayLimit = Array(repeating: LimitLoad(), count: dayCount)
        dayCost = Array(repeating: 0, count: dayCount)
        foodCost = Array(repeating: 0, count: foods.count)
        restart(from: cells)
    }

    /// Takes a plan as it is and adds up its cost.
    mutating func restart(from plan: Cells) {
        cells = plan
        weekTarget = TargetLoad()
        for day in 0..<dayCount {
            let sums = sums(day, plan)
            dayTarget[day] = sums.target
            dayLimit[day] = sums.limit
            dayCost[day] = costOfDay(day, plan, target: sums.target)
            weekTarget += sums.target
        }
        for food in choices.indices { foodCost[food] = costOfFood(food, plan) }
        cost = dayCost.reduce(0, +) + foodCost.reduce(0, +) + costOfWeek(weekTarget) + costOfChanges(plan)
    }

    // MARK: Sums and "never give way" rules

    private func sums(_ day: Int, _ plan: Cells) -> (target: TargetLoad, limit: LimitLoad) {
        var target = fixedTarget[day]
        var limit = LimitLoad()
        for cell in day * Self.slotCount..<(day + 1) * Self.slotCount {
            for item in plan[cell] {
                target += choices[item.food].target[item.portions - 1]
                limit += choices[item.food].limit[item.portions - 1]
            }
        }
        return (target, limit)
    }

    /// N3 and N15: true when no planned item on these days adds to a limit that its day or a 7-day window passes.
    private func keepsLimits(_ changed: [(day: Int, limit: LimitLoad, target: TargetLoad)]) -> Bool {
        var weekly = false
        for change in changed {
            var broken = LimitCheck.over(day: ledger.loads[firstPosition + change.day] + change.limit, targets: targets)
                .intersection(change.limit.adds)
            // E36: the protein cap gives way only to the N5 floor, so "lose some weight" pays for it in the score.
            if targets.goal == .loseWeight { broken.remove(.protein) }
            if !broken.isEmpty { return false }
            let before = dayLimit[change.day]
            if change.limit.retinolUg > before.retinolUg || change.limit.liver > before.liver
                || change.limit.oilyFish > before.oilyFish { weekly = true }
        }
        guard weekly else { return true }
        func planned(_ day: Int) -> LimitLoad {
            for change in changed where change.day == day { return change.limit }
            return dayLimit[day]
        }
        let ends = min(ledger.loads.count, firstPosition + dayCount + 6)
        for end in firstPosition..<ends {
            var fixed = LimitLoad()
            var plan = LimitLoad()
            for position in max(0, end - 6)...end {
                fixed += ledger.loads[position]
                let day = position - firstPosition
                if day >= 0, day < dayCount { plan += planned(day) }
            }
            if !LimitCheck.over(week: fixed + plan, targets: targets).intersection(plan.adds).isEmpty { return false }
        }
        return true
    }

    /// The same food at most once a day, with the items that stay counted.
    private func isRepeat(_ food: Int, day: Int, in plan: Cells) -> Bool {
        var count = 0
        for other in fixedItems[day] where other == food { count += 1 }
        for cell in day * Self.slotCount..<(day + 1) * Self.slotCount {
            for item in plan[cell] where item.food == food { count += 1 }
        }
        return count > 1
    }

    // MARK: Cost (N15's order: floor, protein cap, as close as possible, ties)

    private func short(_ amount: Double, _ need: Double) -> Double {
        need > 0 && amount < need ? 1 - amount / need : 0
    }

    private func costOfDay(_ day: Int, _ plan: Cells, target: TargetLoad) -> Double {
        var cost = 0.0
        let aim = targets.energyAimKcal
        let off = abs(target.energy - targets.energyKcal) / targets.energyKcal
        if targets.goal == .loseWeight {
            // N5: the floor comes before everything that may give way.
            if target.energy < aim.lowerBound - 1 {
                cost += 1000 + 10_000 * (aim.lowerBound - target.energy) / targets.energyKcal
            }
            if target.protein > targets.proteinCapG { cost += 50 + 100 * (target.protein / targets.proteinCapG - 1) }
        } else if target.energy < aim.lowerBound {
            cost += 0.3 + 8 * (aim.lowerBound - target.energy) / targets.energyKcal
        } else if target.energy > aim.upperBound {
            cost += 0.3 + 8 * (target.energy - aim.upperBound) / targets.energyKcal
        }
        cost += 0.5 * off
        cost += 1.5 * short(target.protein, perDay.protein) + 1.0 * short(target.fibre, perDay.fibre)
        cost += 0.12 * (short(target.vitaminC, perDay.vitaminC) + short(target.folate, perDay.folate)
            + short(target.b12, perDay.b12) + short(target.iron, perDay.iron)
            + short(target.calcium, perDay.calcium) + short(target.potassium, perDay.potassium))
        let moreEnergy = targets.goal == .moreEnergy
        for slot in 0..<Self.slotCount {
            let cell = day * Self.slotCount + slot
            if isOpen[cell], slot != 2, plan[cell].isEmpty, fixedCount[cell] == 0 { cost += moreEnergy ? 0.6 : 0.25 }
            guard moreEnergy else { continue }
            // N4: three eating times, none over 40% of the day's energy; foods that are not high in sugars.
            var energy = fixedSlotEnergy[cell]
            for item in plan[cell] {
                energy += choices[item.food].target[item.portions - 1].energy
                if choices[item.food].sugary { cost += 0.03 }
            }
            let share = energy / targets.energyKcal
            if share > 0.4 { cost += 0.3 + 5 * (share - 0.4) }
        }
        return cost
    }

    /// E42: every chased target at 90% or more over the week, then as close to 100% as possible.
    private func costOfWeek(_ sum: TargetLoad) -> Double {
        let days = Double(dayCount)
        func gap(_ amount: Double, _ need: Double) -> Double {
            let short = short(amount, need * days)
            return days * (0.4 * short + 1.6 * max(0, short - 0.1))
        }
        let energising = targets.goal == .moreEnergy ? 2.0 : 1.0
        return gap(sum.protein, perDay.protein) + gap(sum.fibre, perDay.fibre)
            + gap(sum.vitaminC, perDay.vitaminC) + gap(sum.calcium, perDay.calcium)
            + gap(sum.potassium, perDay.potassium)
            + energising * (gap(sum.folate, perDay.folate) + gap(sum.b12, perDay.b12) + gap(sum.iron, perDay.iron))
    }

    /// Ties (E41): liked, lazy, some variety, less cooking, and leftovers eaten rather than wasted (N6).
    private func costOfFood(_ food: Int, _ plan: Cells) -> Double {
        let choice = choices[food]
        var cost = 0.0
        var days = 0
        var meals: [Date] = []
        for cell in openCells {
            for item in plan[cell] where item.food == food {
                days += 1
                cost += choice.tieBreak + (item.portions > 1 ? 0.004 : 0)
                if choice.food.dish != nil { meals.append(times[cell]) }
            }
        }
        if days > 3 { cost += (choice.food.dish == nil ? 0.01 : 0.04) * Double(days - 3) }
        guard let dish = choice.food.dish else { return cost }
        meals.append(contentsOf: fixedTimes[food] ?? [])
        let batches = stock[food] ?? []
        guard !meals.isEmpty || !batches.isEmpty else { return cost }
        meals.sort()
        let leftovers = LeftoverPlan(meals: meals.map { .init(at: $0) }, dish: dish, stock: batches, now: now)
        let frozenUnused = leftovers.toFreeze.values.reduce(0) { $0 + $1.count }
        cost += 0.03 * Double(leftovers.cookings) + 0.06 * Double(leftovers.wasted) + 0.01 * Double(frozenUnused)
        return cost
    }

    private func costOfChanges(_ plan: Cells) -> Double {
        guard let current else { return 0 }
        var changes = 0
        for cell in openCells where plan[cell] != current[cell] {
            for item in plan[cell] where !current[cell].contains(item) { changes += 1 }
            for item in current[cell] where !plan[cell].contains(item) { changes += 1 }
        }
        return 0.15 * Double(changes)
    }

    // MARK: Steps

    /// Tries new contents for one or two meals. Keeps them when the rules hold and `accept` likes the cost change.
    @discardableResult
    private mutating func attempt(_ changes: [(cell: Int, items: [Item])], accept: (Double) -> Bool) -> Bool {
        steps += 1
        var plan = cells
        var touchedDays: [Int] = []
        var touchedFoods: [Int] = []
        for change in changes {
            let old = cells[change.cell]
            guard old != change.items else { continue }
            for item in old where !change.items.contains(item) { touchedFoods.append(item.food) }
            for (at, item) in change.items.enumerated() {
                // The same food twice in one meal is caught here: it counts as touched, then as a repeat.
                let twice = change.items[..<at].contains { $0.food == item.food }
                if twice || !old.contains(item) { touchedFoods.append(item.food) }
            }
            plan[change.cell] = change.items
            let day = change.cell / Self.slotCount
            if !touchedDays.contains(day) { touchedDays.append(day) }
        }
        guard !touchedFoods.isEmpty else { return false }
        for day in touchedDays {
            for food in touchedFoods where isRepeat(food, day: day, in: plan) { return false }
        }
        var changed: [(day: Int, limit: LimitLoad, target: TargetLoad)] = []
        for day in touchedDays {
            let sums = sums(day, plan)
            changed.append((day, sums.limit, sums.target))
        }
        guard keepsLimits(changed) else { return false }

        var week = weekTarget
        var newDayCosts: [Double] = []
        var total = 0.0
        for change in changed {
            week -= dayTarget[change.day]
            week += change.target
            let cost = costOfDay(change.day, plan, target: change.target)
            newDayCosts.append(cost)
            total += cost - dayCost[change.day]
        }
        var newFoodCosts: [(food: Int, cost: Double)] = []
        for food in touchedFoods where !newFoodCosts.contains(where: { $0.food == food }) {
            let cost = costOfFood(food, plan)
            newFoodCosts.append((food, cost))
            total += cost - foodCost[food]
        }
        total += costOfWeek(week) - costOfWeek(weekTarget)
        if current != nil { total += costOfChanges(plan) - costOfChanges(cells) }
        guard accept(total) else { return false }

        cells = plan
        weekTarget = week
        for (change, cost) in zip(changed, newDayCosts) {
            dayTarget[change.day] = change.target
            dayLimit[change.day] = change.limit
            dayCost[change.day] = cost
        }
        for new in newFoodCosts { foodCost[new.food] = new.cost }
        cost += total
        return true
    }

    /// Takes a whole plan when it keeps every "never give way" rule (the exact tests use it).
    mutating func take(_ plan: Cells) -> Bool {
        for cell in openCells where !plan[cell].isEmpty {
            guard attempt([(cell, plan[cell])], accept: { _ in true }) else { return false }
        }
        return true
    }

    private func room(_ cell: Int) -> Int { Self.mostItems[cell % Self.slotCount] - fixedCount[cell] }

    /// Puts the plan before this one back, one item at a time, leaving out what no longer fits.
    mutating func fill(from plan: Cells) {
        for cell in openCells {
            for item in plan[cell] where cells[cell].count < room(cell) {
                attempt([(cell, cells[cell] + [item])]) { _ in true }
            }
        }
    }

    /// First pass: the best single food for each meal, again until nothing helps.
    mutating func fillFromBest(stop: () -> Bool) {
        for cell in openCells {
            while cells[cell].count < room(cell) {
                var best: (cost: Double, item: Item)?
                for food in bySlot[cell % Self.slotCount] {
                    if stop() { return }
                    for portions in 1...choices[food].food.maxPortions {
                        let item = Item(food: food, portions: portions)
                        attempt([(cell, cells[cell] + [item])]) { change in
                            if change < (best?.cost ?? -0.000_001) { best = (change, item) }
                            return false
                        }
                    }
                }
                guard let best else { break }
                attempt([(cell, cells[cell] + [best.item])]) { _ in true }
            }
        }
    }

    /// Second pass: random swaps. Worse plans are sometimes taken early on, so the search can leave a dead end; the
    /// best plan seen is kept.
    mutating func improve(steps most: Int, seed: UInt64, stop: () -> Bool) {
        guard !openCells.isEmpty, !choices.isEmpty, most > 0 else { return }
        var random = SeededRandom(seed: seed)
        var best = cells
        var bestCost = cost
        // Four rounds, each from the best plan so far, each starting cooler: the first can undo a whole day, the last
        // only tidies.
        let round = max(1, most / 4)
        let cold = 0.005
        var heat = 0.0, cooling = 1.0
        for step in 0..<most {
            if stop() { break }
            if step % round == 0, step / round < 4 {
                if step > 0, best != cells { restart(from: best) }
                // A plan far from its targets has bigger hills to cross.
                heat = max(1, bestCost / 3) * [1.0, 0.5, 0.2, 0.05][step / round]
                cooling = pow(cold / heat, 1 / Double(round))
            }
            heat *= cooling
            let cell = openCells[random.below(openCells.count)]
            let options = bySlot[cell % Self.slotCount]
            guard !options.isEmpty else { continue }
            var items = cells[cell]
            var changes: [(cell: Int, items: [Item])] = []
            switch random.below(24) {
            case 20..<23:
                // One food out of another meal that day, a new one in here: one salty food can fill a whole day's
                // limit, so removing it and adding others must be one step.
                let day = cell / Self.slotCount
                let other = day * Self.slotCount + random.below(Self.slotCount)
                guard other != cell, isOpen[other], !cells[other].isEmpty, items.count < room(cell) else { continue }
                var otherItems = cells[other]
                let out = random.below(otherItems.count)
                if otherItems[out].portions > 1, random.below(2) == 0 {
                    otherItems[out].portions = 1
                } else {
                    otherItems.remove(at: out)
                }
                let food = options[random.below(options.count)]
                items.append(Item(food: food, portions: 1 + random.below(choices[food].food.maxPortions)))
                changes.append((other, otherItems))
            case 23:
                // A fresh day: every meal emptied, then one random food in some of them.
                let day = cell / Self.slotCount
                items = []
                for slot in 0..<Self.slotCount {
                    let other = day * Self.slotCount + slot
                    guard isOpen[other], room(other) > 0 else { continue }
                    var fresh: [Item] = []
                    if !bySlot[slot].isEmpty, random.below(3) > 0 {
                        let food = bySlot[slot][random.below(bySlot[slot].count)]
                        fresh = [Item(food: food, portions: 1 + random.below(choices[food].food.maxPortions))]
                    }
                    if other == cell { items = fresh } else { changes.append((other, fresh)) }
                }
            case 0..<10:
                let food = options[random.below(options.count)]
                let item = Item(food: food, portions: 1 + random.below(choices[food].food.maxPortions))
                if items.count < room(cell), items.isEmpty || random.below(2) == 0 {
                    items.append(item)
                } else if !items.isEmpty {
                    items[random.below(items.count)] = item
                } else { continue }
            case 10..<13:
                guard !items.isEmpty else { continue }
                items.remove(at: random.below(items.count))
            case 13..<15:
                guard !items.isEmpty else { continue }
                let at = random.below(items.count)
                guard choices[items[at].food].food.maxPortions > 1 else { continue }
                items[at].portions = items[at].portions == 1 ? 2 : 1
            default:
                // Two meals swap a food, or one gives a food to the other.
                let other = openCells[random.below(openCells.count)]
                guard other != cell, !items.isEmpty else { continue }
                var otherItems = cells[other]
                let mine = random.below(items.count)
                guard choices[items[mine].food].food.slots.contains(PlanSlot.allCases[other % Self.slotCount])
                else { continue }
                let given = items.remove(at: mine)
                if !otherItems.isEmpty, random.below(3) > 0 {
                    let theirs = random.below(otherItems.count)
                    guard choices[otherItems[theirs].food].food.slots
                        .contains(PlanSlot.allCases[cell % Self.slotCount]) else { continue }
                    items.append(otherItems.remove(at: theirs))
                }
                guard otherItems.count < room(other) else { continue }
                otherItems.append(given)
                changes.append((other, otherItems))
            }
            changes.append((cell, items))
            let dice = random.share()
            attempt(changes) { $0 <= 0 || dice < exp(-$0 / heat) }
            if cost < bestCost - 0.000_001 {
                bestCost = cost
                best = cells
            }
        }
        if best != cells { restart(from: best) }
    }

    /// Last pass: every single change to every meal, until none helps.
    mutating func polish(stop: () -> Bool) {
        var helped = true
        while helped {
            helped = false
            for cell in openCells {
                for food in bySlot[cell % Self.slotCount] {
                    for portions in 1...choices[food].food.maxPortions {
                        if stop() { return }
                        let item = Item(food: food, portions: portions)
                        guard !cells[cell].contains(item) else { continue }
                        for at in 0...cells[cell].count {
                            var items = cells[cell]
                            if at < items.count {
                                items[at] = item
                            } else if items.count < room(cell) {
                                items.append(item)
                            } else { continue }
                            if attempt([(cell, items)], accept: { $0 < -0.000_001 }) { helped = true }
                        }
                    }
                }
                for at in cells[cell].indices.reversed() {
                    var items = cells[cell]
                    items.remove(at: at)
                    if attempt([(cell, items)], accept: { $0 < -0.000_001 }) { helped = true }
                }
            }
        }
    }
}
