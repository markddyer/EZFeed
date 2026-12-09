import EZFeedRules
import SwiftUI

/// The Food tab (DR-4): Add and search at the top, then My foods, liked first, with a count. "New this week" (step 7)
/// and Recipes (step 4) come later.
struct FoodView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @State private var scanning = false
    @State private var text = ""
    @FocusState private var searching: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Food · \(model.myFoods.count) foods")
                        .textRole(.greeting)
                        .foregroundStyle(Palette.ink)
                    HStack(spacing: 8) {
                        // DR-4: Add offers scan or type (paste a link comes with recipes, step 4).
                        Menu {
                            Button("Scan", systemImage: "barcode.viewfinder") { scanning = true }
                            Button("Type it", systemImage: "keyboard") { adding = true }
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .buttonStyle(FilledButtonStyle())
                        .fixedSize()
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
                            TextField("Foods", text: $text)
                                .focused($searching)
                                .submitLabel(.search)
                                .textRole(.body)
                            if !text.isEmpty {
                                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                                    .labelStyle(.iconOnly)
                                    .foregroundStyle(Palette.secondary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 50)
                        .background(Palette.surface, in: .rect(cornerRadius: 14))
                    }
                    if text.trimmingCharacters(in: .whitespaces).isEmpty {
                        myFoods
                    } else {
                        results
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background)
            .navigationDestination(for: Food.self) { FoodDetailView(food: $0) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $adding) { TypeItView(purpose: .add) }
        .sheet(isPresented: $scanning) { ScanView() }
    }

    /// Liked first, then by name (DR-4).
    private var sorted: [FoodRecord] {
        model.myFoods.sorted { ($0.liked ? 0 : 1, $0.name) < ($1.liked ? 0 : 1, $1.name) }
    }

    @ViewBuilder private var myFoods: some View {
        HStack {
            Text("My foods").textRole(.sectionTitle).foregroundStyle(Palette.ink)
            Spacer()
            Text("\(model.myFoods.count)").textRole(.detail).foregroundStyle(Palette.secondary)
        }
        if model.myFoods.isEmpty {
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
                NavigationLink(value: food) {
                    FoodRow(food: food, saved: model.savedFood(for: food.id) != nil, chevron: true)
                }
            }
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
                    Text(food.name).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    Text(record.map { $0.refKind == "packet" ? Words.source($0) : "My foods" } ?? Words.source(food.id))
                        .textRole(.detail).foregroundStyle(Palette.secondary)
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
        .background(Palette.background)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $logging) { CheckAndLogSheet(item: .new(food)) }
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
                Text("g").textRole(.body).foregroundStyle(Palette.secondary)
            }
            .frame(minHeight: 50)
            Divider()
            Toggle("Liked", isOn: Binding(get: { record.liked }, set: { model.setLiked(record, $0) }))
                .textRole(.body)
                .frame(minHeight: 50)
            Divider()
            Toggle("Never suggest", isOn: Binding(
                get: { model.profile?.neverWords.contains(food.name) ?? false },
                set: { $0 ? model.addNever(food.name) : model.removeNever(food.name) }))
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

    /// N9: the 8 values on a UK label, per 100 g. Unknown stays "unknown", never zero.
    private var label: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Per 100 g").textRole(.headline).foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                ForEach(Array(Nutrient.label.enumerated()), id: \.offset) { index, nutrient in
                    HStack {
                        Text(Words.name(nutrient)).textRole(.body).foregroundStyle(Palette.ink)
                        Spacer()
                        Text(food.per100g[nutrient].map { Words.amount($0, nutrient) } ?? "unknown")
                            .textRole(.body)
                            .foregroundStyle(food.per100g[nutrient] == nil ? Palette.secondary : Palette.ink)
                    }
                    .frame(minHeight: 40)
                    if index < Nutrient.label.count - 1 { Divider() }
                }
            }
            .surface(padding: 14)
        }
    }
}
