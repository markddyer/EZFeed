import EZFeedAI
import EZFeedRules
import SwiftUI

/// One typed meal, from its words to "Log all" (DR-7, E39, N12). It shows what the meal is now: being read, waiting to
/// be read, or read and ready to check. Used in "Type it" (`typed`) and from a waiting meal's row.
struct MealFlowView: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    /// Just typed in "Type it"; false when opened from its row.
    var typed = false
    /// When the owner opened "Type it", for the median seconds per log (ENG-T21).
    var startedAt: Date?
    /// "Type it": back to the words. Not once the meal waits for signal: it is saved, so there is "Done" or "Delete".
    var back: (() -> Void)?
    let done: () -> Void

    var body: some View {
        let meal = model.meal(id)
        let canGoBack = model.mealReads[id] != nil || meal?.isRead == true
        Group {
            if let meal {
                if meal.isRead {
                    MealReviewView(meal: meal, typed: typed, startedAt: startedAt, done: done)
                } else if model.mealReads[id] != nil {
                    reading(meal)
                } else {
                    waiting(meal)
                }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.background.ignoresSafeArea())
        .toolbar {
            if let back, canGoBack {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back", systemImage: "chevron.left", action: back)
                }
            }
        }
    }

    private func title(_ meal: MealRecord, _ state: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Words.startUpper(meal.words)).textRole(.sectionTitle).foregroundStyle(Palette.ink).lineLimit(4)
            Text(state).textRole(.body).foregroundStyle(Palette.secondary)
        }
    }

    private func reading(_ meal: MealRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            title(meal, ScreenLines.reading)
            ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            // A busy AI can take minutes (E12): the meal waits on Today, and the read goes on.
            if typed { Button(ScreenLines.readLater, action: done).buttonStyle(OutlinedButtonStyle()) }
        }
        .padding(16)
    }

    /// N12: "Waiting to read": kept with its time, read when signal returns, or logged by hand now.
    private func waiting(_ meal: MealRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title(meal, Words.mealState(meal, reading: false))
                if typed {
                    Button("Done", action: done).buttonStyle(FilledButtonStyle())
                } else {
                    Button(ScreenLines.tryAgain) { Task { await model.readMeal(id) } }
                        .buttonStyle(FilledButtonStyle())
                }
                Button(ScreenLines.pickFoods) { model.pickFoodsByHand(id) }
                    .buttonStyle(OutlinedButtonStyle())
                Button("Delete", role: .destructive) {
                    model.deleteMeal(id, undo: true)
                    done()
                }
                .buttonStyle(OutlinedButtonStyle())
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// The read items, one row each (DR-7): the owner can change any food and amount, remove one or add one (E39), then
/// "Log all". Nothing is logged before that tap (E19). An item with no food or no amount holds the button back.
struct MealReviewView: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    let words: String
    let typed: Bool
    let startedAt: Date?
    let done: () -> Void
    @State private var items: [MealItem]
    @State private var time: Date
    @State private var editing: MealItem?

    init(meal: MealRecord, typed: Bool, startedAt: Date?, done: @escaping () -> Void) {
        id = meal.id
        words = meal.words
        self.typed = typed
        self.startedAt = startedAt
        self.done = done
        _items = State(initialValue: meal.items)
        _time = State(initialValue: meal.eatenAt)
    }

    private struct Line: Identifiable {
        let item: MealItem
        let food: Food?
        var id: UUID { item.id }
        var entryGrams: Double? { item.grams.flatMap { $0 > 0 ? $0 : nil } }
    }

    var body: some View {
        let lines = items.map { Line(item: $0, food: model.food(of: $0)) }
        let entries = lines.compactMap { line in
            line.food.flatMap { food in
                line.entryGrams.map { LogWriter.entry(for: food, grams: $0, eatenAt: time, calendar: model.calendar) }
            }
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(Words.startUpper(words)).textRole(.sectionTitle).foregroundStyle(Palette.ink).lineLimit(3)
                if lines.isEmpty {
                    StateLine(text: ScreenLines.noResults)
                } else {
                    RowList(items: lines) { line in
                        Button { editing = line.item } label: { row(line) }
                    }
                }
                Button(ScreenLines.addFood, systemImage: "plus") {
                    editing = MealItem(words: "", name: "", foodID: nil, grams: nil, choices: [])
                }
                .textRole(.headline)
                .foregroundStyle(Palette.action)
                .frame(minHeight: 44)
                if !entries.isEmpty {
                    Text(Words.adds(LogWriter.total(entries)))
                        .textRole(.body).foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                }
                ForEach(model.logWarnings(lines.compactMap(\.food), adding: entries), id: \.self) { WarningLine(text: $0) }
                DatePicker("Time", selection: $time, in: ...model.now.addingTimeInterval(3600),
                           displayedComponents: [.date, .hourAndMinute])
                    .textRole(.body)
                    .foregroundStyle(Palette.ink)
            }
            .padding(16)
            .smoothChange(items)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            buttons(ready: !lines.isEmpty && entries.count == lines.count).padding(16).background(Palette.background)
        }
        .navigationDestination(item: $editing) { item in
            MealItemView(item: item, isNew: !items.contains { $0.id == item.id }, save: save) {
                items.removeAll { $0.id == item.id }
                editing = nil
            }
        }
        .onChange(of: items) { model.changeMeal(id, items: items, eatenAt: time) }
        .onChange(of: time) { model.changeMeal(id, items: items, eatenAt: time) }
    }

    private func row(_ line: Line) -> some View {
        HStack(spacing: 12) {
            FoodThumb(name: line.food?.name ?? line.item.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.food?.name ?? Words.startUpper(line.item.name)).textRole(.headline).foregroundStyle(Palette.ink)
                Text(detail(line))
                    .textRole(.detail)
                    .foregroundStyle(line.food == nil || line.entryGrams == nil ? Palette.cautionText : Palette.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(Palette.secondary)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(.rect)
    }

    /// "100 g · 109 kcal"; "No match" (E39); "Unclear" (CEO-8 (3)).
    private func detail(_ line: Line) -> String {
        guard let food = line.food else { return ScreenLines.noMatch }
        guard let grams = line.entryGrams else { return ScreenLines.unclear }
        let kcal = food.per100g[.energyKcal].map { " · \(Words.number($0 * grams / 100)) kcal" } ?? ""
        return Words.grams(grams) + kcal
    }

    private func buttons(ready: Bool) -> some View {
        AdaptiveStack(spacing: 8) {
            if !typed {
                Button("Delete", role: .destructive) {
                    model.deleteMeal(id, undo: true)
                    done()
                }
                .buttonStyle(OutlinedButtonStyle())
            }
            Button(items.count == 1 ? "Log it" : "Log all") {
                model.logMeal(id, items: items, at: time,
                              seconds: typed ? startedAt.map { Date().timeIntervalSince($0) } : nil, waited: !typed)
                done()
            }
            .buttonStyle(FilledButtonStyle())
            .disabled(!ready)
        }
    }

    private func save(_ item: MealItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
        } else if item.foodID != nil {
            items.append(item)
        }
    }
}

/// One item of a typed meal: its amount (N8) and its food, from the short list or by search (E39).
struct MealItemView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var item: MealItem
    let isNew: Bool
    let save: (MealItem) -> Void
    let remove: () -> Void

    @State private var grams: Double = 0
    /// What the quick buttons are shares of: the amount read, or a newly picked food's own portion.
    @State private var portion: Double = 100
    @State private var search = ""
    @FocusState private var typing: Bool
    @FocusState private var searching: Bool

    var body: some View {
        let chosen = model.food(of: item)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let chosen {
                    Text(chosen.name).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    AmountField(grams: $grams, portion: portion, typing: $typing)
                    Text(Words.adds(chosen.per100g.forGrams(grams))).textRole(.body).foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                        .smoothChange(grams)
                } else if !item.name.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Words.startUpper(item.name)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                        Text(ScreenLines.noMatch).textRole(.detail).foregroundStyle(Palette.cautionText)
                    }
                }
                foods(chosen)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background)
        .navigationTitle(isNew ? ScreenLines.addFood : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isNew {
                ToolbarItem(placement: .primaryAction) {
                    Button("Remove", systemImage: "trash", role: .destructive, action: remove)
                }
            }
        }
        .onAppear {
            grams = item.grams ?? 0
            portion = item.grams ?? 100
        }
        .onChange(of: grams) {
            guard item.foodID != nil, item.grams != grams else { return }
            item.grams = grams > 0 ? grams : nil
            save(item)
        }
    }

    @ViewBuilder private func foods(_ chosen: Food?) -> some View {
        let listed = item.choices.compactMap { model.food(choiceID: $0) }
        let more = chosen.map { food in listed.contains { $0.id == food.id } ? [] : [food] } ?? []
        let typedSearch = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let found = typedSearch ? Array(model.search(search).prefix(20)) : more + listed
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
            TextField("Foods", text: $search).submitLabel(.search).textRole(.body).focused($searching)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 50)
        .background(Palette.surface, in: .rect(cornerRadius: 14))
        if found.isEmpty {
            if typedSearch { StateLine(text: ScreenLines.noResults) }
        } else {
            RowList(items: found) { food in
                Button { pick(food) } label: {
                    HStack {
                        FoodRow(food: food, saved: model.savedFood(for: food.id) != nil)
                        if food.id.choiceID == item.foodID {
                            Image(systemName: "checkmark").foregroundStyle(Palette.action)
                        }
                    }
                }
                .accessibilityAddTraits(food.id.choiceID == item.foodID ? .isSelected : [])
            }
        }
    }

    /// N8: the food's saved portion; else the amount already there; else 100 g.
    private func pick(_ food: Food) {
        let saved = model.savedFood(for: food.id).flatMap { $0.portionGrams > 0 ? $0.portionGrams : nil }
        let amount = saved ?? item.grams ?? 100
        item.foodID = food.id.choiceID
        item.grams = amount
        if item.name.isEmpty { item.name = food.name }
        search = ""
        searching = false
        portion = amount
        grams = amount
        save(item)
        // A new item is done; a changed one stays, so its amount can be set.
        if isNew { dismiss() }
    }
}

/// N12: typed meals not logged yet, on Today and on their day's list. A tap opens one; it never goes by itself.
struct WaitingMealRow: View {
    @Environment(AppModel.self) private var model
    let meal: MealRecord

    var body: some View {
        let reading = model.mealReads[meal.id] != nil
        HStack(spacing: 12) {
            Image(systemName: meal.isRead ? "checklist" : "clock")
                .foregroundStyle(Palette.action)
                .frame(width: 36, height: 36)
                .background(Palette.action.opacity(0.12), in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(Words.mealName(meal.words)).textRole(.headline).foregroundStyle(Palette.ink)
                Text(when + " · " + Words.mealState(meal, reading: reading))
                    .textRole(.detail).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(Palette.secondary)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(.rect)
    }

    private var when: String {
        let time = meal.eatenAt.formatted(.dateTime.hour().minute())
        guard FoodDay(containing: meal.eatenAt, calendar: model.calendar) != model.today else { return time }
        return meal.eatenAt.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_GB"))) + " " + time
    }
}

/// Opens a waiting meal in the half-height sheet (DR-7).
struct MealSheet: View {
    struct Route: Identifiable { let id: UUID }

    let id: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MealFlowView(id: id) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Palette.background)
    }
}
