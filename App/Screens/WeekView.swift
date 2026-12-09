import EZFeedRules
import SwiftUI

/// The Week tab before the Planner (step 5): "No plan yet." (DR-10), then the oily fish line (N16) and the last 7
/// food days. A day with fewer than 3 eating times reads "Not logged" (DR-9, CEO-11); a tap opens its list to change
/// it (DR-13).
struct WeekView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageTitle(title: "Week", line: ScreenLines.noPlan)
                    Text("Last 7 days").textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    if let fish = model.oilyFishWeek {
                        let line = Words.oilyFishWeek(fish.portions, aim: fish.aim, limit: fish.limit)
                        // N16 and N3: over the limit warns; under the aim is only shown, never nagged.
                        if fish.portions > fish.limit {
                            WarningLine(text: line)
                        } else {
                            StateLine(text: line, symbol: "fish")
                        }
                    }
                    RowList(items: model.lastSevenDays) { day in
                        NavigationLink(value: day) { DayRow(day: day) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, PageTitle.topSpace)
                .padding(.bottom, 24)
            }
            .background(Palette.background)
            .navigationDestination(for: FoodDay.self) { LoggedDayView(day: $0) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }
}

/// One food day: its short name and date, then its energy and item count, or "Not logged" (DR-9, CEO-11).
struct DayRow: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    var body: some View {
        row(day)
    }

    private func row(_ day: FoodDay) -> some View {
        let entries = model.entries(on: day)
        let kcal = entries.compactMap { $0.nutrients[.energyKcal] }.reduce(0, +)
        let isToday = day == model.today
        let logged = isToday || LogQueries.isLoggedDay(day, entries: entries)
        let start = day.start(calendar: model.calendar)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(start.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_GB"))))
                    .textRole(.headline)
                    .foregroundStyle(isToday ? Palette.action : Palette.ink)
                Text(isToday ? "Today" : start.formatted(.dateTime.day()))
                    .textRole(.small)
                    .foregroundStyle(Palette.secondary)
            }
            .frame(width: 52, alignment: .leading)
            Text(logged ? "\(Words.number(kcal)) kcal · \(entries.count) items" : "Not logged")
                .textRole(.body)
                .foregroundStyle(logged ? Palette.ink : Palette.secondary)
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Palette.secondary)
        }
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}
