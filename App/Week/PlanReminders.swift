import EZFeedRules
import Foundation
import UserNotifications

/// N6: "Move chilli portion 3 to the fridge", the evening before it is eaten, with "Moved it" on the notification
/// (its 24 hours start at that tap, E1). Planned again after every change. Never in sample mode.
@MainActor
enum PlanReminders {
    nonisolated static let prefix = "move-"
    nonisolated static let category = "MOVE_PORTION"
    nonisolated static let movedAction = "MOVED"

    static var notificationCategory: UNNotificationCategory {
        UNNotificationCategory(
            identifier: category,
            actions: [UNNotificationAction(identifier: movedAction, title: ScreenLines.movedIt)],
            intentIdentifiers: [])
    }

    /// The reminders still to come.
    static func due(_ model: AppModel) -> [PlanPortions.Move] {
        guard model.planOn else { return [] }
        return (model.plan.portions?.moves ?? []).filter { $0.moveAt > model.now }
    }

    static func schedule(_ model: AppModel) {
        guard !model.launch.isSample, model.storeState == .open else { return }
        let moves = due(model)
        let calendar = model.calendar
        Task {
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !moves.isEmpty else { return }
            let status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined {
                guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            } else if status == .denied {
                return
            }
            for move in moves {
                let content = UNMutableNotificationContent()
                content.body = Words.move(name: move.name, portion: move.portion)
                content.sound = .default
                content.categoryIdentifier = category
                content.userInfo = ["batch": move.batch.uuidString, "portion": move.portion]
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: move.moveAt)
                try? await center.add(UNNotificationRequest(
                    identifier: prefix + move.batch.uuidString + "-\(move.portion)", content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }
}
