import EZFeedRules
import SwiftUI

/// "Logged today" (DR-13): every item logged that food day with its time and amount. A tap opens Check and log with
/// Save and Delete; a swipe left deletes, with the 5-second Undo bar. Past days open the same list from Week.
struct LoggedDayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: FoodDay
    @State private var sheet: CheckItem?
    @State private var mealSheet: MealSheet.Route?

    var body: some View {
        let entries = model.entries(on: day)
        let typed = model.waitingMeals(on: day)
        List {
            // N12: typed meals of this day that are not logged yet.
            ForEach(typed) { meal in
                Button { mealSheet = .init(id: meal.id) } label: { WaitingMealRow(meal: meal) }
                    .buttonStyle(.plain)
                    .listRowBackground(Palette.surface)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button("Delete", systemImage: "trash", role: .destructive) { model.deleteMeal(meal.id, undo: true) }
                    }
            }
            if entries.isEmpty, typed.isEmpty {
                Text(day == model.today ? ScreenLines.nothingLogged : "Not logged")
                    .textRole(.body)
                    .foregroundStyle(Palette.secondary)
                    .listRowBackground(Color.clear)
            }
            ForEach(entries) { entry in
                Button {
                    sheet = .edit(entry)
                } label: {
                    HStack(spacing: 12) {
                        FoodThumb(name: entry.name)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).textRole(.headline).foregroundStyle(Palette.ink)
                            Text(entry.eatenAt.formatted(.dateTime.hour().minute()) + " · " + Words.grams(entry.grams))
                                .textRole(.detail).foregroundStyle(Palette.secondary)
                        }
                        Spacer(minLength: 8)
                        if let kcal = entry.nutrients[.energyKcal] {
                            Text("\(Words.number(kcal)) kcal").textRole(.detail).foregroundStyle(Palette.secondary)
                        }
                    }
                    .frame(minHeight: 56)
                }
                .buttonStyle(.plain)
                .listRowBackground(Palette.surface)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button("Delete", systemImage: "trash", role: .destructive) { model.deleteWithUndo(entry.id) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth, value: entries.map(\.id))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let banner = model.banner {
                LoggedBar(text: banner.text, undo: model.bannerUndo, changeAmount: nil)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .smoothChange(model.banner)
        .sheet(item: $sheet) { CheckAndLogSheet(item: $0) }
        .sheet(item: $mealSheet) { MealSheet(id: $0.id) }
    }

    private var title: String {
        if day == model.today { return "Logged today" }
        return day.start(calendar: model.calendar)
            .formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_GB")))
    }
}
