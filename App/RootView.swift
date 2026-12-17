import SwiftUI

/// The five tabs (DR-31), after the store opens and the profile is set. Each has one job. The time-of-day colours run
/// edge to edge under both screens (D11, D12).
struct RootView: View {
    let launch: AppLaunch
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    /// DR-46: light, dark, or as the phone is set.
    @AppStorage(Appearance.key) private var appearance = Appearance.auto
    @State private var tab: Place

    init(launch: AppLaunch) {
        self.launch = launch
        _tab = State(initialValue: launch.screen.tab)
    }

    var body: some View {
        Group {
            #if EZFEED_DEV
            if launch.screen == .styles {
                StylesPage()
            } else {
                main
            }
            #else
            main
            #endif
        }
        .followsTheDay()
        .preferredColorScheme(appearance.scheme)  // DR-46: the whole app, with its sheets
        .task {
            model.activeSince = Date()
            await model.start()
            WeekPlanScheduler.schedule(model)
            // E59: Sunday's plan, at the first open after Sunday 18:00, beside the AI catch-up.
            async let planned: Void = model.planIfDue()
            await model.catchUpAI()
            await planned
            #if EZFEED_DEV
            // tools/show-screen.sh waits for this line before it takes the screenshot.
            guard launch.isSample else { return }
            try? await Task.sleep(for: .milliseconds(600))
            // DX19: the window's width tells the tool when the Duo simulator is closed (382 points) or open (951).
            let wide = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 0
            SampleLaunch.say("sample: \(launch.screen.rawValue) ready, \(Int(wide.rounded())) wide")
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, model.storeState == .open else { return }
            model.activeSince = Date()
            model.reload()
            Task {
                await model.readHealthIfReady()
                async let planned: Void = model.planIfDue()
                await model.catchUpAI()
                await planned
            }
        }
    }

    @ViewBuilder private var main: some View {
        switch model.storeState {
        case .loading:
            GlowBackground().ignoresSafeArea()
        case .failed:
            StoreFailedView()
        case .open:
            if !model.healthChecked {
                // A moment while Health is read, so the first-run screen never flashes (owner, 9 Dec 2026).
                GlowBackground().ignoresSafeArea()
            } else if model.needsProfile {
                ProfileSetupView()
            } else if model.needsKitchenStep {
                KitchenListView()
            } else {
                tabs
            }
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Eat", systemImage: "fork.knife", value: Place.eat) { EatView().inTab(.eat) }
            Tab(ScreenLines.today, systemImage: "chart.pie.fill", value: Place.today) { TodayView().inTab(.today) }
            Tab(ScreenLines.plan, systemImage: "calendar", value: Place.plan) { PlanView().inTab(.plan) }
            Tab(ScreenLines.shoppingTab, systemImage: "cart.fill", value: Place.shopping) {
                ShoppingView().inTab(.shopping)
            }
            Tab(ScreenLines.recipes, systemImage: "book.closed.fill", value: Place.recipes) {
                RecipesView().inTab(.recipes)
            }
        }
        .tint(Palette.action)
    }
}

private extension View {
    /// The app's "tap here" colour for the tab's controls, not the tab bar's.
    func inTab(_ place: Place) -> some View { tint(Palette.link) }
}

/// DX-T5, DR-10: the store would not open. Nothing is deleted or reset (DX15); "Try again" opens it again.
struct StoreFailedView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WarningLine(text: ScreenLines.storeFailed)
            Button("Try again") { Task { await model.retryStore() } }
                .buttonStyle(FilledButtonStyle())
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dayPage()
    }
}
