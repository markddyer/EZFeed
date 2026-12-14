import EZFeedAI
import EZFeedRules
import SwiftUI

/// N2: one ingredient line. The owner picks its food from the shortlist or by search ("cour" for courgette), changes
/// the grams with minus and plus, or marks it negligible. A line the owner set is never changed by AI again (E3).
/// Owner's choice C (9 Dec 2026): when no food fits, "Search UK packets" lists Open Food Facts' UK packets by name;
/// a picked packet is saved in My foods (so later recipes find it first) and chosen for the line.
struct RecipeLineSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let recipeID: UUID
    let line: RecipeLine

    @State private var foodID: String?
    @State private var grams: Double = 0
    @State private var negligible = false
    @State private var search = ""
    @State private var packets: PacketSearch?
    @State private var searching = false
    @State private var adding: String?
    @ScaledMetric(relativeTo: .subheadline) private var iconSize = 16.0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(line.text).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    if !line.reason.isEmpty {
                        Text(line.reason).textRole(.detail).foregroundStyle(.quiet).onPage()
                    }
                    Toggle(ScreenLines.negligible, isOn: $negligible)
                        .textRole(.body)
                        .tint(Palette.action)
                        .frame(minHeight: 50)
                        .surface(padding: 14)
                    if !negligible {
                        amount
                        foods
                        packetSearch
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .fadesAtFoot()  // DR-45: no band behind "Save"
            .dayPage()
            .safeAreaInset(edge: .bottom) {
                Button("Save", action: save)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!negligible && (foodID == nil || grams <= 0))
                    .pinnedBand()  // DR-42: the corner's food lies above it
                    .padding(16)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(.page)
        .onAppear {
            foodID = line.foodID
            grams = line.grams ?? Measures.grams(IngredientLine.parse(line.text)) ?? 100
            negligible = line.negligible
        }
    }

    /// N2: grams with minus and plus; small steps for small amounts.
    private var amount: some View {
        HStack(spacing: 12) {
            stepButton("Less", symbol: "minus") { grams = max(1, grams - step) }
            TextField("Grams", value: $grams, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .textRole(.headline)
                .frame(minWidth: 60)
                .fixedSize()
            Text("g").textRole(.body).foregroundStyle(.quiet)
            stepButton("More", symbol: "plus") { grams += step }
            Spacer()
        }
        .frame(minHeight: 50)
        .surface(padding: 14)
    }

    /// Minus and plus are the same size (owner, 10 December 2026): the minus icon alone is much shorter than the plus.
    private func stepButton(_ name: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: iconSize, height: iconSize)
        }
        .buttonStyle(CapsuleButtonStyle())
        .accessibilityLabel(name)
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
                Image(systemName: "magnifyingglass").foregroundStyle(.quiet)
                TextField("Foods", text: $search, prompt: .quiet("Foods"))
                    .submitLabel(.search)
                    .textRole(.body)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .background(.box, in: .rect(cornerRadius: 14))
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
                                Image(systemName: "checkmark").foregroundStyle(Palette.link)
                            }
                        }
                    }
                    .accessibilityAddTraits(food.id.choiceID == foodID ? .isSelected : [])
                }
            }
        }
    }

    /// Owner's choice C (9 Dec 2026): the typed words, else the line's food words.
    @ViewBuilder private var packetSearch: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(ScreenLines.searchPackets, systemImage: "magnifyingglass", action: searchPackets)
                .buttonStyle(OutlinedButtonStyle())
                .disabled(searching || adding != nil)
            if searching {
                ProgressView().frame(maxWidth: .infinity, minHeight: 44)
            } else {
                switch packets {
                case nil:
                    EmptyView()
                case .noSignal:
                    StateLine(text: Words.copyProblem(.noSignal))
                case .failed:
                    StateLine(text: ScreenLines.searchFailed)
                case .found(let hits) where hits.isEmpty:
                    StateLine(text: ScreenLines.noPackets)
                case .found(let hits):
                    RowList(items: hits) { hit in
                        Button { pick(hit) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(hit.name).textRole(.body).foregroundStyle(Palette.ink)
                                    Text(Words.packetHit(hit)).textRole(.detail).foregroundStyle(.quiet)
                                }
                                Spacer(minLength: 8)
                                if adding == hit.barcode { ProgressView() }
                            }
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .disabled(adding != nil)
                    }
                }
            }
        }
    }

    private func searchPackets() {
        let typed = search.trimmingCharacters(in: .whitespaces)
        let words = typed.isEmpty ? IngredientLine.parse(line.text).foodWords : typed
        searching = true
        Task {
            packets = await model.searchPackets(words)
            searching = false
        }
    }

    private func pick(_ hit: PacketHit) {
        adding = hit.barcode
        Task {
            if let record = await model.addSearchedPacket(hit) {
                foodID = record.food.id.choiceID
                search = ""
                packets = nil
            } else {
                packets = .failed
            }
            adding = nil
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
                changed.state = Yields.state(ofFoodNamed: food.ruleName)
            }
        }
        changed.reason = ""
        model.setLine(record, changed)
        dismiss()
    }
}
