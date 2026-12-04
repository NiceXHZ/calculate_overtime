import SwiftUI

struct TodayView: View {
    let today: Date
    let log: AttendanceLog
    let holidays: [String: Bool]
    let cutoff: Int
    let working: Bool
    let loaded: Bool
    let clockIn: () -> Void
    let add: () -> Void
    let details: () -> Void
    let loadYear: (String) async -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let day = WorkTime.day(today)
        let entries = log.rows(on: day)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AttendanceHeading(title: "今日", accent: "打卡", detail: attendanceDate(today, template: "MMMMdEEEE"))
                AttendanceCard(highlighted: true) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("最近打卡", systemImage: "clock")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AttendanceStyle.muted)
                        if let last = entries.last {
                            Text(WorkTime.time(last.time))
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(AttendanceStyle.tint)
                                .contentTransition(.numericText())
                        } else {
                            Text("今天还没有打卡")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(AttendanceStyle.ink)
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                clockButton
                                addButton
                            }
                            VStack(spacing: 8) {
                                clockButton
                                addButton
                            }
                        }
                        .padding(.top, 4)
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: entries.last?.id)
                }
                dayOverview(day, count: entries.count)
                todayTimeline(entries)
            }
            .attendancePage()
        }
        .background { AttendanceBackdrop() }
        .navigationTitle("今天")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: day) { await loadYear(String(day.prefix(4))) }
    }

    private func dayOverview(_ day: String, count: Int) -> some View {
        let holiday = holidays[day]
        let off = holiday ?? [1, 7].contains(WorkTime.calendar.component(.weekday, from: today))
        let cutoffTime = String(format: "%02d:%02d", cutoff / 60, cutoff % 60)
        let seconds = log.overtime(on: day, cutoff: cutoff, holiday: holiday)
        let rule = off ? "按首末两次打卡计算" : "\(cutoffTime) 后计入加班"
        return AttendanceCard {
            VStack(alignment: .leading, spacing: 11) {
                Label("今日概览", systemImage: "chart.bar.xaxis")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        overviewMetric("已打卡", value: "\(count) 次")
                        overviewMetric("累计加班", value: WorkTime.duration(seconds))
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        overviewMetric("已打卡", value: "\(count) 次")
                        overviewMetric("累计加班", value: WorkTime.duration(seconds))
                    }
                }
                Label((off ? "休息日 · " : "工作日 · ") + rule, systemImage: "calendar")
                    .font(.footnote)
                    .foregroundStyle(AttendanceStyle.muted)
                if off && count == 1 {
                    Text("还缺一次打卡，本日加班时长暂未计入。")
                        .font(.footnote)
                        .foregroundStyle(AttendanceStyle.muted)
                }
            }
            .foregroundStyle(AttendanceStyle.ink)
        }
    }

    private func overviewMetric(_ name: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.footnote).foregroundStyle(AttendanceStyle.muted)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var clockButton: some View {
        Button(action: clockIn) {
            Label("记录打卡", systemImage: "checkmark")
                .font(.body.weight(.semibold))
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(AttendanceStyle.onStrong)
        }
        .buttonStyle(.glassProminent)
        .tint(AttendanceStyle.strong)
        .disabled(working || !loaded)
        .accessibilityHint("记录当前北京时间")
    }

    private var addButton: some View {
        Button(action: add) {
            Label("补录", systemImage: "plus")
                .font(.body.weight(.semibold))
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .foregroundStyle(AttendanceStyle.ink)
        }
        .buttonStyle(.glass)
        .disabled(working || !loaded)
    }

    private func todayTimeline(_ entries: [PunchRow]) -> some View {
        AttendanceCard {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Label("打卡明细", systemImage: "list.bullet")
                        .font(.headline)
                        .foregroundStyle(AttendanceStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !entries.isEmpty {
                        Text("\(entries.count) 次")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AttendanceStyle.soft, in: Capsule())
                            .foregroundStyle(AttendanceStyle.tint)
                    }
                }
                if entries.isEmpty {
                    Text("打卡或补录后，记录会显示在这里。")
                        .font(.subheadline)
                        .foregroundStyle(AttendanceStyle.muted)
                        .padding(.vertical, 8)
                } else {
                    ForEach(entries.reversed()) { entry in
                        if entry.id != entries.last?.id { Divider().overlay(AttendanceStyle.line) }
                        HStack(spacing: 11) {
                            AttendanceIcon(symbol: "clock")
                            Text(WorkTime.time(entry.time, includesSeconds: true))
                                .font(.system(.body, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(AttendanceStyle.ink)
                    }
                    Button("管理今日记录", systemImage: "chevron.right", action: details)
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
        }
    }
}

struct RecordsView: View {
    let log: AttendanceLog
    let details: (String) -> Void
    @State private var query = ""

    var body: some View {
        let days = log.dates.reversed().filter { log.entryCount(on: $0) > 0 }
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = days.filter { key in
            if search.isEmpty || key.contains(search) { return true }
            guard let date = WorkTime.start(key) else { return false }
            return attendanceDate(date, template: "MMMMdEEE").contains(search)
                || attendanceDate(date, template: "yyyyMMMMdEEEE").contains(search)
        }
        let grouped = Dictionary(grouping: matches) { String($0.prefix(7)) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                AttendanceHeading(title: "打卡", accent: "明细",
                                  detail: days.isEmpty ? nil : "共 \(days.count) 天有打卡")
                if days.isEmpty {
                    AttendanceCard {
                        ContentUnavailableView("暂无打卡记录", systemImage: "clock",
                                               description: Text("在「今天」打卡，或从设置导入 JSON。"))
                    }
                } else if matches.isEmpty {
                    AttendanceCard { ContentUnavailableView.search(text: search) }
                } else {
                    ForEach(grouped.keys.sorted(by: >), id: \.self) { month in
                        monthRecords(month, days: grouped[month] ?? [])
                    }
                }
            }
            .attendancePage()
        }
        .background { AttendanceBackdrop() }
        .navigationTitle("记录")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索日期或星期")
    }

    private func monthRecords(_ month: String, days: [String]) -> some View {
        AttendanceCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(WorkTime.start(month + "-01").map { attendanceDate($0, template: "yyyyMMMM") } ?? month,
                          systemImage: "calendar")
                        .font(.headline)
                        .foregroundStyle(AttendanceStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(days.count) 天")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.muted)
                }
                ForEach(Array(days.enumerated()), id: \.element) { item in
                    if item.offset > 0 { Divider().overlay(AttendanceStyle.line) }
                    recordRow(item.element)
                }
            }
        }
    }

    private func recordRow(_ key: String) -> some View {
        let entries = log.entries(on: key)
        let date = WorkTime.start(key)
        let first = entries.first.map { WorkTime.time($0) } ?? ""
        let last = entries.last.map { WorkTime.time($0) } ?? ""
        return Button { details(key) } label: {
            HStack(spacing: 10) {
                Text(String(key.suffix(2)))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(AttendanceStyle.tint)
                    .padding(9)
                    .background(AttendanceStyle.soft, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(date.map { attendanceDate($0, template: "MMMMdEEE") } ?? key)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.ink)
                    Text(entries.count == 1 ? first : "\(first) – \(last)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(AttendanceStyle.muted)
                }
                Spacer(minLength: 2)
                Text("\(entries.count) 次")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AttendanceStyle.muted)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.tint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct DayDetail: View {
    @Environment(\.dismiss) private var dismiss
    let key: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entries: [PunchRow]
    let overtime: Int
    let working: Bool
    let add: () -> Void
    let remove: (Date) -> Void
    @State private var removing: Date?

    var body: some View {
        let countsByTime = Dictionary(grouping: entries, by: \.id.milliseconds).mapValues(\.count)
        NavigationStack {
            List {
                Section("当日概览") {
                    LabeledContent("打卡次数", value: "\(entries.count) 次")
                    LabeledContent("累计加班", value: WorkTime.duration(overtime))
                }
                Section("打卡明细") {
                    if entries.isEmpty {
                        ContentUnavailableView("这天没有打卡", systemImage: "clock")
                            .listRowBackground(Color.clear)
                    }
                    ForEach(countsByTime.keys.sorted(), id: \.self) { milliseconds in
                        let date = WorkTime.date(milliseconds)
                        let count = countsByTime[milliseconds, default: 1]
                        LabeledContent {
                            if count > 1 { Text("\(count) 笔").foregroundStyle(AttendanceStyle.muted) }
                        } label: {
                            Label(WorkTime.detailTime(date), systemImage: "clock")
                                .monospacedDigit()
                        }
                        .swipeActions(allowsFullSwipe: false) {
                            Button(count > 1 ? "删除一笔" : "删除", systemImage: "trash") { removing = date }
                                .tint(.red)
                                .disabled(working)
                        }
                        .accessibilityAction(named: Text("删除一笔打卡")) {
                            if !working { removing = date }
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: entries.map(\.id))
            .scrollContentBackground(.hidden)
            .background { AttendanceBackdrop() }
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
                Button("删除 \(WorkTime.detailTime(date)) 的一笔打卡", role: .destructive) {
                    remove(date)
                }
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
            .disabled(working)
            .scrollContentBackground(.hidden)
            .background { AttendanceBackdrop() }
            .navigationTitle("补录打卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(working) }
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
        .interactiveDismissDisabled(working)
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
    @Environment(\.dynamicTypeSize) private var textSize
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
        let recorded = monthDays.filter { log.entryCount(on: $0) > 0 }
        let total = recorded.reduce(0) { $0 + overtime($1) }
        let overtimeDays = recorded.filter { overtime($0) > 0 }.count
        let punches = recorded.reduce(0) { $0 + log.entryCount(on: $1) }
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                AttendanceHeading(title: "加班", accent: "月报")
                monthChooser
                summary(total: total, recordedDays: recorded.count, overtimeDays: overtimeDays, punches: punches)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: month)
                AttendanceCard(horizontalPadding: 5) {
                    VStack(alignment: .leading, spacing: 13) {
                        Label("月历热力图", systemImage: "calendar")
                            .font(.headline)
                            .foregroundStyle(AttendanceStyle.ink)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, 11)
                        calendarGrid
                        heatLegend.padding(.horizontal, 11)
                        if !holidays.keys.contains(where: { $0.hasPrefix(year + "-") }) {
                            Text("暂无该年节假日数据，暂按星期计算。")
                                .font(.footnote)
                                .foregroundStyle(AttendanceStyle.muted)
                                .padding(.horizontal, 11)
                        }
                    }
                }
                monthRhythm(recorded)
            }
            .attendancePage()
        }
        .navigationTitle("统计")
        .navigationBarTitleDisplayMode(.inline)
        .background { AttendanceBackdrop() }
        .toolbar {
            Button("导出当月 CSV", systemImage: "square.and.arrow.up") {
                export(monthKey, recorded.map { "\($0),\(log.entries(on: $0).count),\(overtime($0))" })
            }
            .disabled(recorded.isEmpty)
        }
        .task(id: year) { await loadYear(year) }
        .sensoryFeedback(trigger: month) { _, _ in haptics ? .selection : nil }
    }

    private func monthRhythm(_ recorded: [String]) -> some View {
        let startOffset = (WorkTime.calendar.component(.weekday, from: month) + 5) % 7
        let daysByWeek = Dictionary(grouping: monthDays.enumerated()) { ($0.offset + startOffset) / 7 }
        let totals = daysByWeek.keys.sorted().map { week in
            (daysByWeek[week] ?? []).reduce(0) { $0 + overtime($1.element) }
        }
        let maximum = max(totals.max() ?? 0, 1)
        let busiest = recorded.max { overtime($0) < overtime($1) }
        return AttendanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("每周加班", systemImage: "chart.bar")
                    .font(.headline)
                    .foregroundStyle(AttendanceStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(totals.enumerated()), id: \.offset) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent("第 \(item.offset + 1) 周", value: WorkTime.duration(item.element))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(AttendanceStyle.muted)
                        ProgressView(value: Double(item.element) / Double(maximum))
                            .tint(AttendanceStyle.tint)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let busiest, let date = WorkTime.start(busiest), overtime(busiest) > 0 {
                    Divider()
                    Button {
                        select(busiest)
                    } label: {
                        Label("最多的一天 · \(attendanceDate(date, template: "MMMMd"))", systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .accessibilityHint(WorkTime.duration(overtime(busiest)))
                }
            }
        }
    }

    private var monthChooser: some View {
        let currentMonth = WorkTime.calendar.dateInterval(of: .month, for: .now)?.start
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                monthControl
                Spacer(minLength: 0)
                if let currentMonth, currentMonth != month {
                    Button("回到本月") { changeMonth(to: currentMonth) }
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                monthControl
                if let currentMonth, currentMonth != month {
                    Button("回到本月") { changeMonth(to: currentMonth) }
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private var monthControl: some View {
        HStack(spacing: 0) {
            monthButton("上个月", symbol: "chevron.left", delta: -1)
            Label(attendanceDate(month, template: "yyyyMMMM"), systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .contentTransition(.numericText())
            monthButton("下个月", symbol: "chevron.right", delta: 1)
        }
        .foregroundStyle(AttendanceStyle.ink)
        .padding(.vertical, 2)
        .glassEffect(.regular, in: .capsule)
    }

    private func summary(total: Int, recordedDays: Int, overtimeDays: Int, punches: Int) -> some View {
        let average = overtimeDays == 0 ? 0 : Double(total) / Double(overtimeDays)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: textSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: 10) {
            metric("本月加班", symbol: "clock", value: hours(Double(total)), unit: "小时",
                   note: WorkTime.duration(total), highlighted: true)
            metric("记录天数", symbol: "calendar", value: String(recordedDays), unit: "天", note: "共 \(punches) 次打卡")
            metric("加班天数", symbol: "sparkle", value: String(overtimeDays), unit: "天")
            metric("平均加班", symbol: "chart.bar", value: hours(average), unit: "小时 / 天")
        }
    }

    private func metric(_ label: String, symbol: String, value: String, unit: String, note: String? = nil,
                        highlighted: Bool = false) -> some View {
        AttendanceCard(highlighted: highlighted) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(.footnote.weight(.medium))
                    Spacer(minLength: 2)
                    Image(systemName: symbol).font(.footnote).accessibilityHidden(true)
                }
                .foregroundStyle(AttendanceStyle.muted)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        metricNumber(value, highlighted: highlighted)
                        Text(unit).font(.caption2).foregroundStyle(AttendanceStyle.muted)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        metricNumber(value, highlighted: highlighted)
                        Text(unit).font(.caption2).foregroundStyle(AttendanceStyle.muted)
                    }
                }
                if let note {
                    Text(note).font(.caption2).foregroundStyle(AttendanceStyle.muted)
                }
            }
            .frame(minHeight: 74, alignment: .topLeading)
            .accessibilityElement(children: .combine)
        }
    }

    private func metricNumber(_ value: String, highlighted: Bool) -> some View {
        Text(value)
            .font(.system(.title, design: .rounded, weight: .bold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(highlighted ? AttendanceStyle.tint : AttendanceStyle.ink)
    }

    private var calendarGrid: some View {
        let offset = (WorkTime.calendar.component(.weekday, from: month) + 5) % 7
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { weekday in
                Text(weekday)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.muted)
                    .padding(.bottom, 3)
                    .accessibilityHidden(true)
            }
            ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 48).accessibilityHidden(true) }
            ForEach(Array(monthDays.enumerated()), id: \.element) { item in
                calendarCell(day: item.offset + 1, key: item.element)
            }
        }
    }

    private func calendarCell(day: Int, key: String) -> some View {
        let seconds = overtime(key)
        let count = log.entries(on: key).count
        let level = heatLevel(seconds)
        let today = key == WorkTime.day(.now)
        return Button { select(key) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(day)").font(.footnote.weight(.semibold)).monospacedDigit()
                Text(seconds > 0 ? "\(hours(Double(seconds)))h" : count > 0 ? "已记" : "—")
                    .font(.caption2.weight(seconds > 0 ? .semibold : .regular))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .foregroundStyle(level == 4 ? AttendanceStyle.heatDeepInk : level == 3 ? AttendanceStyle.heatDarkInk : AttendanceStyle.ink)
            .background(AttendanceStyle.heat[level], in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if today {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(AttendanceStyle.tint, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(key)，\(count) 次打卡，加班 \(WorkTime.duration(seconds))")
    }

    private var heatLegend: some View {
        HStack(spacing: 4) {
            Text("少")
            ForEach(AttendanceStyle.heat.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2).fill(AttendanceStyle.heat[index])
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
            }
            Text("多")
            Spacer(minLength: 4)
            Text("点按日期查看记录")
        }
        .font(.caption2)
        .foregroundStyle(AttendanceStyle.muted)
    }

    private func monthButton(_ label: String, symbol: String, delta: Int) -> some View {
        Button {
            if let next = WorkTime.calendar.date(byAdding: .month, value: delta, to: month) { changeMonth(to: next) }
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func changeMonth(to value: Date) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { month = value }
    }

    private func heatLevel(_ seconds: Int) -> Int {
        switch seconds {
        case 0: 0
        case ..<3600: 1
        case ..<10800: 2
        case ..<21600: 3
        default: 4
        }
    }

    private func hours(_ seconds: Double) -> String {
        (seconds / 3600).formatted(.number.precision(.fractionLength(0...1)))
    }

    private func overtime(_ key: String) -> Int {
        log.overtime(on: key, cutoff: cutoff, holiday: holidays[key])
    }
}
