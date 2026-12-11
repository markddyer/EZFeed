import EZFeedRules
import SwiftUI

/// The Food tab (DR-4): Add and search at the top, then My foods, liked first, then Recipes (Part 6), each with a
/// count in the page line. "New this week" (the weekly hunt, App/Hunt/) sits above My foods.
struct FoodView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @State private var scanning = false
    /// Part 6: "Paste a link", with the link to start from ("Try again" on a shared page's note).
    @State private var copying: CopyStart?
    @State private var path = NavigationPath()
    @State private var opened = false
    @State private var text = ""
    @FocusState private var searching: Bool

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: PageTitle.groupSpace) {
                    PageTitle(title: "Food", line: Words.foodsAndRecipes(model.ownFoods.count, model.recipes.count))
                    HStack(spacing: 8) {
                        // DR-4: Add offers paste a link, scan or type.
                        Menu {
                            Button(ScreenLines.pasteLink, systemImage: "link") { copying = CopyStart(link: "") }
                            Button("Scan", systemImage: "barcode.viewfinder") { scanning = true }
                            Button("Type it", systemImage: "keyboard") { adding = true }
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .buttonStyle(FilledButtonStyle())
                        .fixedSize()
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.quiet)
                            TextField("Foods and recipes", text: $text, prompt: .quiet("Foods and recipes"))
                                .focused($searching)
                                .submitLabel(.search)
                                .textRole(.body)
                            if !text.isEmpty {
                                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                                    .labelStyle(.iconOnly)
                                    .foregroundStyle(.quiet)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 50)
                        .background(.box, in: .rect(cornerRadius: 14))
                    }
                    if text.trimmingCharacters(in: .whitespaces).isEmpty {
                        copyNotes
                        NewThisWeekSection { path.append(RecipeRoute(id: $0)) }
                        myFoods
                        recipes
                    } else {
                        results
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, PageTitle.topSpace)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .dayPage()
            .navigationDestination(for: Food.self) { FoodDetailView(food: $0) }
            .navigationDestination(for: RecipeRoute.self) { RecipeView(id: $0.id) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $adding) { TypeItView(purpose: .add) }
        .sheet(isPresented: $scanning) { ScanView() }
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

    /// Liked first, then by name (DR-4).
    private var sorted: [FoodRecord] {
        model.ownFoods.sorted { ($0.liked ? 0 : 1, $0.shownName) < ($1.liked ? 0 : 1, $1.shownName) }
    }

    @ViewBuilder private var myFoods: some View {
        // DR-30: the count is in the page line ("11 foods"), so it is not repeated here.
        Text("My foods").textRole(.sectionTitle).foregroundStyle(Palette.ink)
        if model.ownFoods.isEmpty {
            StateLine(text: ScreenLines.noFoods)
            Button {
                adding = true
            } label: {
                Label("Type it", systemImage: "keyboard")
            }
            .buttonStyle(FilledButtonStyle())
        } else {
            RowList(items: sorted) { record in
                NavigationLink(value: record.food) {
                    FoodRow(food: record.food, detail: Self.usual(record), chevron: true)
                }
            }
        }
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

    /// Part 6: copied recipes, newest first: photo, hands-on minutes and lazy score, or the check's state (N12).
    @ViewBuilder private var recipes: some View {
        Text(ScreenLines.recipes).textRole(.sectionTitle).foregroundStyle(Palette.ink)
        if model.recipes.isEmpty {
            StateLine(text: ScreenLines.noRecipes)
            Button {
                copying = CopyStart(link: "")
            } label: {
                Label(ScreenLines.pasteLink, systemImage: "link")
            }
            .buttonStyle(OutlinedButtonStyle())
        } else {
            RowList(items: model.recipes) { record in
                NavigationLink(value: RecipeRoute(id: record.id)) {
                    RecipeRow(record: record)
                }
            }
        }
    }

    /// E14: shared pages that made no recipe: the site, its one line, and "Try again".
    @ViewBuilder private var copyNotes: some View {
        ForEach(model.copyNotes) { note in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Words.site(note.link)).textRole(.headline).foregroundStyle(Palette.ink)
                    Text(Words.copyProblem(note.problem)).textRole(.detail).foregroundStyle(Palette.cautionText)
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

    /// "Usual 150 g · liked".
    static func usual(_ record: FoodRecord) -> String {
        if record.readingLater { return Words.source(record) }
        var parts = [record.portionGrams > 0 ? "Usual \(Words.grams(record.portionGrams))" : "No usual amount"]
        if record.liked { parts.append("liked") }
        return parts.joined(separator: " · ")
    }
}

/// Rows of one kind in one surface with thin dividers (DR-15).
struct RowList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                if index < items.count - 1 {
                    Divider().padding(.leading, 62)
                }
            }
        }
        .surface(padding: 0)
    }
}

/// A food (DR-4, D14): its label values per 100 g; in My foods, its usual portion, liked and the never list.
struct FoodDetailView: View {
    @Environment(AppModel.self) private var model
    let food: Food
    @State private var portion: Double?
    @State private var logging = false

    private var record: FoodRecord? { model.savedFood(for: food.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    FoodName(food: food, role: .sectionTitle)
                    Text(record.map { $0.refKind == "packet" ? Words.source($0) : "My foods" } ?? Words.source(food.id))
                        .textRole(.detail).foregroundStyle(.quiet).onPage()
                }
                if let record { saved(record) }
                label
                VStack(spacing: 8) {
                    Button("Log it") { logging = true }
                        .buttonStyle(FilledButtonStyle())
                    if let record {
                        Button("Remove from My foods", role: .destructive) { model.removeFromMyFoods(record) }
                            .buttonStyle(OutlinedButtonStyle())
                    } else {
                        Button("Add to My foods") { model.saveToMyFoods(food, portionGrams: food.portionGrams) }
                            .buttonStyle(OutlinedButtonStyle())
                    }
                }
            }
            .padding(16)
        }
        .dayPage()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $logging) { CheckAndLogSheet(item: .new(record?.food ?? food)) }
        .onAppear { portion = record.map { $0.portionGrams > 0 ? $0.portionGrams : 100 } }
    }

    private func saved(_ record: FoodRecord) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Usual amount").textRole(.body).foregroundStyle(Palette.ink)
                Spacer()
                TextField("Grams", value: $portion, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .textRole(.headline)
                    .fixedSize()
                    .onSubmit(savePortion)
                    .onChange(of: portion) { savePortion() }
                Text("g").textRole(.body).foregroundStyle(.quiet)
            }
            .frame(minHeight: 50)
            Divider()
            Toggle("Liked", isOn: Binding(get: { record.liked }, set: { model.setLiked(record, $0) }))
                .textRole(.body)
                .frame(minHeight: 50)
            Divider()
            // The pack's name goes on the list, so a new name never lets the food back in (D14).
            Toggle("Never suggest", isOn: Binding(
                get: { model.profile?.neverWords.contains(record.name) ?? false },
                set: { $0 ? model.addNever(record.name) : model.removeNever(record.name) }))
                .textRole(.body)
                .frame(minHeight: 50)
        }
        .tint(Palette.action)
        .surface(padding: 14)
    }

    private func savePortion() {
        guard let record, let portion, portion > 0, portion != record.portionGrams else { return }
        model.setPortion(record, grams: portion)
    }

    /// N9: the 8 values on a UK label, then omega-3 (N16), per 100 g. Unknown stays "unknown", never zero.
    static let shown: [Nutrient] = Nutrient.label + [.omega3G]

    private var label: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Per 100 g").textRole(.headline).foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                ForEach(Array(Self.shown.enumerated()), id: \.offset) { index, nutrient in
                    HStack {
                        Text(Words.name(nutrient)).textRole(.body).foregroundStyle(Palette.ink)
                        Spacer()
                        Text(food.per100g[nutrient].map { Words.amount($0, nutrient) } ?? "unknown")
                            .textRole(.body)
                            .foregroundStyle(.quiet(when: food.per100g[nutrient] == nil, else: Palette.ink))
                    }
                    .frame(minHeight: 40)
                    if index < Self.shown.count - 1 { Divider() }
                }
            }
            .surface(padding: 14)
        }
    }
}
