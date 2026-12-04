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

    init(log: AttendanceLog, date: Date) {
        let dayKey = WorkTime.day(date)
        let recordedDays = log.dates.filter { log.entryCount(on: $0) > 0 }
        let currentMonth = recordedDays.filter { $0.hasPrefix(dayKey.prefix(7)) }
        latest = log.latest
        todayCount = log.entryCount(on: dayKey)
        monthDays = currentMonth.count
        monthCount = currentMonth.reduce(0) { $0 + log.entryCount(on: $1) }
        recentDays = recordedDays.suffix(4).reversed().compactMap { key in
            let entries = log.entries(on: key)
            guard let first = entries.first, let last = entries.last else { return nil }
            return RecentDay(id: key, first: first, last: last, count: entries.count)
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
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let entry = currentEntry()
        let calendar = WorkTime.calendar
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: entry.date))!
        guard entry.available else {
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(300))))
            return
        }
        if let feedback = entry.feedback {
            let expiry = feedback.time.addingTimeInterval(Self.feedbackLifetime)
            let cleared = ClockEntry(date: expiry, summary: entry.summary)
            completion(Timeline(entries: expiry < tomorrow ? [entry, cleared] : [entry], policy: .after(tomorrow)))
        } else {
            completion(Timeline(entries: [entry], policy: .after(tomorrow)))
        }
    }

    private func currentEntry() -> ClockEntry {
        let now = Date.now
        guard let store = try? SharedAttendance.store(requireGroup: true) else {
            return ClockEntry(date: now, summary: nil)
        }
        let log = try? store.load()
        let currentFeedback = try? store.widgetFeedback()
        let feedback = currentFeedback.flatMap { feedback in
            let age = now.timeIntervalSince(feedback.time)
            return (0..<Self.feedbackLifetime).contains(age) ? feedback : nil
        }
        return ClockEntry(date: now, summary: log.map { ClockSummary(log: $0, date: now) }, feedback: feedback)
    }
}

private struct ClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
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
        VStack(alignment: .leading, spacing: 5) {
            Text("最近打卡").font(.caption.weight(.semibold))
            lastTime
            status
            Spacer(minLength: 0)
            clockButton
        }
    }

    private var mediumBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("最近打卡").font(.caption.weight(.semibold))
                    lastTime
                }
                Spacer(minLength: 6)
                clockButton
            }
            status
            Divider()
            HStack(spacing: 7) {
                metric("今日打卡", value: "\((entry.summary?.todayCount ?? 0)) 次")
                metric("本月记录", value: "\((entry.summary?.monthDays ?? 0)) 天")
            }
            .invalidatableContent()
        }
    }

    private var largeBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("最近打卡", systemImage: "clock").font(.subheadline.weight(.semibold))
                    lastTime
                }
                Spacer(minLength: 6)
                clockButton
            }
            status
            HStack(spacing: 6) {
                metric("今日打卡", value: "\((entry.summary?.todayCount ?? 0)) 次")
                metric("本月记录", value: "\((entry.summary?.monthDays ?? 0)) 天")
                metric("本月打卡", value: "\((entry.summary?.monthCount ?? 0)) 次")
            }
            .padding(9)
            .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
            .invalidatableContent()
            VStack(alignment: .leading, spacing: 5) {
                Text("最近记录").font(.subheadline.weight(.semibold))
                let recentDays = entry.summary?.recentDays ?? []
                if recentDays.isEmpty {
                    Text(entry.available ? "打卡后会显示日期和时间" : "打开 App 检查记录")
                        .font(.caption)
                }
                ForEach(recentDays) { day in
                    HStack(spacing: 6) {
                        Text(day.id == entry.dayKey ? "今天" : String(day.id.suffix(5)))
                            .fontWeight(.semibold)
                            .frame(minWidth: 36, alignment: .leading)
                        Spacer(minLength: 0)
                        Text(day.count == 1 ? WorkTime.time(day.first) : "\(WorkTime.time(day.first))–\(WorkTime.time(day.last))")
                            .monospacedDigit()
                        Text("\(day.count) 次")
                            .frame(minWidth: 32, alignment: .trailing)
                    }
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    if day.id != recentDays.last?.id { Divider() }
                }
            }
            .invalidatableContent()
        }
    }

    private var lastTime: some View {
        Text(entry.summary?.latest.map { WorkTime.time($0, includesSeconds: true) } ?? "—")
            .font(.system(.title2, design: .rounded, weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .contentTransition(.numericText())
            .widgetAccentable()
            .invalidatableContent()
    }

    private var status: some View {
        Label(statusMessage.text, systemImage: statusMessage.symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .contentTransition(.opacity)
            .invalidatableContent()
    }

    private var statusMessage: (text: String, symbol: String) {
        if let feedback = entry.feedback {
            switch feedback.kind {
            case .recorded: return ("已打卡 · \(WorkTime.time(feedback.time, includesSeconds: true))", "checkmark.circle.fill")
            case .duplicate: return ("刚刚已打卡", "clock.badge.checkmark")
            case .failed: return ("保存失败，请打开 App", "exclamationmark.circle")
            }
        }
        if !entry.available { return ("记录不可用，请打开 App", "exclamationmark.circle") }
        if let last = entry.summary?.latest { return (WorkTime.day(last), "calendar") }
        return ("暂无记录", "clock")
    }

    private func metric(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.subheadline.monospacedDigit().weight(.semibold))
            Text(label).font(.caption2)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var clockButton: some View {
        Button(intent: WidgetClockInIntent()) {
            Label("打卡", systemImage: "checkmark")
                .font(.callout.weight(.semibold))
        }
        .buttonStyle(.borderedProminent)
        .tint(accent)
        .disabled(!entry.available)
        .accessibilityHint("记录当前北京时间")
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
