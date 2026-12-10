import BackgroundTasks
import EZFeedRules
import Foundation

/// E59, DR-24: next week's plan, every Sunday at 18:00. iOS decides when the app may wake; when it did not (or Health
/// could not be read with the phone locked), the first open after Sunday 18:00 makes the plan (`AppModel.planIfDue`).
@MainActor
enum WeekPlanScheduler {
    /// One per app, so EZFeed and EZFeedDev do not share it; `project.yml` lists the same name.
    nonisolated static let identifier = (Bundle.main.bundleIdentifier ?? "com.tracker.ezfeed") + ".weekplan"

    /// Asks iOS to wake the app at the next Sunday 18:00. Asking again replaces the earlier request.
    static func schedule(_ model: AppModel) {
        guard !model.launch.isSample else { return }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = PlanWeek.nextRun(after: model.now, calendar: model.calendar)
        // A refusal (Background App Refresh off) changes nothing: the first open after Sunday 18:00 makes the plan.
        Task { try? await BGTaskScheduler.shared.submitTaskRequest(request) }
    }

    static func run(_ model: AppModel) async {
        schedule(model)
        await model.start()
        model.reload()
        await model.planIfDue()
    }
}
