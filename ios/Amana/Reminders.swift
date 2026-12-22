import Foundation
import UserNotifications

/// Local notifications for each block's time. The page sends the next 7 days of reminders; they are replaced on every change.
enum Reminders {
    static let playAction = "BISMILLAH"
    private static let prefix = "block-"

    static func requestIfUndecided() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined { requestPermission() } else { reportPermission() }
        }
    }

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            reportPermission()
        }
    }

    static func reportPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let status: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral: status = "granted"
            case .denied: status = "denied"
            default: status = "default"
            }
            DispatchQueue.main.async { Bridge.shared.sendPermission(status) }
        }
    }

    static func schedule(_ items: [[String: Any]]) {
        let center = UNUserNotificationCenter.current()

        // One category per button wording ("Bismillah ▶" / "بسم الله ▶"); its action starts the block.
        let buttons = Set(items.compactMap { $0["button"] as? String })
        center.setNotificationCategories(Set(buttons.map { button in
            UNNotificationCategory(identifier: categoryID(button),
                                   actions: [UNNotificationAction(identifier: playAction, title: button, options: [.foreground])],
                                   intentIdentifiers: [], options: [])
        }))

        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            for item in items {
                guard let id = item["id"] as? String,
                      let year = item["year"] as? Int, let month = item["month"] as? Int, let day = item["day"] as? Int,
                      let hour = item["hour"] as? Int, let minute = item["minute"] as? Int,
                      let block = item["block"] as? Int else { continue }
                let content = UNMutableNotificationContent()
                content.title = item["title"] as? String ?? ""
                content.body = item["body"] as? String ?? ""
                content.sound = .default
                content.threadIdentifier = "amana"
                content.userInfo = ["block": block]
                if let button = item["button"] as? String { content.categoryIdentifier = categoryID(button) }
                let when = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
                let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
                center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }

    private static func categoryID(_ button: String) -> String {
        button.range(of: "\\p{Arabic}", options: .regularExpression) != nil ? "block-ar" : "block-latin"
    }
}
