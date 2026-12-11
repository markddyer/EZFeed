import EZFeedRules
import SwiftUI

// The plan's parts on Today and the Week tab (DR-1 item 5, DR-3, DR-24, N6, E1, E54). Build step 5.

/// "Today's plan" (DR-1): the lines about the plan, then one surface with the eaten line folded and the rows to eat.
struct TodayPlan: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rows = model.rows(on: model.today).filter { !model.isEaten($0) }
        if model.planOn, !rows.isEmpty || !model.planLines.isEmpty || PlanTasks.any(model) {
            VStack(alignment: .leading, spacing: 8) {
                Text(ScreenLines.todaysPlan).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                PlanLines()
                PlanTasks()
                VStack(spacing: 0) {
                    EatenLine().padding(.horizontal, 14).padding(.vertical, 12)
                    if !rows.isEmpty { Divider().padding(.leading, 14) }
                    PlanRows(rows: rows)
                }
                .surface(padding: 0)
            }
            .smoothChange(rows)
        } else if model.todayEntries.isEmpty {
            EatenLine()
        } else {
            EatenLine().surface(padding: 14)
        }
    }
}

/// "3 eaten: Oats, Tuna sandwich, Chilli" opens Logged today (DR-13); "Nothing logged today." when empty (DR-9).
struct EatenLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let eaten = model.todayEntries
        if eaten.isEmpty {
            StateLine(text: ScreenLines.nothingLogged)
        } else {
            NavigationLink(value: LoggedRoute(day: model.today)) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
                    Text("\(eaten.count) eaten: " + eaten.map { Words.short($0.name) }.joined(separator: " · "))
                        .textRole(.detail)
                        .foregroundStyle(.quiet)
                        .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").foregroundStyle(.quiet)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Plan rows with thin dividers (DR-15); the caller gives the surface.
struct PlanRows: View {
    let rows: [PlanRow]

    var body: some View {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            PlanRowView(row: row)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            if index < rows.count - 1 { Divider().padding(.leading, 62) }
        }
    }
}

/// One planned food: "Chilli con carne, 1 of 4", "Dinner · cook for 4", "Swap", and today "Cooked it" or "Ate it".
struct PlanRowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let row: PlanRow
    @State private var swapping = false

    var body: some View {
        let eaten = model.isEaten(row)
        AdaptiveStack(spacing: 10) {
            HStack(spacing: 12) {
                FoodThumb(name: row.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.portionWords(row))
                        .textRole(.headline)
                        .foregroundStyle(.quiet(when: eaten, else: Palette.ink))
                        .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    Text(detail).textRole(.detail).foregroundStyle(.quiet)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if eaten {
                Image(systemName: "checkmark").foregroundStyle(Palette.fibre)
            } else {
                HStack(spacing: 12) {
                    Button(ScreenLines.swap) { swapping = true }
                        .textRole(.detail)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.action)
                        .frame(minHeight: 44)
                    if row.day == model.today { action }
                }
                .fixedSize()
            }
        }
        .frame(minHeight: 56)
        .sheet(isPresented: $swapping) { SwapSheet(row: row) }
    }

    /// E1: a dish is cooked before it is eaten, so its safe time starts with a real tap.
    @ViewBuilder private var action: some View {
        if case .cook = model.source(row) {
            Button(ScreenLines.cookedIt) { model.cooked(row, at: model.now) }.buttonStyle(CapsuleButtonStyle())
        } else {
            Button("Ate it") { model.eat(row) }.buttonStyle(CapsuleButtonStyle())
        }
    }

    private var detail: String {
        let source = model.source(row)
        return Words.slot(row.slot) + " · " + (Words.from(source) ?? Words.grams(row.grams))
    }
}

/// "Dinner now: Chilli, 2 of 4 · Undo" and "Thursday's salmon swapped: oily fish limit · Undo" (DR-24, E54).
struct PlanLines: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(model.planLines) { change in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(change.text ?? "").textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if change.canUndo {
                    Button("Undo") { model.undo(change) }
                        .textRole(.detail)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.action)
                }
            }
        }
        .smoothChange(model.planLines)
    }
}

/// What a cooked dish asks of the owner (N6, E1): when it was cooked, what to freeze, what to move to the fridge, and
/// what is too old.
struct PlanTasks: View {
    @Environment(AppModel.self) private var model

    static func any(_ model: AppModel) -> Bool {
        !model.cookedQuestions.isEmpty || !model.freezesNow.isEmpty || !model.movesNow.isEmpty
            || !model.expiredPortions.isEmpty
    }

    var body: some View {
        if Self.any(model) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(model.cookedQuestions) { row in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Words.cookedQuestion(row.name)).textRole(.headline).foregroundStyle(Palette.ink)
                        FlowChips {
                            ForEach(model.cookedAnswers(row), id: \.kind) { answer in
                                Button(Words.cookedAnswer(answer, planned: row.day, calendar: model.calendar)) {
                                    model.cooked(row, at: answer.cookedAt)
                                }
                                .buttonStyle(CapsuleButtonStyle())
                            }
                            Button(ScreenLines.notCooked) { model.notCooked(row) }.buttonStyle(CapsuleButtonStyle())
                        }
                    }
                }
                ForEach(model.freezesNow, id: \.batch) { freeze in
                    task(Words.freeze(freeze), symbol: "snowflake", button: ScreenLines.frozeThem) { model.froze(freeze) }
                }
                ForEach(model.movesNow, id: \.self) { move in
                    task(Words.move(name: move.name, portion: move.portion), symbol: "refrigerator",
                         button: ScreenLines.movedIt) {
                        model.movedToFridge(batch: move.batch, portion: move.portion)
                    }
                }
                ForEach(model.expiredPortions) { expired in
                    task(Words.pastSafeTime(name: expired.name, numbers: expired.portions),
                         symbol: "exclamationmark.triangle.fill", warning: true, button: ScreenLines.binnedIt) {
                        model.binned(expired)
                    }
                }
            }
            .surface(padding: 14)
        }
    }

    private func task(_ text: String, symbol: String, warning: Bool = false, button: String,
                      action: @escaping () -> Void) -> some View {
        AdaptiveStack(spacing: 10) {
            Label(text, systemImage: symbol)
                .textRole(.detail)
                .fontWeight(.semibold)
                .foregroundStyle(warning ? Palette.warning : Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(button, action: action).buttonStyle(CapsuleButtonStyle()).fixedSize()
        }
    }
}

/// One day of the week (DR-3): its name and date, its meals in short, how close it is to its targets, and "Swap".
struct WeekDayRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let day: FoodDay
    let report: PlanReport?
    var chosen = false
    @State private var swapping: PlanRow?

    var body: some View {
        AdaptiveStack(spacing: 12) {
            DayLabel(day: day, chosen: chosen)
            VStack(alignment: .leading, spacing: 6) {
                // A line never starts with the dot.
                Text(words.replacing(" · ", with: "\u{00A0}· "))
                    .textRole(.detail).fontWeight(isEmpty ? .regular : .semibold)
                    .foregroundStyle(.quiet(when: isEmpty, else: Palette.ink))
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                if let report, !isEmpty {
                    HStack(spacing: 8) {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Palette.action.opacity(0.15))
                                Capsule().fill(Palette.action).frame(width: proxy.size.width * report.closeness)
                            }
                        }
                        .frame(height: 4)
                        Text(Words.percent(report.closeness)).textRole(.small).foregroundStyle(.quiet)
                            .fixedSize()
                    }
                    .smoothChange(report.closeness)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !open.isEmpty { swapMenu }
        }
        .frame(minHeight: 56)
        .contentShape(.rect)
        .sheet(item: $swapping) { SwapSheet(row: $0) }
    }

    /// The day's rows that can still change.
    private var open: [PlanRow] {
        day < model.today || !model.planOn ? [] : model.rows(on: day).filter { !model.isEaten($0) }
    }

    private var swapMenu: some View {
        Menu(ScreenLines.swap) {
            ForEach(open) { row in
                Button(Words.slot(row.slot) + " · " + Words.few(row.name)) { swapping = row }
            }
        }
        .textRole(.detail)
        .fontWeight(.semibold)
        .foregroundStyle(Palette.action)
        .frame(minHeight: 44)
        .fixedSize()
    }

    private var isEmpty: Bool { words == "Not logged" || words == ScreenLines.nothingPlanned }

    /// "Oats · Tuna sandwich · Chilli": each main meal's biggest item. A past day: what was logged (DR-9, CEO-11).
    private var words: String {
        let entries = model.entries(on: day)
        if day < model.today {
            guard LogQueries.isLoggedDay(day, entries: entries) else { return "Not logged" }
            let kcal = entries.compactMap { $0.nutrients[.energyKcal] }.reduce(0, +)
            return "\(Words.number(kcal)) kcal · \(entries.count) items"
        }
        let rows = model.rows(on: day)
        let names = PlanSlot.allCases.filter(\.isMainMeal).compactMap { slot in
            rows.filter { $0.slot == slot }.max { energy($0) < energy($1) }.map { Words.few($0.name) }
        }
        return names.isEmpty ? ScreenLines.nothingPlanned : names.joined(separator: " · ")
    }

    private func energy(_ row: PlanRow) -> Double {
        (model.savedFood(for: row.food)?.food.per100g[.energyKcal] ?? 0) * row.grams
    }
}
