import EventKit
import EZFeedRules
import Foundation

/// N14: the shopping list, worked out from the plan each time. Only "Already got it" and "staple" are stored.
extension AppModel {
    private var gotKeys: Set<String> { Set(weekPlan(planWeek)?.gotKeys ?? []) }
    private var stapleKeys: Set<String> { Set(profile?.stapleKeys ?? []) }

    /// N7: library foods ticked "Already got it".
    var gotFoods: Set<FoodRef> {
        let keys = gotKeys
        return keys.isEmpty ? [] : Set(myFoods.map(\.food.id).filter { keys.contains(ShoppingList.key($0)) })
    }

    /// Everything the rest of the week's plan needs. A dish cooked once is bought once; leftovers need nothing.
    private var allShopping: [ShoppingItem] {
        let days = Set(planDays)
        var foods: [(food: Food, grams: Double)] = []
        var cookings: [ShoppingList.Cooking] = []
        for row in upcoming where days.contains(row.day) {
            let needsCooking = switch source(row) {
            case .single, .cook: true
            case .fridge, .frozen, .waiting: false
            }
            guard needsCooking else { continue }
            if case .recipe(let id) = row.food {
                if let recipe = recipe(id) { cookings.append(.init(lines: recipe.lines)) }
            } else if let food = savedFood(for: row.food)?.food {
                foods.append((food, row.grams))
            }
        }
        return ShoppingList.make(foods: foods, cookings: cookings) { [self] in food(choiceID: $0) }
    }

    struct Shopping {
        /// By aisle, in the shop's order; staples are left out.
        var aisles: [(aisle: Aisle, items: [ShoppingItem])] = []
        var got: Set<String> = []
        var staples: [ShoppingItem] = []

        /// The lines still to get: the button's count, Reminders and the shared text.
        var toBuy: [ShoppingItem] { aisles.flatMap(\.items).filter { !got.contains($0.id) } }
        var isEmpty: Bool { aisles.isEmpty && staples.isEmpty }
    }

    var shopping: Shopping {
        guard planOn else { return Shopping() }
        let all = allShopping, hidden = stapleKeys
        var list = Shopping(got: gotKeys, staples: all.filter { hidden.contains($0.id) })
        let shown = Dictionary(grouping: all.filter { !hidden.contains($0.id) }, by: \.aisle)
        list.aisles = Aisle.allCases.compactMap { aisle in shown[aisle].map { (aisle, $0) } }
        return list
    }

    /// "Already got it".
    func setGot(_ item: ShoppingItem, _ got: Bool) {
        guard let record = weekPlan(planWeek) else { return }
        record.gotKeys.removeAll { $0 == item.id }
        if got { record.gotKeys.append(item.id) }
        persist()
    }

    /// "Staple": marked once, then hidden.
    func setStaple(_ item: ShoppingItem, _ staple: Bool) {
        guard let profile else { return }
        profile.stapleKeys.removeAll { $0 == item.id }
        if staple { profile.stapleKeys.append(item.id) }
        persist()
    }

    /// The list as text, for the Share button.
    func shoppingText(_ list: Shopping) -> String {
        let aisles = list.aisles.compactMap { aisle, items in
            let left = items.filter { !list.got.contains($0.id) }
            return left.isEmpty ? nil : ([Words.aisle(aisle)] + left.map { "- " + Words.shopping($0) }).joined(separator: "\n")
        }
        return aisles.joined(separator: "\n\n")
    }
}

/// Part 8: the list in Apple Reminders, in its own "EZFeed" list. Lines are only ever added: a line already there and
/// not ticked is left alone, and nothing of the owner's is changed or deleted.
enum RemindersExport {
    enum Outcome: Equatable {
        case added(Int)
        /// No permission, or Reminders failed: the app offers the text instead.
        case useText
    }

    static let listName = "EZFeed"

    @MainActor
    static func add(_ lines: [String]) async -> Outcome {
        let store = EKEventStore()
        guard (try? await store.requestFullAccessToReminders()) == true else { return .useText }
        guard let list = list(in: store) else { return .useText }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        let titles: [String] = await withCheckedContinuation { done in
            store.fetchReminders(matching: predicate) { done.resume(returning: ($0 ?? []).compactMap(\.title)) }
        }
        let new = missing(lines, in: titles)
        do {
            for line in new {
                let reminder = EKReminder(eventStore: store)
                reminder.title = line
                reminder.calendar = list
                try store.save(reminder, commit: false)
            }
            try store.commit()
        } catch {
            store.reset()
            return .useText
        }
        return .added(new.count)
    }

    /// The lines not on the list yet, each once.
    nonisolated static func missing(_ lines: [String], in titles: [String]) -> [String] {
        var seen = Set(titles.map { $0.lowercased() })
        return lines.filter { seen.insert($0.lowercased()).inserted }
    }

    private static func list(in store: EKEventStore) -> EKCalendar? {
        if let list = store.calendars(for: .reminder).first(where: { $0.title == listName && $0.allowsContentModifications }) {
            return list
        }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = listName
        list.source = store.defaultCalendarForNewReminders()?.source ?? store.sources.first
        return (try? store.saveCalendar(list, commit: true)).map { list }
    }
}
