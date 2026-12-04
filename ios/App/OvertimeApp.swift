import SwiftUI
import UIKit
import Combine
import UniformTypeIdentifiers

@main
struct OvertimeApp: App {
    var body: some Scene {
        WindowGroup { AttendanceHome() }
    }
}

private struct AttendanceHome: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = AttendanceModel()
    @State private var today = Date.now
    @State private var significantTimeRevision = 0
    @AppStorage("attendanceCutoff") private var cutoff = 17 * 60 + 30
    @AppStorage("attendanceHaptics") private var haptics = true
    @AppStorage("attendanceAppearance") private var appearance = "system"
    @State private var tab = TabPage.initial
    @State private var selection: DaySelection?
    @State private var dismissalTestDay: DaySelection?
    @State private var editingDate: Date?
    @State private var showingEditor = false
    @State private var importing = false
    @State private var exporting = false
    @State private var document: AttendanceDocument?
    @State private var exportType = UTType.json
    @State private var exportName = "overtime_log"

    var body: some View {
        let day = WorkTime.day(today)
        ZStack {
            if let test = dismissalTestDay {
                SheetDismissalTestPage(
                    day: test.key,
                    open: { selection = test },
                    close: { dismissalTestDay = nil }
                )
            } else {
                tabs(day: day)
            }
        }
        .task(id: phase) {
            guard phase == .active else { return }
            await model.reload()
            await model.loadHolidays(for: String(WorkTime.day(.now).prefix(4)))
        }
        .task(id: DayClockKey(phase: phase, revision: significantTimeRevision)) {
            guard phase == .active else { return }
            await followBeijingDay()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = .now
            significantTimeRevision += 1
        }
        .task(id: model.feedbackID) {
            guard model.notice != nil else { return }
            do {
                try await Task.sleep(for: .seconds(5))
                model.notice = nil
            } catch { return }
        }
        .overlay(alignment: .top) {
            if let notice = model.notice {
                feedbackBanner(notice)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.notice)
        .sensoryFeedback(trigger: model.feedbackID) { _, _ in haptics ? model.feedback : nil }
        .sensoryFeedback(trigger: tab) { _, _ in haptics ? .selection : nil }
        .sheet(item: $selection) { day in
            DayDetail(key: day.key, entries: model.log.rows(on: day.key),
                      overtime: model.log.overtime(on: day.key, cutoff: cutoff, holiday: model.holidays[day.key]),
                      working: model.working,
                      add: { await model.add($0) },
                      remove: { date in Task { await model.remove(date) } })
                .task(id: day.key) { await model.loadHolidays(for: String(day.key.prefix(4))) }
                .modifier(AttendanceErrorAlert(error: $model.error))
        }
        .sheet(isPresented: $showingEditor, onDismiss: { editingDate = nil }) {
            EntryEditorSheet(date: editingDate ?? .now, working: model.working,
                             save: { await model.add($0) }, close: { showingEditor = false })
                .modifier(AttendanceErrorAlert(error: $model.error))
        }
        .modifier(AttendanceErrorAlert(error: $model.error, active: selection == nil && !showingEditor))
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): Task { await model.importBackup(url) }
            case .failure(let error): model.error = error.localizedDescription
            }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: exportType,
                      defaultFilename: exportName) { result in
            if case .failure(let error) = result { model.error = error.localizedDescription }
        }
        .tint(AttendanceStyle.tint)
        .environment(\.calendar, WorkTime.calendar)
        .environment(\.timeZone, WorkTime.zone)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
    }

    private func tabs(day: String) -> some View {
        TabView(selection: $tab) {
            Tab("今天", systemImage: "clock", value: TabPage.today) {
                NavigationStack {
                    TodayView(today: today, log: model.log, holidays: model.holidays, cutoff: cutoff, working: model.working, loaded: model.loaded,
                              clockIn: { Task { await model.clockIn() } },
                              add: { openEditor(.now) },
                              details: { selection = DaySelection(key: day) },
                              loadYear: { await model.loadHolidays(for: $0) })
                }
            }
            Tab("记录", systemImage: "list.bullet", value: TabPage.records) {
                NavigationStack {
                    RecordsView(today: today, history: model.history, details: { selection = DaySelection(key: $0) })
                        .toolbar {
                            Button("补录", systemImage: "plus") { openEditor(.now) }
                                .disabled(!model.loaded || model.working)
                        }
                }
            }
            Tab("统计", systemImage: "chart.bar", value: TabPage.statistics) {
                NavigationStack {
                    StatisticsView(log: model.log, holidays: model.holidays, cutoff: cutoff, todayKey: day, loaded: model.loaded,
                                   select: { selection = DaySelection(key: $0) },
                                   loadYear: { await model.loadHolidays(for: $0) },
                                   export: exportCSV)
                }
            }
            Tab("设置", systemImage: "gearshape", value: TabPage.settings) {
                NavigationStack { settings }
            }
        }
    }

    private var settings: some View {
        Form {
            Section("计算") {
                DatePicker("工作日下班时间", selection: cutoffBinding, displayedComponents: .hourAndMinute)
                    .environment(\.locale, .attendanceClock)
                LabeledContent {
                    Text("北京时间").foregroundStyle(AttendanceStyle.muted)
                } label: {
                    Label("打卡时区", systemImage: "globe.asia.australia")
                }
            }
            Section("体验") {
                Picker(selection: $appearance) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                } label: {
                    Label("外观", systemImage: "circle.lefthalf.filled")
                }
                Toggle(isOn: $haptics) {
                    Label("App 内触感反馈", systemImage: "waveform.path")
                }
            }
            Section {
                Button("导入 JSON 备份", systemImage: "square.and.arrow.down") { importing = true }
                    .disabled(model.working)
                Button("导出完整 JSON", systemImage: "square.and.arrow.up") {
                    Task {
                        if let data = await model.exportBackup() {
                            prepareExport(data, type: .json, name: "overtime_log")
                        }
                    }
                }
                .disabled(!model.loaded || model.working)
            } header: {
                Text("备份")
            } footer: {
                Text("导入会合并记录。网页、安卓版和旧打卡快捷指令的 JSON 都可通过「文件」导入。")
            }
            Section("诊断") {
                Button("下滑关闭对照", systemImage: "arrow.down.to.line") {
                    let currentDay = WorkTime.day(.now)
                    let recordedDay = model.log.dates.last {
                        $0 <= currentDay && model.log.entryCount(on: $0) > 0
                    }
                    dismissalTestDay = DaySelection(key: recordedDay ?? currentDay)
                }
                .disabled(!model.loaded || model.working)
            }
        }
        .scrollContentBackground(.hidden)
        .background { AttendanceBackdrop() }
        .navigationTitle("设置")
    }

    private var cutoffBinding: Binding<Date> {
        Binding {
            WorkTime.calendar.startOfDay(for: .now).addingTimeInterval(Double(cutoff) * 60)
        } set: { date in
            let time = WorkTime.calendar.dateComponents([.hour, .minute], from: date)
            cutoff = (time.hour ?? 17) * 60 + (time.minute ?? 30)
        }
    }

    private func feedbackBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Text(message).font(.subheadline.weight(.semibold))
            if model.undoTime != nil {
                Button("撤销") { Task { await model.undoClockIn() } }
                    .disabled(model.working)
                    .font(.subheadline.weight(.semibold))
            }
            Button("关闭提示", systemImage: "xmark") { model.notice = nil }
                .labelStyle(.iconOnly)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func followBeijingDay() async {
        let calendar = WorkTime.calendar
        while !Task.isCancelled {
            let now = Date.now
            today = now
            guard let end = calendar.dateInterval(of: .day, for: now)?.end else { return }
            do { try await Task.sleep(for: .seconds(max(1, end.timeIntervalSince(now)))) }
            catch { return }
        }
    }

    private func openEditor(_ date: Date) {
        editingDate = date
        showingEditor = true
    }

    private func prepareExport(_ data: Data, type: UTType, name: String) {
        document = AttendanceDocument(data)
        exportType = type
        exportName = name
        exporting = true
    }

    private func exportCSV(_ month: String, _ rows: [String]) {
        let csv = (["日期,打卡次数,加班秒数"] + rows).joined(separator: "\r\n")
        prepareExport(Data(("\u{FEFF}" + csv + "\r\n").utf8), type: .commaSeparatedText, name: "overtime-\(month)")
    }
}

private struct SheetDismissalTestPage: View {
    let day: String
    let open: () -> Void
    let close: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("对照日期")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(day)
                    .font(.attendanceNumber(.title2, weight: .semibold))
                Button("打开打卡明细", action: open)
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(24)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("下滑关闭对照")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("退出测试", action: close)
                }
            }
        }
    }
}

private struct AttendanceErrorAlert: ViewModifier {
    @Binding var error: String?
    var active = true

    func body(content: Content) -> some View {
        content.alert("无法完成操作", isPresented: Binding(
            get: { active && error != nil },
            set: { if !$0 { error = nil } }
        )) {
            Button("好", role: .cancel) { error = nil }
        } message: {
            Text(error ?? "")
        }
    }
}

private struct DayClockKey: Equatable {
    let phase: ScenePhase
    let revision: Int
}

private enum TabPage: Hashable {
    case today, records, statistics, settings

    static var initial: TabPage {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-UITestTab"),
           arguments.indices.contains(index + 1) {
            switch arguments[index + 1] {
            case "records": return .records
            case "statistics": return .statistics
            case "settings": return .settings
            default: return .today
            }
        }
        return .today
    }
}
private struct DaySelection: Identifiable {
    let key: String
    var id: String { key }
}
