import EZFeedRules
import SwiftUI

/// The open screen's rings (DESIGN.md shared part 6, DR-27): 96 pt, 10 pt stroke, the track the same colour at 15%,
/// the number in the centre and "of 50 g protein" under it. Targets off or the accessibility text sizes: the numbers
/// line instead (DR-26, DR-22).
struct RingsRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let status: TodayStatus
    let targetsOn: Bool
    /// Laptop pose (mockup panel 7): "Low today" and the warnings stand beside the rings.
    var linesBeside = false

    var body: some View {
        if !targetsOn || textSize.isAccessibilitySize {
            NumbersLine(status: status, targetsOn: targetsOn)
        } else if linesBeside {
            HStack(alignment: .center, spacing: 24) {
                rings.fixedSize()  // the lines beside them wrap, never the labels under them
                VStack(alignment: .leading, spacing: 8) { StatusLines(status: status) }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                rings
                StatusLines(status: status)
            }
        }
    }

    private var rings: some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(status.numbers, id: \.nutrient) { RingView(number: $0) }
        }
    }
}

struct RingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let number: TodayStatus.Number
    @State private var shown = 0.0

    private var share: Double {
        guard let target = number.target, target > 0 else { return 0 }
        return min(1, number.eaten / target)
    }

    var body: some View {
        let colour = NumbersLine.colour(number.nutrient)
        VStack(spacing: 6) {
            ZStack {
                // The stroke is inside the 96 points, so the first ring starts at the page's margin.
                Circle().inset(by: 5).stroke(colour.opacity(0.15), lineWidth: 10)
                Circle().inset(by: 5)
                    .trim(from: 0, to: shown)
                    .stroke(colour, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(Words.number(number.eaten))
                    .textRole(.ringNumber)
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText(value: number.eaten))
            }
            .frame(width: 96, height: 96)
            Text("\(Text(target).fontWeight(.semibold).foregroundStyle(Palette.ink)) \(unit)")
                .textRole(.small).foregroundStyle(.quiet)
        }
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

/// "Nutrients today" (DR-8, DR-15's second box): the vitamins and minerals the card chases, then the salt limit.
/// A value without enough data shows a dash, never zero (E9, E31).
struct NutrientsTodayCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    /// Today: what was eaten. Any other day, or today on the Week tab: eaten and planned together (DR-3).
    let day: FoodDay
    var withPlan = false

    static let shown: [Nutrient] = [.vitaminCMg, .folateUg, .vitaminB12Ug, .ironMg, .calciumMg, .potassiumMg]

    var body: some View {
        if let targets = model.targets {
            let totals = withPlan ? model.dayTotals(day) : model.todayTotals
            VStack(alignment: .leading, spacing: 10) {
                Text(withPlan ? "Nutrients" : "Nutrients today").textRole(.headline).foregroundStyle(Palette.ink)
                ForEach(Self.shown, id: \.self) { nutrient in
                    if let target = targets.references[nutrient] {
                        bar(Words.name(nutrient), eaten: totals.hasEnoughData(nutrient) ? totals.known[nutrient] ?? 0 : nil,
                            of: target, nutrient: nutrient, colour: Palette.secondary)
                    }
                }
                let salt = totals.forLimits[.saltG] ?? 0
                if salt > targets.limits.saltG {
                    WarningLine(text: Words.warning(.dailyLimit(.salt, .saltG, value: salt)))
                    bar("Salt", eaten: salt, of: targets.limits.saltG, nutrient: .saltG, colour: Palette.warning)
                } else {
                    bar("Salt", eaten: salt, of: targets.limits.saltG, nutrient: .saltG, colour: Palette.secondary)
                }
            }
            .surface()
        }
    }

    private func bar(_ name: String, eaten: Double?, of target: Double, nutrient: Nutrient, colour: Color) -> some View {
        // DR-22: at the accessibility sizes the name, the bar and the amount stack.
        AdaptiveStack(spacing: textSize.isAccessibilitySize ? 4 : 10) {
            Text(name).textRole(.detail).foregroundStyle(Palette.ink)
                .frame(width: textSize.isAccessibilitySize ? nil : 96, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(colour.opacity(0.15))
                    Capsule().fill(colour).frame(width: proxy.size.width * min(1, (eaten ?? 0) / max(target, 0.001)))
                }
            }
            .frame(height: 6)
            Text((eaten.map { Words.amount($0, nutrient) } ?? "—") + " / " + Words.amount(target, nutrient))
                .textRole(.small)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: true)
        }
        .smoothChange(eaten)
    }
}

/// The open screen's right half (DR-8): today's plan and the week; with no plan, "Logged today" and the last 7 days.
struct DayHalf: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var sheet: CheckItem?
    /// Opens a copied recipe.
    let openRecipe: (UUID) -> Void

    var body: some View {
        content
        NewThisWeekSection(open: openRecipe)
    }

    @ViewBuilder private var content: some View {
        if model.planOn, model.hasWeekPlan || !model.rows(on: model.today).isEmpty {
            TodayPlan()
            week
        } else {
            Text(ScreenLines.todaysPlan).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            StateLine(text: ScreenLines.noPlan)
            logged
            Text("Last 7 days").textRole(.sectionTitle).foregroundStyle(Palette.ink)
            RowList(items: model.lastSevenDays) { day in
                NavigationLink(value: day) { DayRow(day: day) }
            }
        }
    }

    /// DR-8, mockup panel 3: each day's bar shows how close it is to its targets. A tap opens the day.
    private var week: some View {
        let days = model.planDays
        let report = model.weekReport(days)
        return VStack(alignment: .leading, spacing: 8) {
            AdaptiveStack(spacing: 8) {
                Text(Words.weekName(model.planWeek, today: model.today))
                    .textRole(.sectionTitle).foregroundStyle(Palette.ink)
                if !textSize.isAccessibilitySize { Spacer(minLength: 0) }
                if let week = report?.week, !week.targets.isEmpty {
                    Text(Words.meets(week)).textRole(.detail).foregroundStyle(.quiet).onPage()
                }
            }
            if textSize.isAccessibilitySize {
                RowList(items: days) { day in
                    NavigationLink(value: day) { WeekDayRow(day: day, report: report?.days[day]) }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        NavigationLink(value: day) { DayBar(day: day, share: report?.days[day]?.closeness) }
                            .buttonStyle(.plain)
                    }
                }
                .surface(padding: 10)
            }
        }
    }

    @ViewBuilder private var logged: some View {
        Text("Logged today").textRole(.sectionTitle).foregroundStyle(Palette.ink)
        let eaten = model.todayEntries
        if eaten.isEmpty {
            StateLine(text: ScreenLines.nothingLogged)
        } else {
            RowList(items: eaten) { entry in
                Button {
                    sheet = .edit(entry)
                } label: {
                    HStack(spacing: 12) {
                        FoodThumb(name: entry.name)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).textRole(.headline).foregroundStyle(Palette.ink)
                            Text(entry.eatenAt.formatted(.dateTime.hour().minute()) + " · " + Words.grams(entry.grams))
                                .textRole(.detail).foregroundStyle(.quiet)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "checkmark").foregroundStyle(Palette.fibre)
                    }
                    .frame(minHeight: 56)
                    .contentShape(.rect)
                }
            }
        }
    }
}

/// One day of the open screen's week (mockup panel 3): its name, a bar filled from the bottom, and its percent. A day
/// with nothing logged or planned shows a dash (DR-9).
struct DayBar: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay
    let share: Double?

    var body: some View {
        let isToday = day == model.today
        let name = day.start(calendar: model.calendar)
            .formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_GB")))
        VStack(spacing: 4) {
            Text(name).textRole(.small).fontWeight(.semibold)
                .foregroundStyle(isToday ? Palette.action : Palette.ink)
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    Capsule().fill(Palette.action.opacity(0.15))
                    Capsule().fill(Palette.action).frame(height: proxy.size.height * (shown ?? 0))
                }
            }
            .frame(width: 18, height: 56)
            Text(shown.map(Words.percent) ?? "–").textRole(.small).foregroundStyle(.quiet)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .smoothChange(shown)
        .accessibilityElement(children: .combine)
    }

    private var shown: Double? {
        let entries = model.entries(on: day)
        let used = day < model.today ? LogQueries.isLoggedDay(day, entries: entries)
            : !(entries.isEmpty && model.rows(on: day).isEmpty)
        return used ? share : nil
    }
}
