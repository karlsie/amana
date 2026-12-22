import SwiftUI
import UserNotifications

@main
struct AmanaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            // The page draws its own safe-area padding (viewport-fit=cover).
            WebView()
                .ignoresSafeArea()
                .background(Color("LaunchBackground").ignoresSafeArea())
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // While the app is open the page shows its own reminder card, so only play the sound and keep it in the list.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.list, .sound])
    }

    // Tapping a reminder opens its block; the "Bismillah ▶" button starts it straight away.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let block = response.notification.request.content.userInfo["block"] as? Int {
            let start = response.actionIdentifier == Reminders.playAction
            DispatchQueue.main.async { Bridge.shared.openBlock(block, start: start) }
        }
        completionHandler()
    }
}
