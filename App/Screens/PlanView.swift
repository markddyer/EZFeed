import EZFeedRules
import SwiftUI

/// What opens from Plan's "…" button.
enum PlanRoute: Hashable {
    case weekTargets, lastWeek
    case nutrients(FoodDay)
}

/// Plan (DR-3, DR-10, DR-31): "What is coming?" The week as seven circles, then one day's meals. Open: the chosen day on
/// the left, the next day on the right.
struct PlanView: View {
    @Environment(AppModel.self) private var model
    @State private var chosen: FoodDay?
    @State private var path = NavigationPath()

    /// The chosen day; first today, or Monday when the plan is next week's.
    private var shown: FoodDay {
        chosen.flatMap { model.planDays.contains($0) ? $0 : nil } ?? max(model.today, model.planWeek)
    }

    /// No plan for this day: "No plan yet." above says it all.
    private var nothingYet: Bool {
        model.planOn && !model.hasWeekPlan && shown >= model.today && model.rows(on: shown).isEmpty
    }

    var body: some View {
        NavigationStack(path: $path) {
            TabPage { _ in
                PageTitle(title: ScreenLines.plan,
                          line: Words.planWeek(model.planWeek, today: model.today, calendar: model.calendar))
                DayCircles(chosen: $chosen, shown: shown)
                if model.planOn {
                    if model.plan.isPlanning { planning } else if !model.hasWeekPlan { makePlan }
                    if !model.planLines.isEmpty { VStack(alignment: .leading, spacing: 8) { PlanLines() } }
                }
                if !nothingYet { PlanDayMeals(day: shown) }
            } second: {
                Group {
                    if nothingYet {
                        EmptyView()
                    } else if let next = model.planDays.first(where: { $0 > shown }) {
                        PlanDayMeals(day: next)
                    } else {
                        WeekTargets(titled: true)
                    }
                }
                .padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                if model.banner != nil { BannerBar().pinnedBottom() }
            }
            .smoothChange(model.banner)
            .smoothChange(shown)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { more }
            }
            .navigationDestination(for: PlanRoute.self) { route in
                switch route {
                case .weekTargets: SubPage(title: ScreenLines.weekTargets) { WeekTargets() }
                case .nutrients(let day):
                    SubPage(title: ScreenLines.dayNutrients, line: Words.weekday(day, calendar: model.calendar)) {
                        NutrientsCard(day: day, withPlan: true)
                    }
                case .lastWeek:
                    SubPage(title: ScreenLines.lastWeek) {
                        RowList(items: lastWeek) { day in NavigationLink(value: day) { DayRow(day: day) } }
                    }
                }
            }
            .navigationDestination(for: FoodDay.self) { LoggedDayView(day: $0) }
        }
    }

    /// DR-13: days before this week still open their own list.
    private var lastWeek: [FoodDay] { model.lastSevenDays.filter { $0 < model.planDays[0] } }

    private var more: some View {
        Menu("More", systemImage: "ellipsis") {
            if model.planOn, model.hasWeekPlan, !model.plan.isPlanning {
                Button(model.planNotes.contains { $0.kind == .bestSoFar } ? ScreenLines.tryAgain : ScreenLines.newPlan,
                       systemImage: "arrow.triangle.2.circlepath") { makeWeek() }
            }
            if model.planOn {
                Button(ScreenLines.weekTargets, systemImage: "target") { path.append(PlanRoute.weekTargets) }
                Button(ScreenLines.dayNutrients, systemImage: "chart.bar.fill") { path.append(PlanRoute.nutrients(shown)) }
            }
            if !lastWeek.isEmpty {
                Button(ScreenLines.lastWeek, systemImage: "clock.arrow.circlepath") { path.append(PlanRoute.lastWeek) }
            }
        }
    }

    private func makeWeek() { Task { await model.makeWeekPlan(by: .owner) } }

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
            StateLine(text: "\(ScreenLines.addFoods) \(model.myFoods.count) of \(AppModel.ownFoodsForIdeas)")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                StateLine(text: ScreenLines.noPlan)
                Button(ScreenLines.makePlan) { makeWeek() }.buttonStyle(FilledButtonStyle())
            }
        }
    }
}

/// How the week meets its targets (DR-3, N15, N16, E58): every target with its share, then what would help.
struct WeekTargets: View {
    @Environment(AppModel.self) private var model
    /// Beside the last day on the open Plan it needs its own title.
    var titled = false

    var body: some View {
        let week = model.weekReport(model.planDays)?.week
        VStack(alignment: .leading, spacing: PageTitle.groupSpace) {
            if titled { Text(ScreenLines.weekTargets).textRole(.sectionTitle).foregroundStyle(Palette.ink) }
            if let week, !week.targets.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text(Words.meets(week)).textRole(.headline).foregroundStyle(Palette.ink)
                    ForEach(week.targets, id: \.nutrient) { target in
                        ShareBar(name: Words.name(target.nutrient), share: target.share,
                                 amount: Words.percent(target.share),
                                 colour: target.isMet ? Palette.fibre : Palette.calories)
                    }
                    if week.targets.contains(where: \.someMissing) {
                        Text(ScreenLines.someMissing).textRole(.small).foregroundStyle(.quiet)
                    }
                }
                .surface()
            } else {
                StateLine(text: ScreenLines.noPlan)
            }
            if let fish = model.oilyFishWeek {
                let line = Words.oilyFishWeek(fish.portions, aim: fish.aim, limit: fish.limit)
                // N16 and N3: over the limit warns; under the aim is only shown, never nagged.
                if fish.portions > fish.limit { WarningLine(text: line) } else { StateLine(text: line, symbol: "fish") }
            }
            ForEach(Array(model.planNotes.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 10) {
                    Text(Words.planNote(note)).textRole(.headline).foregroundStyle(Palette.ink)
                    if case .tooFewFoods = note.kind { helpful(note) }
                }
                .surface()
            }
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
}

/// A name, a bar and an amount in one line; stacked at the accessibility text sizes (DR-22).
struct ShareBar: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let name: String
    let share: Double
    let amount: String
    let colour: Color
    /// The room for the longest amount, so all bars of a card end at the same place.
    var amountWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    var body: some View {
        AdaptiveStack(spacing: textSize.isAccessibilitySize ? 4 : 10) {
            Text(name).textRole(.detail).foregroundStyle(Palette.ink)
                .frame(width: textSize.isAccessibilitySize ? nil : 98, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.track)
                    Capsule().fill(colour).frame(width: proxy.size.width * min(1, max(0, share)))
                }
            }
            .frame(height: 8)
            Text(amount)
                .textRole(.small)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: true)
                .frame(minWidth: textSize.isAccessibilitySize ? nil : amountWidth * scale, alignment: .trailing)
        }
        .smoothChange(share)
        .accessibilityElement(children: .combine)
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
