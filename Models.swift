import Foundation
import SwiftUI

/// 班次类型。休息日不发任何打卡提醒。
enum ShiftType: String, Codable, CaseIterable, Identifiable {
    case early = "早班"
    case office = "办公班"
    case night = "夜班"
    case rest = "休息"

    var id: String { rawValue }
    var title: String { rawValue }

    var shortTitle: String {
        switch self {
        case .early: return "早"
        case .office: return "办"
        case .night: return "夜"
        case .rest: return "休"
        }
    }

    var color: Color {
        switch self {
        case .early: return .orange
        case .office: return .blue
        case .night: return .indigo
        case .rest: return .green
        }
    }

    var isWork: Bool { self != .rest }

    /// 弹性打卡下，在岗时长固定：
    /// 早班 08:30→19:30 / 09:30→20:30，共 11 小时
    /// 办公班 08:30→17:30 / 09:30→18:30，共 9 小时
    /// 夜班 19:30→次日08:30 / 20:30→次日09:30，共 13 小时
    /// 所以下班时间 = 实际上班打卡时间 + 在岗时长。
    /// 例：早班 09:00 打卡，下班就是 20:00。
    var workDuration: TimeInterval? {
        switch self {
        case .early: return 11 * 3600
        case .office: return 9 * 3600
        case .night: return 13 * 3600
        case .rest: return nil
        }
    }

    var workDurationText: String {
        switch self {
        case .early: return "11 小时"
        case .office: return "9 小时"
        case .night: return "13 小时"
        case .rest: return "—"
        }
    }

    /// 上班打卡窗口（当天）
    func clockInWindow(on day: Date, calendar: Calendar = .current) -> (start: Date, end: Date)? {
        let base = calendar.startOfDay(for: day)
        switch self {
        case .early, .office:
            return (base.adding(hours: 8, minutes: 30), base.adding(hours: 9, minutes: 30))
        case .night:
            return (base.adding(hours: 19, minutes: 30), base.adding(hours: 20, minutes: 30))
        case .rest:
            return nil
        }
    }

    /// 下班打卡窗口（夜班为次日）。还没上班打卡时，用它做暂定提醒；
    /// 一旦记录了实际上班时间，就改用 expectedClockOut 的精确时间。
    func clockOutWindow(on day: Date, calendar: Calendar = .current) -> (start: Date, end: Date)? {
        let base = calendar.startOfDay(for: day)
        switch self {
        case .early:
            return (base.adding(hours: 19, minutes: 30), base.adding(hours: 20, minutes: 30))
        case .office:
            return (base.adding(hours: 17, minutes: 30), base.adding(hours: 18, minutes: 30))
        case .night:
            let next = calendar.date(byAdding: .day, value: 1, to: base) ?? base
            return (next.adding(hours: 8, minutes: 30), next.adding(hours: 9, minutes: 30))
        case .rest:
            return nil
        }
    }

    func expectedClockOut(clockIn: Date) -> Date? {
        guard let duration = workDuration else { return nil }
        return clockIn.addingTimeInterval(duration)
    }

    var windowText: String {
        switch self {
        case .early: return "上班 08:30–09:30 · 下班 19:30–20:30"
        case .office: return "上班 08:30–09:30 · 下班 17:30–18:30"
        case .night: return "上班 19:30–20:30 · 次日下班 08:30–09:30"
        case .rest: return "全天休息，不提醒"
        }
    }
}

struct ClockRecord: Codable, Equatable {
    var clockIn: Date?
    var clockOut: Date?
}

extension Date {
    func adding(hours: Int, minutes: Int) -> Date {
        addingTimeInterval(TimeInterval(hours * 3600 + minutes * 60))
    }

    /// 排班表的存储键，如 2027-01-05
    var dayKey: String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: self)
    }

    static func fromDayKey(_ key: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: key)
    }
}

enum DateText {
    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func dayTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: date)
    }

    static func fullDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: date)
    }

    static func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: date)
    }
}
