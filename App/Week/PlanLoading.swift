import EZFeedRules
import Foundation
import SwiftData

extension AppModel {
    /// Reads the plans from last week on and every batch, and works out where each portion is from.
    func reloadPlan() {
        guard let context else { return }
        let since = PlanWeek.monday(of: today, calendar: calendar).adding(days: -7, calendar: calendar).description
        let records = (try? context.fetch(FetchDescriptor<PlanRecord>(
            predicate: #Predicate { $0.weekStart >= since },
            sortBy: [SortDescriptor(\.weekStart), SortDescriptor(\.madeAt, order: .reverse)]))) ?? []
        // Two phones could each make a week's plan before they sync: the newest one counts.
        var weeks: Set<String> = []
        plans = records.filter { weeks.insert($0.weekStart).inserted }
        batches = (try? context.fetch(FetchDescriptor<BatchRecord>(sortBy: [SortDescriptor(\.cookedAt)]))) ?? []
        let ate = batches.flatMap { $0.batch.portions.compactMap(\.entryID) }
        batchEntryIDs = ate.isEmpty ? [] : Set(((try? context.fetch(FetchDescriptor<LogRecord>(
            predicate: #Predicate { ate.contains($0.id) }))) ?? []).map(\.id))
        plan.rows = namedNow(plans.flatMap(\.rows), \.food, \.name)
        plan.portions = plan.rows.isEmpty && batches.isEmpty ? nil : portions(for: plan.rows)
        PlanReminders.schedule(self)
        // E54: a planned food that left the library, or a recipe that is no longer complete, is swapped.
        if planOn, upcoming.contains(where: isGone) { planChanged(.init(mustRecheck: true)) }
    }

    private func isGone(_ row: PlanRow) -> Bool {
        guard savedFood(for: row.food) != nil else { return true }
        guard case .recipe(let id) = row.food else { return false }
        return !(recipe(id).map(isUsable) ?? false)
    }

    /// "Chilli con carne, 2 of 4".
    func portionWords(_ row: PlanRow) -> String { Words.portion(Words.short(row.name), source(row)) }

    func rows(on days: [FoodDay]) -> [PlanRow] { plan.rows.filter { days.contains($0.day) } }

    /// N15, E58: one line per reason, for the days still to come.
    var planNotes: [PlanNote] {
        var notes: [PlanNote] = []
        for note in weekPlan(planWeek)?.notes ?? [] where note.day >= today {
            if !notes.contains(where: { $0.kind == note.kind }) { notes.append(note) }
        }
        return notes
    }

    /// N15: "suggests up to 5 no-preparation foods from CoFID that would help."
    func helpfulFoods(_ note: PlanNote) -> [Food] {
        guard let table, let context = planContext(rows: upcoming) else { return [] }
        return HelpfulFoods.suggest(for: note, in: context, table: table)
    }

    // MARK: How close the plan is to the targets (DR-3, N15)

    /// Everything eaten or planned on these days. A past day counts only when it was logged (CEO-11).
    private func food(on days: [FoodDay], with planned: PlanContext) -> [[LogEntry]] {
        days.compactMap { day in
            let logged = entries(on: day)
            if day < today { return LogQueries.isLoggedDay(day, entries: logged) ? logged : nil }
            return logged + Planner.entries(planned.rows.filter { $0.day == day }, in: planned)
        }
    }

    /// The shown week's report, and each day's closeness for its bar.
    func weekReport(_ days: [FoodDay]) -> (week: PlanReport, days: [FoodDay: PlanReport])? {
        guard let targets, let context = planContext(rows: upcoming) else { return nil }
        var each: [FoodDay: PlanReport] = [:]
        var all: [[LogEntry]] = []
        for day in days {
            guard let food = food(on: [day], with: context).first, !food.isEmpty else { continue }
            each[day] = PlanReport(days: [food], targets: targets)
            all.append(food)
        }
        return (PlanReport(days: all, targets: targets), each)
    }

    /// A day's totals, eaten and planned, for its nutrients.
    func dayTotals(_ day: FoodDay) -> DayTotals {
        let planned = planContext(rows: upcoming).map { context in
            Planner.entries(context.rows.filter { $0.day == day }, in: context)
        } ?? []
        return DayTotals(day: day, entries: entries(on: day) + planned, standIns: standIns)
    }
}
