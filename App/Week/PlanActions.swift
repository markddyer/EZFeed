import EZFeedRules
import Foundation
import SwiftData

/// Part 3 on the phone: makes the week's plan, changes it (DR-24, E54) and keeps the cooked batches (N6, E1). The
/// rules are in `EZFeedRules`; this file only gathers their inputs, saves their answers and keeps the Undo.
extension AppModel {
    // MARK: What the plan holds

    /// DR-26: the Planner is paused when the targets are off.
    var planOn: Bool { targets != nil }

    func isEaten(_ row: PlanRow) -> Bool { row.entryID.map(entryIDs.contains) ?? false }

    func rows(on day: FoodDay) -> [PlanRow] {
        plan.rows.filter { $0.day == day }.sorted { ($0.slot, $0.name) < ($1.slot, $1.name) }
    }

    /// The rows still to eat, from today on.
    var upcoming: [PlanRow] { plan.rows.filter { $0.day >= today && !isEaten($0) } }

    func weekPlan(_ monday: FoodDay) -> PlanRecord? {
        plans.first { $0.weekStart == monday.description }
    }

    /// The week Plan and Shopping show: this week, and next week from Sunday 18:00 (E59).
    var planWeek: FoodDay { PlanWeek.target(now: now, calendar: calendar) }

    var planDays: [FoodDay] { PlanWeek.days(from: planWeek, calendar: calendar) }

    var hasWeekPlan: Bool { weekPlan(planWeek)?.isMade ?? false }

    func source(_ row: PlanRow) -> PortionSource { plan.portions?.sources[row.id] ?? .single }

    // MARK: The Planner's inputs

    /// N6: a recipe's batch size, whether it holds rice, and whether it freezes.
    func dish(_ recipe: RecipeRecord) -> PlanFood.Dish {
        PlanFood.Dish(servings: Int(max(1, recipe.servings).rounded()),
                      hasRice: LeftoverClock.hasRice(recipe.lines) { [self] in food(choiceID: $0)?.group },
                      freezesWell: recipe.freezesWell)
    }

    /// The library as the Planner sees it. N2, E29: a recipe joins only once it is checked and complete; a food with no
    /// energy value (a label still to be read) cannot be planned.
    var planFoods: [PlanFood] {
        let usable = Dictionary(recipes.filter(isUsable).map { ($0.id.uuidString, $0) },
                                uniquingKeysWith: { first, _ in first })
        return myFoods.compactMap { record in
            let food = record.food
            guard food.per100g[.energyKcal] != nil, !record.readingLater else { return nil }
            let recipe = usable[record.refValue]
            let isRecipe = record.refKind == "recipe"
            if isRecipe, recipe == nil { return nil }
            let grams = record.portionGrams > 0 ? record.portionGrams : 100
            return PlanFood(food: food, grams: grams,
                            slots: MealFit.slots(for: food, isRecipe: isRecipe, portionGrams: grams),
                            liked: record.liked, lazyScore: recipe?.lazyScore ?? record.lazyScore, dish: recipe.map(dish))
        }
    }

    func planContext(rows: [PlanRow]) -> PlanContext? {
        guard let targets else { return nil }
        return PlanContext(targets: targets, standIns: standIns, foods: planFoods, never: neverList, logged: entries,
                           rows: rows, stock: stock, mealTimes: mealTimes, now: now, calendar: calendar)
    }

    // MARK: Save

    /// Saves the plan's rows week by week. `cooks` is brought up to date first, so the app knows later which dish to
    /// ask about (E1).
    func setPlanRows(_ rows: [PlanRow], made: (week: FoodDay, by: PlanMaker, notes: [PlanNote])? = nil) {
        let rows = portions(for: rows).labelled(rows).sorted { ($0.day, $0.slot, $0.name) < ($1.day, $1.slot, $1.name) }
        let byWeek = Dictionary(grouping: rows) { PlanWeek.monday(of: $0.day, calendar: calendar) }
        for week in Set(byWeek.keys).union(plans.compactMap(\.monday)).union(made.map { [$0.week] } ?? []) {
            let list = byWeek[week] ?? []
            var record = weekPlan(week)
            if record == nil, !list.isEmpty || made?.week == week {
                let fresh = PlanRecord()
                fresh.weekStart = week.description
                context?.insert(fresh)
                plans.append(fresh)
                record = fresh
            }
            guard let record else { continue }
            if record.rows != list { record.rows = list }
            if let made, made.week == week {
                record.madeAt = now
                record.madeBy = made.by.rawValue
                record.notes = made.notes
            }
        }
        persist()
        reloadPlan()
    }

    /// The real sources of these rows, worked out fresh: nothing about leftovers is stored but the owner's taps (E1).
    func portions(for rows: [PlanRow]) -> PlanPortions {
        let coming = rows.filter { $0.day >= today && !isEaten($0) }
        var dishes: [FoodRef: PlanFood.Dish] = [:]
        for ref in Set(coming.map(\.food)) {
            if case .recipe(let id) = ref, let recipe = recipe(id) { dishes[ref] = dish(recipe) }
        }
        return PlanPortions(rows: coming, dishes: dishes, stock: stock, unanswered: Set(uncooked(in: rows).map(\.food)),
                            mealTimes: mealTimes, now: now, calendar: calendar)
    }

    // MARK: Make the week's plan (E18, E59)

    /// E59: Sunday's plan, at Sunday 18:00 or at the first open after it. DR-11: from 10 of the owner's own foods.
    func planIfDue() async {
        guard storeState == .open, planOn, myFoods.count >= Self.ownFoodsForIdeas, !plan.isPlanning,
              let started = profile.flatMap({ FoodDay(string: $0.startedOn) }) else { return }
        let planned = Set(plans.filter(\.isMade).compactMap(\.monday))
        guard PlanWeek.due(now: now, planned: planned, startedOn: started, calendar: calendar) != nil else { return }
        await makeWeekPlan(by: .sunday)
    }

    /// DR-24: plans from now to Sunday. Eaten rows, past days and the rows the owner chose stay. The old plan stays on
    /// screen until the new one is ready (DR-10).
    func makeWeekPlan(by maker: PlanMaker) async {
        guard planOn, !plan.isPlanning else { return }
        plan.isPlanning = true
        let task = Task {
            await searchWeek(by: maker)
            plan.isPlanning = false
        }
        weekTask = task
        await task.value
    }

    private func searchWeek(by maker: PlanMaker) async {
        await planSettled()
        let week = planWeek
        let meals = openMeals(planDays.filter { $0 >= today })
        let asked = Set(meals)
        let going = upcoming.filter { !$0.pinned && asked.contains(PlanMeal(day: $0.day, slot: $0.slot)) }
        let goingIDs = Set(going.map(\.id))
        guard let context = planContext(rows: upcoming.filter { !goingIDs.contains($0.id) }) else { return }
        let version = plan.version
        let before = Set(plan.rows.map(\.id)), oldLines = Set(plan.changes.map(\.id))
        // "Try again" looks in another way; made-up data always gives the same plan (DX5).
        let seed: UInt64 = launch.isSample ? 1 : UInt64(max(1, Date().timeIntervalSince1970))
        let started = Date()
        let outcome = await Self.search(context, meals: meals, current: [], seed: seed,
                                        seconds: launch.isSample ? nil : Planner.secondsForWeek)
        DevLog.event(.weekPlanned, [.ms: Int(Date().timeIntervalSince(started) * 1000), .foods: context.foods.count,
                                    .days: Set(meals.map(\.day)).count])
        // Something changed meanwhile: today stays as it is now, and the checks below run on the new facts.
        let changed = plan.version != version
        // DR-24: so does a meal the owner chose a food for meanwhile, with its line and Undo.
        let chosen = Set(plan.rows.filter { $0.pinned && !before.contains($0.id) }
            .map { PlanMeal(day: $0.day, slot: $0.slot) })
        func stays(_ row: PlanRow) -> Bool {
            (changed && row.day == today) || chosen.contains(PlanMeal(day: row.day, slot: row.slot))
        }
        let keep = plan.rows.filter { row in
            isEaten(row) || row.pinned || !asked.contains(PlanMeal(day: row.day, slot: row.slot)) || stays(row)
        }
        // DR-24 (CI, 11 December 2026): a meal of today eaten as something else meanwhile is not planned now. It
        // was open when the search began, and the first plan of a week has no rows for the log to change.
        let goneNow = replacedToday
        let fresh = outcome.rows.filter { !stays($0) && !($0.day == today && goneNow.contains($0.slot)) }
        plan.changes.removeAll { oldLines.contains($0.id) }
        setPlanRows(keep + fresh, made: (week, maker, outcome.notes))
        if changed { planChanged(.init(mustReplan: true, mustRecheck: true)) }
        await planSettled()
    }

    /// E18: off the main thread, so the screen never waits for the search.
    private static func search(_ context: PlanContext, meals: [PlanMeal], current: [PlanRow], seed: UInt64,
                               seconds: Double?) async -> PlanOutcome {
        await Task.detached(priority: .userInitiated) {
            Planner.plan(context, meals: meals, current: current, seed: seed, seconds: seconds)
        }.value
    }

    /// The meals that can still be planned: not over, and not already eaten as something else.
    private func openMeals(_ days: [FoodDay]) -> [PlanMeal] {
        let gone = replacedToday
        return PlanDay.open(days, now: now, mealTimes: mealTimes, calendar: calendar)
            .filter { !($0.day == today && gone.contains($0.slot)) }
    }

    private var replacedToday: Set<PlanSlot> {
        guard let targets else { return [] }
        return PlanDay.replaced(on: today, logged: entries, rows: plan.rows, targets: targets, mealTimes: mealTimes,
                                calendar: calendar)
    }

    // MARK: After a change (DR-24, E54)

    /// Asks for the work a change needs. Changes that come close together are handled in one go.
    func planChanged(_ work: PlanState.Work) {
        guard storeState == .open, !plan.rows.isEmpty else { return }
        plan.version += 1
        plan.waiting.merge(work)
        let before = planTask
        planTask = Task { [weak self] in
            await before?.value
            await self?.doWaitingWork()
        }
    }

    /// Waits until every change is worked through.
    func planSettled() async {
        while let task = planTask {
            await task.value
            if planTask == task { planTask = nil }
        }
    }

    private func doWaitingWork() async {
        guard planOn else {
            plan.waiting = .init()
            return
        }
        var work = plan.waiting
        plan.waiting = .init()
        // A log that was undone meanwhile needs nothing.
        work.causes = work.causes.filter(entryIDs.contains)
        if work.mustReplan || !work.causes.isEmpty || !work.new.isEmpty {
            guard await replanToday(work) else {
                // Something changed during the search, so its facts are old. That change has its own task in the line,
                // which does this work too.
                plan.waiting.merge(work)
                return
            }
        }
        if work.mustRecheck || work.mustReplan || !work.causes.isEmpty || !work.new.isEmpty {
            recheck(from: today)
        }
    }

    /// DR-24: the rest of today (rows not eaten, whose meal is not over) plans itself again. Returns false when the
    /// facts changed during the search.
    private func replanToday(_ work: PlanState.Work) async -> Bool {
        let week = PlanWeek.monday(of: today, calendar: calendar)
        guard weekPlan(week)?.isMade ?? false else {
            // Only dishes the owner added: there is nothing to re-plan.
            say(old: work.old, new: work.new, causes: work.causes)
            return true
        }
        let gone = replacedToday
        let meals = openMeals([today])
        let slots = Set(meals.map(\.slot))
        let uneaten = upcoming.filter { $0.day == today && !$0.pinned }
        let current = uneaten.filter { slots.contains($0.slot) }
        let dropped = uneaten.filter { gone.contains($0.slot) }
        let leaving = Set((current + dropped).map(\.id))
        guard let context = planContext(rows: upcoming.filter { !leaving.contains($0.id) }) else { return true }
        let version = plan.version
        let outcome = meals.isEmpty ? PlanOutcome()
            : await Self.search(context, meals: meals, current: current, seed: 1,
                                seconds: launch.isSample ? nil : Planner.secondsForToday)
        guard plan.version == version else { return false }
        let before = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let after = Dictionary(outcome.rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let old = current.filter { after[$0.id]?.grams != $0.grams }
        let new = outcome.rows.filter { before[$0.id]?.grams != $0.grams }
        if !old.isEmpty || !new.isEmpty || !dropped.isEmpty {
            setPlanRows(plan.rows.filter { !leaving.contains($0.id) } + outcome.rows)
        }
        say(old: work.old + old, new: work.new + new, replanned: (old, new), hidden: dropped, causes: work.causes)
        return true
    }

    /// The line "Dinner now: Chilli 2 of 4 · Undo". Only the last one of today stays.
    private func say(old: [PlanRow], new: [PlanRow], replanned: (old: [PlanRow], new: [PlanRow]) = ([], []),
                     hidden: [PlanRow] = [], causes: Set<UUID>) {
        guard !old.isEmpty || !new.isEmpty || !hidden.isEmpty else { return }
        let told = replanned.old.isEmpty && replanned.new.isEmpty ? (old, new) : (replanned.old, replanned.new)
        let text = Words.planChange(old: told.0, new: told.1, today: today, calendar: calendar) { [self] in
            portionWords($0)
        }
        plan.changes.removeAll { !$0.byLimit && $0.canUndo }
        plan.changes.append(PlanChange(text: text, old: old + hidden, new: new, causes: causes))
    }

    /// E54: later rows that now break a "never give way" rule are swapped, each with its own line.
    private func recheck(from day: FoodDay) {
        guard let context = planContext(rows: upcoming) else { return }
        let found = Planner.recheck(context, from: day)
        guard !found.isEmpty else { return }
        let gone = Set(found.map(\.old.id))
        // A meal whose time is over gets nothing new: its row just goes.
        let swaps = found.filter { mealTimes.ends($0.old.slot, on: $0.old.day, calendar: calendar) > now }
        setPlanRows(plan.rows.filter { !gone.contains($0.id) } + swaps.compactMap(\.new))
        for swap in swaps {
            let byLimit = if case .limit = swap.reason { true } else { false }
            plan.changes.append(PlanChange(text: Words.swapped(swap, today: today, calendar: calendar), old: [swap.old],
                                           new: swap.new.map { [$0] } ?? [], byLimit: byLimit, canUndo: byLimit))
        }
    }

    /// The lines to show: a change whose new rows were eaten, or whose day is over, has nothing left to undo.
    var planLines: [PlanChange] {
        plan.changes.filter { change in
            change.text != nil && (change.old + change.new).allSatisfy { $0.day >= today }
                && change.new.allSatisfy { row in plan.rows.contains { $0.id == row.id && !isEaten($0) } }
        }
    }

    /// DR-24: Undo puts the plan back as it was before this change.
    func undo(_ change: PlanChange) {
        plan.changes.removeAll { $0.id == change.id }
        let new = Set(change.new.map(\.id))
        var rows = plan.rows.filter { !new.contains($0.id) || isEaten($0) }
        for old in change.old where !rows.contains(where: { $0.id == old.id }) {
            var row = old
            if change.byLimit { row.putBack = true }
            rows.append(row)
        }
        setPlanRows(rows)
        planChanged(.init(mustRecheck: true))
    }

    // MARK: Swap (DR-24)

    /// The rows that plan themselves again after a swap of this row: the rest of today.
    private func replanned(with row: PlanRow) -> Set<UUID> {
        guard row.day == today, weekPlan(PlanWeek.monday(of: today, calendar: calendar))?.isMade ?? false else { return [] }
        let open = Set(openMeals([today]).map(\.slot))
        return Set(upcoming.filter { $0.day == today && !$0.pinned && $0.id != row.id && open.contains($0.slot) }
            .map(\.id))
    }

    func swapChoices(for row: PlanRow) -> [PlanFood] {
        guard let context = planContext(rows: upcoming) else { return [] }
        return Planner.swapChoices(for: row, in: context, replanned: replanned(with: row), got: gotFoods)
    }

    /// "Pick from my foods": every food, with the rule that stops it when there is one.
    func swapBlocked(for row: PlanRow) -> [FoodRef: PlanBreak] {
        guard let context = planContext(rows: upcoming) else { return [:] }
        return Planner.blocked(for: row, in: context, replanned: replanned(with: row))
    }

    /// Only this row changes; then the rest of today plans itself again.
    func swap(_ row: PlanRow, to food: PlanFood) {
        let new = PlanRow(day: row.day, slot: row.slot, food: food.food.id, name: food.food.name, grams: food.grams,
                          pinned: true)
        setPlanRows(plan.rows.filter { $0.id != row.id } + [new])
        if row.day == today {
            planChanged(.init(old: [row], new: [new], mustRecheck: true))
        } else {
            say(old: [row], new: [new], causes: [])
            planChanged(.init(mustRecheck: true))
        }
    }

    // MARK: Logged food and the plan

    /// "Ate it" on a planned meal: all its foods in one tap, with one Undo (DR-31).
    func eat(_ meal: [PlanRow]) {
        let items = meal.compactMap { row in savedFood(for: row.food).map { (row, $0.food) } }
        if items.count == 1, let (row, food) = items.first {
            log(food, grams: row.grams, via: "plan", row: row)
            return
        }
        guard !items.isEmpty else { return }
        let timed = UseCheck.oneTapSeconds(activeSince: activeSince, now: Date())
        let new = items.map { row, food in
            LogWriter.entry(for: food, grams: row.grams, eatenAt: now, calendar: calendar)
        }
        for (index, entry) in new.enumerated() {
            context?.insert(LogRecord(entry, via: "plan", logSeconds: index == 0 ? timed : nil))
        }
        persist()
        reload()
        showBanner(Banner(text: "Logged: \(new.count) items", undo: .unlog(new.map(\.id)), changeID: nil))
        planLogged(new, rows: items.map(\.0))
        DevLog.event(.logged)
    }

    /// After a log: a planned food ticks its row and takes its portion; anything else plans the rest of today again.
    /// `tapped`: the plan's own rows, one for each entry.
    func planLogged(_ new: [LogEntry], rows tapped: [PlanRow] = []) {
        var rows = plan.rows
        var unplanned: Set<UUID> = []
        var ticked = false
        for (index, entry) in new.enumerated() {
            let row = tapped.indices.contains(index) ? tapped[index]
                : PlanDay.row(for: entry, in: rows, eaten: entryIDs, mealTimes: mealTimes, calendar: calendar)
            takePortion(for: entry, from: row)
            if let place = rows.firstIndex(where: { $0.id == row?.id }) {
                rows[place].entryID = entry.id
                ticked = true
            } else if entry.foodDay == today {
                unplanned.insert(entry.id)
            }
        }
        persist()
        reloadPlan()
        if ticked { setPlanRows(rows) }
        planChanged(.init(causes: unplanned, mustRecheck: true))
    }

    /// An entry was changed, deleted or put back. A ticked row follows its entry by itself.
    func planEntriesChanged(_ changed: [LogEntry]) {
        let ids = Set(changed.map(\.id))
        if ids.isDisjoint(with: entryIDs), let change = plan.changes.last(where: { !$0.causes.isDisjoint(with: ids) }) {
            return undo(change)
        }
        let planned = Set(plan.rows.compactMap(\.entryID))
        planChanged(.init(mustReplan: changed.contains { $0.foodDay == today && !planned.contains($0.id) },
                          mustRecheck: true))
    }

    // MARK: Cooked batches (N6, E1)

    /// The real batches. A portion is eaten only while its log entry exists, so Undo gives the portion back.
    var stock: [Batch] {
        batches.map { record in
            var batch = record.batch
            for index in batch.portions.indices {
                if let entry = batch.portions[index].entryID, batchEntryIDs.contains(entry) {
                    batch.portions[index].place = .eaten
                }
            }
            return batch
        }
    }

    private func takePortion(for entry: LogEntry, from row: PlanRow?) {
        guard case .recipe = entry.food else { return }
        let stock = stock.filter { $0.recipe == entry.food }
        var found: (batch: UUID, portion: Int)?
        if let row {
            switch source(row) {
            case .fridge(let portion, _, let batch?), .frozen(let portion, _, let batch?): found = (batch, portion)
            default: break
            }
        }
        if found == nil {
            found = stock.compactMap { batch in
                batch.ready(at: max(entry.eatenAt, batch.cookedAt)).first.map { (batch.id, $0.number) }
            }.first
        }
        guard let found, let record = batches.first(where: { $0.id == found.batch }) else { return }
        changeBatch(record) { batch in
            guard let index = batch.portions.firstIndex(where: { $0.number == found.portion }) else { return }
            batch.portions[index].entryID = entry.id
        }
    }

    private func changeBatch(_ record: BatchRecord, _ change: (inout Batch) -> Void) {
        var batch = record.batch
        change(&batch)
        record.batch = batch
    }

    private func batchesChanged() {
        persist()
        reloadPlan()
        setPlanRows(plan.rows)
    }

    /// "Cooked it": the safe time starts (E1). `time` is now, or the answer to "Cooked when?".
    func cooked(_ row: PlanRow, at time: Date) {
        guard case .recipe(let id) = row.food, let recipe = recipe(id) else { return }
        let dish = dish(recipe)
        var batch = Batch(recipe: row.food, name: recipe.name, cookedAt: time, hasRice: dish.hasRice,
                          freezesWell: dish.freezesWell, servings: dish.servings)
        // The meal that cooked it was already logged: that was portion 1.
        if let entry = row.entryID, isEaten(row) { batch.portions[0].entryID = entry }
        context?.insert(BatchRecord(batch))
        persist()
        reloadPlan()
        setPlanRows(plan.rows.map { $0.id == row.id ? Self.notCooking($0) : $0 })
        showBanner(Banner(text: "Cooked: \(Words.short(recipe.name))", undo: .uncook(batch.id, row), changeID: nil))
    }

    /// E1: "Not cooked": the rows that wait for it become a cooking again.
    func notCooked(_ row: PlanRow) {
        setPlanRows(plan.rows.map { $0.id == row.id ? Self.notCooking($0) : $0 })
    }

    private static func notCooking(_ row: PlanRow) -> PlanRow {
        var row = row
        row.cooks = false
        return row
    }

    func undoCooked(_ batch: UUID, row: PlanRow) {
        if let record = batches.first(where: { $0.id == batch }) {
            context?.delete(record)
        }
        persist()
        reloadPlan()
        setPlanRows(plan.rows.map { $0.id == row.id ? row : $0 })
    }

    /// "Froze them" (N6): after the deadline they are past their safe time, whatever happens later (E1).
    func froze(_ freeze: PlanPortions.Freeze) {
        guard let record = batches.first(where: { $0.id == freeze.batch }) else { return }
        changeBatch(record) { $0.froze(Set(freeze.portions), at: now) }
        batchesChanged()
    }

    /// "Moved to fridge": its 24 hours start (E1).
    func movedToFridge(batch: UUID, portion: Int) {
        guard let record = batches.first(where: { $0.id == batch }) else { return }
        changeBatch(record) { $0.movedToFridge(portion, at: now) }
        batchesChanged()
    }

    /// "Past safe time" was read: the portions leave the list for good.
    func binned(_ expired: ExpiredPortions) {
        guard let record = batches.first(where: { $0.id == expired.batch }) else { return }
        changeBatch(record) { batch in
            for index in batch.portions.indices where expired.portions.contains(batch.portions[index].number) {
                batch.portions[index].place = .pastSafeTime
            }
        }
        batchesChanged()
    }

    struct ExpiredPortions: Identifiable, Equatable {
        let batch: UUID
        let name: String
        let portions: [Int]
        var id: UUID { batch }
    }

    /// Fridge portions whose safe time ended.
    var expiredPortions: [ExpiredPortions] {
        stock.compactMap { batch in
            let gone = batch.expired(at: now).map(\.number)
            return gone.isEmpty ? nil : ExpiredPortions(batch: batch.id, name: batch.name, portions: gone)
        }
    }

    /// E1: dishes whose cooking was planned for an earlier day, or that were eaten, with no "Cooked it" tap.
    func uncooked(in rows: [PlanRow]) -> [PlanRow] {
        rows.filter { $0.cooks && ($0.day < today || isEaten($0)) }
    }

    /// The questions to ask now, the newest for each recipe, from the last 7 days.
    var cookedQuestions: [PlanRow] {
        let since = today.adding(days: -7, calendar: calendar)
        var seen: Set<FoodRef> = []
        return uncooked(in: plan.rows).filter { $0.day >= since }.sorted { $0.day > $1.day }
            .filter { seen.insert($0.food).inserted }
    }

    /// E1: "Yesterday evening", "Earlier today", and the planned day when that was before yesterday.
    func cookedAnswers(_ row: PlanRow) -> [CookedWhen.Answer] {
        // A dish eaten today asks in the same way.
        let planned = min(row.day, today.adding(days: -1, calendar: calendar))
        guard case .ask(let answers) = CookedWhen.tapped(at: now, planned: planned, mealTimes: mealTimes,
                                                         calendar: calendar) else { return [] }
        return row.day == today ? answers.filter { $0.kind == .earlierToday } : answers
    }

    /// N6: frozen portions to move now for a coming meal.
    var movesNow: [PlanPortions.Move] { (plan.portions?.moves ?? []).filter { $0.moveAt <= now } }

    /// N6: "Freeze portions 3 and 4 tonight".
    var freezesNow: [PlanPortions.Freeze] { plan.portions?.freezes ?? [] }

    // MARK: "Add to this week" and "Cook today" (mockup panel 5)

    /// Puts the recipe in the first evening meal (then lunch) of the week where it fits the limits; `today` only for
    /// "Cook today". With a made plan, the days from there on plan themselves around it.
    func addToPlan(_ recipe: RecipeRecord, todayOnly: Bool) async {
        guard let food = planFoods.first(where: { $0.food.id == recipe.ref }) else { return }
        // The week's own plan comes first (E59): its search, up to 8 seconds, would overwrite this dish's line and Undo.
        await planIfDue()
        await weekTask?.value
        await planSettled()
        let later = planDays.filter { $0 > today }
        // "Add to this week" starts tomorrow: today's food is in the house already.
        let days = todayOnly || later.isEmpty ? [today] : later
        let meals = openMeals(days).filter { $0.slot == .eveningMeal } + openMeals(days).filter { $0.slot == .lunch }
        for meal in meals {
            let there = upcoming.filter { $0.day == meal.day && $0.slot == meal.slot }
            guard !there.contains(where: \.pinned), let context = planContext(rows: upcoming.filter { row in
                // The other meals of that day give way: they plan themselves again below.
                row.pinned || row.day != meal.day
            }) else { continue }
            let row = PlanRow(day: meal.day, slot: meal.slot, food: food.food.id, name: food.food.name,
                              grams: food.grams, pinned: true)
            guard Planner.blocked(for: row, in: context)[row.food] == nil else { continue }
            let before = plan.rows
            let version = plan.version
            let gone = Set(there.map(\.id))
            setPlanRows(plan.rows.filter { !gone.contains($0.id) } + [row])
            await planAround(meal, week: PlanWeek.monday(of: meal.day, calendar: calendar), version: version)
            let ids = Set(before.map(\.id))
            let now = Set(plan.rows.map(\.id))
            plan.changes.removeAll { !$0.byLimit && $0.canUndo }
            plan.changes.append(PlanChange(text: Words.added(food.food.name, meal: meal, today: today,
                                                             calendar: calendar),
                                           old: before.filter { !now.contains($0.id) },
                                           new: plan.rows.filter { !ids.contains($0.id) }))
            return
        }
        showBanner(Banner(text: ScreenLines.noMealFits, undo: nil, changeID: nil))
    }

    private func planAround(_ meal: PlanMeal, week: FoodDay, version: Int) async {
        guard weekPlan(week)?.isMade ?? false else { return }
        let days = PlanWeek.days(from: week, calendar: calendar).filter { $0 >= meal.day }
        let meals = openMeals(days)
        let asked = Set(meals)
        let current = upcoming.filter { !$0.pinned && asked.contains(PlanMeal(day: $0.day, slot: $0.slot)) }
        let going = Set(current.map(\.id))
        guard let context = planContext(rows: upcoming.filter { !going.contains($0.id) }) else { return }
        let outcome = await Self.search(context, meals: meals, current: current, seed: 1,
                                        seconds: launch.isSample ? nil : Planner.secondsForToday)
        guard plan.version == version else { return planChanged(.init(mustReplan: true, mustRecheck: true)) }
        setPlanRows(plan.rows.filter { !going.contains($0.id) } + outcome.rows)
    }
}
