import EZFeedRules
import SwiftUI

/// What opens from Today.
enum TodayRoute: Hashable { case vitamins, me }

/// Today (DR-31): "How am I doing?" The rings, what is low, and what was eaten. The button with a person opens Me. Open:
/// the rings on the left, what was eaten on the right.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var path = NavigationPath()
    @State private var opened = false

    var body: some View {
        NavigationStack(path: $path) {
            TabPage { open in
                PageTitle(title: ScreenLines.today, line: Words.date(model.today.start(calendar: model.calendar)))
                DayNumbers()
                if !open { EatenList() }
            } second: {
                EatenList().padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                if model.banner != nil { BannerBar().pinnedBottom() }
            }
            .smoothChange(model.banner)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ScreenLines.me, systemImage: "person.fill") { path.append(TodayRoute.me) }
                }
            }
            .navigationDestination(for: TodayRoute.self) { route in
                switch route {
                case .vitamins: VitaminsView()
                case .me: MeView().place(.me)
                }
            }
            .navigationDestination(for: MeRoute.self) { $0.page.place(.me) }
            .navigationDestination(for: Food.self) { FoodDetailView(food: $0).place(.me) }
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

/// Vitamins and salt, one tap from Today (DR-31).
struct VitaminsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SubPage(title: ScreenLines.vitaminsAndSalt) { NutrientsCard(day: model.today) }
    }
}
