import SwiftUI
import UserNotifications

/// App 在前台时也弹出通知横幅并响铃，
/// 这样测试通知和打卡提醒在打开 App 时也能看到。
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }
}

@main
struct ShiftClockReminderApp: App {
    @StateObject private var store = ScheduleStore()
    @Environment(\.scenePhase) private var scenePhase
    private let presenter = NotificationPresenter()

    init() {
        UNUserNotificationCenter.current().delegate = presenter
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    await store.refreshNotificationStatus()
                    if !store.notificationsAuthorized {
                        await store.requestNotifications()
                    }
                    store.rescheduleNotifications()
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        // 每次打开 App 都把通知窗口往后滚动
                        store.rescheduleNotifications()
                        Task { await store.refreshNotificationStatus() }
                    }
                }
        }
    }
}
