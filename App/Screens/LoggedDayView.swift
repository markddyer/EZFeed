import EZFeedRules
import SwiftUI

/// A past day from Plan's "Last week" (DR-13): every item logged that food day, to change or delete, with Undo.
struct LoggedDayView: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    var body: some View {
        SubPage(title: Words.weekday(day, calendar: model.calendar),
                line: Words.date(day.start(calendar: model.calendar))) {
            EatenList(day: day)
        }
        .safeAreaInset(edge: .bottom) {
            if model.banner != nil { BannerBar().pinnedBottom() }
        }
        .smoothChange(model.banner)
    }
}
