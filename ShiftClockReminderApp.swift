import SwiftUI

@main
struct ShiftClockReminderApp: App {
    @StateObject private var store = ScheduleStore()
    @Environment(\.scenePhase) private var scenePhase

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
