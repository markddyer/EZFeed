import EZFeedRules
import SwiftUI

/// "Type it" in build step 2: a search on the phone, no AI (step 6 adds typed meals). The owner's own foods come
/// first, then the UK food table (E40). A tap opens Check and log (logging) or the food (adding to My foods).
struct TypeItView: View {
    enum Purpose { case log, add }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var purpose: Purpose = .log

    @State private var text = ""
    @State private var opened = Date()
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                let results = model.search(text)
                if !text.trimmingCharacters(in: .whitespaces).isEmpty, results.isEmpty {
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
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle(purpose == .log ? "Type it" : "Add")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Food")
            .searchFocused($focused)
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
        .onAppear {
            opened = Date()
            focused = true
        }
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
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(.rect)
    }

    private var defaultDetail: String {
        let kcal = food.per100g[.energyKcal].map { "\(Words.number($0)) kcal per 100 g" } ?? "kcal unknown"
        return saved ? "My foods · " + kcal : kcal
    }
}
