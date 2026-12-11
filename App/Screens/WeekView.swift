import EZFeedRules
import SwiftUI

/// The Week tab (DR-3, DR-10; approved mockup panel 6): how the week's plan meets the targets, the shopping list, and
/// Monday to Sunday. Open screen: the days on the left half, the chosen day on the right half.
struct WeekView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var chosen: FoodDay?

    struct ShoppingRoute: Hashable {}

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let shape = TodayView.shape(size: proxy.size, fold: proxy.reservedRegions(kind: .division).first?.frame)
                Group {
                    if shape == .open {
                        ArrangementView {
                            column { week(open: true) }
                        } secondary: {
                            column { chosenDay }
                        }
                        .arrangementViewStyle(.split.axes(.horizontal))
                    } else {
                        column { week(open: false) }
                    }
                }
                .smoothChange(shape)
            }
            .dayPage()
            .navigationDestination(for: FoodDay.self) { day in
                if day < model.today { LoggedDayView(day: day) } else { PlanDayView(day: day) }
            }
            .navigationDestination(for: LoggedRoute.self) { LoggedDayView(day: $0.day) }
            .navigationDestination(for: ShoppingRoute.self) { _ in ShoppingListView() }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    private func column<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PageTitle.groupSpace, content: content)
                .padding(.horizontal, 16)
                .padding(.top, PageTitle.topSpace)
                .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: The week

    @ViewBuilder private func week(open: Bool) -> some View {
        let days = model.planDays
        let report = model.weekReport(days)
        let planned = model.hasWeekPlan
        PageTitle(title: "Week", lines: [Words.week(model.planWeek, today: model.today, calendar: model.calendar)]
            + (planned || !model.planOn ? [] : [ScreenLines.noPlan]))
        if planned, let week = report?.week, !week.targets.isEmpty { summary(week) }
        if let fish = model.oilyFishWeek {
            let line = Words.oilyFishWeek(fish.portions, aim: fish.aim, limit: fish.limit)
            // N16 and N3: over the limit warns; under the aim is only shown, never nagged.
            if fish.portions > fish.limit { WarningLine(text: line) } else { StateLine(text: line, symbol: "fish") }
        }
        if model.planOn {
            if model.plan.isPlanning { planning } else if !planned { makePlan }
            if planned { shoppingButton }
            if !model.planLines.isEmpty { VStack(alignment: .leading, spacing: 8) { PlanLines() } }
        }
        RowList(items: days) { day in
            if open {
                Button { chosen = day } label: { row(day, report, chosen: day == shown) }
            } else {
                NavigationLink(value: day) { row(day, report, chosen: false) }
            }
        }
        if planned, let week = report?.week { notes(week) }
        lastWeek(before: days[0])
    }

    private func row(_ day: FoodDay, _ report: (week: PlanReport, days: [FoodDay: PlanReport])?, chosen: Bool)
        -> some View {
        WeekDayRow(day: day, report: report?.days[day], chosen: chosen)
    }

    /// "Meets 7 of 9 targets", then "Low: iron, folate".
    private func summary(_ week: PlanReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Words.meets(week)).textRole(.headline).foregroundStyle(Palette.ink)
            if let low = Words.lowInPlan(week) {
                Text(low).textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink)
            }
        }
        .onPage()
    }

    /// DR-10: the old plan stays below while a new one is made.
    private var planning: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(ScreenLines.planning).textRole(.body).foregroundStyle(.quiet)
        }
    }

    /// DR-10 and DR-11: from 10 of the owner's own foods.
    @ViewBuilder private var makePlan: some View {
        if model.myFoods.count < AppModel.ownFoodsForIdeas {
            StateLine(text: ScreenLines.addFoods)
            Text("\(model.myFoods.count) of \(AppModel.ownFoodsForIdeas) foods")
                .textRole(.detail).foregroundStyle(.quiet)
        } else {
            Button(ScreenLines.makePlan) { Task { await model.makeWeekPlan(by: .owner) } }
                .buttonStyle(FilledButtonStyle())
        }
    }

    private var shoppingButton: some View {
        NavigationLink(value: ShoppingRoute()) {
            Label(Words.shoppingList(model.shopping.toBuy.count), systemImage: "cart")
        }
        .buttonStyle(OutlinedButtonStyle())
        .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)  // mockup panel 6: as wide as its words
    }

    // MARK: Under the plan (N15, E58)

    @ViewBuilder private func notes(_ week: PlanReport) -> some View {
        let notes = model.planNotes
        if !notes.isEmpty || !week.low.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                    Text(Words.planNote(note)).textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink)
                    if case .tooFewFoods = note.kind { helpful(note) }
                }
                ForEach(week.low, id: \.nutrient) { target in
                    Text(Words.underTarget(target)).textRole(.detail).foregroundStyle(.quiet)
                }
            }
        }
        if !model.plan.isPlanning {
            Button(notes.contains { $0.kind == .bestSoFar } ? ScreenLines.tryAgain : ScreenLines.newPlan) {
                Task { await model.makeWeekPlan(by: .owner) }
            }
            .buttonStyle(OutlinedButtonStyle())
        }
    }

    /// N15: up to 5 no-preparation foods that would help. A tap adds one to My foods, for the next plan.
    @ViewBuilder private func helpful(_ note: PlanNote) -> some View {
        let foods = model.helpfulFoods(note)
        if !foods.isEmpty {
            Text(ScreenLines.wouldHelp).textRole(.detail).foregroundStyle(.quiet)
            FlowChips {
                ForEach(foods) { food in
                    Button {
                        model.saveToMyFoods(food, portionGrams: food.portionGrams)
                    } label: {
                        Label(Words.few(food.name), systemImage: "plus")
                    }
                    .buttonStyle(CapsuleButtonStyle())
                }
            }
        }
    }

    /// DR-13: days before this week still open their own list.
    @ViewBuilder private func lastWeek(before monday: FoodDay) -> some View {
        let days = model.lastSevenDays.filter { $0 < monday }
        if !days.isEmpty {
            Text(ScreenLines.lastWeek).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            RowList(items: days) { day in NavigationLink(value: day) { DayRow(day: day) } }
        }
    }

    // MARK: Open screen, right half

    private var shown: FoodDay { chosen.flatMap { model.planDays.contains($0) ? $0 : nil } ?? max(model.today, model.planWeek) }

    @ViewBuilder private var chosenDay: some View {
        Text(PlanDayContent.title(shown, model)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
        PlanDayContent(day: shown)
    }
}

/// One past food day: its short name and date, then its energy and item count, or "Not logged" (DR-9, CEO-11).
struct DayRow: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    var body: some View {
        row(day)
    }

    private func row(_ day: FoodDay) -> some View {
        let entries = model.entries(on: day)
        let kcal = entries.compactMap { $0.nutrients[.energyKcal] }.reduce(0, +)
        let isToday = day == model.today
        let logged = isToday || LogQueries.isLoggedDay(day, entries: entries)
        return HStack(spacing: 12) {
            DayLabel(day: day)
            Text(logged ? "\(Words.number(kcal)) kcal · \(entries.count) items" : "Not logged")
                .textRole(.body)
                .foregroundStyle(.quiet(when: !logged, else: Palette.ink))
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.quiet)
        }
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}
