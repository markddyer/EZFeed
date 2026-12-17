import EZFeedRules
import SwiftUI

/// Opens the search page from Recipes.
struct SearchRoute: Hashable {}

/// DR-39 (R16): opens My foods from Recipes.
struct MyFoodsRoute: Hashable {}

/// Recipes (DR-4, DR-31, DR-33): "What new thing can I cook?" New this week, then the owner's own recipes. "+" pastes a
/// link; the glass searches foods and recipes. Open: the new ones across the whole screen, the owner's own under them
/// in two columns, one each side of the fold.
struct RecipesView: View {
    @Environment(AppModel.self) private var model
    /// Part 6: "Paste a link", with the link to start from ("Try again" on a shared page's note).
    @State private var copying: CopyStart?
    @State private var path = NavigationPath()
    @State private var opened = false
    /// DR-35: the order of "My recipes".
    @AppStorage(RecipeSort.key) private var sort = RecipeSort.newest

    var body: some View {
        NavigationStack(path: $path) {
            TabPage(wide: true) { open in
                PageTitle(title: ScreenLines.recipes, line: model.recipes.isEmpty ? nil : Words.recipesSaved(model.recipes.count))
                copyNotes
                NewThisWeekSection { path.append(RecipeRoute(id: $0)) }
                mine(open: open)
                // DR-39 (R16): the owner's foods live with the recipes. Open: under the left column.
                if open {
                    FoldColumns { myFoods } right: { Color.clear.frame(height: 0) }
                } else {
                    myFoods
                }
            } second: {
                EmptyView()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(ScreenLines.pasteLink, systemImage: "plus") { copying = CopyStart(link: "") }
                    Button(ScreenLines.search, systemImage: "magnifyingglass") { path.append(SearchRoute()) }
                }
            }
            .navigationDestination(for: RecipeRoute.self) { RecipeView(id: $0.id) }
            .navigationDestination(for: Food.self) { FoodDetailView(food: $0) }
            .navigationDestination(for: SearchRoute.self) { _ in SearchView() }
            .navigationDestination(for: MyFoodsRoute.self) { _ in MyFoodsView() }
        }
        .onAppear {
            // EZFeedDev: `-openScreen recipe` opens straight on the first copied recipe.
            guard !opened else { return }
            opened = true
            if model.launch.screen == .recipe, let first = model.recipes.first { path.append(RecipeRoute(id: first.id)) }
        }
        .sheet(item: $copying) { start in
            RecipeCopyView(link: start.link) { path.append(RecipeRoute(id: $0)) }
        }
    }

    /// Part 6: copied recipes in the chosen order (DR-35): photo, hands-on minutes and lazy score, or the check's state
    /// (N12).
    private func mine(open: Bool) -> some View {
        let recipes = sort.sorted(model.recipes)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ScreenLines.myRecipes).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
                if model.recipes.count > 1 { sortMenu }
            }
            if model.recipes.isEmpty {
                StateLine(text: ScreenLines.noRecipes)
                Button { copying = CopyStart(link: "") } label: { Label(ScreenLines.pasteLink, systemImage: "link") }
                    .buttonStyle(OutlinedButtonStyle())
                    .frame(maxWidth: open ? 400 : nil)
            } else if open {
                // DR-33: down the left column, then down the right.
                let half = (recipes.count + 1) / 2
                let rest = Array(recipes.dropFirst(half))
                FoldColumns {
                    recipeList(Array(recipes.prefix(half)))
                } right: {
                    if !rest.isEmpty { recipeList(rest) }
                }
            } else {
                recipeList(recipes)
            }
        }
        .smoothChange(sort)
    }

    private var myFoods: some View {
        NavigationLink(value: MyFoodsRoute()) {
            MeLine(title: ScreenLines.myFoods, value: "\(model.ownFoods.count)", symbol: "fork.knife",
                   colour: Color(hex: 0x1B7D44))
        }
        .buttonStyle(.plain)
        .surface(padding: 0)
    }

    /// DR-35 (R11): Newest, Laziest, Quickest.
    private var sortMenu: some View {
        Menu {
            Picker(ScreenLines.sortRecipes, selection: $sort) {
                ForEach(RecipeSort.allCases) { Text($0.name).tag($0) }
            }
        } label: {
            Label(sort.name, systemImage: "arrow.up.arrow.down")
                .textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.link)
                .colouredOnPage()
        }
        .accessibilityIdentifier("recipeSort")
    }

    private func recipeList(_ records: [RecipeRecord]) -> some View {
        RowList(items: records) { record in
            NavigationLink(value: RecipeRoute(id: record.id)) { RecipeRow(record: record) }
        }
    }

    /// E14: shared pages that made no recipe: the site, its one line, and "Try again".
    @ViewBuilder private var copyNotes: some View {
        ForEach(model.copyNotes) { note in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Words.site(note.link)).textRole(.headline).foregroundStyle(Palette.ink)
                    Text(Words.copyProblem(note.problem)).textRole(.detail).foregroundStyle(.quiet)
                }
                Spacer(minLength: 8)
                Button(ScreenLines.tryAgain) {
                    model.copyNotes.removeAll { $0.id == note.id }
                    copying = CopyStart(link: note.link)
                }
                .buttonStyle(CapsuleButtonStyle())
                .fixedSize()
                Button("Close", systemImage: "xmark") { model.copyNotes.removeAll { $0.id == note.id } }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.quiet)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .surface(padding: 14)
        }
    }
}

/// Search for foods and recipes (DR-31: one tap from Recipes): the owner's own first, then the UK food table.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @FocusState private var searching: Bool

    var body: some View {
        SubPage(title: ScreenLines.search) {
            SearchBox(text: $text, prompt: "Foods and recipes", searching: $searching)
            if !text.trimmingCharacters(in: .whitespaces).isEmpty { results }
        }
        .onAppear { if text.isEmpty { searching = true } }
    }

    @ViewBuilder private var results: some View {
        let found = model.search(text)
        if found.isEmpty {
            StateLine(text: ScreenLines.noResults)
        } else {
            RowList(items: found) { food in
                if case .recipe(let id) = food.id {
                    NavigationLink(value: RecipeRoute(id: id)) {
                        FoodRow(food: food, detail: Words.source(food.id), chevron: true)
                    }
                } else {
                    NavigationLink(value: food) {
                        FoodRow(food: food, saved: model.savedFood(for: food.id) != nil, chevron: true)
                    }
                }
            }
        }
    }
}

/// The search box of the search page and of "Log food" (DR-40): the phone's own search, no AI.
struct SearchBox: View {
    @Binding var text: String
    let prompt: String
    @FocusState.Binding var searching: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.quiet)
            TextField(prompt, text: $text, prompt: .quiet(prompt))
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textRole(.body)
                .foregroundStyle(Palette.ink)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.quiet)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .background(.box, in: .rect(cornerRadius: 16))
    }
}
