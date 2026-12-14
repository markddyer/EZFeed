import EZFeedRules
import SwiftUI

/// What opens from Today. The vitamins are a day's: today's, or a past day's (DR-40).
enum TodayRoute: Hashable {
    case vitamins(FoodDay)
    case me
}

/// Today (DR-31): "How am I doing?" The rings, what is low, and what was eaten. The button with a person opens Me. Open:
/// the rings on the left, what was eaten on the right. DR-40 (R18): the date's arrows step back as far as 6 food days;
/// a past day shows its own rings and its "Eaten" list, to change or delete (DR-13).
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var path = NavigationPath()
    @State private var opened = false
    /// Food days back from today: 0 to `DayStepper.furthest`.
    @State private var back = 0

    /// Nil: today.
    private var past: FoodDay? { back == 0 ? nil : model.today.adding(days: -back, calendar: model.calendar) }

    var body: some View {
        NavigationStack(path: $path) {
            TabPage(allDay: true) { open in
                VStack(alignment: .leading, spacing: 2) {
                    PageTitle(title: past.map { Words.weekday($0, calendar: model.calendar) } ?? ScreenLines.today)
                    DayStepper(back: $back)
                }
                DayNumbers(day: past)
                if !open { EatenList(day: past, titled: true) }
            } second: {
                EatenList(day: past, titled: true).padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                if model.banner != nil { BannerBar().pinnedBottom() }
            }
            .smoothChange(model.banner)
            .smoothChange(back)
            // A new food day starts at today again.
            .onChange(of: model.today) { back = 0 }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ScreenLines.me, systemImage: "person.fill") { path.append(TodayRoute.me) }
                }
            }
            .navigationDestination(for: TodayRoute.self) { route in
                switch route {
                case .vitamins(let day): VitaminsView(day: day)
                case .me: MeView()
                }
            }
            .navigationDestination(for: MeRoute.self) { $0.page }
            .navigationDestination(for: Food.self) { FoodDetailView(food: $0) }
        }
        .onAppear {
            // EZFeedDev: `-openScreen me` and `aiUse` open straight on their page.
            guard !opened else { return }
            opened = true
            if [.me, .aiUse].contains(model.launch.screen) { path.append(TodayRoute.me) }
            if model.launch.screen == .aiUse { path.append(MeRoute.aiUse) }
        }
    }
}

/// Vitamins and salt, one tap from Today (DR-31): the day's that Today shows.
struct VitaminsView: View {
    @Environment(AppModel.self) private var model
    let day: FoodDay

    var body: some View {
        SubPage(title: ScreenLines.vitaminsAndSalt,
                line: day == model.today ? nil : Words.date(day.start(calendar: model.calendar))) {
            NutrientsCard(day: day)
        }
    }
}

/// DR-40 (R18): the date with an arrow each side: back one food day at a time, as far as 6 days, and forward to today.
struct DayStepper: View {
    @Environment(AppModel.self) private var model
    @Binding var back: Int

    /// The log keeps 21 days in memory; a week back is what the owner asked for.
    static let furthest = 6

    var body: some View {
        let day = model.today.adding(days: -back, calendar: model.calendar)
        HStack(spacing: 8) {
            arrow(ScreenLines.dayBefore, "chevron.left", on: back < Self.furthest) { back += 1 }
            Text(Words.date(day.start(calendar: model.calendar)))
                .textRole(.detail)
                .foregroundStyle(.quiet)
                .onPage()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .contentTransition(.numericText())
            arrow(ScreenLines.dayAfter, "chevron.right", on: back > 0) { back -= 1 }
        }
    }

    private func arrow(_ name: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(name, systemImage: symbol) { withAnimation(.smooth) { action() } }
            .labelStyle(.iconOnly)
            .textRole(.headline)
            .foregroundStyle(Palette.ink)
            .frame(width: 44, height: 44)
            .background(.box, in: .circle)
            .contentShape(.circle)
            .disabled(!on)
            .opacity(on ? 1 : 0.35)
    }
}
