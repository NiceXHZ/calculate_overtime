import SwiftUI

struct WeekChart: View {
    let report: MonthlyReport
    let interactive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: Int?
    @State private var appeared = false
    @ScaledMetric(relativeTo: .footnote) private var rowHeight: CGFloat = 50

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if interactive, let selection, report.calendarRows.indices.contains(selection) {
                let days = report.calendarRows[selection].compactMap { $0 }
                let punches = days.reduce(0) { $0 + $1.punches }
                Text("\(days.first?.number ?? 1)–\(days.last?.number ?? 1) 日 · \(punches) 次打卡 · \(WorkTime.duration(report.weekTotals[selection]))")
                    .accessibilityIdentifier("selected-week-detail")
                    .foregroundStyle(AttendanceStyle.tint)
                    .font(.caption.weight(.semibold))
            } else {
                Text(interactive ? "按月历分周，轻点或按住滑动查看明细。" : "按月历中的周汇总加班时长。")
                    .font(.caption)
                    .foregroundStyle(AttendanceStyle.muted)
            }
            if interactive {
                bars
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.25)
                            .sequenced(before: DragGesture(minimumDistance: 0))
                            .onChanged { gesture in
                                guard case .second(true, let drag?) = gesture else { return }
                                let count = report.weekTotals.count
                                selection = PresentationMath.week(at: Double(drag.location.y),
                                                                  height: Double(rowHeight) * Double(count),
                                                                  count: count)
                            }
                    )
            } else {
                bars
            }
        }
        .onAppear { appeared = true }
    }

    private var bars: some View {
        VStack(spacing: 0) {
            ForEach(report.weekTotals.indices, id: \.self) { index in
                if interactive {
                    Button { selection = index } label: { row(index) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("report-week-\(index)")
                        .accessibilityAddTraits(selection == index ? .isSelected : [])
                } else {
                    row(index)
                }
            }
        }
    }

    private func row(_ index: Int) -> some View {
        let seconds = report.weekTotals[index]
        let maximum = max(report.weekTotals.max() ?? 0, 1)
        let selected = selection == index
        let animate = interactive && !reduceMotion
        let fraction = animate && !appeared ? 0 : CGFloat(seconds) / CGFloat(maximum)
        return VStack(spacing: 5) {
            LabeledContent("第 \(index + 1) 周", value: WorkTime.duration(seconds))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .font(.attendanceNumber(.footnote, weight: selected ? .bold : .regular))
                .foregroundStyle(selected ? AttendanceStyle.tint : AttendanceStyle.ink)
            GeometryReader { proxy in
                Capsule().fill(AttendanceStyle.soft)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(LinearGradient(colors: [AttendanceStyle.tint, .teal, .mint],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, proxy.size.width * fraction))
                            .shadow(color: AttendanceStyle.tint.opacity(selected ? 0.35 : 0), radius: 5)
                            .animation(animate ? .smooth(duration: 0.42).delay(Double(index) * 0.045) : nil, value: fraction)
                    }
            }
            .frame(height: selected ? 9 : 7)
        }
        .padding(.horizontal, 6)
        .frame(height: rowHeight)
        .background(AttendanceStyle.tint.opacity(selected ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .animation(animate ? .smooth(duration: 0.18) : nil, value: selected)
    }
}
