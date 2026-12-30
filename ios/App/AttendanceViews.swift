import SwiftUI
import UIKit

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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 40
    @State private var timeline: PreparedDayRows?

    var body: some View {
        let day = WorkTime.day(today)
        let off = holidays[day] ?? [1, 7].contains(WorkTime.calendar.component(.weekday, from: today))
        let input = PreparedDayRows.Input(day: day, timestamps: log.timestamps(on: day), mode: .preview)
        let count = input.timestamps.count
        let latest = input.timestamps.last
        let preparedTimeline = timeline?.rows(for: input)
        let expanded = widthClass == .regular && !textSize.isAccessibilitySize
        let layout = expanded
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AttendanceHeading(title: "今日", accent: "打卡", kicker: "ATTENDANCE")
                layout {
                    VStack(alignment: .leading, spacing: 16) {
                        punchCard(latest: latest, off: off)
                        dayOverview(day, count: count, off: off)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    todayTimeline(count: count, preview: preparedTimeline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .attendancePage(expanded: expanded)
        }
        .background { AttendanceBackdrop() }
        .navigationTitle("今天")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: input) {
            guard timeline?.rows(for: input) == nil else { return }
            let prepared = await PreparedDayRows.prepare(input)
            guard !Task.isCancelled else { return }
            timeline = prepared
        }
    }

    private func punchCard(latest: Int64?, off: Bool) -> some View {
        AttendanceCard(highlighted: true) {
            VStack(alignment: .leading, spacing: 14) {
                let header = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 8))
                header {
                    Label("最近打卡", systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(attendanceDate(today, template: "MMMMdEEEE"))
                        .font(.footnote)
                    Text(off ? "休息日" : "工作日")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AttendanceStyle.surface.opacity(0.68), in: Capsule())
                        .overlay { Capsule().strokeBorder(AttendanceStyle.edge, lineWidth: 0.75) }
                }
                .foregroundStyle(AttendanceStyle.muted)
                Group {
                    if let latest {
                        Text(WorkTime.time(WorkTime.date(latest)))
                            .font(.system(size: clockSize, weight: .bold, design: .rounded).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(AttendanceStyle.tint)
                            .contentTransition(.numericText())
                    } else {
                        Text("今天还没有打卡")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(AttendanceStyle.ink)
                    }
                }
                .frame(minHeight: clockSize * 1.25, alignment: .leading)
                .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: latest)
                PunchControlsHost(loaded: loaded, working: working, clockIn: clockIn, add: add)
                    .padding(.top, 4)
                    // Block input immediately, but avoid flashing both glass buttons for a short write.
                    .allowsHitTesting(!working)
            }
        }
    }

    private func dayOverview(_ day: String, count: Int, off: Bool) -> some View {
        let holiday = holidays[day]
        let cutoffTime = WorkTime.timeOfDay(minutes: cutoff)
        let seconds = log.overtime(on: day, cutoff: cutoff, holiday: holiday)
        let overtime = WorkTime.duration(seconds)
        let rule = off ? "按首末两次打卡计算" : "\(cutoffTime) 后计入加班"
        return AttendanceCard {
            VStack(alignment: .leading, spacing: 11) {
                Label("今日概览", systemImage: "chart.bar.xaxis")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        overviewMetric("已打卡", value: "\(count) 次")
                        overviewMetric("累计加班", value: overtime)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        overviewMetric("已打卡", value: "\(count) 次")
                        overviewMetric("累计加班", value: overtime)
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
            Text(value).font(.attendanceNumber(.title3, weight: .semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func todayTimeline(count: Int, preview: DayDetailRows?) -> some View {
        AttendanceCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Label("打卡明细", systemImage: "list.bullet")
                        .font(.headline)
                        .foregroundStyle(AttendanceStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if count > 0 {
                        Text("\(count) 次")
                            .font(.attendanceNumber(.footnote, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AttendanceStyle.soft, in: Capsule())
                            .foregroundStyle(AttendanceStyle.tint)
                    }
                }
                if count == 0 {
                    Text("打卡或补录后，记录会显示在这里。")
                        .font(.subheadline)
                        .foregroundStyle(AttendanceStyle.muted)
                        .padding(.vertical, 8)
                } else {
                    if let preview {
                        if preview.punchCount < count {
                            Text("仅显示最近 \(PreparedDayRows.previewLimit) 个打卡时间，含 \(preview.punchCount) 次打卡")
                                .font(.subheadline)
                                .foregroundStyle(AttendanceStyle.muted)
                        }
                        VStack(spacing: 0) {
                            ForEach(preview.sections.reversed()) { section in
                                timelineGroup(section, newest: preview.sections.last?.rows.last?.id,
                                              oldest: preview.sections.first?.rows.first?.id)
                            }
                        }
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    }
                    Button("管理今日记录", systemImage: "chevron.right", action: details)
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private func timelineGroup(_ group: DayDetailRows.Section, newest: Int64?, oldest: Int64?) -> some View {
        let first = group.rows.last?.id == newest
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(group.id.rawValue)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(group.punchCount) 次")
                    .font(.attendanceNumber(.subheadline, weight: .medium))
                    .foregroundStyle(AttendanceStyle.muted)
            }
            .padding(.leading, 24)
            .padding(.top, first ? 0 : 14)
            .padding(.bottom, 6)
            .overlay(alignment: .leading) {
                if !first { timelineLine }
            }

            ForEach(group.rows.reversed()) { row in
                HStack {
                    PunchClockText(time: row.label)
                    Spacer(minLength: 0)
                    if row.count > 1 {
                        Text("×\(row.count)")
                            .font(.attendanceNumber(.subheadline))
                            .foregroundStyle(AttendanceStyle.muted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .padding(.horizontal, 12)
                .background(AttendanceStyle.soft.opacity(0.43), in: RoundedRectangle(cornerRadius: 14))
                .padding(.leading, 24)
                .padding(.vertical, 4)
                .overlay(alignment: .leading) {
                    let latest = row.id == newest
                    VStack(spacing: 0) {
                        timelineLine.opacity(latest ? 0 : 1)
                        timelineLine.opacity(row.id == oldest ? 0 : 1)
                    }
                    .overlay {
                        Circle()
                            .fill(latest ? AttendanceStyle.tint : AttendanceStyle.line)
                            .frame(width: latest ? 10 : 8, height: latest ? 10 : 8)
                            .background {
                                if latest { Circle().fill(AttendanceStyle.tint.opacity(0.13)).padding(-4) }
                            }
                    }
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(group.id.rawValue) \(row.label)，\(row.count) 次")
                .accessibilityIdentifier("today-punch-time")
            }
        }
    }

    private var timelineLine: some View {
        Rectangle().fill(AttendanceStyle.line).frame(width: 1).frame(width: 12)
            .accessibilityHidden(true)
    }
}

// Keep the tint override local to the two glass buttons. The sheet and the rest
// of the window still inherit UIKit's normal modal dimming behavior.
private struct PunchControlsHost: UIViewControllerRepresentable {
    let loaded: Bool
    let working: Bool
    let clockIn: () -> Void
    let add: () -> Void

    // Refresh callbacks without replacing the glass hierarchy on unrelated updates.
    @MainActor final class Coordinator {
        var actions: PunchControlsHost

        init(_ actions: PunchControlsHost) { self.actions = actions }

        var controls: PunchControls {
            PunchControls(loaded: actions.loaded, working: actions.working,
                          clockIn: { self.actions.clockIn() }, add: { self.actions.add() })
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIHostingController<PunchControls> {
        let host = UIHostingController(rootView: context.coordinator.controls)
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        host.view.tintAdjustmentMode = .normal
        return host
    }

    func updateUIViewController(_ host: UIHostingController<PunchControls>, context: Context) {
        let previous = context.coordinator.actions
        context.coordinator.actions = self
        guard previous.loaded != loaded || previous.working != working else { return }
        host.rootView = context.coordinator.controls
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController host: UIHostingController<PunchControls>,
                      context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let size = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(size.height))
    }
}

private struct PunchControls: View {
    let loaded: Bool
    let working: Bool
    let clockIn: () -> Void
    let add: () -> Void
    @State private var showBusy = false

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            PunchActionsLayout {
                clockButton
                    .glassEffectTransition(.identity)
                    #if DEBUG
                    .background {
                        if PunchAppearanceProbe.tracing {
                            PunchAppearanceProbe(name: "clock", working: working)
                        }
                    }
                    #endif
                addButton
                    .glassEffectTransition(.identity)
                    #if DEBUG
                    .background {
                        if PunchAppearanceProbe.tracing {
                            PunchAppearanceProbe(name: "add", working: working)
                        }
                    }
                    #endif
            }
        }
        .tint(AttendanceStyle.tint)
        .disabled(!loaded || (working && showBusy))
        .task(id: working) {
            showBusy = false
            guard working else { return }
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            showBusy = true
        }
    }

    private var clockButton: some View {
        Button {
            if loaded && !working { clockIn() }
        } label: {
            Label("记录打卡", systemImage: "checkmark")
                .font(.body.weight(.semibold))
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(AttendanceStyle.controlInk)
        }
        .buttonStyle(.glassProminent)
        .tint(AttendanceStyle.controlFill)
        .accessibilityHint("记录当前北京时间")
    }

    private var addButton: some View {
        Button {
            if loaded && !working { add() }
        } label: {
            Label("补录", systemImage: "plus")
                .font(.body.weight(.semibold))
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .foregroundStyle(AttendanceStyle.ink)
        }
        .buttonStyle(.glass)
    }
}

// Keep one pair of glass controls mounted when the tab is measured again after a sheet.
private struct PunchActionsLayout: Layout {
    private let spacing: CGFloat = 10

    func makeCache(subviews: Subviews) -> CGFloat {
        subviews.reduce(spacing) { $0 + $1.sizeThatFits(.unspecified).width }
    }

    private func stack(width: CGFloat?, idealWidth: CGFloat) -> AnyLayout {
        if let width, width < idealWidth {
            return AnyLayout(VStackLayout(spacing: 8))
        }
        return AnyLayout(HStackLayout(spacing: spacing))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout CGFloat) -> CGSize {
        let layout = stack(width: proposal.width, idealWidth: cache)
        var stackCache = layout.makeCache(subviews: subviews)
        return layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &stackCache)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout CGFloat) {
        let layout = stack(width: bounds.width, idealWidth: cache)
        var stackCache = layout.makeCache(subviews: subviews)
        layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &stackCache)
    }
}

private struct PunchClockText: View {
    let time: String

    var body: some View {
        let clock = Text(String(time.dropLast(4)))
        let milliseconds = Text(String(time.suffix(4)))
            .font(.attendanceNumber(.footnote, weight: .medium))
            .foregroundColor(AttendanceStyle.muted)
        Text("\(clock)\(milliseconds)")
            .font(.attendanceNumber(.title3, weight: .semibold))
            .foregroundStyle(AttendanceStyle.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

struct RecordsView: View {
    let today: Date
    let history: AttendanceHistory
    let holidays: [String: Bool]
    let details: (String) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var query = ""
    @State private var result: AttendanceHistory.SearchResult?
    @State private var searchPresented = false
    @State private var selectedMonth: String?

    var body: some View {
        let key = history.searchKey(query)
        let search = key.query
        let month = selectedMonth.flatMap { id in history.months.first { $0.id == id } }
            ?? history.defaultMonth(at: today)
        return ScrollViewReader { scroll in
            List {
                AttendanceHeading(title: "打卡", accent: "明细",
                                  detail: history.dayCount == 0 ? nil : "共 \(history.dayCount) 天有打卡",
                                  kicker: "DAILY RECORDS")
                    .attendanceListRow(padding: 12)
                    .id("records-top")
                if let month {
                    if search.isEmpty {
                        monthChooser(month, in: history.months)
                            .attendanceListRow(padding: 8)
                        monthRows(month)
                    } else if let result, result.key == key {
                        searchResults(result)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).attendanceListRow(padding: 8)
                    }
                } else {
                    AttendanceCard {
                        ContentUnavailableView("暂无打卡记录", systemImage: "clock",
                                               description: Text("在「今天」打卡，或从设置导入 JSON。"))
                    }
                    .attendanceListRow(padding: 8)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .onChange(of: search) { _, _ in
                scroll.scrollTo("records-top", anchor: .top)
            }
        }
        .background { AttendanceBackdrop() }
        .task(id: key) {
            guard !search.isEmpty, history.dayCount > 0 else {
                if result != nil { result = nil }
                return
            }
            guard result?.key != key, let matches = await history.results(for: key),
                  !Task.isCancelled else { return }
            result = matches
        }
        .navigationTitle("记录")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, isPresented: $searchPresented, prompt: "搜索所有月份的日期或星期")
        .attendanceFeedback(trigger: searchPresented) { _, opening in opening ? .selection : nil }
    }

    private func searchResults(_ result: AttendanceHistory.SearchResult) -> some View {
        let matches = result.months

        return Group {
            if matches.isEmpty {
                AttendanceCard { ContentUnavailableView.search(text: result.key.query) }
                    .attendanceListRow(padding: 8)
            } else {
                let count = result.count
                Text("找到 \(count) 天记录")
                    .font(.attendanceNumber(.subheadline, weight: .medium))
                    .foregroundStyle(AttendanceStyle.muted)
                    .attendanceListRow(padding: 8)
                ForEach(matches) { month in
                    Section {
                        monthRows(month)
                    } header: {
                        monthHeading(month)
                    }
                }
            }
        }
    }

    private func monthChooser(_ month: AttendanceHistory.Month, in months: [AttendanceHistory.Month]) -> some View {
        let index = months.firstIndex { $0.id == month.id } ?? 0
        let older = months.indices.contains(index + 1) ? months[index + 1] : nil
        let newer = months.indices.contains(index - 1) ? months[index - 1] : nil
        return VStack(alignment: .leading, spacing: 8) {
            if months.count > 1 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 3) {
                        monthStep("上一个有记录的月份", symbol: "chevron.left", target: older)
                        monthMenu(month, months: months)
                        monthStep("下一个有记录的月份", symbol: "chevron.right", target: newer)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        monthMenu(month, months: months)
                        HStack(spacing: 8) {
                            monthStep("上一个有记录的月份", symbol: "chevron.left", target: older)
                            monthStep("下一个有记录的月份", symbol: "chevron.right", target: newer)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .padding(.vertical, 2)
                .background { MonthSelectorGlass().allowsHitTesting(false) }
            } else {
                Label(monthTitle(month.id), systemImage: "calendar")
                    .font(.attendanceNumber(.headline, weight: .semibold))
                    .foregroundStyle(AttendanceStyle.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Text("当月有打卡 \(month.days.count) 天")
                .font(.attendanceNumber(.subheadline, weight: .medium))
                .foregroundStyle(AttendanceStyle.muted)
                .padding(.leading, 4)
        }
    }

    private func monthStep(_ label: String, symbol: String, target: AttendanceHistory.Month?) -> some View {
        Button {
            if let target { selectMonth(target.id) }
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(target == nil ? AttendanceStyle.muted : AttendanceStyle.tint)
        .accessibilityLabel(label)
        .disabled(target == nil)
    }

    private func monthMenu(_ month: AttendanceHistory.Month, months: [AttendanceHistory.Month]) -> some View {
        let years = Dictionary(grouping: months) { String($0.id.prefix(4)) }
        return Menu {
            if years.count == 1 {
                monthOptions(months, selected: month.id)
            } else {
                ForEach(years.keys.sorted(by: >), id: \.self) { year in
                    Menu("\(year)年") {
                        monthOptions(years[year, default: []], selected: month.id)
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "calendar")
                    .accessibilityHidden(true)
                Text(monthTitle(month.id))
                    .font(.attendanceNumber(.headline, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(AttendanceStyle.ink)
            .frame(minHeight: 44)
            .padding(.horizontal, 5)
        }
        .accessibilityLabel("切换月份")
        .accessibilityValue(monthTitle(month.id))
        .accessibilityIdentifier("records-month-menu")
    }

    private func monthOptions(_ months: [AttendanceHistory.Month], selected: String) -> some View {
        ForEach(months) { month in
            Button {
                if month.id != selected { selectMonth(month.id) }
            } label: {
                if month.id == selected {
                    Label(monthTitle(month.id), systemImage: "checkmark")
                } else {
                    Text(monthTitle(month.id))
                }
            }
        }
    }

    private func selectMonth(_ id: String) {
        guard selectedMonth != id else { return }
        selectedMonth = id
        playAttendanceSelectionFeedback()
    }

    // Month labels always use the same Chinese locale and Beijing time zone.
    private static let monthTitles: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 120
        return cache
    }()

    private func monthTitle(_ key: String) -> String {
        if let title = Self.monthTitles.object(forKey: key as NSString) { return title as String }
        guard let date = WorkTime.start(key + "-01") else { return key }
        let title = attendanceDate(date, template: "yyyyMMMM")
        Self.monthTitles.setObject(title as NSString, forKey: key as NSString)
        return title
    }

    private func monthHeading(_ month: AttendanceHistory.Month) -> some View {
        HStack {
            Label(monthTitle(month.id), systemImage: "calendar")
                .font(.headline)
                .foregroundStyle(AttendanceStyle.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text("\(month.days.count) 天")
                .font(.attendanceNumber(.caption, weight: .semibold))
                .foregroundStyle(AttendanceStyle.muted)
        }
        .padding(.vertical, 8)
    }

    private func monthRows(_ month: AttendanceHistory.Month) -> some View {
        ForEach(month.days, id: \.self) { day in
            recordRow(day, summary: history.summaries[day, default: .init(key: day, timestamps: [])])
                .attendanceListRow(padding: 4)
        }
    }

    private func recordRow(_ key: String, summary: AttendanceHistory.DaySummary) -> some View {
        let groups = summary.periods
        let date = summary.dateLabel
        let spokenGroups = groups.map { "\($0.id.rawValue) \($0.timeRange)，\($0.count) 次" }.joined(separator: "；")
        return Button { details(key) } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Text(String(key.suffix(2)))
                        .font(.attendanceNumber(.title3, weight: .bold))
                        .foregroundStyle(AttendanceStyle.tint)
                        .padding(8)
                        .background(AttendanceStyle.soft.gradient, in: RoundedRectangle(cornerRadius: 11))
                        .accessibilityHidden(true)
                    HStack(spacing: 6) {
                        Text(summary.monthDay)
                            .foregroundStyle(AttendanceStyle.ink)
                        if !summary.weekdayLabel.isEmpty {
                            let rest = summary.isRestDay(holiday: holidays[key])
                            Text(summary.weekdayLabel)
                                .foregroundStyle(rest ? AttendanceStyle.tint : AttendanceStyle.muted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .background(rest ? AttendanceStyle.soft : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .font(.attendanceNumber(.subheadline, weight: .semibold))
                    Spacer(minLength: 2)
                    Text("共 \(summary.count) 次")
                        .font(.attendanceNumber(.caption, weight: .medium))
                        .foregroundStyle(AttendanceStyle.muted)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.tint)
                        .accessibilityHidden(true)
                }
                periodSummary(groups)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background { AttendancePanel(radius: 18) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date)，共 \(summary.count) 次打卡。\(spokenGroups)")
        .accessibilityHint("查看单日打卡明细")
        .accessibilityIdentifier("day-record-row")
    }

    private func periodSummary(_ groups: [AttendanceHistory.DaySummary.PeriodSummary]) -> some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(group.id.rawValue)
                                Spacer(minLength: 0)
                                Text("\(group.count) 次").font(.attendanceNumber(.footnote))
                            }
                            Text(group.timeRange).font(.attendanceNumber(.footnote))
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
                                .font(.attendanceNumber(.footnote))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(group.count) 次")
                                .font(.attendanceNumber(.footnote))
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

private extension View {
    func attendanceListRow(padding: CGFloat = 4) -> some View {
        listRowInsets(EdgeInsets(top: padding, leading: 18, bottom: padding, trailing: 18))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

struct DayDetail: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let key: String
    let timestamps: [Int64]
    let overtime: Int
    let working: Bool
    let close: () -> Void
    let add: (Date) async -> Bool
    let remove: (Date) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var pendingDelete: DayDetailRows.Row?
    @State private var preparedRows: PreparedDayRows?
    @State private var editing = false
    @State private var cancelledDeletes = 0
    @State private var cancelledEdits = 0

    private enum ScrollTarget: Hashable {
        case deleteConfirmation
    }

    private var editorDate: Date {
        let now = Date.now
        guard key != WorkTime.day(now), let start = WorkTime.start(key) else { return now }
        let time = WorkTime.calendar.dateComponents([.hour, .minute], from: now)
        return WorkTime.calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                                      second: 0, of: start) ?? start
    }

    var body: some View {
        let input = PreparedDayRows.Input(day: key, timestamps: timestamps, mode: .detail)
        let rows = preparedRows?.rows(for: input)
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        overview
                            .padding(.bottom, 12)
                        if rows == nil && !timestamps.isEmpty {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        } else if (rows?.sections ?? []).isEmpty {
                            Label("这天没有打卡", systemImage: "clock")
                                .font(.body)
                                .foregroundStyle(AttendanceStyle.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .background { AttendancePanel(radius: 16) }
                        } else {
                            ForEach(rows?.sections ?? []) { section in
                                periodHeader(section.id, count: section.punchCount)
                                    .padding(.top, 12)
                                ForEach(section.rows) { row in
                                    VStack(spacing: 8) {
                                        timeRow(row)
                                        if pendingDelete?.id == row.id {
                                            confirmation(for: row)
                                                .id(ScrollTarget.deleteConfirmation)
                                                .transition(.opacity)
                                        }
                                    }
                                    .padding(.bottom, 8)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .swipeActionsContainer()
                .scrollBounceBehavior(.basedOnSize)
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: pendingDelete?.id)
                .onChange(of: pendingDelete?.id) { _, _ in
                    guard let row = pendingDelete else { return }
                    Task { @MainActor in
                        await Task.yield()
                        guard pendingDelete != nil else { return }
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                            scroll.scrollTo(ScrollTarget.deleteConfirmation)
                        }
                    }
                    AccessibilityNotification.Announcement(
                        "删除 \(row.period.rawValue) \(row.label) 的打卡？"
                    ).post()
                }
            }
            .background { SheetBackdrop() }
            .navigationTitle("打卡明细 · " + key)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭", action: close) }
                ToolbarItem(placement: .primaryAction) {
                    Button("补录", systemImage: "plus") {
                        pendingDelete = nil
                        editing = true
                    }
                    .accessibilityIdentifier("day-detail-add")
                    .disabled(working || key > WorkTime.day(.now))
                }
            }
            .navigationDestination(isPresented: $editing) {
                EntryEditor(date: editorDate, lockedDay: WorkTime.start(key),
                            working: working, save: add) { result in
                    if result == .cancelled { cancelledEdits &+= 1 }
                    editing = false
                }
                    .navigationBarBackButtonHidden()
            }
        }
        .task(id: input) {
            guard preparedRows?.rows(for: input) == nil else { return }
            let updated = await PreparedDayRows.prepare(input)
            guard !Task.isCancelled else { return }
            preparedRows = updated
        }
        .attendanceFeedback(trigger: pendingDelete?.id) { _, target in target == nil ? nil : .warning }
        .attendanceFeedback(.selection, trigger: cancelledDeletes)
        .attendanceFeedback(.selection, trigger: cancelledEdits)
        .attendanceFeedback(trigger: editing) { _, isOpening in isOpening ? .selection : nil }
        .presentationDetents([textSize.isAccessibilitySize ? .large : .fraction(0.618)])
        .presentationDragIndicator(editing ? .hidden : .visible)
        .interactiveDismissDisabled(working || editing)
    }

    private var overview: some View {
        let overtimeText = WorkTime.duration(overtime)
        let punchCount = timestamps.count
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                overviewMetric("打卡", value: "\(punchCount) 次")
                Divider().frame(height: 40)
                overviewMetric("加班", value: overtimeText)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                overviewMetric("打卡", value: "\(punchCount) 次")
                overviewMetric("加班", value: overtimeText)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { AttendancePanel(radius: 16) }
        .accessibilityElement(children: .combine)
    }

    private func overviewMetric(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(AttendanceStyle.muted)
            Text(value)
                .font(.attendanceNumber(.title3, weight: .semibold))
                .foregroundStyle(AttendanceStyle.ink)
        }
    }

    private func periodHeader(_ period: PunchPeriod, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(period.rawValue)
                .font(.body.weight(.semibold))
                .foregroundStyle(AttendanceStyle.ink)
            Text("\(count) 次")
                .font(.attendanceNumber(.subheadline))
                .foregroundStyle(AttendanceStyle.muted)
            Spacer(minLength: 0)
        }
        .padding(.leading, 12)
        .padding(.bottom, 8)
    }

    private func timeRow(_ row: DayDetailRows.Row) -> some View {
        let time = row.label
        return HStack(spacing: 10) {
            PunchClockText(time: time)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("\(row.period.rawValue) \(time)")
            if row.count > 1 {
                Text("×\(row.count)")
                    .font(.attendanceNumber(.subheadline))
                    .foregroundStyle(AttendanceStyle.muted)
                    .accessibilityLabel("同一时间 \(row.count) 笔")
            }
            Button {
                if pendingDelete?.id == row.id {
                    cancelDeletion()
                } else {
                    pendingDelete = row
                }
            } label: {
                Image(systemName: "trash")
                    .font(.body.weight(.medium))
                    .foregroundStyle(AttendanceStyle.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("删除 \(row.period.rawValue) \(time) 的打卡")
            .accessibilityIdentifier("punch-delete-button")
            .disabled(working)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .frame(minHeight: 62)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(pendingDelete?.id == row.id ? AttendanceStyle.soft.opacity(0.9)
                                                  : AttendanceStyle.soft.opacity(0.5))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(AttendanceStyle.line.opacity(0.35))
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("删除", systemImage: "trash") { pendingDelete = row }
                .tint(.red)
                .disabled(working)
        }
        .accessibilityAction(named: Text("删除一笔打卡")) {
            if !working { pendingDelete = row }
        }
    }

    private func confirmation(for row: DayDetailRows.Row) -> some View {
        let time = row.label
        return VStack(alignment: .leading, spacing: 6) {
            Label("删除这笔打卡？", systemImage: "trash.circle.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(AttendanceStyle.danger)
            Text("\(row.period.rawValue) · \(time)")
                .font(.attendanceNumber(.body))
                .foregroundStyle(AttendanceStyle.ink)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { confirmationActions(for: row) }
                VStack(alignment: .leading, spacing: 2) { confirmationActions(for: row) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(AttendanceStyle.danger.opacity(0.22))
        }
        .disabled(working)
    }

    private func cancelDeletion() {
        pendingDelete = nil
        cancelledDeletes &+= 1
    }

    @ViewBuilder
    private func confirmationActions(for row: DayDetailRows.Row) -> some View {
        Button(action: cancelDeletion) {
            Text("取消")
                .font(.body.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(AttendanceStyle.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(AttendanceStyle.soft,
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("cancel-inline-delete")

        Button(role: .destructive) {
            pendingDelete = nil
            remove(row.time)
        } label: {
            Text("确认删除")
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(AttendanceStyle.danger)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(AttendanceStyle.danger.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("confirm-inline-delete")
    }
}

struct EntryEditorSheet: View {
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var fieldsHeight: CGFloat = 178
    let date: Date
    let working: Bool
    let save: (Date) async -> Bool
    let close: (EntryEditor.Result) -> Void

    var body: some View {
        NavigationStack {
            EntryEditor(date: date, working: working, save: save, close: close,
                        onHeightChange: { fieldsHeight = $0 })
        }
        .presentationDetents([textSize.isAccessibilitySize || heightClass == .compact ? .large : .height(fieldsHeight + 56)])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(true)
    }
}

struct EntryEditor: View {
    enum Result: Equatable {
        case saved
        case cancelled
    }

    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var textSize
    @State var date: Date
    var lockedDay: Date? = nil
    let working: Bool
    let save: (Date) async -> Bool
    let close: (Result) -> Void
    var onHeightChange: ((CGFloat) -> Void)? = nil

    var body: some View {
        Group {
            if textSize.isAccessibilitySize || heightClass == .compact {
                ScrollView { fields }
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                fields
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .background { SheetBackdrop() }
        .navigationTitle("补录打卡")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { close(.cancelled) }
                    .accessibilityIdentifier("entry-editor-cancel")
                    .disabled(working)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    guard let minute = WorkTime.calendar.dateInterval(of: .minute, for: date)?.start else { return }
                    Task {
                        if await save(minute) { close(.saved) }
                    }
                }
                .accessibilityIdentifier("entry-editor-save")
                .disabled(working)
            }
        }
        .environment(\.calendar, WorkTime.calendar)
        .environment(\.timeZone, WorkTime.zone)
    }

    private var fields: some View {
        VStack(spacing: 0) {
            if let lockedDay {
                LabeledContent("打卡日期", value: attendanceDate(lockedDay, template: "yyyyMMMMd"))
                    .frame(minHeight: 62)
                    .accessibilityIdentifier("entry-editor-date")
            } else {
                DatePicker("打卡日期", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .frame(minHeight: 62)
                    .accessibilityIdentifier("entry-editor-date")
            }
            AttendanceDivider()
            Group {
                if let lockedDay, let nextDay = WorkTime.calendar.date(byAdding: .day, value: 1, to: lockedDay) {
                    let latest = min(Date.now, nextDay.addingTimeInterval(-1))
                    DatePicker("打卡时间", selection: $date, in: lockedDay...max(lockedDay, latest),
                               displayedComponents: .hourAndMinute)
                } else {
                    DatePicker("打卡时间", selection: $date, in: ...Date.now, displayedComponents: .hourAndMinute)
                }
            }
            .font(.attendanceNumber(.title3))
            .environment(\.locale, .attendanceClock)
            .frame(minHeight: 62)
            .accessibilityIdentifier("entry-editor-time")
        }
        .frame(maxWidth: 520)
        .datePickerStyle(.compact)
        .font(.title3)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background { AttendancePanel(radius: 20, editor: true) }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .onGeometryChange(for: CGFloat.self, of: { ceil($0.size.height) }) { height in
            if height > 0 { onHeightChange?(height) }
        }
        .disabled(working)
    }
}
