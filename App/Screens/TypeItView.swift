import EZFeedRules
import SwiftUI

/// "Type it" (DR-6): type or say what you ate. "Read this meal" sends the words to the AI (N2; build step 6), then the
/// owner checks every item. Under it, a search on the phone with no AI: the owner's own foods first, then the UK food
/// table (E40). A tap on one opens Check and log (logging) or the food (adding to My foods).
struct TypeItView: View {
    enum Purpose { case log, add }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var purpose: Purpose = .log

    @State private var text = ""
    @State private var opened = Date()
    @FocusState private var focused: Bool
    /// The typed meal being read or checked.
    @State private var meal: UUID?

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                let results = model.search(text)
                Section {
                    // A whole meal finds nothing here, and that is not a fault: the button above reads it.
                    if purpose == .add, !words.isEmpty, results.isEmpty {
                        Text(ScreenLines.noResults)
                            .textRole(.body)
                            .foregroundStyle(Palette.secondary)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(results) { food in
                        NavigationLink(value: food) {
                            FoodRow(food: food, saved: model.savedFood(for: food.id) != nil)
                        }
                        .listRowBackground(Palette.surface)
                    }
                } header: {
                    // In the header, so it has the list's own edges and keeps its button shape.
                    if purpose == .log, !words.isEmpty {
                        Button(ScreenLines.readMeal, systemImage: "sparkle", action: read)
                            .buttonStyle(FilledButtonStyle())
                            .textCase(nil)
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 12, trailing: 0))
                    }
                }
            }
            .contentMargins(.top, 12, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle(purpose == .log ? "Type it" : "Add")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: purpose == .log ? ScreenLines.whatDidYouEat : "Food")
            .searchFocused($focused)
            // The keyboard's blue key reads the words only when the phone's own search has nothing to show.
            .onSubmit(of: .search) { if purpose == .log, !words.isEmpty, model.search(text).isEmpty { read() } }
            .navigationDestination(item: $meal) { id in
                MealFlowView(id: id, typed: true, startedAt: opened, back: { backToWords(id) }, done: { dismiss() })
                    .navigationBarBackButtonHidden()
            }
            .navigationDestination(for: Food.self) { food in
                switch purpose {
                case .log:
                    CheckAndLogView(item: .new(food), startedAt: opened) { dismiss() }
                case .add:
                    FoodDetailView(food: food)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        // A swipe down never loses a typed meal.
        .interactiveDismissDisabled(meal != nil)
        .onAppear {
            opened = Date()
            focused = true
        }
    }

    private func read() {
        focused = false
        let id = model.typeMeal(words)
        Task { await model.readMeal(id) }
        meal = id
    }

    /// The words are still in the search box, so this try goes away with no line about it (E4: a late answer too).
    private func backToWords(_ id: UUID) {
        meal = nil
        model.deleteMeal(id, undo: false)
    }
}

/// One food in a list: thumbnail, name, and its source or usual portion.
struct FoodRow: View {
    let food: Food
    var saved = false
    var detail: String?
    /// Rows in a `List` get the system's arrow; rows in a `RowList` draw their own.
    var chevron = false

    var body: some View {
        HStack(spacing: 12) {
            FoodThumb(name: food.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name).textRole(.headline).foregroundStyle(Palette.ink)
                Text(detail ?? defaultDetail).textRole(.detail).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 8)
            if chevron { Image(systemName: "chevron.right").foregroundStyle(Palette.secondary) }
        }
        // Space above and below a name on two lines.
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(.rect)
    }

    private var defaultDetail: String {
        let kcal = food.per100g[.energyKcal].map { "\(Words.number($0)) kcal per 100 g" } ?? "kcal unknown"
        return saved ? "My foods · " + kcal : kcal
    }
}
