import AppIntents
import SwiftUI
import WidgetKit

private struct ClockSummary {
    struct RecentDay: Identifiable {
        let id: String
        let first: Date
        let last: Date
        let count: Int
    }

    let latest: Date?
    let todayCount: Int
    let monthDays: Int
    let monthCount: Int
    let recentDays: [RecentDay]

    init(log: AttendanceLog, date: Date, previous: ClockSummary? = nil, previousDate: Date? = nil) {
        let dayKey = WorkTime.day(date)
        let monthKey = dayKey.prefix(7)
        todayCount = log.entryCount(on: dayKey)

        if let previous, let previousDate, WorkTime.day(previousDate).prefix(7) == monthKey {
            latest = previous.latest
            recentDays = previous.recentDays
            monthDays = previous.monthDays
            monthCount = previous.monthCount
        } else {
            let recordedDays = log.dates.filter { log.entryCount(on: $0) > 0 }
            latest = previous?.latest ?? log.latest
            let currentMonth = recordedDays.filter { $0.hasPrefix(monthKey) }
            monthDays = currentMonth.count
            monthCount = currentMonth.reduce(0) { $0 + log.entryCount(on: $1) }
            recentDays = previous?.recentDays ?? recordedDays.suffix(4).reversed().compactMap { key in
                let times = log.timestamps(on: key)
                guard let first = times.first, let last = times.last else { return nil }
                return RecentDay(id: key, first: WorkTime.date(first), last: WorkTime.date(last), count: times.count)
            }
        }
    }
}

private struct ClockEntry: TimelineEntry {
    let date: Date
    let summary: ClockSummary?
    var feedback: WidgetClockFeedback?

    var dayKey: String { WorkTime.day(date) }
    var available: Bool { summary != nil }
}

private struct ClockProvider: TimelineProvider {
    private static let feedbackLifetime: TimeInterval = 300

    func placeholder(in context: Context) -> ClockEntry {
        let now = Date.now
        var sample = AttendanceLog()
        try? sample.insert(now.addingTimeInterval(-900))
        try? sample.insert(now)
        return ClockEntry(date: now, summary: ClockSummary(log: sample, date: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentSnapshot().entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let snapshot = currentSnapshot()
        let entry = snapshot.entry
        guard let log = snapshot.log else {
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(300))))
            return
        }
        let tomorrow = WorkTime.calendar.dateInterval(of: .day, for: entry.date)!.end
        var entries = [entry]
        if let feedback = entry.feedback {
            let expiry = feedback.time.addingTimeInterval(Self.feedbackLifetime)
            if expiry < tomorrow {
                entries.append(ClockEntry(date: expiry, summary: entry.summary))
            }
        }
        entries.append(ClockEntry(date: tomorrow, summary: ClockSummary(log: log, date: tomorrow,
                                                                          previous: entry.summary, previousDate: entry.date)))
        completion(Timeline(entries: entries, policy: .after(tomorrow)))
    }

    private func currentSnapshot() -> (entry: ClockEntry, log: AttendanceLog?) {
        guard let store = try? SharedAttendance.store(requireGroup: true),
              let snapshot = try? store.widgetSnapshot() else {
            return (ClockEntry(date: .now, summary: nil), nil)
        }
        let now = Date.now
        let feedback = snapshot.feedback.flatMap { feedback -> WidgetClockFeedback? in
            let age = now.timeIntervalSince(feedback.time)
            guard (0..<Self.feedbackLifetime).contains(age) else { return nil }
            switch feedback.kind {
            case .recorded: return snapshot.log?.contains(feedback.time) == true ? feedback : nil
            case .duplicate: return snapshot.log?.hasRecentPunch(near: feedback.time) == true ? feedback : nil
            case .failed: return feedback
            }
        }
        let summary = snapshot.log.map { ClockSummary(log: $0, date: now) }
        return (ClockEntry(date: now, summary: summary, feedback: feedback), snapshot.log)
    }

}

private struct ClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var scheme
    let entry: ClockEntry

    var body: some View {
        Group {
            switch family {
            case .systemLarge: largeBody
            case .systemMedium: mediumBody
            default: smallBody
            }
        }
        .foregroundStyle(accent)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [backgroundTop, backgroundBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .strokeBorder(accent.opacity(0.10), lineWidth: 17)
                        .frame(width: 118, height: 118)
                        .offset(x: 35, y: 38)
                        .accessibilityHidden(true)
                }
                .clipped()
        }
    }

    private var smallBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            latestPunch
            clockButton
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }

    private var mediumBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            punchHeader
            metrics
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }

    private var largeBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            punchHeader
            metrics
            recentRecords
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }

    private var punchHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            latestPunch
                .frame(maxWidth: .infinity, alignment: .leading)
            clockButton
        }
    }

    private var metrics: some View {
        HStack(spacing: 8) {
            metric("今日打卡", count: entry.summary?.todayCount, unit: "次")
            metric("本月天数", count: entry.summary?.monthDays, unit: "天")
            metric("本月打卡", count: entry.summary?.monthCount, unit: "次")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
        .invalidatableContent()
    }

    private var recentRecords: some View {
        let recentDays = entry.summary?.recentDays ?? []
        return VStack(alignment: .leading, spacing: 6) {
            Text("最近记录").font(.subheadline.weight(.bold))
            if recentDays.isEmpty {
                Text(entry.available ? "打卡后会显示最近的日期、时段和次数" : "打开 App 检查记录")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            } else {
                VStack(spacing: 0) {
                    ForEach(recentDays) { day in
                        HStack(spacing: 8) {
                            Text(day.id == entry.dayKey ? "今天" : String(day.id.suffix(5)))
                                .font(.attendanceNumber(.caption, weight: .bold))
                                .frame(width: 42, alignment: .leading)
                            Text(WorkTime.timeRange(from: day.first, through: day.last))
                                .font(.attendanceNumber(.caption, weight: .semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(day.count) 次")
                                .font(.attendanceNumber(.caption, weight: .bold))
                                .frame(minWidth: 32, alignment: .trailing)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(minHeight: 28, maxHeight: 38)
                        .accessibilityElement(children: .combine)
                        if day.id != recentDays.last?.id { Divider() }
                    }
                }
            }
        }
        .invalidatableContent()
    }

    private var latestPunch: some View {
        let status = statusMessage
        return VStack(alignment: .leading, spacing: 3) {
            Label(status.text, systemImage: status.symbol)
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.opacity)
            if let latest = entry.summary?.latest {
                Text(WorkTime.time(latest, includesSeconds: true))
                    .font(.attendanceNumber(.title2, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .contentTransition(.numericText())
                    .widgetAccentable()
            }
        }
        .accessibilityElement(children: .combine)
        .invalidatableContent()
    }

    private var statusMessage: (text: String, symbol: String) {
        if let feedback = entry.feedback {
            switch feedback.kind {
            case .recorded: return ("已打卡", "checkmark.circle.fill")
            case .duplicate: return ("刚刚已打卡", "clock.badge.checkmark")
            case .failed: return ("保存失败，请打开 App", "exclamationmark.circle")
            }
        }
        if !entry.available { return ("记录不可用，请打开 App", "exclamationmark.circle") }
        if let last = entry.summary?.latest {
            let day = WorkTime.day(last)
            let date = day == entry.dayKey ? "今天" : String(day.suffix(5))
            return ("最近打卡 · " + date, "clock")
        }
        return ("暂无打卡", "clock")
    }

    private func metric(_ label: String, count: Int?, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(count.map { "\($0) \(unit)" } ?? "—")
                .font(.attendanceNumber(.subheadline, weight: .bold))
            Text(label).font(.caption2.weight(.semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var clockButton: some View {
        let capsule = Capsule()
        return Button(intent: WidgetClockInIntent()) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark")
                    .accessibilityHidden(true)
                Text("打卡")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(.callout.weight(.bold))
            .foregroundStyle(buttonInk)
            .padding(.horizontal, 14)
            .frame(minWidth: family == .systemSmall ? 70 : 112, minHeight: family == .systemSmall ? 52 : 55)
            .frame(maxWidth: family == .systemSmall ? .infinity : nil)
            .background(buttonFill, in: capsule)
            .overlay { capsule.strokeBorder(buttonRim).allowsHitTesting(false) }
            .contentShape(capsule)
        }
        .buttonStyle(.plain)
        .disabled(!entry.available)
        .accessibilityLabel("打卡")
        .accessibilityHint("记录当前北京时间")
    }

    private var buttonInk: Color {
        if renderingMode == .accented { return .white }
        return Color(red: 0.11, green: 0.25, blue: 0.18)
    }

    private var buttonFill: Color {
        if renderingMode == .accented { return .white.opacity(0.20) }
        return scheme == .dark
            ? Color(red: 0.61, green: 0.80, blue: 0.67)
            : Color(red: 0.80, green: 0.91, blue: 0.82)
    }

    private var buttonRim: Color {
        if renderingMode == .accented { return .white.opacity(0.40) }
        return .white.opacity(scheme == .dark ? 0.42 : 0.80)
    }

    private var backgroundTop: Color {
        scheme == .dark ? Color(red: 0.17, green: 0.31, blue: 0.21) : Color(red: 0.83, green: 0.91, blue: 0.84)
    }

    private var backgroundBottom: Color {
        scheme == .dark ? Color(red: 0.11, green: 0.20, blue: 0.15) : Color(red: 0.94, green: 0.97, blue: 0.93)
    }

    private var accent: Color {
        scheme == .dark ? Color(red: 0.63, green: 0.87, blue: 0.73) : Color(red: 0.12, green: 0.35, blue: 0.25)
    }
}

@main
struct AttendanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedAttendance.widgetKind, provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName("加班打卡")
        .description("查看最近打卡与记录统计，在桌面直接打卡。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
