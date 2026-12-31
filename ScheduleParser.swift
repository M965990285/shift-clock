import Foundation

/// 把各种来源的排班文字解析成 [yyyy-MM-dd: 班次]。
/// 支持的写法（任选其一，混着写也可以）：
///   1 早班 / 2号 夜班 / 3: 休息 / 2027-01-05 办公班
///   CSV/Excel 复制出来的两列：  5,早班   或   5⇥夜
///   只按顺序列班次（从 1 号开始依次排）：早班 早班 夜班 休息 …
/// 识别顺序：先找带完整日期的，再找带日号的，最后才按顺序排。
enum ScheduleParser {

    private static let shiftNames = "早班|办公班|夜班|休息|办公"

    static func parse(text: String, month: Date) -> [String: ShiftType] {
        let calendar = Calendar.current
        let comps = calendar.dateComponents([.year, .month], from: month)
        guard let year = comps.year, let monthNumber = comps.month,
              let monthStart = calendar.date(from: comps),
              let dayCount = calendar.range(of: .day, in: .month, for: monthStart)?.count
        else { return [:] }

        func key(day: Int) -> String? {
            guard (1...dayCount).contains(day),
                  let date = calendar.date(from: DateComponents(year: year, month: monthNumber, day: day))
            else { return nil }
            return date.dayKey
        }

        var result: [String: ShiftType] = [:]

        // 1) 完整日期：2027-01-05 早班 / 2027年1月5日 夜班
        let fullDatePattern = #"(20\d{2})\s*[-/年]\s*(\d{1,2})\s*[-/月]\s*(\d{1,2})\s*日?[^\n早办夜休]{0,12}?("# + shiftNames + ")"
        for match in matches(fullDatePattern, in: text) {
            guard match.count >= 5,
                  let y = Int(match[1]), let m = Int(match[2]), let d = Int(match[3]),
                  let shift = shift(from: match[4]),
                  let date = calendar.date(from: DateComponents(year: y, month: m, day: d))
            else { continue }
            result[date.dayKey] = shift
        }
        if !result.isEmpty { return result }

        // 2) 日号 + 班次：1 早班 / 2号：夜班 / 3,休息 / 4⇥办
        let dayPattern = #"(?<!\d)(\d{1,2})\s*[日号]?\s*[:：,，、\t ]\s*("# + shiftNames + #"|早|办|夜|休)(?![\u4e00-\u9fa5])"#
        for match in matches(dayPattern, in: text) {
            guard match.count >= 3,
                  let d = Int(match[1]),
                  let shift = shift(from: match[2]),
                  let k = key(day: d)
            else { continue }
            result[k] = shift
        }
        if !result.isEmpty { return result }

        // 3) 只按顺序列班次，从 1 号开始依次填
        let sequencePattern = "(" + shiftNames + ")"
        let tokens = matches(sequencePattern, in: text).compactMap { $0.count >= 2 ? shift(from: $0[1]) : nil }
        guard tokens.count >= 7 else { return [:] }
        for (index, shift) in tokens.prefix(dayCount).enumerated() {
            if let k = key(day: index + 1) {
                result[k] = shift
            }
        }
        return result
    }

    static func shift(from token: String) -> ShiftType? {
        switch token {
        case "早班", "早": return .early
        case "办公班", "办公", "办": return .office
        case "夜班", "夜": return .night
        case "休息", "休": return .rest
        default: return nil
        }
    }

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsText = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)).map { match in
            (0..<match.numberOfRanges).map { i in
                let range = match.range(at: i)
                return range.location == NSNotFound ? "" : nsText.substring(with: range)
            }
        }
    }
}
