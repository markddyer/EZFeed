import EZFeedRules
import SwiftUI

/// A planned day (DR-3): what is eaten, what is planned, and its nutrients.
struct PlanDayView: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { PlanDayContent(day: day) }
                .padding(16)
        }
        .background(Palette.background)
        .navigationTitle(PlanDayContent.title(day, model))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The same on the open screen's right half.
struct PlanDayContent: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    static func title(_ day: FoodDay, _ model: AppModel) -> String {
        day.start(calendar: model.calendar)
            .formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_GB")))
    }

    var body: some View {
        let eaten = model.entries(on: day)
        let rows = model.rows(on: day).filter { !model.isEaten($0) }
        if !eaten.isEmpty {
            NavigationLink(value: LoggedRoute(day: day)) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
                    Text("\(eaten.count) eaten: " + eaten.map { Words.short($0.name) }.joined(separator: " · "))
                        .textRole(.detail).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.secondary)
                }
                .surface(padding: 14)
            }
            .buttonStyle(.plain)
        }
        if day >= model.today, model.planOn {
            if rows.isEmpty {
                if eaten.isEmpty { StateLine(text: ScreenLines.nothingPlanned) }
            } else {
                VStack(spacing: 0) { PlanRows(rows: rows) }
                    .surface(padding: 0)
                    .smoothChange(rows)
            }
        } else if eaten.isEmpty {
            StateLine(text: "Not logged")
        }
        if !rows.isEmpty || !eaten.isEmpty { NutrientsTodayCard(day: day, withPlan: true) }
    }
}

/// "Logged today", or the same list for another day.
struct LoggedRoute: Hashable {
    let day: FoodDay
}
