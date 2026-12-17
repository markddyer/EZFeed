import EZFeedRules
import SwiftUI

/// My foods (DR-4; opened from Recipes since DR-39): the owner's foods, liked first. Add one by typing or scanning.
struct MyFoodsView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @State private var scanning = false

    /// Liked first, then by name (DR-4).
    private var sorted: [FoodRecord] {
        model.ownFoods.sorted { ($0.liked ? 0 : 1, $0.shownName) < ($1.liked ? 0 : 1, $1.shownName) }
    }

    var body: some View {
        PageColumn(top: PageTitle.topUnderBar) {
            PageTitle(title: ScreenLines.myFoods, line: Words.foodCount(model.ownFoods.count))
            AdaptiveStack(spacing: 12) {
                Button("Type it", systemImage: "keyboard") { adding = true }
                    .buttonStyle(BigTileStyle(colour: TileColour.type))
                Button("Scan", systemImage: "barcode.viewfinder") { scanning = true }
                    .buttonStyle(BigTileStyle(colour: TileColour.scan))
            }
            if model.ownFoods.isEmpty {
                StateLine(text: ScreenLines.noFoods)
            } else {
                RowList(items: sorted) { record in
                    NavigationLink(value: record.food) {
                        FoodRow(food: record.food, detail: Self.usual(record), chevron: true)
                    }
                }
            }
        }
        .dayPage(topFood: true)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) { TypeItView(purpose: .add) }
        .sheet(isPresented: $scanning) { ScanView() }
    }

    /// "Usual 150 g · liked".
    static func usual(_ record: FoodRecord) -> String {
        if record.readingLater { return Words.source(record) }
        var parts = [record.portionGrams > 0 ? "Usual \(Words.grams(record.portionGrams))" : "No usual amount"]
        if record.liked { parts.append("liked") }
        return parts.joined(separator: " · ")
    }
}

/// A food (DR-4, D14): its label values per 100 g; in My foods, its usual portion, liked and the never list.
struct FoodDetailView: View {
    @Environment(AppModel.self) private var model
    let food: Food
    @State private var portion: Double?
    @State private var logging = false
    @State private var retaking = false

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
                    // DR-34: a label photo still waiting has no values to log; it can be photographed again.
                    if let record, record.readingLater {
                        Button("Photograph again") { retaking = true }
                            .buttonStyle(FilledButtonStyle())
                    } else {
                        Button("Log it") { logging = true }
                            .buttonStyle(FilledButtonStyle())
                    }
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
        .sheet(isPresented: $retaking) { ScanView(retake: record) }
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
            RowLine()
            Toggle("Liked", isOn: Binding(get: { record.liked }, set: { model.setLiked(record, $0) }))
                .textRole(.body)
                .frame(minHeight: 50)
            RowLine()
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
                    if index < Self.shown.count - 1 { RowLine() }
                }
            }
            .surface(padding: 14)
        }
    }
}
