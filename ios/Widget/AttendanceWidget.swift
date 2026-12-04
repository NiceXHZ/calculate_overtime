import AppIntents
import SwiftUI
import WidgetKit

private struct ClockEntry: TimelineEntry {
    let date: Date
    let last: Date?
    var canRecord = true
    var status: String?
}

private struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, last: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let entry = currentEntry()
        let tomorrow = WorkTime.calendar.date(byAdding: .day, value: 1, to: WorkTime.calendar.startOfDay(for: entry.date))!
        guard entry.canRecord else {
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(300))))
            return
        }
        if entry.status != nil {
            let cleared = ClockEntry(date: entry.date.addingTimeInterval(30), last: entry.last)
            completion(Timeline(entries: [entry, cleared], policy: .after(tomorrow)))
        } else {
            completion(Timeline(entries: [entry], policy: .after(tomorrow)))
        }
    }

    private func currentEntry() -> ClockEntry {
        do {
            let last = try SharedAttendance.store(requireGroup: true).load().latest
            let now = Date.now
            return ClockEntry(date: now, last: last, status: SharedAttendance.widgetStatus(at: now))
        } catch {
            return ClockEntry(date: .now, last: nil, canRecord: false)
        }
    }
}

private struct ClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: ClockEntry

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 12) {
                    summary
                    Spacer(minLength: 0)
                    clockButton
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    summary
                    Spacer(minLength: 0)
                    clockButton
                }
            }
        }
        .containerBackground(for: .widget) {
            ZStack(alignment: .bottomTrailing) {
                LinearGradient(colors: [widgetTop, widgetBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .strokeBorder(widgetAccent.opacity(0.12), lineWidth: 15)
                    .frame(width: 103, height: 103)
                    .offset(x: 28, y: 32)
                    .accessibilityHidden(true)
            }
            .clipped()
        }
    }

    private var widgetTop: Color {
        scheme == .dark ? Color(red: 0.17, green: 0.31, blue: 0.21) : Color(red: 0.83, green: 0.91, blue: 0.84)
    }

    private var widgetBottom: Color {
        scheme == .dark ? Color(red: 0.11, green: 0.20, blue: 0.15) : Color(red: 0.94, green: 0.97, blue: 0.93)
    }

    private var widgetAccent: Color {
        scheme == .dark ? Color(red: 0.63, green: 0.87, blue: 0.73) : Color(red: 0.12, green: 0.35, blue: 0.25)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("最近打卡", systemImage: "clock")
                .font(.caption)
            if let last = entry.last {
                Text(WorkTime.time(last, includesSeconds: true))
                    .font(.system(.title, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .contentTransition(.numericText())
                Text(entry.status ?? WorkTime.day(last))
                    .font(.caption2)
            } else {
                Text(entry.status ?? (entry.canRecord ? "暂无记录" : "记录不可用"))
                    .font(.headline)
            }
        }
        .foregroundStyle(widgetAccent)
        .widgetAccentable()
        .invalidatableContent()
    }

    private var clockButton: some View {
        Button(intent: WidgetClockInIntent()) {
            Label("打卡", systemImage: "checkmark")
                .font(.callout.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .tint(widgetAccent)
        .disabled(!entry.canRecord)
        .accessibilityHint("记录当前北京时间")
    }
}

@main
struct AttendanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedAttendance.widgetKind, provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName("加班打卡")
        .description("查看最近一次打卡，在桌面记录现在的时间。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
