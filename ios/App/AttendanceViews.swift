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
    @ScaledMetric(relativeTo: .caption) private var periodWidth = 38.0

    var body: some View {
        let day = WorkTime.day(today)
        let entries = log.rows(on: day)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AttendanceHeading(title: "今日", accent: "打卡", detail: attendanceDate(today, template: "MMMMdEEEE"),
                                  kicker: "ATTENDANCE")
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
                        GlassEffectContainer(spacing: 6) {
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
                .foregroundStyle(AttendanceStyle.controlInk)
        }
        .buttonStyle(.glassProminent)
        .tint(AttendanceStyle.controlFill)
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
                    ForEach(PunchPeriod.groups(in: entries).reversed()) { group in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(group.id.rawValue).font(.footnote.weight(.semibold))
                                Spacer()
                                Text("\(group.rows.count) 次").font(.footnote.monospacedDigit())
                            }
                            .foregroundStyle(AttendanceStyle.muted)
                            ForEach(group.rows.reversed()) { entry in
                                if entry.id != group.rows.last?.id { Divider().overlay(AttendanceStyle.line) }
                                HStack(spacing: 10) {
                                    Text(group.id.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AttendanceStyle.tint)
                                        .frame(width: periodWidth, alignment: .leading)
                                    Text(WorkTime.time(entry.time, includesSeconds: true))
                                        .font(.system(.body, design: .monospaced).weight(.semibold))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .foregroundStyle(AttendanceStyle.ink)
                                .accessibilityElement(children: .combine)
                            }
                        }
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
    @Environment(\.dynamicTypeSize) private var textSize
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
                                  detail: days.isEmpty ? nil : "共 \(days.count) 天有打卡",
                                  kicker: "DAILY RECORDS")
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
        let entries = log.rows(on: key)
        let groups = PunchPeriod.groups(in: entries)
        let date = WorkTime.start(key).map { attendanceDate($0, template: "MMMMdEEE") } ?? key
        let spokenGroups = groups.map { "\($0.id.rawValue) \($0.timeRange)，\($0.rows.count) 次" }.joined(separator: "；")
        return Button { details(key) } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Text(String(key.suffix(2)))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(AttendanceStyle.tint)
                        .padding(8)
                        .background(AttendanceStyle.soft, in: RoundedRectangle(cornerRadius: 11))
                        .accessibilityHidden(true)
                    Text(date)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.ink)
                    Spacer(minLength: 2)
                    Text("共 \(entries.count) 次")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(AttendanceStyle.muted)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.tint)
                        .accessibilityHidden(true)
                }
                periodSummary(groups)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date)，共 \(entries.count) 次打卡。\(spokenGroups)")
        .accessibilityHint("查看单日打卡明细")
        .accessibilityIdentifier("day-record-row")
    }

    private func periodSummary(_ groups: [PunchPeriod.Group]) -> some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(group.id.rawValue)
                                Spacer(minLength: 0)
                                Text("\(group.rows.count) 次").monospacedDigit()
                            }
                            Text(group.timeRange).monospacedDigit()
                        }
                    }
                }
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    ForEach(groups) { group in
                        GridRow {
                            Text(group.id.rawValue)
                                .fontWeight(.semibold)
                            Text(group.timeRange)
                                .monospacedDigit()
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(group.rows.count) 次")
                                .monospacedDigit()
                                .gridColumnAlignment(.trailing)
                        }
                    }
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(AttendanceStyle.muted)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(AttendanceStyle.soft.opacity(0.46), in: RoundedRectangle(cornerRadius: 11))
    }
}

struct DayDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let key: String
    let entries: [PunchRow]
    let overtime: Int
    let working: Bool
    let add: () -> Void
    let remove: (Date) -> Void
    @State private var pendingDelete: TimeRow?
    @ScaledMetric(relativeTo: .caption) private var periodWidth = 38.0

    var body: some View {
        let times = Dictionary(grouping: entries, by: \.id.milliseconds)
            .map { TimeRow(id: $0.key, count: $0.value.count) }
            .sorted { $0.id < $1.id }
        let sections = PunchPeriod.allCases.compactMap { period in
            let rows = times.filter { $0.period == period }
            return rows.isEmpty ? nil : PeriodSection(id: period, rows: rows)
        }
        NavigationStack {
            List {
                Section {
                    overview
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listSectionSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 2, trailing: 16))
                }
                if sections.isEmpty {
                    Section {
                        Label("这天没有打卡", systemImage: "clock")
                            .font(.subheadline)
                            .foregroundStyle(AttendanceStyle.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(AttendanceStyle.surface.opacity(0.72),
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listSectionSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                    }
                }
                ForEach(sections) { section in
                    Section {
                        ForEach(section.rows) { row in
                            timeRow(row, period: section.id)
                        }
                    } header: {
                        periodHeader(section.id, count: section.punchCount)
                    }
                }
            }
            .listStyle(.plain)
            .listSectionSpacing(8)
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .environment(\.defaultMinListRowHeight, 44)
            .animation(reduceMotion ? nil : .smooth(duration: 0.23), value: entries.map(\.id))
            .background { AttendanceBackdrop() }
            .navigationTitle("打卡明细 · " + key)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("补录", systemImage: "plus", action: add)
                        .disabled(working || key > WorkTime.day(.now))
                }
            }
            .overlay(alignment: .bottom) {
                if let pendingDelete {
                    confirmation(for: pendingDelete)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: pendingDelete?.id)
            .onChange(of: pendingDelete?.id) { _, _ in
                guard let row = pendingDelete else { return }
                AccessibilityNotification.Announcement(
                    "删除 \(row.period.rawValue) \(WorkTime.detailTime(row.time)) 的打卡？"
                ).post()
            }
        }
        .presentationDetents([.fraction(0.618)])
        .presentationDragIndicator(.visible)
    }

    private var overview: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                overviewMetric("打卡", value: "\(entries.count) 次")
                Divider().frame(height: 34)
                overviewMetric("加班", value: WorkTime.duration(overtime))
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                overviewMetric("打卡", value: "\(entries.count) 次")
                overviewMetric("加班", value: WorkTime.duration(overtime))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AttendanceStyle.surface.opacity(0.72),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(AttendanceStyle.line.opacity(0.35))
        }
        .accessibilityElement(children: .combine)
    }

    private func overviewMetric(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(AttendanceStyle.muted)
            Text(value)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(AttendanceStyle.ink)
        }
    }

    private func periodHeader(_ period: PunchPeriod, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(period.rawValue)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AttendanceStyle.ink)
            Text("\(count) 次")
                .font(.caption.monospacedDigit())
                .foregroundStyle(AttendanceStyle.muted)
            Spacer(minLength: 0)
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: 8, leading: 28, bottom: 2, trailing: 16))
    }

    private func timeRow(_ row: TimeRow, period: PunchPeriod) -> some View {
        HStack(spacing: 10) {
            Text(period.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AttendanceStyle.tint)
                .frame(width: periodWidth, alignment: .leading)
                .accessibilityHidden(true)
            Text(WorkTime.detailTime(row.time))
                .font(.system(.body, design: .monospaced).weight(.medium))
                .monospacedDigit()
                .foregroundStyle(AttendanceStyle.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("\(period.rawValue) \(WorkTime.detailTime(row.time))")
            if row.count > 1 {
                Text("×\(row.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AttendanceStyle.muted)
                    .accessibilityLabel("同一时间 \(row.count) 笔")
            }
            Button {
                pendingDelete = pendingDelete?.id == row.id ? nil : row
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(AttendanceStyle.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("删除 \(period.rawValue) \(WorkTime.detailTime(row.time)) 的打卡")
            .accessibilityIdentifier("punch-delete-button")
            .disabled(working)
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(minHeight: 48)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(pendingDelete?.id == row.id ? AttendanceStyle.soft.opacity(0.9)
                                                  : AttendanceStyle.soft.opacity(0.5))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(AttendanceStyle.line.opacity(0.35))
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listSectionSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("删除", systemImage: "trash") { pendingDelete = row }
                .tint(.red)
                .disabled(working)
        }
        .accessibilityAction(named: Text("删除一笔打卡")) {
            if !working { pendingDelete = row }
        }
    }

    private func confirmation(for row: TimeRow) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "trash.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("删除这笔打卡？")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.ink)
                    Text("\(row.period.rawValue) · \(WorkTime.detailTime(row.time))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AttendanceStyle.muted)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button("取消") { pendingDelete = nil }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("cancel-inline-delete")
                Button(role: .destructive) {
                    pendingDelete = nil
                    remove(row.time)
                } label: {
                    Text("确认删除")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .accessibilityIdentifier("confirm-inline-delete")
            }
            .font(.subheadline)
        }
        .padding(14)
        .background(AttendanceStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AttendanceStyle.line.opacity(0.5))
        }
        .shadow(color: AttendanceStyle.ink.opacity(0.16), radius: 16, y: 6)
    }

    private struct PeriodSection: Identifiable {
        let id: PunchPeriod
        let rows: [TimeRow]
        var punchCount: Int { rows.reduce(0) { $0 + $1.count } }
    }

    private struct TimeRow: Identifiable {
        let id: Int64
        let count: Int
        var time: Date { WorkTime.date(id) }
        var period: PunchPeriod { PunchPeriod(time: time) }
    }
}

struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var date: Date
    let working: Bool
    let save: (Date) -> Void
    @State private var fieldsHeight: CGFloat = 130

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DatePicker("打卡日期", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .frame(minHeight: 46)
                    .accessibilityIdentifier("entry-editor-date")
                Divider()
                DatePicker("打卡时间", selection: $date, in: ...Date.now, displayedComponents: .hourAndMinute)
                    .frame(minHeight: 46)
                    .accessibilityIdentifier("entry-editor-time")
            }
            .datePickerStyle(.compact)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(AttendanceStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self, of: { ceil($0.size.height) }) { height in
                if height > 0 { fieldsHeight = height }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .disabled(working)
            .background { AttendanceBackdrop() }
            .navigationTitle("补录打卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .accessibilityIdentifier("entry-editor-cancel")
                        .disabled(working)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if let minute = WorkTime.calendar.dateInterval(of: .minute, for: date)?.start {
                            save(minute)
                        }
                    }
                    .accessibilityIdentifier("entry-editor-save")
                    .disabled(working)
                }
            }
        }
        .environment(\.calendar, WorkTime.calendar)
        .environment(\.timeZone, WorkTime.zone)
        .presentationDetents([.height(fieldsHeight + 56)])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(working)
    }
}
