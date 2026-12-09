import EZFeedAI
import EZFeedRules
import SwiftUI

/// N2: one ingredient line. The owner picks its food from the shortlist or by search ("cour" for courgette), changes
/// the grams with minus and plus, or marks it negligible. A line the owner set is never changed by AI again (E3).
struct RecipeLineSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let recipeID: UUID
    let line: RecipeLine

    @State private var foodID: String?
    @State private var grams: Double = 0
    @State private var negligible = false
    @State private var search = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(line.text).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    if !line.reason.isEmpty {
                        Text(line.reason).textRole(.detail).foregroundStyle(Palette.secondary)
                    }
                    Toggle(ScreenLines.negligible, isOn: $negligible)
                        .textRole(.body)
                        .tint(Palette.action)
                        .frame(minHeight: 50)
                        .surface(padding: 14)
                    if !negligible {
                        amount
                        foods
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background)
            .safeAreaInset(edge: .bottom) {
                Button("Save", action: save)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!negligible && (foodID == nil || grams <= 0))
                    .padding(16)
                    .background(Palette.background)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Palette.background)
        .onAppear {
            foodID = line.foodID
            grams = line.grams ?? Measures.grams(IngredientLine.parse(line.text)) ?? 100
            negligible = line.negligible
        }
    }

    /// N2: grams with minus and plus; small steps for small amounts.
    private var amount: some View {
        HStack(spacing: 12) {
            Button("Less", systemImage: "minus") { grams = max(1, grams - step) }
                .labelStyle(.iconOnly)
                .buttonStyle(CapsuleButtonStyle())
            TextField("Grams", value: $grams, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .textRole(.headline)
                .frame(minWidth: 60)
                .fixedSize()
            Text("g").textRole(.body).foregroundStyle(Palette.secondary)
            Button("More", systemImage: "plus") { grams += step }
                .labelStyle(.iconOnly)
                .buttonStyle(CapsuleButtonStyle())
            Spacer()
        }
        .frame(minHeight: 50)
        .surface(padding: 14)
    }

    private var step: Double { grams < 20 ? 1 : grams < 100 ? 5 : 10 }

    /// The shortlist (N2 step 1), the chosen food when it is not on it, and search results.
    @ViewBuilder private var foods: some View {
        let shortlist = RecipeShortlist.make(for: IngredientLine.parse(line.text), own: model.ownFoods.map(\.food),
                                             table: model.table)
        let chosen = foodID.flatMap { id in model.food(choiceID: id) }
        let listed = (chosen.map { food in shortlist.contains { $0.id == food.id } ? [] : [food] } ?? []) + shortlist
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
                TextField("Foods", text: $search)
                    .submitLabel(.search)
                    .textRole(.body)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .background(Palette.surface, in: .rect(cornerRadius: 14))
            let found = search.trimmingCharacters(in: .whitespaces).isEmpty
                ? listed
                : model.search(search).filter { if case .recipe = $0.id { false } else { true } }
            if found.isEmpty {
                StateLine(text: ScreenLines.noResults)
            } else {
                RowList(items: found) { food in
                    Button {
                        foodID = food.id.choiceID
                    } label: {
                        HStack {
                            FoodRow(food: food)
                            if food.id.choiceID == foodID {
                                Image(systemName: "checkmark").foregroundStyle(Palette.action)
                            }
                        }
                    }
                    .accessibilityAddTraits(food.id.choiceID == foodID ? .isSelected : [])
                }
            }
        }
    }

    private func save() {
        guard let record = model.recipe(recipeID) else { return dismiss() }
        var changed = line
        changed.negligible = negligible
        if negligible {
            changed.grams = nil
        } else {
            changed.foodID = foodID
            changed.grams = grams
            if let id = foodID, let food = model.food(choiceID: id) {
                changed.state = Yields.state(ofFoodNamed: food.name)
            }
        }
        changed.reason = ""
        model.setLine(record, changed)
        dismiss()
    }
}
