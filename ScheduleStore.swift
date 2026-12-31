import Foundation

@MainActor
final class ScheduleStore: ObservableObject {
    @Published private(set) var shifts: [String: ShiftType] = [:]
    @Published private(set) var records: [String: ClockRecord] = [:]
    @Published var advanceMinutes: Int {
        didSet {
            UserDefaults.standard.set(advanceMinutes, forKey: "advanceMinutes")
            rescheduleNotifications()
        }
    }
    @Published var notificationsAuthorized = false

    private let shiftsKey = "shifts.v1"
    private let recordsKey = "records.v1"

    init() {
        let savedAdvance = UserDefaults.standard.integer(forKey: "advanceMinutes")
        advanceMinutes = savedAdvance == 0 ? 30 : savedAdvance
        shifts = Self.load([String: ShiftType].self, key: shiftsKey) ?? [:]
        records = Self.load([String: ClockRecord].self, key: recordsKey) ?? [:]
    }

    // MARK: - 查询

    func shift(on day: Date) -> ShiftType? {
        shifts[day.dayKey]
    }

    func record(on day: Date) -> ClockRecord? {
        records[day.dayKey]
    }

    func hasAnyShift(inMonthOf date: Date) -> Bool {
        let prefix = String(date.dayKey.prefix(7)) // yyyy-MM
        return shifts.keys.contains { $0.hasPrefix(prefix) }
    }

    func counts(inMonthOf date: Date) -> [(ShiftType, Int)] {
        let prefix = String(date.dayKey.prefix(7))
        return ShiftType.allCases.map { type in
            (type, shifts.filter { $0.key.hasPrefix(prefix) && $0.value == type }.count)
        }
    }

    /// 当前正在进行的班次所在日期。
    /// 昨晚夜班还没下班打卡时，返回昨天；否则返回今天。
    func activeDay(now: Date = Date()) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
           shift(on: yesterday) == .night,
           let record = record(on: yesterday),
           record.clockIn != nil, record.clockOut == nil {
            return yesterday
        }
        return today
    }

    // MARK: - 修改排班

    func setShift(_ shift: ShiftType?, on day: Date) {
        if let shift {
            shifts[day.dayKey] = shift
        } else {
            shifts.removeValue(forKey: day.dayKey)
        }
        saveShifts()
        rescheduleNotifications()
    }

    /// 导入一个月排班：只覆盖导入里出现的日期，其它日期保留。
    func applyImported(_ imported: [String: ShiftType]) {
        for (key, shift) in imported {
            shifts[key] = shift
        }
        saveShifts()
        rescheduleNotifications()
    }

    // MARK: - 打卡

    func clockIn(on day: Date, at time: Date) {
        var record = records[day.dayKey] ?? ClockRecord()
        record.clockIn = time
        records[day.dayKey] = record
        saveRecords()
        rescheduleNotifications()
    }

    func clockOut(on day: Date, at time: Date) {
        var record = records[day.dayKey] ?? ClockRecord()
        record.clockOut = time
        records[day.dayKey] = record
        saveRecords()
        rescheduleNotifications()
    }

    func clearRecord(on day: Date) {
        records.removeValue(forKey: day.dayKey)
        saveRecords()
        rescheduleNotifications()
    }

    func clearAll() {
        shifts = [:]
        records = [:]
        saveShifts()
        saveRecords()
        rescheduleNotifications()
    }

    // MARK: - 通知

    func refreshNotificationStatus() async {
        let status = await NotificationManager.authorizationStatus()
        notificationsAuthorized = (status == .authorized || status == .provisional)
    }

    func requestNotifications() async {
        notificationsAuthorized = await NotificationManager.requestAuthorization()
        rescheduleNotifications()
    }

    func sendTestNotification() {
        NotificationManager.sendTestNotification()
    }

    func rescheduleNotifications() {
        NotificationManager.reschedule(shifts: shifts,
                                       records: records,
                                       advanceMinutes: advanceMinutes)
    }

    // MARK: - 持久化

    private func saveShifts() { Self.save(shifts, key: shiftsKey) }
    private func saveRecords() { Self.save(records, key: recordsKey) }

    private static func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
