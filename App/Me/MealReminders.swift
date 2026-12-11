import EZFeedRules
import Foundation
import UIKit
import UserNotifications

/// DR-12, Design T9: one notification when a meal time ends with nothing logged: "No lunch logged." with "Same as
/// yesterday's lunch" (logs without opening the app) and "Open". Planned again after every change, so a logged
/// meal's reminder is taken away. The "Meal reminders" switch in Me turns them off. Never in sample mode.
@MainActor
enum MealReminders {
    nonisolated static let prefix = "meal-"
    nonisolated static let sameAction = "SAME"
    nonisolated static let openAction = "OPEN"

    static func category(_ meal: MealTime) -> String { "MEAL_" + meal.rawValue }

    static func registerCategories() {
        let categories = MealTime.allCases.map { meal in
            UNNotificationCategory(
                identifier: category(meal),
                actions: [
                    UNNotificationAction(identifier: sameAction, title: "Same as yesterday's \(Words.meal(meal))"),
                    UNNotificationAction(identifier: openAction, title: "Open", options: [.foreground]),
                ],
                intentIdentifiers: [])
        }
        UNUserNotificationCenter.current()
            .setNotificationCategories(Set(categories + [PlanReminders.notificationCategory]))
    }

    static func text(_ meal: MealTime) -> String { "No \(Words.meal(meal)) logged." }

    static func schedule(_ model: AppModel) {
        guard !model.launch.isSample, model.storeState == .open else { return }
        let enabled = (model.profile?.mealReminders ?? false) && !model.needsProfile
        let plan = enabled ? MealReminderPlan.due(now: model.now, entries: model.entries,
                                                  typedAt: model.waitingMeals.map(\.eatenAt),
                                                  mealTimes: model.mealTimes, calendar: model.calendar) : []
        let calendar = model.calendar
        Task {
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !plan.isEmpty else { return }
            let status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined {
                guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            } else if status == .denied {
                return
            }
            for reminder in plan {
                let content = UNMutableNotificationContent()
                content.body = text(reminder.meal)
                content.sound = .default
                content.categoryIdentifier = category(reminder.meal)
                content.userInfo = ["meal": reminder.meal.rawValue, "logAt": reminder.logAt.timeIntervalSince1970]
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireAt)
                let request = UNNotificationRequest(
                    identifier: prefix + reminder.day.description + "-" + reminder.meal.rawValue,
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
                try? await center.add(request)
            }
        }
    }
}

/// Owns the app's one model, so a notification button can log while the app stays closed.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let model = AppModel(launch: AppLaunch.current)

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        MealReminders.registerCategories()
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        // N6: "Moved it": the portion's 24 hours start now (E1).
        if response.actionIdentifier == PlanReminders.movedAction {
            guard let batch = (info["batch"] as? String).flatMap(UUID.init), let portion = info["portion"] as? Int
            else { return }
            await MainActor.run {
                let model = self.model
                Task { @MainActor in
                    await model.start()
                    model.movedToFridge(batch: batch, portion: portion)
                }
            }
            return
        }
        guard response.actionIdentifier == MealReminders.sameAction else { return }
        guard let raw = info["meal"] as? String, let meal = MealTime(rawValue: raw),
              let seconds = info["logAt"] as? Double
        else { return }
        let time = Date(timeIntervalSince1970: seconds)
        await MainActor.run {
            let model = self.model
            Task { @MainActor in
                await model.start()
                model.logSameAsBefore(meal, at: time)
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
