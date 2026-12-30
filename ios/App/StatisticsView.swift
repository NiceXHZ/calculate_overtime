import SwiftUI

struct StatisticsView: View {
    let log: AttendanceLog
    let holidays: [String: Bool]
    let cutoff: Int
    let todayKey: String
    let loaded: Bool
    let holidayCheck: AttendanceModel.HolidayCheck?
    let calendarLoaded: Bool
    let select: (String) -> Void
    let export: (String, [String]) -> Void
    let share: (MonthlyReport, ColorScheme) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selection = ReportMonthSelection()
    private var month: Date { selection.month(todayKey: todayKey) }
    @State private var updatedReport: ReportOutput?

    var body: some View {
        let input = ReportInput(month: month, todayKey: todayKey, log: log, cutoff: cutoff, holidays: holidays)
        let report = loaded && updatedReport?.input == input ? updatedReport?.report : nil
        // The visible month and its export actions must use exactly the same snapshot.
        let holidaysReady = calendarLoaded && holidayCheck != .manual &&
            (holidayCheck == nil || report?.hasHolidayData == true)
        let exportableReport = holidaysReady ? report : nil
        reportContent(report, month: input.month, holidaysReady: holidaysReady)
        .navigationTitle("统计")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("分享月报图片", systemImage: "photo") {
                    if let exportableReport { share(exportableReport, scheme) }
                }
                .disabled(exportableReport == nil)
                .accessibilityIdentifier("share-monthly-report")
                Button("导出当月 CSV", systemImage: "tablecells") {
                    guard let report = exportableReport else { return }
                    export(report.monthKey, report.csvRows)
                }
                .disabled(exportableReport?.csvRows.isEmpty != false)
            } label: {
                Label("分享与导出", systemImage: "square.and.arrow.up")
            }
            .disabled(exportableReport == nil)
            .accessibilityIdentifier("report-actions")
        }
        .task(id: input) {
            guard updatedReport?.input != input else { return }
            let result = await Task.detached(priority: .userInitiated) {
                MonthlyReport(month: input.month, todayKey: input.todayKey, log: input.log,
                              cutoff: input.cutoff, holidays: input.holidays)
            }.value
            if !Task.isCancelled {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) {
                    updatedReport = ReportOutput(input: input, report: result)
                }
            }
        }
    }

    private func reportContent(_ report: MonthlyReport?, month: Date, holidaysReady: Bool) -> some View {
        let expanded = widthClass == .regular && !textSize.isAccessibilitySize
        return ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                AttendanceHeading(title: "加班", accent: "月报", detail: "按月查看打卡与加班分布", kicker: "MONTHLY REPORT")
                monthChooser(month)
                if !holidaysReady {
                    ProgressView("正在核对节假日，完成后可导出")
                        .font(.footnote)
                }
                if !loaded {
                    Text("记录尚未载入，请在设置中重新载入。")
                } else if let report {
                    MonthlyReportContent(report: report, select: select, usesColumns: expanded)
                        .transition(.opacity)
                } else {
                    ProgressView("计算月报")
                        .frame(maxWidth: .infinity, minHeight: 150)
                }
            }
            .attendancePage(expanded: expanded)
        }
        .background { AttendanceBackdrop() }
    }

    private struct ReportOutput {
        let input: ReportInput
        let report: MonthlyReport
    }

    private struct ReportInput: Equatable, Sendable {
        let month: Date
        let todayKey: String
        let log: AttendanceLog
        let cutoff: Int
        let holidays: [String: Bool]
    }

    private func monthChooser(_ month: Date) -> some View {
        let currentMonth = ReportMonthSelection.current(todayKey: todayKey)
        let control = monthControl(month)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                control
                Spacer(minLength: 0)
                if currentMonth != month {
                    Button("回到本月") { changeMonth(to: currentMonth) }
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                control
                if currentMonth != month {
                    Button("回到本月") { changeMonth(to: currentMonth) }
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private func monthControl(_ month: Date) -> some View {
        HStack(spacing: 0) {
            monthButton("上个月", symbol: "chevron.left", delta: -1)
            Label(attendanceDate(month, template: "yyyyMMMM"), systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .contentTransition(.numericText())
            monthButton("下个月", symbol: "chevron.right", delta: 1)
        }
        .foregroundStyle(AttendanceStyle.ink)
        .padding(.vertical, 2)
        .background { MonthSelectorGlass().allowsHitTesting(false) }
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
        guard value != month else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { selection.select(value, todayKey: todayKey) }
        playAttendanceSelectionFeedback()
    }

}

struct MonthlyReportContent: View {
    let report: MonthlyReport
    let select: ((String) -> Void)?
    var usesColumns = false
    private var liveMaterial: Bool { select != nil }
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if usesColumns {
            HStack(alignment: .top, spacing: 15) {
                VStack(alignment: .leading, spacing: 15) {
                    summary
                    monthCalendar
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 15) {
                    monthlyGlance
                    monthRhythm
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if liveMaterial {
            LazyVStack(alignment: .leading, spacing: 15) {
                sections
            }
        } else {
            // ImageRenderer needs all sections, including those outside the phone viewport.
            VStack(alignment: .leading, spacing: 15) {
                sections
            }
        }
    }

    @ViewBuilder private var sections: some View {
        summary
        monthCalendar
        monthlyGlance
        monthRhythm
    }

    private var monthCalendar: some View {
        AttendanceCard(horizontalPadding: 5, usesMaterial: liveMaterial) {
            VStack(alignment: .leading, spacing: 13) {
                reportSection("这一月的节奏", kicker: "MONTHLY RHYTHM", symbol: "calendar")
                    .padding(.horizontal, 11)
                calendarGrid
                AttendanceDivider().padding(.horizontal, 11)
                heatLegend.padding(.horizontal, 11)
                if !report.hasHolidayData {
                    Label("暂无该年节假日数据，暂按星期计算 · 北京时间", systemImage: "globe.asia.australia")
                        .font(.caption)
                        .foregroundStyle(AttendanceStyle.muted)
                        .padding(.horizontal, 11)
                }
            }
        }
    }

    private func reportSection(_ title: String, kicker: String, symbol: String) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                AttendanceKicker(text: kicker)
                Text(title)
                    .font(.system(.title3, design: .serif, weight: .semibold))
                    .foregroundStyle(AttendanceStyle.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            AttendanceIcon(symbol: symbol)
        }
    }

    private var summary: some View {
        let average = report.overtimeDayCount == 0 ? 0 : Double(report.totalSeconds) / Double(report.overtimeDayCount)
        return Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            if textSize.isAccessibilitySize {
                GridRow { totalCard }
                GridRow { recordedCard }
                GridRow { overtimeDaysCard }
                GridRow { averageCard(average) }
            } else {
                GridRow { totalCard; recordedCard }
                GridRow { overtimeDaysCard; averageCard(average) }
            }
        }
    }

    private var totalCard: some View {
        metric("本月加班", symbol: "clock", value: hours(Double(report.totalSeconds)), unit: "小时",
               note: report.totalSeconds == 0 ? "工作日与休息日合计" : WorkTime.duration(report.totalSeconds),
               highlighted: true)
    }

    private var recordedCard: some View {
        metric("记录天数", symbol: "calendar", value: String(report.recordedDayCount), unit: "天",
               note: "共 \(report.punchCount) 次打卡")
    }

    private var overtimeDaysCard: some View {
        metric("加班天数", symbol: "sparkle", value: String(report.overtimeDayCount), unit: "天", note: "只计有加班的日期")
    }

    private func averageCard(_ value: Double) -> some View {
        metric("平均加班", symbol: "chart.bar", value: hours(value), unit: "小时 / 天", note: "按加班天数平均")
    }

    private var calendarGrid: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { weekday in
                    Text(weekday)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AttendanceStyle.muted)
                        .padding(.bottom, 3)
                        .accessibilityHidden(true)
                }
            }
            ForEach(report.calendarRows.indices, id: \.self) { index in
                GridRow {
                    ForEach(report.calendarRows[index].indices, id: \.self) { column in
                        if let day = report.calendarRows[index][column] {
                            if let select {
                                Button { select(day.key) } label: { calendarCell(day) }
                                    .buttonStyle(.plain)
                            } else {
                                calendarCell(day)
                            }
                        } else {
                            Color.clear.frame(height: 48).gridCellUnsizedAxes(.horizontal)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }

    private func calendarCell(_ day: MonthlyReport.Day) -> some View {
        let level = day.heatLevel
        let ink = calendarInk(for: level)
        let spokenDate = day.isToday ? "今天，\(day.key)" : day.key
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(day.number)").font(.attendanceNumber(.footnote, weight: .semibold))
            Text(day.overtimeSeconds > 0 ? "\(hours(Double(day.overtimeSeconds)))h" : day.punches > 0 ? "已记" : "—")
                .font(.caption2.weight(day.overtimeSeconds > 0 ? .semibold : .regular))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .foregroundStyle(ink)
        .background(AttendanceStyle.heatFill(level), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            if day.isToday {
                todayOutline(ink, cornerRadius: 8)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel("\(spokenDate)，\(day.punches) 次打卡，加班 \(WorkTime.duration(day.overtimeSeconds))")
    }

    private func calendarInk(for level: Int) -> Color {
        switch level {
        case 4: AttendanceStyle.heatDeepInk
        case 3: AttendanceStyle.heatDarkInk
        default: AttendanceStyle.ink
        }
    }

    private func todayOutline(_ ink: Color, cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .strokeBorder(ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 3]))
            .allowsHitTesting(false)
    }

    private var monthlyGlance: some View {
        let date = report.busiest.flatMap { WorkTime.start($0.key) }
        return AttendanceCard(usesMaterial: liveMaterial) {
            VStack(alignment: .leading, spacing: 13) {
                reportSection("月度一瞥", kicker: "MONTHLY GLANCE", symbol: "sparkles")
                Text(glanceHeadline)
                    .font(.system(.title3, design: .serif, weight: .semibold))
                    .foregroundStyle(AttendanceStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(glanceNarrative(date))
                    .font(.subheadline)
                    .foregroundStyle(AttendanceStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let busiest = report.busiest, let date {
                    busiestDay(busiest, date: date)
                }
            }
        }
    }

    private var glanceHeadline: String {
        if report.overtimeDayCount > 0 {
            return "这月有 \(report.overtimeDayCount) 天，多努力了一点"
        }
        if report.recordedDayCount > 0 { return "按自己的节奏，刚刚好" }
        return "留白，也是一种节奏"
    }

    private func glanceNarrative(_ date: Date?) -> String {
        if let busiest = report.busiest, let date {
            return "\(attendanceDate(date, template: "MMMMd"))是加班最多的一天，留下了 \(WorkTime.duration(busiest.overtimeSeconds))的记录。"
        }
        if report.recordedDayCount > 0 {
            return "目前没有产生加班时长。完整的打卡，依然值得被记下。"
        }
        return "这个月还没有记录。可以切换月份回看，也可以补上遗漏的打卡。"
    }

    @ViewBuilder
    private func busiestDay(_ day: MonthlyReport.Day, date: Date) -> some View {
        let content = HStack(spacing: 12) {
            AttendanceIcon(symbol: "flame")
            VStack(alignment: .leading, spacing: 3) {
                Text("最多的一天")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.tint)
                Text(attendanceDate(date, template: "MMMMdEEEE"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(WorkTime.duration(day.overtimeSeconds))
                    .font(.attendanceNumber(.body, weight: .bold))
                    .foregroundStyle(AttendanceStyle.ink)
                Text("加班")
                    .font(.caption2)
                    .foregroundStyle(AttendanceStyle.muted)
            }
            if select != nil {
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.tint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AttendanceStyle.soft.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(AttendanceStyle.line.opacity(0.45))
        }
        .contentShape(Rectangle())

        if let select {
            Button { select(day.key) } label: { content }
                .buttonStyle(.plain)
                .accessibilityLabel("最多的一天，\(attendanceDate(date, template: "yyyyMMMMdEEEE"))，加班 \(WorkTime.duration(day.overtimeSeconds))")
                .accessibilityHint("查看当日打卡明细")
                .accessibilityIdentifier("busiest-day")
        } else {
            content
                .accessibilityElement(children: .combine)
        }
    }

    private var monthRhythm: some View {
        let maximum = max(report.weekTotals.max() ?? 0, 1)
        return AttendanceCard(usesMaterial: liveMaterial) {
            VStack(alignment: .leading, spacing: 12) {
                reportSection("每周加班", kicker: "WEEKLY TREND", symbol: "chart.bar")
                Text("按月历中的周汇总加班时长。")
                    .font(.caption)
                    .foregroundStyle(AttendanceStyle.muted)
                ForEach(report.weekTotals.indices, id: \.self) { index in
                    let seconds = report.weekTotals[index]
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent("第 \(index + 1) 周", value: WorkTime.duration(seconds))
                            .font(.attendanceNumber(.footnote))
                            .foregroundStyle(AttendanceStyle.muted)
                        Capsule()
                            .fill(AttendanceStyle.soft)
                            .frame(height: 4)
                            .overlay(alignment: .leading) {
                                GeometryReader { track in
                                    Capsule().fill(AttendanceStyle.tint)
                                        .frame(width: track.size.width * CGFloat(seconds) / CGFloat(maximum))
                                }
                            }
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func metric(_ label: String, symbol: String, value: String, unit: String, note: String,
                        highlighted: Bool = false) -> some View {
        AttendanceCard(highlighted: highlighted, usesMaterial: liveMaterial) {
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
                Text(note).font(.caption).foregroundStyle(AttendanceStyle.muted)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func metricNumber(_ value: String, highlighted: Bool) -> some View {
        Text(value)
            .font(.attendanceNumber(.title, weight: .bold))
            .contentTransition(.numericText())
            .foregroundStyle(highlighted ? AttendanceStyle.tint : AttendanceStyle.ink)
    }

    private static let hourFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))

    private func hours(_ seconds: Double) -> String {
        if seconds > 0 && seconds < 180 { return "<0.1" }
        return (seconds / 3600).formatted(Self.hourFormat)
    }

    private var heatLegend: some View {
        let intervals = [
            ("无加班", "无加班"), ("<1h", "不足一小时"), ("1–<3h", "一小时起，不足三小时"),
            ("3–<6h", "三小时起，不足六小时"), ("6h+", "六小时及以上")
        ]
        return VStack(alignment: .leading, spacing: 9) {
            let columns = textSize.isAccessibilitySize ? 2 : 5
            Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: intervals.count, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + columns, intervals.count), id: \.self) { index in
                            VStack(alignment: .leading, spacing: 4) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(AttendanceStyle.heatFill(index))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 3).strokeBorder(AttendanceStyle.line.opacity(0.55))
                                    }
                                    .frame(width: 21, height: 8)
                                    .accessibilityHidden(true)
                                Text(intervals[index].0)
                                    .font(.attendanceNumber(.caption2))
                                    .accessibilityLabel(intervals[index].1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            if let today = report.days.first(where: \.isToday) {
                Label {
                    Text(select != nil ? "虚线边框标记今天，点日期查看打卡" : "虚线边框标记今天")
                } icon: {
                    todayOutline(calendarInk(for: today.heatLevel), cornerRadius: 3)
                        .background(AttendanceStyle.heatFill(today.heatLevel), in: RoundedRectangle(cornerRadius: 3))
                        .frame(width: 12, height: 12)
                        .accessibilityHidden(true)
                }
                .font(.caption)
            } else if select != nil {
                Label("点日期查看打卡", systemImage: "calendar")
                    .font(.caption)
            }
        }
        .foregroundStyle(AttendanceStyle.muted)
    }
}
