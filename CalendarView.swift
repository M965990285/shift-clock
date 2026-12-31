import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var store: ScheduleStore
    @State private var displayedMonth = Calendar.current.startOfDay(for: Date())
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    monthHeader
                    weekdayHeader
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(0..<leadingBlanks, id: \.self) { _ in
                            Color.clear.frame(height: 52)
                        }
                        ForEach(daysInMonth, id: \.self) { day in
                            dayCell(day)
                        }
                    }
                    summary
                    editor
                }
                .padding()
            }
            .navigationTitle("排班日历")
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                moveMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(DateText.monthTitle(displayedMonth))
                .font(.title3.bold())
            Spacer()
            Button {
                moveMonth(1)
            } label: {
                Image(systemName: "chevron.right")
            }
            Button("本月") {
                displayedMonth = calendar.startOfDay(for: Date())
                selectedDay = calendar.startOfDay(for: Date())
            }
            .font(.subheadline)
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: 6) {
            ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { name in
                Text(name)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let shift = store.shift(on: day)
        let isToday = calendar.isDateInToday(day)
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
        return Button {
            selectedDay = day
        } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.subheadline.bold())
                Text(shift?.shortTitle ?? "·")
                    .font(.caption.bold())
                    .foregroundStyle(shift?.color ?? .secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                (shift?.color.opacity(0.15) ?? Color(.tertiarySystemBackground)),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.accentColor : (isToday ? Color.orange : Color.clear),
                            lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private var summary: some View {
        HStack(spacing: 12) {
            ForEach(ShiftType.allCases) { type in
                VStack {
                    Text("\(store.counts(inMonthOf: displayedMonth).first { $0.0 == type }?.1 ?? 0)")
                        .font(.headline)
                        .foregroundStyle(type.color)
                    Text(type.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(DateText.fullDay(selectedDay)) 的班次")
                .font(.headline)
            if let shift = store.shift(on: selectedDay) {
                Text("\(shift.title) · \(shift.windowText)")
                    .foregroundStyle(shift.color)
            } else {
                Text("还没排班，选一个：")
                    .foregroundStyle(.secondary)
            }
            HStack {
                ForEach(ShiftType.allCases) { shift in
                    Button(shift.title) {
                        store.setShift(shift, on: selectedDay)
                    }
                    .buttonStyle(.bordered)
                    .tint(shift.color)
                }
            }
            if store.shift(on: selectedDay) != nil {
                Button("清除这一天的排班", role: .destructive) {
                    store.setShift(nil, on: selectedDay)
                }
                .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func moveMonth(_ value: Int) {
        if let next = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
            displayedMonth = next
        }
    }

    private var monthStart: Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: displayedMonth)) ?? displayedMonth
    }

    /// 周一为一周第一天时，1 号前面要空几格
    private var leadingBlanks: Int {
        let weekday = calendar.component(.weekday, from: monthStart) // 周日=1 … 周六=7
        return (weekday + 5) % 7
    }

    private var daysInMonth: [Date] {
        guard let count = calendar.range(of: .day, in: .month, for: monthStart)?.count else { return [] }
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: monthStart) }
    }
}
