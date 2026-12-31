import Foundation
import UserNotifications

enum NotificationManager {

    private struct Planned {
        let date: Date
        let id: String
        let title: String
        let body: String
    }

    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// 首页「测试通知」按钮：5 秒后发一条测试通知，
    /// 用来验证通知权限、横幅和声音都正常。
    static func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "打卡提醒 · 测试通知"
        content.body = "收到这条就说明通知正常，上下班提醒会准时到 ✅"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: "test-notification",
                                            content: content,
                                            trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    /// 重新排布全部本地通知。
    ///
    /// iOS 只允许一个 App 最多挂 64 条待发通知，所以这里按时间顺序
    /// 只排最近的 60 条（大约覆盖未来两周多的班次）。App 每次打开、
    /// 每次导入排班、每次打卡时都会重新排，窗口会自动往后滚动。
    static func reschedule(shifts: [String: ShiftType],
                           records: [String: ClockRecord],
                           advanceMinutes: Int) {
        let center = UNUserNotificationCenter.current()
        let now = Date()
        let calendar = Calendar.current
        var planned: [Planned] = []

        // 每月 1 号 09:00 提醒上传当月排班表（排未来 3 个月）
        for offset in 0..<3 {
            guard let month = calendar.date(byAdding: .month, value: offset, to: now),
                  let first = calendar.date(from: calendar.dateComponents([.year, .month], from: month))
            else { continue }
            let fire = first.adding(hours: 9, minutes: 0)
            if fire > now {
                planned.append(Planned(
                    date: fire,
                    id: "upload-\(first.dayKey)",
                    title: "上传本月排班表",
                    body: "今天是 1 号，把这个月的排班表导入「打卡提醒」，我来按班次提醒你上下班打卡。"
                ))
            }
        }

        // 从昨天开始看：昨晚的夜班今早还要提醒下班。
        for offset in -1...45 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  let shift = shifts[day.dayKey],
                  shift.isWork,
                  let inWindow = shift.clockInWindow(on: day),
                  let outWindow = shift.clockOutWindow(on: day)
            else { continue }

            let record = records[day.dayKey]
            let key = day.dayKey

            if record?.clockIn == nil {
                // 上班提醒：窗口开始前 advanceMinutes 分钟
                planned.append(Planned(
                    date: inWindow.start.addingTimeInterval(TimeInterval(-advanceMinutes * 60)),
                    id: "\(key)-in-early",
                    title: "\(shift.title) · 准备上班打卡",
                    body: "打卡窗口 \(DateText.time(inWindow.start))–\(DateText.time(inWindow.end))，别忘了打卡。打完在 App 里点一下，我按你的实际时间算下班。"
                ))
                // 窗口快结束还没打卡的兜底提醒（打过卡后会被取消重排）
                planned.append(Planned(
                    date: inWindow.end.addingTimeInterval(-15 * 60),
                    id: "\(key)-in-last",
                    title: "\(shift.title) · 还没上班打卡？",
                    body: "打卡窗口 \(DateText.time(inWindow.end)) 就结束了，还没打的话现在赶紧打。"
                ))
            }

            if record?.clockOut == nil {
                if let clockIn = record?.clockIn, let expected = shift.expectedClockOut(clockIn: clockIn) {
                    // 已知实际上班时间：下班提醒精确到分钟
                    planned.append(Planned(
                        date: expected.addingTimeInterval(-15 * 60),
                        id: "\(key)-out-early",
                        title: "\(shift.title) · 快下班了",
                        body: "你 \(DateText.time(clockIn)) 上班打的卡，\(DateText.time(expected)) 可以下班打卡了，还有 15 分钟。"
                    ))
                    planned.append(Planned(
                        date: expected,
                        id: "\(key)-out-now",
                        title: "\(shift.title) · 下班打卡",
                        body: "到点了：\(DateText.time(clockIn)) 上班 + \(shift.workDurationText)，现在 \(DateText.time(expected)) 下班打卡。"
                    ))
                } else if record?.clockIn == nil {
                    // 还不知道实际上班时间，先按下班窗口开始前 15 分钟暂定提醒
                    planned.append(Planned(
                        date: outWindow.start.addingTimeInterval(-15 * 60),
                        id: "\(key)-out-window",
                        title: "\(shift.title) · 下班打卡窗口快到了",
                        body: "下班窗口 \(DateText.dayTime(outWindow.start))–\(DateText.time(outWindow.end))。如果你在 App 里记了上班时间，我会改成你的精确下班时间提醒。"
                    ))
                }
            }
        }

        let upcoming = planned
            .filter { $0.date > now.addingTimeInterval(5) }
            .sorted { $0.date < $1.date }
            .prefix(60)

        // 清掉旧排班通知再重排，但保留刚发的测试通知
        center.getPendingNotificationRequests { pending in
            let staleIDs = pending.map(\.identifier).filter { $0 != "test-notification" }
            center.removePendingNotificationRequests(withIdentifiers: staleIDs)
            for item in upcoming {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                                         from: item.date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
                center.add(request)
            }
        }
    }
}
