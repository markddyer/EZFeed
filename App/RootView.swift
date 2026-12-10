import SwiftUI

/// The four tabs (DR-4), after the store opens and the profile is set. The background runs edge to edge under both
/// screens (D12).
struct RootView: View {
    let launch: AppLaunch
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppScreen

    init(launch: AppLaunch) {
        self.launch = launch
        let first: AppScreen = switch launch.screen {
        case .styles: .today
        case .aiUse: .me
        case .recipe: .food
        default: launch.screen
        }
        _tab = State(initialValue: first)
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
            SampleLaunch.say("sample: \(launch.screen.rawValue) ready")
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
            Palette.background.ignoresSafeArea()
        case .failed:
            StoreFailedView()
        case .open:
            if !model.healthChecked {
                // A moment while Health is read, so the first-run screen never flashes (owner, 9 Dec 2026).
                Palette.background.ignoresSafeArea()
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
            Tab("Today", systemImage: "sun.max", value: AppScreen.today) { TodayView() }
            Tab("Week", systemImage: "calendar", value: AppScreen.week) { WeekView() }
            Tab("Food", systemImage: "fork.knife", value: AppScreen.food) { FoodView() }
            Tab("Me", systemImage: "person", value: AppScreen.me) { MeView() }
        }
        .tint(Palette.action)
    }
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
        .background(Palette.background.ignoresSafeArea())
    }
}
