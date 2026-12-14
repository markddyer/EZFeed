import EZFeedRules
import SwiftUI

// The plan's parts (DR-3, DR-24, DR-31, N6, E1, E54): the week's circles, a day's meals, one meal, the lines about
// changes, and what cooked dishes ask for.

/// Monday to Sunday as seven circles (DR-31, shared part 7): the date inside, the day's letter under it. The edge fills
/// with how close the day is to its targets; the chosen day is filled.
struct DayCircles: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var chosen: FoodDay?
    let shown: FoodDay

    var body: some View {
        let days = model.planDays
        let report = model.weekReport(days)
        if textSize.isAccessibilitySize {
            ScrollView(.horizontal) {
                HStack(spacing: 10) { circles(days, report?.days ?? [:], size: 84) }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .sidewaysRow()
        } else {
            HStack(spacing: 0) { circles(days, report?.days ?? [:], size: 46).frame(maxWidth: .infinity) }
        }
    }

    private func circles(_ days: [FoodDay], _ reports: [FoodDay: PlanReport], size: CGFloat) -> some View {
        ForEach(days, id: \.self) { day in
            Button { withAnimation(.snappy) { chosen = day } } label: {
                DayCircle(day: day, share: share(day, reports[day]), chosen: day == shown, size: size)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(day == shown ? .isSelected : [])
        }
    }

    /// A day with nothing logged or planned has an empty edge (DR-9).
    private func share(_ day: FoodDay, _ report: PlanReport?) -> Double {
        let entries = model.entries(on: day)
        let used = day < model.today ? LogQueries.isLoggedDay(day, entries: entries)
            : !(entries.isEmpty && model.rows(on: day).isEmpty)
        return used ? report?.closeness ?? 0 : 0
    }
}

private struct DayCircle: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay
    let share: Double
    let chosen: Bool
    let size: CGFloat

    var body: some View {
        let start = day.start(calendar: model.calendar)
        let british = Locale(identifier: "en_GB")
        VStack(spacing: 5) {
            ZStack {
                if chosen { Circle().inset(by: 4).fill(Palette.action) }
                Circle().inset(by: 2.25).stroke(Palette.track, lineWidth: 4.5)
                Circle().inset(by: 2.25)
                    .trim(from: 0, to: share)
                    .stroke(Palette.ink, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(day.day)")
                    .textRole(.headline)
                    .foregroundStyle(chosen ? Palette.onAction : Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 8)
            }
            .frame(width: size, height: size)
            Text(start.formatted(.dateTime.weekday(.narrow).locale(british)))
                .textRole(.small)
                .fontWeight(day == model.today ? .bold : .semibold)
                .foregroundStyle(day == model.today ? Palette.link : Palette.ink)
        }
        .contentShape(.rect)
        .smoothChange(share)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(british)))
        .accessibilityValue(Words.percent(share))
    }
}

/// One day of the plan: its name, then one box with a row for each meal. A day gone by shows what was eaten.
struct PlanDayMeals: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    private struct Meal: Identifiable {
        let id: PlanSlot
        let rows: [PlanRow]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Words.weekday(day, calendar: model.calendar)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            if day < model.today || !model.planOn {
                if day <= model.today { EatenList(day: day) } else { StateLine(text: ScreenLines.nothingPlanned) }
            } else {
                let meals = PlanSlot.allCases.map { Meal(id: $0, rows: model.meal($0, on: day)) }.filter { !$0.rows.isEmpty }
                if meals.isEmpty {
                    StateLine(text: ScreenLines.nothingPlanned)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(meals.enumerated()), id: \.element.id) { index, meal in
                            PlanMealRow(slot: meal.id, rows: meal.rows)
                            if index < meals.count - 1 { RowLine(inset: 76) }
                        }
                    }
                    .surface(padding: 0)
                    .smoothChange(meals.flatMap(\.rows))
                }
            }
        }
    }
}

/// One planned meal (DR-31, shared part 8): its picture, "Lunch", its foods, and "Swap", or a tick when it is eaten. A
/// tap on it shows each food with its amount, and today "Ate it".
struct PlanMealRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let slot: PlanSlot
    let rows: [PlanRow]
    @State private var swapping: PlanRow?
    @State private var opened = false

    var body: some View {
        let open = rows.filter { !model.isEaten($0) }
        AdaptiveStack(spacing: 10) {
            Button { opened = true } label: {
                HStack(spacing: 12) {
                    FoodThumb(name: rows[0].name, food: rows[0].food,
                              group: model.savedFood(for: rows[0].food)?.food.group ?? "", size: 50)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(label).textRole(.small).fontWeight(.semibold).foregroundStyle(.quiet)
                        Text(Words.foods(rows.map(\.name)))
                            .textRole(.headline)
                            .foregroundStyle(.quiet(when: open.isEmpty, else: Palette.ink))
                            .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    }
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if open.isEmpty {
                Image(systemName: "checkmark.circle.fill").imageScale(.large).foregroundStyle(Palette.fibre)
                    .accessibilityLabel(ScreenLines.eaten)
            } else {
                swap(open)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 76)
        .sheet(item: $swapping) { SwapSheet(row: $0) }
        .sheet(isPresented: $opened) { PlanMealSheet(slot: slot, day: rows[0].day) }
    }

    /// "Dinner · cook for 4".
    private var label: String {
        ([Words.slot(slot)] + [Words.from(model.source(rows[0]))].compactMap { $0 }).joined(separator: " · ")
    }

    /// A meal of more than one food first asks which one.
    @ViewBuilder private func swap(_ open: [PlanRow]) -> some View {
        Group {
            if open.count == 1 {
                Button(ScreenLines.swap) { swapping = open[0] }
            } else {
                Menu(ScreenLines.swap) {
                    ForEach(open) { row in Button(Words.few(row.name)) { swapping = row } }
                }
                .menuStyle(.button)
            }
        }
        .buttonStyle(CapsuleButtonStyle())
        .fixedSize()
        .accessibilityLabel("\(ScreenLines.swap) \(Words.slot(slot).lowercased())")
    }
}

/// One planned meal: each food with its amount and what it gives. Today's can be eaten early or late from here; a dish
/// is cooked first (E1).
struct PlanMealSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let slot: PlanSlot
    let day: FoodDay

    var body: some View {
        let rows = model.meal(slot, on: day)
        let open = rows.filter { !model.isEaten($0) }
        PageColumn(top: 20) {
            SheetTitle(text: Words.slot(slot))
            RowList(items: rows) { row in
                FoodLine(name: model.portionWords(row), food: row.food,
                         group: model.savedFood(for: row.food)?.food.group ?? "",
                         detail: Words.gives(amount: model.amount(row.grams, of: row.food),
                                             kcal: model.nutrient(.energyKcal, in: [row]),
                                             protein: model.nutrient(.proteinG, in: [row]))) {
                    if model.isEaten(row) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
                            .accessibilityLabel(ScreenLines.eaten)
                    }
                }
            }
            if day == model.today, !open.isEmpty {
                if let dish = model.toCook(open) {
                    Button(ScreenLines.cookedIt) { act { model.cooked(dish, at: model.now) } }
                        .buttonStyle(FilledButtonStyle())
                } else {
                    Button("Ate it") { act { model.eat(open) } }.buttonStyle(FilledButtonStyle())
                }
            }
        }
        .dayPage()
        .presentationDetents([.medium, .large])
        .halfSheet()
    }

    private func act(_ action: () -> Void) {
        dismiss()
        action()
    }
}

/// "Dinner now: Chilli, 2 of 4 · Undo" and "Thursday's salmon swapped: oily fish limit · Undo" (DR-24, E54).
struct PlanLines: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(model.planLines) { change in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(change.text ?? "").textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink).onPage()
                    .frame(maxWidth: .infinity, alignment: .leading)
                if change.canUndo {
                    Button("Undo") { model.undo(change) }.buttonStyle(CapsuleButtonStyle()).fixedSize()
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
                .padding(.horizontal, warning ? 10 : 0)
                .padding(.vertical, warning ? 6 : 0)
                .background(warning ? Palette.warningFill : .clear, in: .rect(cornerRadius: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(button, action: action).buttonStyle(CapsuleButtonStyle()).fixedSize()
        }
    }
}
