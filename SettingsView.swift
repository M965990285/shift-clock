import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var store: ScheduleStore
    @State private var showClearConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("上班提醒") {
                    Picker("提前多久提醒", selection: $store.advanceMinutes) {
                        ForEach([10, 15, 30, 45, 60], id: \.self) { minutes in
                            Text("\(minutes) 分钟").tag(minutes)
                        }
                    }
                    Text("在打卡窗口开始前提醒你准备打卡；窗口结束前 15 分钟如果还没记打卡，会再提醒一次。下班则在你的精确下班时间前 15 分钟和到点时各提醒一次。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("班次规则") {
                    ForEach(ShiftType.allCases) { shift in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(shift.title)
                                .bold()
                                .foregroundStyle(shift.color)
                            Text(shift.windowText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if shift.isWork {
                                Text("下班 = 上班打卡时间 + \(shift.workDurationText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    Text("例子：早班 09:00 上班打卡，下班提醒就是 20:00；夜班 20:10 打卡，次日 09:10 下班。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("通知") {
                    HStack {
                        Text("通知权限")
                        Spacer()
                        Text(store.notificationsAuthorized ? "已打开" : "未打开")
                            .foregroundStyle(store.notificationsAuthorized ? .green : .red)
                    }
                    if !store.notificationsAuthorized {
                        Button("打开通知权限") {
                            Task { await store.requestNotifications() }
                        }
                        Button("去系统设置里打开") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                    Text("iOS 最多允许挂 64 条待发通知，所以 App 只排最近约两周的提醒，每次打开 App 会自动往后滚动。隔几天打开一次就行，打卡时本来也要打开。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button("清空全部排班和打卡记录", role: .destructive) {
                        showClearConfirm = true
                    }
                }
            }
            .navigationTitle("设置")
            .confirmationDialog("确定清空吗？排班和打卡记录都会删掉，提醒也会取消。",
                                isPresented: $showClearConfirm,
                                titleVisibility: .visible) {
                Button("清空", role: .destructive) { store.clearAll() }
                Button("取消", role: .cancel) {}
            }
            .task { await store.refreshNotificationStatus() }
        }
    }
}
