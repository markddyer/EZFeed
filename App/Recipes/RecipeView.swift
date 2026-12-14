import EZFeedAI
import EZFeedRules
import SwiftUI

/// The way to a recipe's page.
struct RecipeRoute: Hashable {
    let id: UUID
}

/// Opens "Paste a link", empty or with a link to try again.
struct CopyStart: Identifiable {
    let id = UUID()
    let link: String
}

/// A recipe in My recipes (DR-4): photo, name, then hands-on minutes and lazy score, or the check's state.
struct RecipeRow: View {
    let record: RecipeRecord

    var body: some View {
        HStack(spacing: 12) {
            FoodThumb(name: record.name, food: record.ref)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.name.isEmpty ? Words.site(record.link) : record.name)
                    .textRole(.headline)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                Text(detail)
                    .textRole(.detail)
                    .foregroundStyle(.quiet)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(.quiet)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(.rect)
    }

    private var detail: String {
        if record.checkFailed { return ScreenLines.checkFailed }
        switch record.state {
        case .checked:
            var parts: [String] = []
            if record.handsOnMinutes > 0 { parts.append(Words.handsOn(record.handsOnMinutes)) }
            parts.append(Words.lazy(record.lazyScore))
            return parts.joined(separator: " · ")
        case .notChecked: return ScreenLines.notChecked
        case .notRead: return ScreenLines.notRead
        case .noRecipe: return Words.copyProblem(.noRecipe)
        }
    }
}

/// A copied recipe (Screens, "A copied recipe"; approved mockup panel 5). DR-38 (R14, R15): photo, name and source,
/// chips, the check line (DR-25) and any warning about the figures, one line of figures, ingredients with food and
/// grams (N2), method, then the table per serving (N1, E29) and "Log it". Phone open: ingredients on the left, method
/// on the right, one each side of the fold; the photo is a band across the top.
struct RecipeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: UUID

    @State private var showingFixes = false
    @State private var editing: RecipeLine?
    @State private var logging = false
    @State private var confirmDelete = false
    @State private var retrying = false
    @State private var adding = false

    var body: some View {
        Group {
            if let record = model.recipe(id) {
                content(record)
            } else {
                Color.clear
            }
        }
        .dayPage()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ record: RecipeRecord) -> some View {
        GeometryReader { proxy in
            let open = DuoShape.of(proxy) == .open
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let data = record.photo { RecipeBanner(data: data, height: open ? 240 : 200) }
                    header(record)
                    chips(record)
                    checkLine(record)
                    if record.pickUnsure, record.pageRecipes.count > 1 { pagePick(record) }
                    figureWarnings(record)
                    figuresLine(record)
                    if open {
                        // DR-38: one each side of the fold, so the owner reads the method with the amounts beside it.
                        FoldColumns { ingredients(record) } right: { method(record) }
                        FoldColumns {
                            VStack(alignment: .leading, spacing: 16) {
                                figures(record)
                                logIt(record)
                            }
                        } right: {
                            Color.clear.frame(height: 0)
                        }
                    } else {
                        ingredients(record)
                        method(record)
                        figures(record)
                        logIt(record)
                    }
                }
                .padding(16)
            }
            .fadesAtFoot()  // DR-45
            .environment(\.fold, open ? proxy.reservedRegions(kind: .division, options: .includeInactive).first?.frame : nil)
        }
        .safeAreaInset(edge: .bottom) {
            if plannable(record) { planButtons(record) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    if let url = URL(string: record.link) {
                        Link(destination: url) { Label(ScreenLines.openPage, systemImage: "safari") }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .confirmationDialog("Delete this recipe?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                model.deleteRecipe(record)
            }
        }
        .sheet(isPresented: $showingFixes) { RecipeFixesView(id: record.id) }
        .sheet(item: $editing) { RecipeLineSheet(recipeID: record.id, line: $0) }
        .sheet(isPresented: $logging) {
            if let food = model.savedFood(for: record.ref)?.food { CheckAndLogSheet(item: .new(food)) }
        }
    }

    /// The main button, until the recipe can go in the plan.
    @ViewBuilder private func logIt(_ record: RecipeRecord) -> some View {
        if model.savedFood(for: record.ref) != nil {
            if plannable(record) {
                Button("Log it") { logging = true }.buttonStyle(OutlinedButtonStyle())
            } else {
                Button("Log it") { logging = true }.buttonStyle(FilledButtonStyle())
            }
        }
    }

    /// N2, E29: only a checked, complete recipe goes in the plan; DR-26: not while the targets are off.
    private func plannable(_ record: RecipeRecord) -> Bool { model.planOn && model.isUsable(record) }

    /// Mockup panel 5: "Add to this week" and "Cook today", pinned; then the line with the day, and Undo.
    private func planButtons(_ record: RecipeRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PlanLines()
            if let banner = model.banner {
                LoggedBar(text: banner.text, undo: model.bannerUndo, changeAmount: nil)
            }
            AdaptiveStack(spacing: 10) {
                Button(ScreenLines.addToWeek) { add(record, todayOnly: false) }.buttonStyle(FilledButtonStyle())
                Button(ScreenLines.cookToday) { add(record, todayOnly: true) }.buttonStyle(OutlinedButtonStyle())
            }
            .disabled(adding)
            .pinnedBand()  // DR-42: the corner's food lies above them
        }
        .pinnedBottom()  // DR-45: no band behind them
        .smoothChange(model.banner)
    }

    private func add(_ record: RecipeRecord, todayOnly: Bool) {
        adding = true
        Task {
            await model.addToPlan(record, todayOnly: todayOnly)
            adding = false
        }
    }

    private func header(_ record: RecipeRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(record.name.isEmpty ? Words.site(record.link) : record.name)
                .textRole(.answer)
                .foregroundStyle(Palette.ink)
                .onPage()
                .accessibilityAddTraits(.isHeader)
            if let url = URL(string: record.link) {
                Link(destination: url) {
                    Label(Words.site(record.link), systemImage: "arrow.up.right")
                        .labelStyle(TrailingIcon())
                }
                .textRole(.detail)
                .foregroundStyle(Palette.link)
                .colouredOnPage()
            }
        }
    }

    @ViewBuilder private func chips(_ record: RecipeRecord) -> some View {
        let checked = record.state == .checked
        FlowChips {
            if record.servings > 0 || checked {
                // N2: the serving count changes every figure per serving; the owner's count is never changed by AI (E3).
                Menu {
                    ForEach(1...12, id: \.self) { count in
                        Button("\(count)") { model.setServings(record, Double(count)) }
                    }
                } label: {
                    Chip(text: Words.serves(max(record.servings, 1), page: RecipeData.yieldRange(record.yieldText)),
                         tappable: true)
                }
            }
            if checked { Chip(text: Words.lazyScore(record.lazyScore)) }
            if checked, record.freezesWell { Chip(text: ScreenLines.freezesWell) }
        }
        // DR-35 (R12): what the score counts.
        if checked {
            Text(Words.lazyParts(minutes: record.handsOnMinutes, toWash: record.washingUpItems,
                                 ingredients: record.scoredIngredients))
                .textRole(.detail).foregroundStyle(.quiet).onPage()
        }
    }

    /// DR-25, N12, E29: the AI check's line.
    @ViewBuilder private func checkLine(_ record: RecipeRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            switch record.state {
            case .checked:
                Button {
                    showingFixes = true
                } label: {
                    HStack {
                        Label {
                            Text(Words.checked(fixes: record.appliedFixes.count)).foregroundStyle(Palette.ink)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
                        }
                        Spacer()
                        if !record.fixes.isEmpty {
                            Text("See fixes").foregroundStyle(Palette.link)
                            Image(systemName: "chevron.right").foregroundStyle(Palette.link)
                        }
                    }
                    .textRole(.headline)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(record.fixes.isEmpty)
                if !record.verdictGood, !record.verdictReason.isEmpty {
                    Text(record.verdictReason).textRole(.detail).foregroundStyle(Palette.cautionText)
                }
            case .notChecked, .notRead:
                if record.checkFailed {
                    Button {
                        retry(record)
                    } label: {
                        HStack(spacing: 8) {
                            Text(ScreenLines.checkFailed)
                            if retrying { ProgressView() }
                        }
                    }
                    .buttonStyle(CautionBadgeStyle())
                    .disabled(retrying)
                } else {
                    CautionBadge(text: record.state == .notRead ? ScreenLines.notRead : ScreenLines.notChecked)
                }
            case .noRecipe:
                CautionBadge(text: Words.copyProblem(.noRecipe))
            }
        }
    }

    /// E15: the pick was unsure; the owner picks the right recipe and it is checked again.
    private func pagePick(_ record: RecipeRecord) -> some View {
        Menu {
            ForEach(Array(record.pageRecipes.enumerated()), id: \.offset) { index, recipe in
                Button {
                    Task { await model.switchRecipe(record, to: index) }
                } label: {
                    if index == record.chosenIndex {
                        Label(recipe.name, systemImage: "checkmark")
                    } else {
                        Text(recipe.name)
                    }
                }
            }
        } label: {
            HStack {
                Text(Words.pageRecipes(record.pageRecipes.count))
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
            }
            .textRole(.body)
            .foregroundStyle(Palette.link)
            .frame(minHeight: 44)
        }
    }

    // MARK: Per serving (N1, E29, E35)

    /// DR-38: what is wrong with the figures stands above them, not under the method.
    @ViewBuilder private func figureWarnings(_ record: RecipeRecord) -> some View {
        if record.state == .checked {
            let totals = model.totals(record)
            if let line = Words.missing(totals.missing) { CautionBadge(text: line) }
            if totals.waiting > 0 { CautionBadge(text: Words.unclearLines(totals.waiting)) }
            if let differ = model.figuresDiffer(record) { CautionBadge(text: differ) }
        }
    }

    /// DR-38: what one serving gives, in one line: "264 kcal · 15 g protein". These are the figures a log uses.
    @ViewBuilder private func figuresLine(_ record: RecipeRecord) -> some View {
        if let saved = model.savedFood(for: record.ref), saved.portionGrams > 0 {
            let serving = saved.food.per100g.forGrams(saved.portionGrams)
            let line = Words.gives(amount: nil, kcal: serving[.energyKcal], protein: serving[.proteinG])
            if !line.isEmpty {
                Text(line).textRole(.headline).foregroundStyle(Palette.ink).onPage()
                    .accessibilityLabel("\(ScreenLines.perServing): \(line)")
            }
        }
    }

    @ViewBuilder private func figures(_ record: RecipeRecord) -> some View {
        let checked = record.state == .checked
        let page = record.correctedPageFigures
        if checked || !page.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(ScreenLines.perServing).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                if checked {
                    workedTable(record, page: page)
                    disagreement(record)
                } else {
                    Text(ScreenLines.fromPage).textRole(.detail).foregroundStyle(.quiet)
                    pageTable(page, fixes: record.appliedFixes)
                }
            }
        }
    }

    private func workedTable(_ record: RecipeRecord, page: PageFigures) -> some View {
        let worked = model.totals(record).perServing(max(record.servings, 1))
        let showPage = !page.isEmpty
        let pageCounts = record.usePageFigures
        let corrected = Set(record.appliedFixes.compactMap { $0.kind == .figure ? $0.nutrient : nil })
        let differing = model.disagreeing(record)
        return VStack(spacing: 0) {
            HStack {
                Spacer()
                Text(ScreenLines.workedOut).frame(width: 92, alignment: .trailing)
                if showPage { Text(ScreenLines.pageSays).frame(width: 92, alignment: .trailing) }
            }
            .textRole(.small)
            .foregroundStyle(.quiet)
            .padding(.bottom, 6)
            ForEach(Nutrient.label, id: \.self) { nutrient in
                let pageValue = page.perServing[nutrient]
                let pageUsed = pageCounts && pageValue != nil
                HStack {
                    AdaptiveStack {
                        Text(Words.name(nutrient)).foregroundStyle(Palette.ink)
                        // N1: the rows that differ from the page.
                        if differing.contains(nutrient) {
                            Image(systemName: "exclamationmark.circle")
                                .foregroundStyle(Palette.cautionText)
                                .accessibilityLabel("differs")
                        }
                    }
                    Spacer()
                    Text(worked[nutrient].map { Words.amount($0, nutrient) } ?? "unknown")
                        .fontWeight(pageUsed ? .regular : .semibold)
                        .foregroundStyle(.quiet(when: pageUsed, else: Self.colour(nutrient)))
                        .frame(width: 92, alignment: .trailing)
                    if showPage {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(pageValue.map { Words.amount($0, nutrient) }
                                 ?? (page.unclear.contains(nutrient) ? ScreenLines.unclear.lowercased() : "–"))
                                .fontWeight(pageUsed ? .semibold : .regular)
                                .foregroundStyle(.quiet(when: !pageUsed, else: Self.colour(nutrient)))
                            if corrected.contains(nutrient), pageValue != nil {
                                Text(ScreenLines.corrected).textRole(.small).foregroundStyle(Palette.cautionText)
                            }
                        }
                        .frame(width: 92, alignment: .trailing)
                    }
                }
                .textRole(.body)
                .frame(minHeight: 36)
                if nutrient != Nutrient.label.last { RowLine() }
            }
        }
        .surface(padding: 14)
    }

    private func pageTable(_ page: PageFigures, fixes: [RecipeFix]) -> some View {
        let corrected = Set(fixes.compactMap { $0.kind == .figure ? $0.nutrient : nil })
        return VStack(spacing: 0) {
            ForEach(Nutrient.label, id: \.self) { nutrient in
                HStack {
                    Text(Words.name(nutrient)).foregroundStyle(Palette.ink)
                    Spacer()
                    Text(page.perServing[nutrient].map { Words.amount($0, nutrient) }
                         ?? (page.unclear.contains(nutrient) ? ScreenLines.unclear.lowercased() : "unknown"))
                        .foregroundStyle(.quiet(when: page.perServing[nutrient] == nil, else: Palette.ink))
                    if corrected.contains(nutrient) {
                        Text(ScreenLines.corrected).textRole(.small).foregroundStyle(Palette.cautionText)
                    }
                }
                .textRole(.body)
                .frame(minHeight: 36)
                if nutrient != Nutrient.label.last { RowLine() }
            }
        }
        .surface(padding: 14)
    }

    /// N1, E35: the likely cause of what differs from the page (a tap opens its line), and "Use page figures" (saved,
    /// and undoable). The warning itself stands above the figures (DR-38).
    @ViewBuilder private func disagreement(_ record: RecipeRecord) -> some View {
        let differ = model.figuresDiffer(record)
        if differ != nil || record.usePageFigures {
            VStack(alignment: .leading, spacing: 8) {
                if differ != nil {
                    if let cause = model.likelyCause(record) {
                        Button {
                            editing = record.lines.first { $0.id == cause.lineID }
                        } label: {
                            HStack(spacing: 6) {
                                Text(Words.figureCause(cause))
                                Image(systemName: "chevron.right").foregroundStyle(.quiet)
                            }
                            .textRole(.detail)
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button(record.usePageFigures ? ScreenLines.useWorkedOut : ScreenLines.usePageFigures) {
                    model.setUsePageFigures(record, !record.usePageFigures)
                }
                .buttonStyle(OutlinedButtonStyle())
            }
        }
    }

    /// DR-20's nutrient colours for the numbers that count.
    static func colour(_ nutrient: Nutrient) -> Color {
        switch nutrient {
        case .energyKcal: Palette.calories
        case .proteinG: Palette.protein
        case .fibreG: Palette.fibre
        default: Palette.ink
        }
    }

    // MARK: Ingredients and method

    @ViewBuilder private func ingredients(_ record: RecipeRecord) -> some View {
        let lines = record.lines
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(ScreenLines.ingredients).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                RowList(items: lines) { line in
                    Button {
                        editing = line
                    } label: {
                        IngredientRow(line: line, food: line.foodID.flatMap { model.food(choiceID: $0) },
                                      checked: record.state == .checked, countedAs: model.countedAs(line))
                    }
                }
            }
        }
    }

    @ViewBuilder private func method(_ record: RecipeRecord) -> some View {
        if !record.method.isEmpty { RecipeMethod(steps: record.method) }
    }

    private func retry(_ record: RecipeRecord) {
        retrying = true
        Task {
            await model.retryCheck(record)
            retrying = false
        }
    }
}

/// One ingredient line: the page's words, then its food and grams (N2), "Negligible", or what it waits for.
struct IngredientRow: View {
    let line: RecipeLine
    let food: Food?
    let checked: Bool
    /// DR-36: why the counted weight differs from the page's ("drained").
    var countedAs: CountedAs?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.text).textRole(.body).foregroundStyle(Palette.ink)
                if checked || line.setBy == .owner || line.toServe {
                    Text(detail)
                        .textRole(.detail)
                        .foregroundStyle(.quiet(when: !(line.missing || line.waits), else: Palette.cautionText))
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(.quiet)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(.rect)
    }

    private var detail: String {
        // N2 (owner, 9 Dec 2026): not in the recipe's figures; logged on its own when eaten.
        if line.toServe { return ScreenLines.toServe }
        if line.negligible { return ScreenLines.negligible }
        if line.missing { return ScreenLines.noMatch }
        let name = food.map { Words.short($0.name) } ?? ""
        guard let grams = line.grams, !line.unclear else {
            return name.isEmpty ? ScreenLines.unclear : name + " · " + ScreenLines.unclear.lowercased()
        }
        return name + " · " + Words.counted(grams, countedAs)
    }
}

/// A fact chip (mockup panel 5): round, on the surface colour.
/// The photo across the top of a recipe: a band of one height, never the whole screen (DR-38). The photo fills the
/// band and is cut to it, at any width.
struct RecipeBanner: View {
    let data: Data
    var height: CGFloat = 200

    var body: some View {
        if let image = UIImage(data: data) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipShape(.rect(cornerRadius: 22))
                .accessibilityHidden(true)
        }
    }
}

/// The method's steps, numbered.
struct RecipeMethod: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ScreenLines.method).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)").textRole(.headline).foregroundStyle(.quiet)
                        Text(step).textRole(.body).foregroundStyle(Palette.ink)
                    }
                }
            }
            .surface(padding: 14)
        }
    }
}

struct Chip: View {
    let text: String
    var tappable = false

    var body: some View {
        Text(text)
            .textRole(.detail)
            .foregroundStyle(tappable ? Palette.link : Palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(.box, in: .capsule)
            .overlay { Capsule().strokeBorder(Palette.edge, lineWidth: 1) }
    }
}

/// DESIGN.md `caution`: "Not checked yet", "unclear": amber words on a pale amber fill, with a symbol. Round ends on
/// one line; at large text sizes the corners never cut into the words.
struct CautionBadge: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle")
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.cautionText)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Palette.cautionFill, in: .rect(cornerRadius: 16))
    }
}

/// A caution badge that is also a button ("Check failed · Retry").
struct CautionBadgeStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.cautionText)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Palette.cautionFill, in: .rect(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Chips that wrap onto the next line.
struct FlowChips<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        FlowLayout(spacing: 8) { content }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var items: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].items.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            var row = rows[rows.count - 1]
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

/// A label with its icon after the words ("bbcgoodfood.com ↗").
struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon.imageScale(.small)
        }
    }
}
