import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            TodayView(selectedTab: $selectedTab)
                .tabItem { Label("今日", systemImage: "clock.badge.checkmark") }
                .tag(0)
            CalendarView()
                .tabItem { Label("排班日历", systemImage: "calendar") }
                .tag(1)
            ImportView()
                .tabItem { Label("导入排班", systemImage: "square.and.arrow.down") }
                .tag(2)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
                .tag(3)
        }
    }
}

struct TodayView: View {
    @EnvironmentObject private var store: ScheduleStore
    @Binding var selectedTab: Int
    @State private var testSent = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !store.hasAnyShift(inMonthOf: Date()) {
                        uploadBanner
                    }
                    if !store.notificationsAuthorized {
                        notificationBanner
                    }
                    activeShiftCard
                    tomorrowCard
                    testNotificationCard
                }
                .padding()
            }
            .navigationTitle("打卡提醒")
        }
    }

    private var uploadBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("本月排班还没导入", systemImage: "calendar.badge.exclamationmark")
                .font(.headline)
            Text("每月 1 号拿到排班表后导入一次，我就按你的班次提醒上下班打卡。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("去导入排班表") { selectedTab = 2 }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }

    private var notificationBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("通知还没打开", systemImage: "bell.slash")
                .font(.headline)
            Text("没有通知权限，我就没法提醒你打卡。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("打开通知") {
                Task { await store.requestNotifications() }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var activeShiftCard: some View {
        let day = store.activeDay()
        let isYesterdayNight = !Calendar.current.isDateInToday(day)
        VStack(alignment: .leading, spacing: 14) {
            Text(isYesterdayNight ? "昨晚的夜班还没下班" : DateText.fullDay(day))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let shift = store.shift(on: day) {
                HStack {
                    Text(shift.title)
                        .font(.largeTitle.bold())
                        .foregroundStyle(shift.color)
                    Spacer()
                    if shift.isWork {
                        Text("在岗 \(shift.workDurationText)")
                            .font(.subheadline)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(shift.color.opacity(0.15), in: Capsule())
                    }
                }
                Text(shift.windowText)
                    .foregroundStyle(.secondary)

                if shift == .rest {
                    Label("今天休息，不用打卡", systemImage: "bed.double.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                } else {
                    clockButtons(day: day, shift: shift)
                }
            } else {
                Text("今天还没排班")
                    .font(.title2.bold())
                Text("导入排班表，或者先手动选一下今天的班次：")
                    .foregroundStyle(.secondary)
                HStack {
                    ForEach(ShiftType.allCases) { shift in
                        Button(shift.title) { store.setShift(shift, on: day) }
                            .buttonStyle(.bordered)
                            .tint(shift.color)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder
    private func clockButtons(day: Date, shift: ShiftType) -> some View {
        let record = store.record(on: day)

        if let clockIn = record?.clockIn {
            HStack {
                Label("上班打卡 \(DateText.time(clockIn))", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Spacer()
                DatePicker("", selection: Binding(
                    get: { clockIn },
                    set: { store.clockIn(on: day, at: $0) }
                ), displayedComponents: .hourAndMinute)
                .labelsHidden()
            }
            Text("时间不对可以改，下班提醒会跟着重新算。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let expected = shift.expectedClockOut(clockIn: clockIn) {
                if let clockOut = record?.clockOut {
                    Label("下班打卡 \(DateText.time(clockOut))，今天收工 🎉",
                          systemImage: "checkmark.seal.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                } else {
                    TimelineView(.periodic(from: Date(), by: 60)) { context in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("下班打卡时间：\(DateText.dayTime(expected))")
                                .font(.title3.bold())
                            Text(countdownText(to: expected, now: context.date))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button {
                        store.clockOut(on: day, at: Date())
                    } label: {
                        Label("我已下班打卡", systemImage: "rectangle.portrait.and.arrow.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
        } else {
            if let window = shift.clockInWindow(on: day) {
                Text("上班打卡窗口 \(DateText.time(window.start))–\(DateText.time(window.end))，打完卡点下面，我按你的实际时间算下班。")
                    .foregroundStyle(.secondary)
            }
            Button {
                store.clockIn(on: day, at: Date())
            } label: {
                Label("我已上班打卡", systemImage: "hand.tap.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }

        if record?.clockIn != nil {
            Button("撤销今天的打卡记录", role: .destructive) {
                store.clearRecord(on: day)
            }
            .font(.footnote)
        }
    }

    private func countdownText(to target: Date, now: Date) -> String {
        let seconds = target.timeIntervalSince(now)
        if seconds <= 0 {
            return "已经到下班时间了，记得打卡！"
        }
        let totalMinutes = Int(seconds / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "还有 \(hours) 小时 \(minutes) 分钟，我会提前 15 分钟提醒你。"
        }
        return "还有 \(minutes) 分钟，我会提前 15 分钟提醒你。"
    }

    private var testNotificationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("验证通知", systemImage: "bell.badge")
                .font(.headline)
            Text(testSent
                 ? "测试通知已发出，5 秒内应该收到。没收到就检查系统设置里本 App 的通知权限。"
                 : "点下面按钮，5 秒后会收到一条测试通知，验证提醒能正常到达。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                store.sendTestNotification()
                testSent = true
            } label: {
                Label("发送测试通知", systemImage: "paperplane.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder
    private var tomorrowCard: some View {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("明天 · \(DateText.fullDay(tomorrow))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let shift = store.shift(on: tomorrow) {
                    Text("\(shift.title)　\(shift.windowText)")
                        .font(.headline)
                        .foregroundStyle(shift.color)
                } else {
                    Text("还没排班")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }
}
