import SwiftUI

struct TodayView: View {
    let log: AttendanceLog
    let working: Bool
    let loaded: Bool
    let clockIn: () -> Void
    let add: () -> Void
    let details: () -> Void

    var body: some View {
        let day = WorkTime.day(.now)
        let entries = log.entries(on: day)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(day).font(.subheadline.monospacedDigit())
                    if let last = entries.last {
                        Text(WorkTime.time(last))
                            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("今天最近一次打卡")
                    } else {
                        Text("今天还没有打卡")
                            .font(.title2.weight(.semibold))
                    }
                    GlassEffectContainer(spacing: 12) {
                        Button(action: clockIn) {
                            Label("记录打卡", systemImage: "checkmark")
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.white)
                        .foregroundStyle(Color(red: 0.11, green: 0.30, blue: 0.23))
                        .disabled(working || !loaded)
                        .accessibilityHint("记录当前北京时间")
                    }
                    .padding(.top, 6)
                }
                .foregroundStyle(.white)
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AttendanceStyle.hero, in: RoundedRectangle(cornerRadius: 28))

                VStack(alignment: .leading, spacing: 12) {
                    Text("今日记录").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if entries.isEmpty {
                        Text("打卡或补录后会显示在这里。")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(entries.enumerated()).reversed(), id: \.offset) { item in
                            Label(WorkTime.time(item.element), systemImage: "clock")
                                .monospacedDigit()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button("查看详情", action: details)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 6)
            }
            .frame(maxWidth: 620)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("今天")
        .toolbar {
            Button("补录", systemImage: "plus", action: add)
                .disabled(working || !loaded)
        }
    }
}

struct RecordsView: View {
    let log: AttendanceLog
    let details: (String) -> Void

    var body: some View {
        let days = log.dates.reversed().filter { !log.entries(on: $0).isEmpty }
        List {
            if days.isEmpty {
                ContentUnavailableView("暂无打卡记录", systemImage: "clock",
                                       description: Text("在「今天」打卡，或从设置导入 JSON。"))
                    .listRowBackground(Color.clear)
            } else {
                ForEach(days, id: \.self) { day in
                    let entries = log.entries(on: day)
                    Button { details(day) } label: {
                        LabeledContent(day, value: "\(entries.count) 次")
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                }
            }
        }
        .navigationTitle("记录")
    }
}

struct DayDetail: View {
    @Environment(\.dismiss) private var dismiss
    let key: String
    let entries: [Date]
    let working: Bool
    let add: () -> Void
    let remove: (Date) -> Void
    @State private var removing: Date?

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    ContentUnavailableView("这天没有打卡", systemImage: "clock")
                        .listRowBackground(Color.clear)
                }
                ForEach(Array(entries.enumerated()), id: \.offset) { item in
                    let date = item.element
                    LabeledContent("打卡 \(item.offset + 1)", value: WorkTime.time(date, includesSeconds: true))
                        .monospacedDigit()
                        .swipeActions {
                            Button("删除", systemImage: "trash", role: .destructive) { removing = date }
                                .disabled(working)
                        }
                        .accessibilityAction(named: Text("删除这次打卡")) { if !working { removing = date } }
                }
            }
            .navigationTitle(key)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("补录", systemImage: "plus", action: add)
                        .disabled(working || key > WorkTime.day(.now))
                }
            }
            .confirmationDialog("删除这次打卡？", isPresented: Binding(
                get: { removing != nil },
                set: { if !$0 { removing = nil } }
            ), titleVisibility: .visible, presenting: removing) { date in
                Button("删除 \(WorkTime.time(date)) 的打卡", role: .destructive) { remove(date) }
            }
        }
    }
}

struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var date: Date
    let working: Bool
    let save: (Date) -> Void

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("打卡日期", selection: $date, in: ...Date.now, displayedComponents: .date)
                DatePicker("打卡时间", selection: $date, in: ...Date.now, displayedComponents: .hourAndMinute)
            }
            .navigationTitle("补录打卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if let minute = WorkTime.calendar.dateInterval(of: .minute, for: date)?.start {
                            save(minute)
                        }
                    }
                    .disabled(working)
                }
            }
        }
    }
}

struct StatisticsView: View {
    let log: AttendanceLog
    let holidays: [String: Bool]
    let cutoff: Int
    let select: (String) -> Void
    let loadYear: (String) async -> Void
    let export: (String, [String]) -> Void

    @AppStorage("attendanceHaptics") private var haptics = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var month = WorkTime.calendar.dateInterval(of: .month, for: .now)!.start

    private var monthKey: String { String(WorkTime.day(month).prefix(7)) }
    private var year: String { String(monthKey.prefix(4)) }
    private var monthDays: [String] {
        let calendar = WorkTime.calendar
        return (calendar.range(of: .day, in: .month, for: month) ?? 1..<1).compactMap { day in
            calendar.date(byAdding: .day, value: day - 1, to: month).map(WorkTime.day)
        }
    }

    var body: some View {
        let recorded = monthDays.filter { !log.entries(on: $0).isEmpty }
        let total = recorded.reduce(0) { $0 + overtime($1) }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(monthKey).font(.title2.bold().monospacedDigit())
                    Spacer()
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            monthButton("上个月", symbol: "chevron.left", delta: -1)
                            monthButton("下个月", symbol: "chevron.right", delta: 1)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("本月累计加班").font(.subheadline)
                    Text(WorkTime.duration(total)).font(.system(.title, design: .rounded, weight: .bold))
                        .contentTransition(.numericText())
                    Text("\(recorded.count) 天有打卡 · \(recorded.filter { overtime($0) > 0 }.count) 天有加班")
                        .font(.footnote)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.white)
                .background(AttendanceStyle.hero, in: RoundedRectangle(cornerRadius: 26))
                calendarGrid
                Text("颜色越深，加班越久").font(.footnote).foregroundStyle(.secondary)
                if !holidays.keys.contains(where: { $0.hasPrefix(year + "-") }) {
                    Text("暂无该年节假日数据，暂按星期计算。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 620)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("统计")
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar {
            Button("导出当月 CSV", systemImage: "square.and.arrow.up") {
                export(monthKey, recorded.map { "\($0),\(log.entries(on: $0).count),\(overtime($0))" })
            }
            .disabled(recorded.isEmpty)
        }
        .task(id: year) { await loadYear(year) }
        .sensoryFeedback(trigger: month) { _, _ in haptics ? .selection : nil }
    }

    private var calendarGrid: some View {
        let offset = (WorkTime.calendar.component(.weekday, from: month) + 5) % 7
        let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { weekday in
                Text(weekday).font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 44).accessibilityHidden(true) }
            ForEach(Array(monthDays.enumerated()), id: \.element) { item in
                let key = item.element
                let seconds = overtime(key)
                Button { select(key) } label: {
                    Text("\(item.offset + 1)")
                        .font(.system(.callout, design: .rounded).weight(.medium))
                        .minimumScaleFactor(0.65)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(.primary)
                        .background(AttendanceStyle.tint.opacity(intensity(seconds)), in: RoundedRectangle(cornerRadius: 9))
                        .overlay {
                            if key == WorkTime.day(.now) {
                                RoundedRectangle(cornerRadius: 9).strokeBorder(AttendanceStyle.tint, lineWidth: 1.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(key)，\(log.entries(on: key).count) 次打卡，加班 \(WorkTime.duration(seconds))")
            }
        }
    }

    private func monthButton(_ label: String, symbol: String, delta: Int) -> some View {
        Button(label, systemImage: symbol) {
            guard let next = WorkTime.calendar.date(byAdding: .month, value: delta, to: month) else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { month = next }
        }
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.glass)
    }

    private func intensity(_ seconds: Int) -> Double {
        switch seconds {
        case 0: 0.07
        case ..<3600: 0.20
        case ..<10800: 0.32
        case ..<21600: 0.45
        default: 0.55
        }
    }

    private func overtime(_ key: String) -> Int {
        log.overtime(on: key, cutoff: cutoff, holiday: holidays[key])
    }
}
