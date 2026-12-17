import EZFeedRules
import SwiftUI

/// "Swap" (DR-24): 3 choices for that meal time that fit the limits, ranked as "What do I eat now?", then "Pick from
/// my foods". Only this row changes; today's later meals then plan themselves again.
struct SwapSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let row: PlanRow
    @State private var choices: [PlanFood]?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Words.short(row.name)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                        Text(when).textRole(.detail).foregroundStyle(.quiet).onPage()
                    }
                    if let choices {
                        if choices.isEmpty {
                            StateLine(text: ScreenLines.nothingToSwap)
                        } else {
                            RowList(items: choices.map(SwapChoice.init)) { choice in
                                Button { pick(choice.food) } label: { SwapChoiceRow(food: choice.food, blocked: nil) }
                            }
                        }
                    }
                    NavigationLink(ScreenLines.pickFromMine) {
                        SwapFromMineView(row: row) { pick($0) }
                    }
                    .buttonStyle(OutlinedButtonStyle())
                }
                .padding(16)
            }
            .dayPage()
            .navigationTitle(ScreenLines.swap)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .halfSheet()
        .onAppear { if choices == nil { choices = model.swapChoices(for: row) } }
    }

    private var when: String {
        let day = row.day == model.today ? "Today" : Words.weekday(row.day, calendar: model.calendar)
        return day + " · " + Words.slot(row.slot).lowercased()
    }

    private func pick(_ food: PlanFood) {
        dismiss()
        model.swap(row, to: food)
    }
}

struct SwapChoice: Identifiable {
    let food: PlanFood
    var id: FoodRef { food.food.id }

    init(_ food: PlanFood) { self.food = food }
}

/// A food with its amount and what it adds; in "Pick from my foods", the rule that stops it.
struct SwapChoiceRow: View {
    @Environment(AppModel.self) private var model
    let food: PlanFood
    let blocked: PlanBreak?

    var body: some View {
        HStack(spacing: 12) {
            FoodThumb(name: food.food.name, food: food.food.id, group: food.food.group)
            VStack(alignment: .leading, spacing: 2) {
                Text(Words.short(food.food.name)).textRole(.headline)
                    .foregroundStyle(.quiet(when: blocked != nil, else: Palette.ink))
                Text(blocked.map(Words.blocked) ?? detail).textRole(.detail).foregroundStyle(.quiet)
            }
            Spacer(minLength: 8)
        }
        .frame(minHeight: 56)
        .contentShape(.rect)
    }

    /// "150 g · 180 kcal · 10 g protein".
    private var detail: String {
        let eaten = food.food.per100g.forGrams(food.grams)
        return [model.amount(food.grams, of: food.food.id), eaten[.energyKcal].map { "\(Words.number($0)) kcal" },
                eaten[.proteinG].map { "\(Words.number($0)) g protein" }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// "Pick from my foods": the whole library; a food that would break a limit says which and cannot be picked (N15: the
/// limits never give way).
struct SwapFromMineView: View {
    @Environment(AppModel.self) private var model
    let row: PlanRow
    let pick: (PlanFood) -> Void
    @State private var foods: [SwapChoice] = []
    @State private var blocked: [FoodRef: PlanBreak] = [:]
    @State private var text = ""

    var body: some View {
        let words = text.trimmingCharacters(in: .whitespaces)
        let shown = words.isEmpty ? foods : foods.filter { $0.food.food.name.localizedCaseInsensitiveContains(words) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if shown.isEmpty {
                    StateLine(text: ScreenLines.noResults)
                } else {
                    RowList(items: shown) { choice in
                        let reason = blocked[choice.id]
                        Button { pick(choice.food) } label: { SwapChoiceRow(food: choice.food, blocked: reason) }
                            .disabled(reason != nil)
                    }
                }
            }
            .padding(16)
        }
        .dayPage()
        .navigationTitle(ScreenLines.pickFromMine)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text)
        .onAppear {
            guard foods.isEmpty else { return }
            blocked = model.swapBlocked(for: row)
            // The foods that fit come first; liked ones before the others.
            foods = model.planFoods.filter { $0.food.id != row.food }
                .sorted {
                    (blocked[$0.food.id] == nil ? 0 : 1, $0.liked ? 0 : 1, $0.food.name)
                        < (blocked[$1.food.id] == nil ? 0 : 1, $1.liked ? 0 : 1, $1.food.name)
                }
                .map(SwapChoice.init)
        }
    }
}
