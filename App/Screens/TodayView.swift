import EZFeedRules
import SwiftUI

/// Today (DR-1, DR-8, DR-21). Closed: one column, the greeting, the numbers line, the "What do I eat now?" card,
/// Recent, the eaten line, and Type it pinned at the bottom (DR-6). Open flat or book: "now" on the left half and the
/// day on the right half, split round the fold by `ArrangementView`. Laptop (fold across): things to read above the
/// fold, things to tap below it (the owner's choice B).
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dayColours) private var dayColours
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typeIt = false
    @State private var scan = false
    @State private var sheet: CheckItem?
    @State private var weightSheet = false
    @State private var mealSheet: MealSheet.Route?
    /// A weekly idea just copied, or copied before (DR-8).
    @State private var recipe: RecipeRoute?

    enum Shape: Equatable { case closed, open, laptop(CGRect) }

    /// Wide enough for two halves: the open inner screen (951 pt), not the closed one (466 pt) or side by side.
    static let twoHalvesWidth: CGFloat = 700

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let shape = Self.shape(size: proxy.size,
                                       fold: proxy.reservedRegions(kind: .division).first?.frame)
                layout(shape)
                    .smoothChange(shape)
            }
            .background {
                GlowBackground(allDay: true).ignoresSafeArea()
            }
            .navigationDestination(for: FoodDay.self) { day in
                // Today's own line opens what was logged (DR-13); a coming day opens its plan (DR-3).
                if day <= model.today { LoggedDayView(day: day) } else { PlanDayView(day: day) }
            }
            .navigationDestination(for: LoggedRoute.self) { LoggedDayView(day: $0.day) }
            .navigationDestination(item: $recipe) { RecipeView(id: $0.id) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $typeIt) { TypeItView() }
        .sheet(isPresented: $scan) { ScanView() }
        .sheet(item: $sheet) { CheckAndLogSheet(item: $0) }
        .sheet(isPresented: $weightSheet) { WeightSheet() }
        .sheet(item: $mealSheet) { MealSheet(id: $0.id) }
        .sensoryFeedback(.success, trigger: model.banner?.text) { _, new in new?.hasPrefix("Logged") == true }
    }

    /// DR-21: the layout follows the window's shape and the fold region, never the hinge angle.
    static func shape(size: CGSize, fold: CGRect?) -> Shape {
        if let fold, fold.width > fold.height { return .laptop(fold) }
        return size.width >= twoHalvesWidth ? .open : .closed
    }

    @ViewBuilder private func layout(_ shape: Shape) -> some View {
        switch shape {
        case .closed:
            column {
                greeting()
                notes
                if let status = model.status { NumbersLine(status: status, targetsOn: model.targets != nil) }
                NowCardView(part: .whole)
                typedMeals
                recent
                TodayPlan()
            }
            .safeAreaInset(edge: .bottom) { bottom }
        case .open:
            ArrangementView {
                column {
                    greeting()
                    notes
                    if let status = model.status { RingsRow(status: status, targetsOn: model.targets != nil) }
                    NowCardView(part: .whole, fridgeInRow: true)
                    typedMeals
                    recent
                    NutrientsTodayCard(day: model.today)
                }
                .safeAreaInset(edge: .bottom) { bottom }
            } secondary: {
                column { DayHalf(sheet: $sheet) { recipe = RecipeRoute(id: $0) } }
            }
            .arrangementViewStyle(.split.axes(.horizontal))
        case .laptop(let fold):
            VStack(spacing: 0) {
                // Mockup panel 7: the whole card stays above the fold, so the greeting is one line and "Low today" is
                // beside the rings. The status bar is above this half, so it needs no more space at the top.
                column(top: 4) {
                    greeting(oneLine: true)
                    if let status = model.status {
                        RingsRow(status: status, targetsOn: model.targets != nil, linesBeside: true)
                    }
                    NowCardView(part: .answer)
                }
                .frame(height: max(0, fold.minY))
                Color.clear.frame(height: fold.height).allowsHitTesting(false)
                column(top: 8) {
                    notes
                    NowCardView(part: .buttons, fridgeInRow: true)
                    typedMeals
                    recent
                    TodayPlan()
                }
                .safeAreaInset(edge: .bottom) { bottom }
            }
        }
    }

    /// `top`: the page's top space; the half below the fold (laptop pose) starts close under the fold.
    private func column<Content: View>(top: CGFloat = PageTitle.topSpace,
                                       @ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PageTitle.groupSpace, content: content)
                .padding(.horizontal, 16)
                .padding(.top, top)
                .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Parts

    /// "Today", then "Good afternoon · Tuesday 8 December" and "2 of 3 eating times" (DR-1, DR-12; big title: owner,
    /// 9 Dec 2026, option A).
    private func greeting(oneLine: Bool = false) -> some View {
        let lines = [Words.greeting(at: model.now, calendar: model.calendar),
                     Words.eatingTimes(model.todayTotals.eatingTimes)]
        return PageTitle(title: "Today", lines: oneLine ? [lines.joined(separator: " · ")] : lines)
    }

    /// Targets off (DR-26), a needed weight (CEO-6), backup off (DR-10) and the expiry line (E27).
    @ViewBuilder private var notes: some View {
        if let off = model.targetsOff {
            HStack(spacing: 8) {
                Text(Words.targetsOff(off)).textRole(.detail).foregroundStyle(Palette.ink)
                if let url = Words.nhsAdvice(off) {
                    Link("NHS advice", destination: url).textRole(.detail).fontWeight(.semibold)
                        .foregroundStyle(Palette.action)
                }
            }
        }
        if model.needsWeight, model.targets != nil {
            Button {
                weightSheet = true
            } label: {
                Label(ScreenLines.weightNeeded, systemImage: "scalemass")
                    .textRole(.detail).fontWeight(.semibold)
            }
            .foregroundStyle(Palette.action)
        }
        if let line = model.expiryLine {
            Label(line, systemImage: "clock.badge.exclamationmark").textRole(.detail).foregroundStyle(Palette.ink)
        }
    }

    /// N12: typed meals not logged yet, whatever day they are from, so none is forgotten.
    @ViewBuilder private var typedMeals: some View {
        if !model.waitingMeals.isEmpty {
            RowList(items: model.waitingMeals) { meal in
                Button { mealSheet = .init(id: meal.id) } label: { WaitingMealRow(meal: meal) }
            }
        }
    }

    /// Recent, with "Same as yesterday's [meal]" first (CEO-4). It scrolls sideways; at the accessibility sizes it is
    /// a short list (DR-22).
    @ViewBuilder private var recent: some View {
        let recent = model.recent
        let same = model.sameAsYesterday
        if !recent.isEmpty || !same.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recent").textRole(.sectionTitle).foregroundStyle(Palette.ink)
                if textSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) { chips(recent: Array(recent.prefix(5)), same: same) }
                } else {
                    // To the column's own edges, not further: never under the tab bar or in the fold (D12, DR-8).
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) { chips(recent: recent, same: same) }
                            .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, 16, for: .scrollContent)
                    .padding(.horizontal, -16)
                    .clipped()
                }
            }
        }
    }

    @ViewBuilder private func chips(recent: [LogEntry], same: [LogEntry]) -> some View {
        if !same.isEmpty {
            Button {
                model.logAgain(same, via: "sameAsYesterday")
            } label: {
                Label("Same as yesterday's \(Words.meal(model.currentMeal))", systemImage: "arrow.counterclockwise")
                    .textRole(.detail).fontWeight(.semibold)
                    .foregroundStyle(Palette.onAction)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Palette.action, in: .capsule)
            }
        }
        ForEach(recent) { entry in
            Button {
                model.logAgain([entry], via: "recent")
            } label: {
                HStack(spacing: 8) {
                    FoodThumb(name: entry.name, size: 28)
                    Text(Words.short(entry.name)).textRole(.detail).fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    Text(Words.grams(entry.grams)).textRole(.small).foregroundStyle(dayColours.quiet)
                }
                .padding(.leading, 4).padding(.trailing, 14).padding(.vertical, 4)
                .background(.box, in: .capsule)
                .overlay(Capsule().strokeBorder(Palette.edge, lineWidth: 1))
            }
        }
    }

    /// The Logged bar above the add buttons (DR-7), then "Type it" and "Scan" (DR-6).
    private var bottom: some View {
        VStack(spacing: 10) {
            if let banner = model.banner {
                LoggedBar(text: banner.text, undo: model.bannerUndo, changeAmount: banner.changeID.map { id in
                    {
                        if let entry = model.entry(id) {
                            model.banner = nil
                            sheet = .edit(entry)
                        }
                    }
                })
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: 10) {
                Button {
                    typeIt = true
                } label: {
                    Label("Type it", systemImage: "keyboard")
                }
                .buttonStyle(FilledButtonStyle())
                Button {
                    scan = true
                } label: {
                    Label("Scan", systemImage: "barcode.viewfinder")
                }
                .buttonStyle(FilledButtonStyle())
            }
            .labelStyle(RoomyLabelStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.page)  // rows scroll away under the buttons, not beside and below them
        .smoothChange(model.banner)
    }
}

/// The slim numbers line (DR-1, DR-27): "1,140 / 2,500 kcal", with a thin bar each; "Low today" and the warnings
/// under it (DR-9). Targets off: amounts only (DR-26).
struct NumbersLine: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let status: TodayStatus
    let targetsOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !targetsOn { Text("Eaten today").textRole(.small).foregroundStyle(.quiet) }
            AdaptiveStack(spacing: 16) {
                ForEach(status.numbers, id: \.nutrient) { number in
                    column(number)
                }
                if !targetsOn {
                    column(TodayStatus.Number(nutrient: .saltG, eaten: status.saltEaten, target: nil))
                }
            }
            StatusLines(status: status)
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
                        Capsule().fill(colour.opacity(0.15))
                        Capsule().fill(colour)
                            .frame(width: proxy.size.width * min(1, number.eaten / target))
                    }
                }
                .frame(height: 4)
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

/// "Low today" and the warning lines under the numbers or the rings (DR-1, DR-9).
struct StatusLines: View {
    let status: TodayStatus

    var body: some View {
        if let low = Words.low(status.low) {
            Text("\(Text("Low today:").fontWeight(.semibold)) \(low)").textRole(.detail).foregroundStyle(Palette.ink)
        }
        ForEach(Array(status.warnings.enumerated()), id: \.offset) { _, warning in
            if case .energyReached = warning {
                Label(Words.warning(warning), systemImage: "checkmark.circle")
                    .textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink)
            } else {
                WarningLine(text: Words.warning(warning))
            }
        }
    }
}

/// The "What do I eat now?" card (DESIGN.md shared part 1, DR-2, N7, E33, E34, DR-11).
struct NowCardView: View {
    /// Laptop pose (DR-21 B): the answer reads above the fold, its buttons sit below it.
    enum Part { case whole, answer, buttons }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    var part: Part = .whole
    /// Open and laptop (mockup panels 3 and 7): the fridge photo is beside the card's buttons, not under them.
    var fridgeInRow = false
    @State private var fridge = false

    var body: some View {
        let card = model.card
        // DR-26: targets off pauses the card and the fridge ideas.
        if card.state != .off {
            Group {
                if part == .buttons {
                    VStack(alignment: .leading, spacing: 10) {
                        content(card.state)
                        notRead(card.mealsNotRead)
                        if !fridgeHasRow(card.state) { fridgeLink }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("What do I eat now?", systemImage: "sparkle")
                            .textRole(.small)
                            .foregroundStyle(.quiet)
                        content(card.state)
                        if part == .whole {
                            notRead(card.mealsNotRead)
                            if !fridgeHasRow(card.state) { fridgeLink }
                        }
                    }
                    .surface()
                }
            }
            .sheet(isPresented: $fridge) { FridgeView() }
        }
    }

    /// True when the fridge photo stands in the row of buttons: there are buttons, and room for one more.
    private func fridgeHasRow(_ state: NowCard.State) -> Bool {
        guard fridgeInRow, !textSize.isAccessibilitySize else { return false }
        return switch state {
        case .suggest(let list): !list.isEmpty
        case .onTrack(let offer), .limitReached(_, let offer), .caloriesDone(let offer): offer != nil
        case .addFoods, .off: false
        }
    }

    /// E30: today's typed meals are not in the totals yet.
    @ViewBuilder private func notRead(_ count: Int) -> some View {
        if count > 0 {
            Text(Words.mealsNotRead(count, allRead: model.waitingMeals(on: model.today).allSatisfy(\.isRead)))
                .textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink)
        }
    }

    /// Part 7: a text link under the card's buttons (shared part 1).
    private var fridgeLink: some View {
        Button(ScreenLines.fridgeIdeas, systemImage: "camera") { fridge = true }
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.action)
            .frame(minHeight: 44)
            .contentShape(.rect)
            // The tap area keeps 44 points; the card's own edge gives part of that space.
            .padding(.vertical, -6)
    }

    @ViewBuilder private func content(_ state: NowCard.State) -> some View {
        let goal = model.targets?.goal ?? .eatBetter
        switch state {
        case .suggest(let list) where list.isEmpty:
            answer(ScreenLines.nothingFits, detail: nil, offer: nil, more: false)
        case .suggest(let list):
            let pick = list[model.cardStep % list.count]
            answer(pick.food.name, detail: detail(pick), offer: pick, more: list.count > 1)
        case .onTrack(let ifHungry):
            answer(ScreenLines.onTrack, detail: ifHungry.map { "\(ScreenLines.ifHungry) \($0.food.name)" },
                   offer: ifHungry, more: false)
        case .limitReached(let kind, let offer):
            answer(Words.limitReached(kind, goal: goal), detail: offer.map(\.food.name), offer: offer, more: false)
        case .caloriesDone(let lightest):
            answer(Words.limitReached(.energy, goal: goal), detail: lightest.map(\.food.name), offer: lightest,
                   more: false)
        case .addFoods where part == .buttons:
            EmptyView()
        case .addFoods:
            Text(ScreenLines.addFoods).textRole(.answer).foregroundStyle(Palette.ink)
            // DR-30: no second "Type it" here; the one at the bottom is a thumb away.
            Text("\(model.myFoods.count) of \(AppModel.ownFoodsForIdeas) foods")
                .textRole(.detail).foregroundStyle(.quiet)
                .contentTransition(.numericText())
        case .off:
            EmptyView()
        }
    }

    /// "150 g · 180 kcal · 10 g protein".
    private func detail(_ pick: NowCandidate) -> String {
        let grams = pick.grams
        var parts = [Words.grams(grams)]
        if let kcal = pick.food.per100g[.energyKcal] { parts.append("\(Words.number(kcal * grams / 100)) kcal") }
        if let protein = pick.food.per100g[.proteinG] {
            parts.append("\(Words.number(protein * grams / 100)) g protein")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func answer(_ line: String, detail: String?, offer: NowCandidate?, more: Bool) -> some View {
        if part != .buttons { answerText(line, detail: detail) }
        if part != .answer { buttons(offer: offer, more: more) }
    }

    private func answerText(_ line: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(line).textRole(.answer).foregroundStyle(Palette.ink)
            if let detail { Text(detail).textRole(.detail).foregroundStyle(.quiet) }
        }
        .id(line + (detail ?? ""))
        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                          removal: .opacity))
        .smoothChange(model.cardStep)
    }

    @ViewBuilder private func buttons(offer: NowCandidate?, more: Bool) -> some View {
        if fridgeHasRow(model.card.state) {
            // With bigger text three buttons do not fit: the fridge photo goes under the other two.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    mainButtons(offer: offer, more: more)
                    Button(ScreenLines.fridge, systemImage: "camera") { fridge = true }
                        .buttonStyle(OutlinedButtonStyle())
                        .fixedSize()
                        .accessibilityLabel(ScreenLines.fridgeIdeas)
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) { mainButtons(offer: offer, more: more) }
                    fridgeLink
                }
            }
        } else if offer != nil || more {
            AdaptiveStack(spacing: 8) { mainButtons(offer: offer, more: more) }
        }
    }

    @ViewBuilder private func mainButtons(offer: NowCandidate?, more: Bool) -> some View {
        if let offer {
            Button("Ate it") {
                model.log(offer.food, grams: offer.grams, via: "card")
            }
            .buttonStyle(FilledButtonStyle())
        }
        if more {
            Button("Something else") {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth) { model.cardStep += 1 }
            }
            .buttonStyle(OutlinedButtonStyle())
            // The long name keeps its one line; "Ate it" takes the rest.
            .fixedSize(horizontal: fridgeInRow && part == .whole && !textSize.isAccessibilitySize, vertical: false)
        }
    }
}

/// CEO-6: a typed weight when Health has none recent enough.
struct WeightSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kilograms: Double?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("Weight", value: $kilograms, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad)
                        .textRole(.answer)
                        .fixedSize()
                    Text("kg").textRole(.headline).foregroundStyle(.quiet)
                }
                Spacer()
                Button("Save") {
                    if let kilograms { model.setTypedWeight(kilograms) }
                    dismiss()
                }
                .buttonStyle(FilledButtonStyle())
                .disabled(!(kilograms.map(HealthRanges.weightKg.contains) ?? false))
            }
            .padding(16)
            .dayPage()
            .navigationTitle("Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .halfSheet()
        .onAppear { kilograms = model.ruleProfile?.weightKg }
    }
}
