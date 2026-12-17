import SwiftUI
import UIKit
import Combine
import Observation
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
    @State private var sheetRouter = AttendanceSheetRouter()
    @State private var noticeDismissals = 0
    @State private var completedExports = 0
    @State private var importing = false
    @State private var choosingRecoveryFile = false
    @State private var recoveryFile: URL?
    @State private var confirmLatest = false
    @State private var confirmContainerSwitch = false
    @State private var exporting = false
    @State private var document: AttendanceDocument?
    @State private var exportType = UTType.json
    @State private var exportName = "overtime_log"

    var body: some View {
        let day = WorkTime.day(today)
        tabs(day: day)
        .task(id: phase) {
            guard phase == .active else { return }
            await model.reload()
            await model.loadHolidays(for: String(WorkTime.day(.now).prefix(4)))
        }
        .task(id: DayClockKey(phase: phase, revision: significantTimeRevision)) {
            guard phase == .active else { return }
            await followBeijingDay()
        }
        .onReceive(NotificationCenter.default.publisher(for: AttendanceModel.recordsChanged)) { _ in
            Task { await model.reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = .now
            significantTimeRevision += 1
        }
        .task(id: model.noticeID) {
            guard model.notice != nil else { return }
            let noticeID = model.noticeID
            do {
                try await Task.sleep(for: .seconds(5))
                if model.noticeID == noticeID { model.notice = nil }
            } catch { return }
        }
        .task(id: model.undoTime) { await model.expireUndo() }
        .overlay(alignment: .top) {
            if let notice = model.notice {
                feedbackBanner(notice)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.notice)
        .attendanceFeedback(trigger: model.feedbackID) { _, _ in model.feedback }
        .attendanceFeedback(.selection, trigger: tab)
        .attendanceFeedback(.selection, trigger: noticeDismissals)
        .attendanceFeedback(trigger: importing) { _, isOpening in isOpening ? .selection : nil }
        .attendanceFeedback(trigger: exporting) { _, isOpening in isOpening ? .selection : nil }
        .attendanceFeedback(.success, trigger: completedExports)
        .overlay {
            AttendanceSheetPresenter(router: sheetRouter, model: model, cutoff: cutoff)
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: exportType,
                      defaultFilename: exportName) { result in
            switch result {
            case .success: completedExports &+= 1
            case .failure(let error): model.reportFileError(error)
            }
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
                              add: { sheetRouter.present(.editor(.now)) },
                              details: { sheetRouter.present(.day(day)) },
                              loadYear: { await model.loadHolidays(for: $0) })
                }
            }
            Tab("记录", systemImage: "list.bullet", value: TabPage.records) {
                NavigationStack {
                    RecordsView(today: today, history: model.history, details: { sheetRouter.present(.day($0)) })
                        .toolbar {
                            Button("补录", systemImage: "plus") { sheetRouter.present(.editor(.now)) }
                                .disabled(!model.loaded || model.working)
                        }
                }
            }
            Tab("统计", systemImage: "chart.bar", value: TabPage.statistics) {
                NavigationStack {
                    StatisticsView(log: model.log, holidays: model.holidays, cutoff: cutoff, todayKey: day, loaded: model.loaded, settledYears: model.settledYears,
                                   select: { sheetRouter.present(.day($0)) },
                                   loadYear: { await model.loadHolidays(for: $0) },
                                   export: exportCSV,
                                   share: { sheetRouter.present(.report($0, $1)) })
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
            storageSection
            Section {
                Button("导入 JSON 备份", systemImage: "square.and.arrow.down") {
                    importing = true
                }
                .disabled(!model.loaded || model.working)
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                    switch result {
                    case .success(let url): Task { await model.importBackup(url) }
                    case .failure(let error): model.reportFileError(error)
                    }
                }
                Button("导出完整 JSON", systemImage: "square.and.arrow.up") {
                    Task {
                        if let data = await model.exportBackup() {
                            prepareExport(data, type: .json, name: "overtime_log")
                        }
                    }
                }
                .disabled(!model.loaded || model.working)
                if !model.loaded && model.route != .disconnected {
                    Button(model.migrationFailed ? "导出共享存储原件" : "导出本地原件", systemImage: "doc") {
                        exportOriginal(.original)
                    }
                    .disabled(model.working)
                    if model.migrationFailed {
                        Button("导出独立存储原件", systemImage: "doc") {
                            exportOriginal(.privateOriginal)
                        }
                        .disabled(model.working)
                    }
                }
            } header: {
                Text("备份")
            } footer: {
                Text("导入会合并记录。网页、安卓版和旧打卡快捷指令的 JSON 都可通过「文件」导入。")
            }
            if model.route != .disconnected {
                Section {
                    Button("从 JSON 文件恢复", systemImage: "doc.badge.clock") {
                        choosingRecoveryFile = true
                    }
                    .accessibilityIdentifier("restore-from-file")
                    .confirmationDialog("从 JSON 文件恢复？", isPresented: Binding(
                        get: { recoveryFile != nil },
                        set: { if !$0 { recoveryFile = nil } }
                    ), titleVisibility: .visible, presenting: recoveryFile) { url in
                        Button("用所选文件替换", role: .destructive) {
                            Task { await model.restoreBackup(from: url) }
                        }
                        Button("取消", role: .cancel) {}
                    } message: { url in
                        Text("将用「\(url.lastPathComponent)」替换本机记录。文件中没有的打卡将不再显示，建议先导出原件。")
                    }
                    .fileImporter(isPresented: $choosingRecoveryFile, allowedContentTypes: [.json]) { result in
                        switch result {
                        case .success(let url): recoveryFile = url
                        case .failure(let error): model.reportFileError(error)
                        }
                    }
                    .attendanceFeedback(trigger: choosingRecoveryFile) { _, opening in opening ? .selection : nil }

                    Button("恢复最近一次有效副本", systemImage: "clock.arrow.circlepath") {
                        confirmLatest = true
                    }
                    .accessibilityIdentifier("restore-latest")
                    .confirmationDialog("恢复最近一次有效副本？", isPresented: $confirmLatest,
                                        titleVisibility: .visible) {
                        Button("用最近有效副本替换", role: .destructive) {
                            Task { await model.restoreBackup(from: nil) }
                        }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("将用最近有效副本替换本机记录。副本之后的新打卡将不再显示，建议先导出原件。")
                    }
                } header: {
                    Text("恢复记录")
                } footer: {
                    Text("修改前自动保留最多 5 份本机副本。恢复将替换记录，损坏原件会另存。请定期将完整 JSON 导出到其他位置。")
                }
                .disabled(model.working)
            }
        }
        .scrollContentBackground(.hidden)
        .background { AttendanceBackdrop() }
        .navigationTitle("设置")
    }

    private var storageSection: some View {
        Section("本机存储") {
            if model.migrationFailed {
                Text("迁移未完成，原记录仍保留。请检查备份和可用空间后重试。")
            } else {
                switch model.route {
                case .shared: Text(model.loaded ? "共享存储正常" : "共享记录尚未载入")
                case .local: Text("独立存储 · 小组件无法访问记录")
                case .disconnected:
                    Text("原共享容器不可用，已暂停写入。请先检查签名账号和 App Group。")
                    Button("改用当前存储") { confirmContainerSwitch = true }
                        .confirmationDialog("确认改用当前存储？", isPresented: $confirmContainerSwitch,
                                            titleVisibility: .visible) {
                            Button("改用当前存储", role: .destructive) {
                                Task { await model.switchContainer() }
                            }
                            Button("取消", role: .cancel) {}
                        } message: {
                            Text("旧容器中的记录不会被转移。新存储可能为空，请确认已有外部备份。")
                        }
                }
            }
            if !model.loaded {
                Button("重新载入") { Task { await model.reload() } }
            }
        }
        .disabled(model.working)
    }

    private func exportOriginal(_ source: AttendanceModel.ExportSource) {
        Task {
            if let data = await model.exportBackup(source) {
                let name = source == .privateOriginal ? "attendance-private" : "attendance-original"
                prepareExport(data, type: .json, name: name)
            }
        }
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
            Button("关闭提示", systemImage: "xmark") {
                noticeDismissals &+= 1
                model.notice = nil
            }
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

@MainActor
@Observable
private final class AttendanceSheetRouter {
    var item: AttendanceSheet?
    @ObservationIgnored private(set) var editorSaved = false

    func present(_ sheet: AttendanceSheet) {
        guard item == nil else { return }
        editorSaved = false
        item = sheet
    }

    func closeEditor(_ result: EntryEditor.Result) {
        editorSaved = result == .saved
        item = nil
    }
}

private struct AttendanceSheetPresenter: View {
    @Bindable var router: AttendanceSheetRouter
    @Bindable var model: AttendanceModel
    let cutoff: Int
    @State private var dismissals = 0

    var body: some View {
        // Only the presenter observes the sheet binding; the tab tree stays mounted.
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .attendanceFeedback(trigger: router.item?.id) { _, item in item == nil ? nil : .selection }
            .attendanceFeedback(.impact(weight: .light, intensity: 0.7), trigger: dismissals)
            .sheet(item: $router.item, onDismiss: {
                if !router.editorSaved { dismissals &+= 1 }
            }) { sheet in
                content(for: sheet)
                    .modifier(AttendanceErrorAlert(error: $model.error))
            }
            .modifier(AttendanceErrorAlert(error: $model.error, active: router.item == nil))
    }

    @ViewBuilder
    private func content(for sheet: AttendanceSheet) -> some View {
        switch sheet {
        case .day(let key):
            DayDetail(key: key, timestamps: model.log.timestamps(on: key),
                      overtime: model.log.overtime(on: key, cutoff: cutoff, holiday: model.holidays[key]),
                      working: model.working,
                      add: { await model.add($0) },
                      remove: { date in Task { await model.remove(date) } })
                .task(id: key) { await model.loadHolidays(for: String(key.prefix(4))) }
        case .editor(let date):
            EntryEditorSheet(date: date, working: model.working, save: { await model.add($0) },
                             close: router.closeEditor)
        case .report(let report, let scheme):
            MonthlyReportShareView(report: report, scheme: scheme)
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
private enum AttendanceSheet: Identifiable {
    case day(String)
    case editor(Date)
    case report(MonthlyReport, ColorScheme)

    var id: String {
        switch self {
        case .day(let key): "day-" + key
        case .editor: "editor"
        case .report(let report, _): "report-" + report.id
        }
    }
}
