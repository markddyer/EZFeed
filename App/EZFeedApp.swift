import SwiftUI

/// EZFeed's entry point. EZFeedDev reads the sample launch flags (DX5); EZFeed never does.
@main
struct EZFeedApp: App {
    /// Owns the one `AppModel`, so a reminder's button can log with the app closed (DR-12).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        // E53: prove the app is genuine in the background at first launch, so the first AI job
        // does not wait for it. Never in sample mode or the simulator.
        AttestAtLaunch.startIfNeeded(launch: AppLaunch.current)
        #if EZFEED_DEV
        // Spike 0c: only with the launch flag `-aiSpike photo`.
        PhotoSpike.runIfAsked()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(launch: delegate.model.launch)
                .environment(delegate.model)
        }
        // E59: Sunday 18:00, with the app closed.
        .backgroundTask(.appRefresh(WeekPlanScheduler.identifier)) {
            await WeekPlanScheduler.run(delegate.model)
        }
    }
}
