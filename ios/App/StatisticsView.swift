import SwiftUI

struct StatisticsView: View {
    let log: AttendanceLog
    let holidays: [String: Bool]
    let cutoff: Int
    let todayKey: String
    let loaded: Bool
    let select: (String) -> Void
    let loadYear: (String) async -> Void
    let export: (String, [String]) -> Void

    @AppStorage("attendanceHaptics") private var haptics = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var month = WorkTime.calendar.dateInterval(of: .month, for: .now)!.start
    @State private var updatedReport: ReportOutput?
    @State private var previewReport: MonthlyReport?

    private var year: String { String(WorkTime.day(month).prefix(4)) }
    private var currentReport: MonthlyReport? {
        guard let output = updatedReport, output.report.month == month else { return nil }
        return output.report
    }

    var body: some View {
        let input = ReportInput(month: month, todayKey: todayKey, log: log, cutoff: cutoff, holidays: holidays)
        let exportableReport = loaded && updatedReport?.input == input ? currentReport : nil
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                AttendanceHeading(title: "加班", accent: "月报")
                monthChooser
                if let report = currentReport {
                    MonthlyReportContent(report: report, select: select)
                } else {
                    ProgressView("计算月报")
                        .frame(maxWidth: .infinity, minHeight: 150)
                }
            }
            .attendancePage()
        }
        .navigationTitle("统计")
        .navigationBarTitleDisplayMode(.inline)
        .background { AttendanceBackdrop() }
        .toolbar {
            Menu {
                Button("分享月报图片", systemImage: "photo") { previewReport = exportableReport }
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
            .accessibilityIdentifier("report-actions")
        }
        .sheet(item: $previewReport) { report in
            MonthlyReportShareView(report: report, scheme: scheme)
        }
        .task(id: year) { await loadYear(year) }
        .task(id: input) {
            let result = await Task.detached(priority: .userInitiated) {
                MonthlyReport(month: input.month, todayKey: input.todayKey, log: input.log,
                              cutoff: input.cutoff, holidays: input.holidays)
            }.value
            if !Task.isCancelled { updatedReport = ReportOutput(input: input, report: result) }
        }
        .sensoryFeedback(trigger: month) { _, _ in haptics ? .selection : nil }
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

}

struct MonthlyReportContent: View {
    let report: MonthlyReport
    let select: ((String) -> Void)?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            summary
            AttendanceCard(horizontalPadding: 5, usesMaterial: false) {
                VStack(alignment: .leading, spacing: 13) {
                    Label("月历热力图", systemImage: "calendar")
                        .font(.headline)
                        .foregroundStyle(AttendanceStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 11)
                    calendarGrid
                    heatLegend.padding(.horizontal, 11)
                    if !report.hasHolidayData {
                        Text("暂无该年节假日数据，暂按星期计算。")
                            .font(.footnote)
                            .foregroundStyle(AttendanceStyle.muted)
                            .padding(.horizontal, 11)
                    }
                }
            }
            monthRhythm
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
               note: WorkTime.duration(report.totalSeconds), highlighted: true)
    }

    private var recordedCard: some View {
        metric("记录天数", symbol: "calendar", value: String(report.recordedDayCount), unit: "天",
               note: "共 \(report.punchCount) 次打卡")
    }

    private var overtimeDaysCard: some View {
        metric("加班天数", symbol: "sparkle", value: String(report.overtimeDayCount), unit: "天")
    }

    private func averageCard(_ value: Double) -> some View {
        metric("平均加班", symbol: "chart.bar", value: hours(value), unit: "小时 / 天")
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
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(day.number)").font(.footnote.weight(.semibold)).monospacedDigit()
            Text(day.overtimeSeconds > 0 ? "\(hours(Double(day.overtimeSeconds)))h" : day.punches > 0 ? "已记" : "—")
                .font(.caption2.weight(day.overtimeSeconds > 0 ? .semibold : .regular))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .foregroundStyle(level == 4 ? AttendanceStyle.heatDeepInk : level == 3 ? AttendanceStyle.heatDarkInk : AttendanceStyle.ink)
        .background(AttendanceStyle.heat[level], in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            if day.isToday {
                RoundedRectangle(cornerRadius: 8).strokeBorder(AttendanceStyle.tint, lineWidth: 1.5)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel("\(day.key)，\(day.punches) 次打卡，加班 \(WorkTime.duration(day.overtimeSeconds))")
    }

    private var monthRhythm: some View {
        let maximum = max(report.weekTotals.max() ?? 0, 1)
        return AttendanceCard(usesMaterial: false) {
            VStack(alignment: .leading, spacing: 12) {
                Label("每周加班", systemImage: "chart.bar")
                    .font(.headline)
                    .foregroundStyle(AttendanceStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(report.weekTotals.indices, id: \.self) { index in
                    let seconds = report.weekTotals[index]
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent("第 \(index + 1) 周", value: WorkTime.duration(seconds))
                            .font(.footnote.monospacedDigit())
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
                if let busiest = report.busiest, let date = WorkTime.start(busiest.key) {
                    Divider()
                    if let select {
                        Button { select(busiest.key) } label: {
                            Label(busiestLabel(date), systemImage: "arrow.up.right")
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 44)
                        }
                        .accessibilityHint(WorkTime.duration(busiest.overtimeSeconds))
                    } else {
                        LabeledContent(busiestLabel(date), value: WorkTime.duration(busiest.overtimeSeconds))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AttendanceStyle.ink)
                    }
                }
            }
        }
    }

    private func busiestLabel(_ date: Date) -> String { "最多的一天 · \(attendanceDate(date, template: "MMMMd"))" }

    private func metric(_ label: String, symbol: String, value: String, unit: String, note: String? = nil,
                        highlighted: Bool = false) -> some View {
        AttendanceCard(highlighted: highlighted, usesMaterial: false) {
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

    private func hours(_ seconds: Double) -> String {
        (seconds / 3600).formatted(.number.precision(.fractionLength(0...1)))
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
            if select != nil { Text("点按日期查看记录") }
        }
        .font(.caption2)
        .foregroundStyle(AttendanceStyle.muted)
    }

}
