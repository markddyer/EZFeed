import EZFeedRules
import SwiftUI

// What a day adds up to: the rings, the amounts, what is low, the vitamins, and what was eaten (DR-9, DR-13, DR-27,
// DR-31). Today shows them; the open Eat shows them beside its card; Plan shows a day's.

/// Today's rings, its warnings, and what is low so far. With targets off: the amounts only (DR-26).
struct DayNumbers: View {
    @Environment(AppModel.self) private var model
    /// On Today "Low: ..." opens the vitamins and salt. Beside Eat's card there is no page to open.
    var linksToVitamins = true
    /// DR-40: a past day; nil is today.
    var day: FoodDay?

    var body: some View {
        if let status = model.status(on: day ?? model.today) {
            RingsRow(status: status, targetsOn: model.targets != nil, today: day == nil)
            StatusLines(status: status)
            if linksToVitamins, model.targets != nil {
                NavigationLink(value: TodayRoute.vitamins(day ?? model.today)) {
                    HStack(spacing: 12) {
                        Text(Words.low(status.low).map { "Low: \($0)" } ?? ScreenLines.vitaminsAndSalt)
                            .textRole(.headline).foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").foregroundStyle(.quiet)
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: 56)
                    .contentShape(.rect)
                    .padding(.horizontal, 14)
                    .surface(padding: 0)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Three rings (DESIGN.md shared part 6, DR-27): 104 pt, 13 pt stroke, the number in the centre and "of 50 g protein"
/// under it. In light mode they stand in a white box. Targets off or the accessibility text sizes: the amounts in
/// words (DR-26, DR-22).
struct RingsRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var scheme
    let status: TodayStatus
    let targetsOn: Bool
    var today = true

    var body: some View {
        if !targetsOn || textSize.isAccessibilitySize {
            NumbersLine(status: status, targetsOn: targetsOn, today: today).surface(padding: 14)
        } else if scheme == .light {
            rings.padding(.vertical, 14).padding(.horizontal, 6).surface(padding: 0)
        } else {
            // DR-42: in dark mode the rings stand on the bare page: no food lies under them.
            rings.wordsOnStone()
        }
    }

    private var rings: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(status.numbers, id: \.nutrient) { RingView(number: $0).frame(maxWidth: .infinity) }
        }
    }
}

struct RingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let number: TodayStatus.Number
    @State private var shown = 0.0

    private static let size: CGFloat = 104
    private static let stroke: CGFloat = 13

    private var share: Double {
        guard let target = number.target, target > 0 else { return 0 }
        return min(1, number.eaten / target)
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // The stroke is inside the ring's size, so the first ring starts at the page's margin.
                Circle().inset(by: Self.stroke / 2).stroke(Palette.track, lineWidth: Self.stroke)
                Circle().inset(by: Self.stroke / 2)
                    .trim(from: 0, to: shown)
                    .stroke(NumbersLine.colour(number.nutrient), style: StrokeStyle(lineWidth: Self.stroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(Words.number(number.eaten))
                    .textRole(.ringNumber)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)  // bigger text stays inside the ring
                    .contentTransition(.numericText(value: number.eaten))
                    .padding(.horizontal, Self.stroke + 3)
            }
            .frame(width: Self.size, height: Self.size)
            Text("\(Text(target).fontWeight(.semibold).foregroundStyle(Palette.ink)) \(unit)")
                .textRole(.small).foregroundStyle(.quiet)
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
        // DR-17: rings fill from 0 when the screen appears and move to each new value.
        .onAppear { withAnimation(reduceMotion ? nil : .smooth(duration: 0.8)) { shown = share } }
        .onChange(of: share) { withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { shown = share } }
        .animation(reduceMotion ? nil : .smooth, value: number.eaten)
    }

    /// "of 2,500 kcal", "of 50 g protein": the target, then the unit.
    private var target: String {
        "of " + Words.number(number.target ?? 0) + (number.nutrient == .energyKcal ? "" : " g")
    }
    private var unit: String {
        number.nutrient == .energyKcal ? "kcal" : Words.name(number.nutrient).lowercased()
    }
}

/// The amounts in words: "1,140 / 2,500 kcal", with a thin bar each. At the accessibility text sizes (DR-22), and with
/// targets off, amounts only (DR-26).
struct NumbersLine: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let status: TodayStatus
    let targetsOn: Bool
    var today = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !targetsOn {
                Text(today ? "Eaten today" : ScreenLines.eaten).textRole(.small).foregroundStyle(.quiet)
            }
            AdaptiveStack(spacing: 16) {
                ForEach(status.numbers, id: \.nutrient) { number in
                    column(number)
                }
                if !targetsOn {
                    column(TodayStatus.Number(nutrient: .saltG, eaten: status.saltEaten, target: nil))
                }
            }
        }
    }

    private func column(_ number: TodayStatus.Number) -> some View {
        let colour = Self.colour(number.nutrient)
        let unit = number.nutrient == .energyKcal ? "kcal" : Words.name(number.nutrient).lowercased()
        let digits = number.nutrient == .saltG ? 1 : 0
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(Words.number(number.eaten, digits: digits)).textRole(.headline).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText(value: number.eaten))
                if let target = number.target {
                    Text(" / " + Words.number(target)).textRole(.detail).foregroundStyle(.quiet)
                }
                if number.nutrient != .energyKcal {
                    Text(" g").textRole(.detail).foregroundStyle(.quiet)
                }
            }
            if let target = number.target, target > 0 {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.track)
                        Capsule().fill(colour)
                            .frame(width: proxy.size.width * min(1, number.eaten / target))
                    }
                }
                .frame(height: 6)
            }
            Text(unit).textRole(.small).foregroundStyle(.quiet)
        }
        .frame(maxWidth: textSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .smoothChange(number.eaten)
    }

    static func colour(_ nutrient: Nutrient) -> Color {
        switch nutrient {
        case .energyKcal: Palette.calories
        case .proteinG: Palette.protein
        case .fibreG: Palette.fibre
        default: Palette.secondary
        }
    }
}

/// The warning lines under the rings (DR-9).
struct StatusLines: View {
    let status: TodayStatus

    var body: some View {
        ForEach(Array(status.warnings.enumerated()), id: \.offset) { _, warning in
            if case .energyReached = warning {
                Label(Words.warning(warning), systemImage: "checkmark.circle")
                    .textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink).onPage()
            } else {
                WarningLine(text: Words.warning(warning))
            }
        }
    }
}

/// The vitamins and minerals the ideas chase, then the salt limit (DR-31: one tap away, on Today and on Plan). A value
/// without enough data shows a dash, never zero (E9, E31).
struct NutrientsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    /// Today: what was eaten. From Plan: eaten and planned together (DR-3).
    let day: FoodDay
    var withPlan = false

    static let shown: [Nutrient] = [.vitaminCMg, .folateUg, .vitaminB12Ug, .ironMg, .calciumMg, .potassiumMg]

    var body: some View {
        if let targets = model.targets {
            let totals = withPlan ? model.dayTotals(day) : model.eatenTotals(day)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Self.shown, id: \.self) { nutrient in
                    if let target = targets.references[nutrient] {
                        bar(Words.name(nutrient), eaten: totals.hasEnoughData(nutrient) ? totals.known[nutrient] ?? 0 : nil,
                            of: target, nutrient: nutrient, colour: Palette.protein)
                    }
                }
                let salt = totals.forLimits[.saltG] ?? 0
                if salt > targets.limits.saltG {
                    WarningLine(text: Words.warning(.dailyLimit(.salt, .saltG, value: salt)))
                    bar("Salt", eaten: salt, of: targets.limits.saltG, nutrient: .saltG, colour: Palette.warning)
                } else {
                    bar("Salt", eaten: salt, of: targets.limits.saltG, nutrient: .saltG, colour: Palette.protein)
                }
            }
            .surface()
        }
    }

    private func bar(_ name: String, eaten: Double?, of target: Double, nutrient: Nutrient, colour: Color) -> some View {
        ShareBar(name: name, share: (eaten ?? 0) / max(target, 0.001),
                 amount: (eaten.map { Words.amount($0, nutrient) } ?? "—") + " / " + Words.amount(target, nutrient),
                 colour: colour, amountWidth: 122)
    }
}

/// "Eaten" (DR-13, DR-31): every item of a day with its time and amount, and typed meals not logged yet (N12). A tap
/// opens Check and log with Save and Delete; a swipe left deletes, with Undo.
struct EatenList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    /// nil: today, with its title and "2 of 3 eating times" (CEO-11).
    var day: FoodDay?
    /// DR-40: a past day on Today has the title too.
    var titled = false
    @State private var sheet: CheckItem?
    @State private var mealSheet: MealSheet.Route?

    private enum Item: Identifiable {
        case typed(MealRecord), logged(LogEntry)

        var id: UUID {
            switch self {
            case .typed(let meal): meal.id
            case .logged(let entry): entry.id
            }
        }
    }

    var body: some View {
        let shown = day ?? model.today
        // N12: today shows every meal that waits, whatever day it is from, so none is forgotten.
        let waiting = day == nil ? model.waitingMeals : model.waitingMeals(on: shown)
        let items = waiting.map(Item.typed)
            + model.entries(on: shown).sorted { $0.eatenAt < $1.eatenAt }.map(Item.logged)
        VStack(alignment: .leading, spacing: 10) {
            if day == nil || titled { title(shown) }
            if items.isEmpty {
                StateLine(text: shown == model.today ? ScreenLines.nothingLogged : "Not logged")
            } else {
                RowList(items: items) { item in
                    row(item)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(item) }
                        }
                }
                .swipeActionsContainer()
            }
        }
        .smoothChange(items.map(\.id))
        .sheet(item: $sheet) { CheckAndLogSheet(item: $0) }
        .sheet(item: $mealSheet) { MealSheet(id: $0.id) }
    }

    private func title(_ shown: FoodDay) -> some View {
        AdaptiveStack(spacing: 8) {
            Text(ScreenLines.eaten).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            if !textSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(Words.eatingTimes(model.eatenTotals(shown).eatingTimes))
                .textRole(.detail).foregroundStyle(.quiet).onPage()
        }
    }

    @ViewBuilder private func row(_ item: Item) -> some View {
        switch item {
        case .typed(let meal):
            Button { mealSheet = .init(id: meal.id) } label: { WaitingMealRow(meal: meal) }
        case .logged(let entry):
            Button { sheet = .edit(entry) } label: {
                FoodLine(name: Words.short(entry.name), food: entry.food, group: entry.group,
                         detail: entry.eatenAt.formatted(.dateTime.hour().minute()) + " · "
                            + model.amount(entry.grams, of: entry.food)) {
                    Image(systemName: "chevron.right").foregroundStyle(.quiet)
                }
            }
        }
    }

    private func delete(_ item: Item) {
        switch item {
        case .typed(let meal): model.deleteMeal(meal.id, undo: true)
        case .logged(let entry): model.deleteWithUndo(entry.id)
        }
    }
}
