import EZFeedRules
import SwiftUI

/// Eat (DR-31): the tab the app opens on. One question, "What do I eat now?", and one answer: the plan's meal for this
/// time of day, or the N7 idea when nothing is planned. Closed: the card, then "Log food" pinned at the bottom. Open:
/// the card on the left, today on the right. Laptop pose: the food above the fold, its buttons below it (DR-21 B).
struct EatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheet: EatSheet?

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let shape = DuoShape.of(proxy)
                layout(shape)
                    .smoothChange(shape)
            }
            .dayPage(allDay: true, topFood: true)
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .logFood: LogFoodSheet(sheet: $sheet)
            case .somethingElse: SomethingElseSheet(sheet: $sheet)
            case .typeIt: TypeItView()
            case .scan: ScanView()
            case .fridge: FridgeView()
            case .weight: WeightSheet()
            case .edit(let entry): CheckAndLogSheet(item: .edit(entry))
            }
        }
        .sensoryFeedback(.success, trigger: model.banner?.text) { _, new in new?.hasPrefix("Logged") == true }
    }

    @ViewBuilder private func layout(_ shape: DuoShape) -> some View {
        switch shape {
        case .closed:
            PageColumn {
                title
                notes
                EatCard(sheet: $sheet)
                PlanTasks()
            }
            .safeAreaInset(edge: .bottom) { bottom }
        case .open:
            ArrangementView {
                PageColumn {
                    title
                    notes
                    EatCard(sheet: $sheet)
                    PlanTasks()
                }
                .safeAreaInset(edge: .bottom) { bottom }
            } secondary: {
                PageColumn {
                    Text(ScreenLines.today).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 8)
                    DayNumbers(linksToVitamins: false)
                    EatenList()
                }
            }
            .arrangementViewStyle(.split.axes(.horizontal))
        case .laptop(let fold):
            VStack(spacing: 0) {
                // The status bar is above this half, so it needs less space at the top.
                PageColumn(top: 8) {
                    title
                    EatCard(part: .food, sheet: $sheet)
                }
                .frame(height: max(0, fold.minY))
                Color.clear.frame(height: fold.height).allowsHitTesting(false)
                PageColumn(top: 16) {
                    notes
                    EatCard(part: .buttons, sheet: $sheet)
                    PlanTasks()
                }
                .safeAreaInset(edge: .bottom) { bottom }
            }
        }
    }

    private var title: some View { PageTitle(title: ScreenLines.eatNow, line: Words.slot(model.eatSlot)) }

    /// A needed weight (CEO-6) and the expiry line (E27).
    @ViewBuilder private var notes: some View {
        if model.needsWeight, model.targets != nil {
            Button { sheet = .weight } label: { Label(ScreenLines.weightNeeded, systemImage: "scalemass") }
                .buttonStyle(CapsuleButtonStyle())
        }
        if let line = model.expiryLine {
            Label(line, systemImage: "clock.badge.exclamationmark").textRole(.detail).foregroundStyle(Palette.ink).onPage()
        }
    }

    /// The Logged bar (DR-7), then "Log food", where the thumb is.
    private var bottom: some View {
        VStack(spacing: 10) {
            BannerBar { sheet = .edit($0) }
            Button { sheet = .logFood } label: { Label(ScreenLines.logFood, systemImage: "plus") }
                .buttonStyle(OutlinedButtonStyle())
                .labelStyle(RoomyLabelStyle())
                .pinnedBand()  // DR-42: the corner's food lies above the band
        }
        .pinnedBottom()
        .smoothChange(model.banner)
    }
}

/// What Eat can open, one at a time.
enum EatSheet: Identifiable {
    case logFood, somethingElse, typeIt, scan, fridge, weight
    case edit(LogEntry)

    var id: String {
        switch self {
        case .logFood: "logFood"
        case .somethingElse: "somethingElse"
        case .typeIt: "typeIt"
        case .scan: "scan"
        case .fridge: "fridge"
        case .weight: "weight"
        case .edit(let entry): "edit-\(entry.id)"
        }
    }
}

/// The Logged bar while there is something to say (DR-7). `edit`: opens the entry for "Change amount".
struct BannerBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var edit: ((LogEntry) -> Void)?

    var body: some View {
        if let banner = model.banner {
            LoggedBar(text: banner.text, undo: model.bannerUndo, changeAmount: change(banner))
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func change(_ banner: AppModel.Banner) -> (() -> Void)? {
        guard let edit, let id = banner.changeID else { return nil }
        return {
            guard let entry = model.entry(id) else { return }
            model.banner = nil
            edit(entry)
        }
    }
}

/// The one card on Eat (DR-31, shared part 1; N7, E1, E33, E34, DR-11, DR-26): one wide picture, the food, what it gives,
/// then
/// "Ate it" and "Something else".
struct EatCard: View {
    /// Laptop pose: the food reads above the fold, its buttons sit below it.
    enum Part { case whole, food, buttons }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var part = Part.whole
    @Binding var sheet: EatSheet?

    var body: some View {
        let answer = self.answer
        Group {
            switch part {
            case .whole:
                VStack(spacing: 0) {
                    picture(answer, height: 150)
                    VStack(spacing: 22) {
                        food(answer)
                        buttons(answer)
                    }
                    .padding(20)
                }
                .clipShape(.rect(cornerRadius: 22))
                .surface(padding: 0)
            case .food:
                // Laptop pose: the top half is short.
                VStack(spacing: 0) {
                    picture(answer, height: 96)
                    food(answer).padding(20)
                }
                .clipShape(.rect(cornerRadius: 22))
                .surface(padding: 0)
            case .buttons:
                buttons(answer)
            }
        }
        .smoothChange(answer.title)
    }

    // MARK: What it says

    private struct Pictured { let name: String, food: FoodRef, group: String }

    /// The one picture across the top of the card: a recipe's own photo when the meal has one.
    @ViewBuilder private func picture(_ answer: Answer, height: CGFloat) -> some View {
        if let picture = answer.picture {
            let photo: UIImage? = if case .recipe(let id) = picture.food,
                                     let data = model.recipes.first(where: { $0.id == id })?.photo {
                PhotoTiles.image(id, data: data, pixels: 1200)
            } else { nil }
            WidePicture(photo: photo, name: picture.name, group: picture.group, height: height)
                .id(picture.food)
                .transition(.opacity)
        }
    }

    private struct Answer {
        var picture: Pictured?
        var title: String
        var lines: [String] = []
        /// Targets off: where the NHS says more.
        var advice: URL?
        /// "Ate it" or "Cooked it", and what the tap does.
        var main: (words: String, action: () -> Void)?
        /// "Something else"; before there are ideas, the fridge photo itself.
        var other: (words: String, sheet: EatSheet)?
    }

    private var answer: Answer {
        if let off = model.targetsOff { return Answer(title: Words.targetsOff(off), advice: Words.nhsAdvice(off)) }
        let planned = model.plannedNow
        return planned.isEmpty ? idea(model.card.state) : meal(planned)
    }

    private static let other = (ScreenLines.somethingElse, EatSheet.somethingElse)

    /// The plan's meal, all its foods as one. A dish is cooked before it is eaten (E1).
    private func meal(_ rows: [PlanRow]) -> Answer {
        let main = rows[0]
        var lines = [rows.count == 1 ? Words.restOfName(main.name)
            : Words.with(model.amount(main.grams, of: main.food),
                         rows.dropFirst().map { ($0.name, model.amount($0.grams, of: $0.food)) }),
                     Words.portionFrom(model.source(main))]
        lines.append(Words.gives(amount: rows.count == 1 ? model.amount(main.grams, of: main.food) : nil,
                                 kcal: model.nutrient(.energyKcal, in: rows),
                                 protein: model.nutrient(.proteinG, in: rows)))
        let cook = model.toCook(rows)
        // A dish with its own photo gives the picture, else the meal's main food.
        let shown = rows.first { row in
            if case .recipe(let id) = row.food { model.recipes.first { $0.id == id }?.photo != nil } else { false }
        } ?? main
        return Answer(
            picture: Pictured(name: shown.name, food: shown.food, group: model.savedFood(for: shown.food)?.food.group ?? ""),
            title: Words.short(main.name), lines: lines.compactMap { $0 },
            main: cook.map { row in (ScreenLines.cookedIt, { model.cooked(row, at: model.now) }) }
                ?? ("Ate it", { model.eat(rows) }),
            other: Self.other)
    }

    /// N7's answer, when nothing is planned for now.
    private func idea(_ state: NowCard.State) -> Answer {
        let goal = model.targets?.goal ?? .eatBetter
        switch state {
        case .suggest(let list):
            guard let pick = list.first else { return Answer(title: ScreenLines.nothingFits, other: Self.other) }
            return offer(pick, title: Words.short(pick.food.name), line: Words.restOfName(pick.food.name))
        case .onTrack(let ifHungry):
            return offer(ifHungry, title: ScreenLines.onTrack,
                         line: ifHungry.map { "\(ScreenLines.ifHungry) \(Words.few($0.food.name).lowercased())" })
        case .limitReached(let kind, let pick):
            return offer(pick, title: Words.limitReached(kind, goal: goal), line: pick.map { Words.short($0.food.name) })
        case .caloriesDone(let pick):
            return offer(pick, title: Words.limitReached(.energy, goal: goal), line: pick.map { Words.short($0.food.name) })
        case .addFoods:
            return Answer(title: ScreenLines.addFoods,
                          lines: ["\(model.myFoods.count) of \(AppModel.ownFoodsForIdeas) foods"],
                          other: (ScreenLines.fridgeIdeas, .fridge))
        case .off:
            return Answer(title: ScreenLines.nothingFits)
        }
    }

    private func offer(_ pick: NowCandidate?, title: String, line: String?) -> Answer {
        guard let pick else { return Answer(title: title, other: Self.other) }
        return Answer(picture: Pictured(name: pick.food.name, food: pick.food.id, group: pick.food.group), title: title,
                      lines: [line, model.gives(pick)].compactMap { $0 },
                      main: ("Ate it", { model.log(pick.food, grams: pick.grams, via: "card") }), other: Self.other)
    }

    // MARK: How it looks

    private func food(_ answer: Answer) -> some View {
        VStack(spacing: 6) {
            Text(answer.title).textRole(.foodName).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(answer.lines, id: \.self) { line in
                Text(line).textRole(.detail).foregroundStyle(.quiet)
            }
            if let advice = answer.advice {
                Link("NHS advice", destination: advice).textRole(.detail).fontWeight(.semibold)
                    .foregroundStyle(Palette.link)
                    .frame(minHeight: 44)
            }
            notRead
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .id(answer.title + answer.lines.joined())
        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                          removal: .opacity))
    }

    /// E30: today's typed meals are not in the totals yet.
    @ViewBuilder private var notRead: some View {
        let count = model.card.mealsNotRead
        if count > 0 {
            Text(Words.mealsNotRead(count, allRead: model.waitingMeals(on: model.today).allSatisfy(\.isRead)))
                .textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink)
        }
    }

    @ViewBuilder private func buttons(_ answer: Answer) -> some View {
        if answer.main != nil || answer.other != nil {
            VStack(spacing: 10) {
                if let main = answer.main {
                    Button(main.words, action: main.action).buttonStyle(FilledButtonStyle())
                }
                if let other = answer.other {
                    Button(other.words) { sheet = other.sheet }.buttonStyle(OutlinedButtonStyle())
                }
            }
        }
    }
}

/// "Log food" (DR-31): type it or scan it, the same meal as last time (CEO-4), or a food from the last 7 days with one
/// tap. The sheet stays open after a "+", so a meal of three foods is three taps; its own bar has Undo.
/// DR-40 (R19): the search box is here too. Its results take the place of the tiles and "Recent"; a tap opens Check
/// and log, as in "Type it". The phone's own search, no AI.
struct LogFoodSheet: View {
    @Environment(AppModel.self) private var model
    @Binding var sheet: EatSheet?
    @State private var text = ""
    @State private var checking: Food?
    @FocusState private var searching: Bool

    var body: some View {
        PageColumn(top: 20) {
            SheetTitle(text: ScreenLines.logFood)
            SearchBox(text: $text, prompt: ScreenLines.searchFoods, searching: $searching)
            if text.trimmingCharacters(in: .whitespaces).isEmpty { quick } else { results }
        }
        .safeAreaInset(edge: .bottom) {
            if model.banner != nil { BannerBar { sheet = .edit($0) }.pinnedBottom() }
        }
        .smoothChange(model.banner)
        .dayPage()
        .presentationDetents([.fraction(0.84), .large])
        .halfSheet()
        .sheet(item: $checking) { CheckAndLogSheet(item: .new($0)) }
        // A logged food gives the tiles and "Recent" back, for the next one.
        .onChange(of: model.banner?.text) { _, new in
            if new?.hasPrefix("Logged") == true { text = "" }
        }
    }

    @ViewBuilder private var results: some View {
        let found = model.search(text)
        if found.isEmpty {
            StateLine(text: ScreenLines.noResults)
        } else {
            RowList(items: found) { food in
                Button {
                    searching = false
                    checking = food
                } label: {
                    FoodRow(food: food, saved: model.savedFood(for: food.id) != nil, chevron: true)
                }
            }
        }
    }

    @ViewBuilder private var quick: some View {
        let same = model.sameAsYesterday
        let recent = model.recent
        Group {
            AdaptiveStack(spacing: 12) {
                Button("Type it", systemImage: "keyboard") { sheet = .typeIt }
                    .buttonStyle(BigTileStyle(colour: TileColour.type))
                Button("Scan", systemImage: "barcode.viewfinder") { sheet = .scan }
                    .buttonStyle(BigTileStyle(colour: TileColour.scan))
            }
            if !same.isEmpty {
                Button {
                    sheet = nil
                    model.logAgain(same, via: "sameAsYesterday")
                } label: {
                    Label("Same as yesterday's \(Words.meal(model.currentMeal))", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(FilledButtonStyle())
                .labelStyle(RoomyLabelStyle())
            }
            if !recent.isEmpty {
                Text("Recent").textRole(.sectionTitle).foregroundStyle(Palette.ink)
                RowList(items: recent) { entry in
                    Button { model.logAgain([entry], via: "recent") } label: {
                        FoodLine(name: Words.short(entry.name), food: entry.food, group: entry.group,
                                 detail: model.amount(entry.grams, of: entry.food)) {
                            Image(systemName: "plus").textRole(.headline).foregroundStyle(Palette.link)
                        }
                    }
                }
            }
        }
    }
}

/// "Something else" (DR-31): other ideas that fit now, then what is in the fridge (Part 7).
struct SomethingElseSheet: View {
    @Environment(AppModel.self) private var model
    @Binding var sheet: EatSheet?

    var body: some View {
        let ideas = model.otherIdeas
        PageColumn(top: 20) {
            SheetTitle(text: ScreenLines.somethingElse)
            if ideas.isEmpty {
                StateLine(text: ScreenLines.nothingToSwap)
            } else {
                RowList(items: ideas.map(Idea.init)) { idea in
                    let food = idea.pick.food
                    let kcal = food.per100g.forGrams(idea.pick.grams)[.energyKcal]
                    FoodLine(name: Words.short(food.name), food: food.id, group: food.group,
                             detail: Words.gives(amount: model.amount(idea.pick.grams, of: food.id), kcal: kcal, protein: nil)) {
                        Button("Ate it") {
                            sheet = nil
                            model.log(food, grams: idea.pick.grams, via: "card")
                        }
                        .buttonStyle(CapsuleButtonStyle())
                        .fixedSize()
                        .accessibilityLabel("Ate it: \(Words.short(food.name))")
                    }
                }
            }
            Button(ScreenLines.fridgeIdeas, systemImage: "camera.fill") { sheet = .fridge }
                .buttonStyle(BigTileStyle(colour: TileColour.fridge))
        }
        .dayPage()
        .presentationDetents([.fraction(0.7), .large])
        .halfSheet()
    }

    private struct Idea: Identifiable {
        let pick: NowCandidate
        var id: FoodRef { pick.food.id }
    }
}

/// The big buttons' colours; white words on each are at least 4.5 to 1.
enum TileColour {
    static let type = Color(hex: 0x6B4DE6)
    static let scan = Color(hex: 0x0A7D85)
    static let fridge = Color(hex: 0xC2347E)
}

/// One food in a list (DR-31, shared part 4): its picture, its name, one quiet line, and what stands at the end.
struct FoodLine<End: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let name: String
    var food: FoodRef?
    var group = ""
    let detail: String
    @ViewBuilder var end: () -> End

    var body: some View {
        AdaptiveStack(spacing: 12) {
            HStack(spacing: 12) {
                FoodThumb(name: name, food: food, group: group)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).textRole(.headline).foregroundStyle(Palette.ink)
                        .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    Text(detail).textRole(.detail).foregroundStyle(.quiet)
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            end()
        }
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .contentShape(.rect)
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
