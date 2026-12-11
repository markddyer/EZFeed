import EZFeedAI
import EZFeedRules
import Foundation

/// A typed meal as it was, for Undo.
struct TypedMealCopy: Equatable {
    let id: UUID
    let createdAt: Date
    let words: String
    let eatenAt: Date
    let state: String
    let tries: Int
    let items: [MealItem]

    init(_ record: MealRecord) {
        id = record.id
        createdAt = record.createdAt
        words = record.words
        eatenAt = record.eatenAt
        state = record.state
        tries = record.tries
        items = record.items
    }
}

extension MealRecord {
    convenience init(_ copy: TypedMealCopy) {
        self.init()
        id = copy.id
        createdAt = copy.createdAt
        words = copy.words
        eatenAt = copy.eatenAt
        state = copy.state
        tries = copy.tries
        items = copy.items
    }

    var items: [MealItem] {
        get { decodeList(itemsJSON) }
        set { itemsJSON = (try? JSONEncoder().encode(newValue)) ?? itemsJSON }
    }

    var isRead: Bool { state == "read" }
}

/// What became of one read of a typed meal.
enum MealRead: Equatable {
    /// The items wait for the owner's "Log all" (E19).
    case read
    /// N12: "Waiting to read": the words and the time are kept.
    case later(AIFailure)
    /// E4: the meal was deleted, or another read answered first. The answer is thrown away.
    case ignored
}

/// Type it (Part 5, N2, E4, E39, E40, N12): the AI turns the words into foods and amounts, and the owner confirms.
extension AppModel {
    /// N12: answers the checks refused, before automatic tries stop.
    nonisolated static let mealTries = 3

    func meal(_ id: UUID) -> MealRecord? { waitingMeals.first { $0.id == id } }

    func waitingMeals(on day: FoodDay) -> [MealRecord] {
        waitingMeals.filter { FoodDay(containing: $0.eatenAt, calendar: calendar) == day }
    }

    /// E30: today's typed meals not logged yet. Each counts as a quarter of the day's energy target and nothing else.
    var mealsNotRead: Int { waitingMeals(on: today).count }

    /// Saves the words and the time first, so nothing the owner typed is lost (N12), then `readMeal` reads them.
    func typeMeal(_ words: String) -> UUID {
        let record = MealRecord()
        record.words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        record.createdAt = now
        record.eatenAt = now
        context?.insert(record)
        mealsChanged()
        return record.id
    }

    /// E4: one read at a time for each meal, with its own job ID. The answer counts only while the meal still waits and
    /// this read is still its read, so a meal is never logged twice and a deleted one never comes back.
    @discardableResult
    func readMeal(_ id: UUID) async -> MealRead {
        guard let words = meal(id).flatMap({ $0.isRead ? nil : $0.words }), mealReads[id] == nil else { return .ignored }
        let job = UUID()
        mealReads[id] = job
        let own = myFoods.filter { !$0.readingLater }.map(\.food)
        let table = table
        let result = await readWords(words) { TypedMeal.shortlist(for: $0, own: own, table: table) }
        guard mealReads[id] == job else { return .ignored }
        mealReads[id] = nil
        guard let record = meal(id), !record.isRead else { return .ignored }
        switch result {
        case .success(let items):
            record.items = items
            record.state = "read"
            mealsChanged()
            return .read
        case .failure(let failure):
            if [.badAnswer, .checkFailed].contains(failure.code) { record.tries += 1 }
            mealsChanged()
            return .later(failure)
        }
    }

    /// N12: at each app open and when signal returns.
    func retryWaitingMeals() async {
        for id in waitingMeals.filter({ !$0.isRead && $0.tries < Self.mealTries }).map(\.id) {
            await readMeal(id)
        }
    }

    /// No signal, or words the AI cannot read: the owner picks the foods. A late answer is ignored (E4).
    func pickFoodsByHand(_ id: UUID) {
        guard let record = meal(id), !record.isRead else { return }
        mealReads[id] = nil
        record.items = []
        record.state = "read"
        mealsChanged()
    }

    /// The owner's changes to the items and the time are kept until the meal is logged (E39).
    func changeMeal(_ id: UUID, items: [MealItem], eatenAt: Date) {
        guard let record = meal(id), record.isRead, record.items != items || record.eatenAt != eatenAt else { return }
        record.items = items
        record.eatenAt = eatenAt
        mealsChanged()
    }

    /// E4: a read still under way is ignored when it lands.
    func deleteMeal(_ id: UUID, undo: Bool) {
        guard let record = meal(id) else { return }
        mealReads[id] = nil
        let copy = TypedMealCopy(record)
        context?.delete(record)
        mealsChanged()
        if undo {
            showBanner(Banner(text: "Deleted: \(Words.mealName(copy.words))", undo: .retype(copy), changeID: nil))
        }
    }

    /// The food of an item, as saved now.
    func food(of item: MealItem) -> Food? { item.foodID.flatMap { food(choiceID: $0) } }

    /// "Log all" (DR-7): every item at once, with one Undo. `waited`: opened from its row, so Undo puts the meal back.
    /// A recipe portion counts down its batch (E40; `planLogged`).
    func logMeal(_ id: UUID, items: [MealItem], at time: Date, seconds: Double?, waited: Bool) {
        guard let record = meal(id) else { return }
        let foods = items.compactMap { item -> (food: Food, grams: Double)? in
            guard let food = food(of: item), let grams = item.grams, grams > 0 else { return nil }
            return (food, grams)
        }
        // Nothing is ever left out quietly: the button waits until every item has a food and an amount.
        guard !foods.isEmpty, foods.count == items.count else { return }
        record.items = items
        let copy = TypedMealCopy(record)
        mealReads[id] = nil
        context?.delete(record)
        var new: [LogEntry] = []
        for (food, grams) in foods {
            let entry = LogWriter.entry(for: food, grams: grams, eatenAt: time, calendar: calendar)
            context?.insert(LogRecord(entry, via: "typeIt", logSeconds: new.isEmpty ? seconds : nil))
            // As with one food (D94): a food logged for the first time joins My foods.
            if savedFood(for: food.id) == nil, !new.contains(where: { $0.food == food.id }) {
                var kept = food
                kept.portionGrams = grams
                context?.insert(FoodRecord(kept))
            }
            new.append(entry)
        }
        mealsChanged()
        cardStep = 0
        let text = new.count == 1 ? "Logged: \(Words.short(new[0].name)) \(Words.number(new[0].grams)) g"
            : "Logged: \(new.count) items"
        showBanner(Banner(text: text, undo: .unlog(new.map(\.id), meal: waited ? copy : nil),
                          changeID: new.count == 1 ? new[0].id : nil))
        planLogged(new)
        DevLog.event(.logged)
    }

    private func mealsChanged() {
        persist()
        reload()
    }

    // MARK: The two requests (N2, E39, E40)

    /// Splits the words into foods with usual amounts, then picks a food for each from its short list. Every item comes
    /// back, also the ones with no food. The kitchen list (DR-11) is read the same way.
    func readWords(_ words: String, shortlist: (CheckedTypedItem) -> [Food]) async -> Result<[MealItem], AIFailure> {
        let split = await gateway.run(.typedWords(TypedWordsRequest(words: words))) { (reply: AIReply) -> Result<[CheckedTypedItem], AICheckFailure> in
            guard case .typedItems(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return TypedItemsCheck.check(answer, end: .complete)
        }
        switch split {
        case .failure(let failure): return .failure(failure)
        case .success(let items): return await pickFoods(items, job: .mealPick, shortlist: shortlist)
        }
    }

    func pickFoods(_ items: [CheckedTypedItem], job: AIJob, shortlist: (CheckedTypedItem) -> [Food]) async
        -> Result<[MealItem], AIFailure> {
        guard !items.isEmpty else { return .success([]) }
        let lists = items.map(shortlist)
        let request = TypedMeal.pickRequest(items, lists)
        let picked = await gateway.run(.foodPick(request, job: job)) { (reply: AIReply) -> Result<[CheckedPick], AICheckFailure> in
            guard case .foodPick(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return FoodPickCheck.check(answer, request: request, end: .complete)
        }
        return picked.map { TypedMeal.items(items, lists: lists, picks: $0) }
    }
}
