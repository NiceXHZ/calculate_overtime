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
        }
        .task(id: phase) {
            guard phase == .active else { return }
            await model.checkHolidays()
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
            ZStack {
                if let notice = model.notice {
                    feedbackBanner(notice)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.notice)
        }
        .attendanceFeedback(trigger: model.feedbackID) { _, _ in model.feedback }
        .attendanceFeedback(.selection, trigger: tab)
        #if DEBUG
        .onChange(of: tab) { _, page in
            PunchAppearanceProbe.trace("tab \(page)")
        }
        #endif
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
                    if model.loaded {
                        TodayView(today: today, log: model.log, holidays: model.holidays, cutoff: cutoff, working: model.working, loaded: model.loaded,
                                  clockIn: { Task { await model.clockIn() } },
                                  add: { sheetRouter.present(.editor(.now)) },
                                  details: { sheetRouter.present(.day(day)) })
                    } else {
                        unavailableRecords
                    }
                }
            }
            Tab("记录", systemImage: "list.bullet", value: TabPage.records) {
                NavigationStack {
                    if model.loaded {
                        RecordsView(today: today, history: model.history, holidays: model.holidays,
                                    details: { sheetRouter.present(.day($0)) })
                            .toolbar {
                                Button("补录", systemImage: "plus") { sheetRouter.present(.editor(.now)) }
                                    .disabled(!model.loaded || model.working)
                            }
                    } else {
                        unavailableRecords
                    }
                }
            }
            Tab("统计", systemImage: "chart.bar", value: TabPage.statistics) {
                NavigationStack {
                    StatisticsView(log: model.log, holidays: model.holidays, cutoff: cutoff, todayKey: day, loaded: model.loaded,
                                   holidayCheck: model.holidayCheck, calendarLoaded: model.holidaySnapshot != nil,
                                   select: { sheetRouter.present(.day($0)) },
                                   export: exportCSV,
                                   share: { sheetRouter.present(.report($0, $1)) })
                }
            }
            Tab("设置", systemImage: "gearshape", value: TabPage.settings) {
                NavigationStack { settings }
            }
        }
    }

    @ViewBuilder
    private var unavailableRecords: some View {
        if model.copyStatus == .paused {
            ContentUnavailableView("记录尚未载入", systemImage: "exclamationmark.triangle",
                                   description: Text("请在设置中检查存储状态并重新载入。"))
        } else {
            ProgressView("正在载入记录")
        }
    }

    private var settings: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                SettingsGroup(title: "计算", symbol: "clock") {
                    DatePicker("工作日下班时间", selection: cutoffBinding, displayedComponents: .hourAndMinute)
                        .environment(\.locale, .attendanceClock)
                    AttendanceDivider()
                    LabeledContent {
                        Text("北京时间").foregroundStyle(AttendanceStyle.muted)
                    } label: {
                        Label("打卡时区", systemImage: "globe.asia.australia")
                    }
                    AttendanceDivider()
                    settingsLink("中国大陆节假日与调休", symbol: "calendar") {
                        holidaySection
                    }
                    .accessibilityIdentifier("settings-holidays")
                }
                SettingsGroup(title: "体验", symbol: "slider.horizontal.3") {
                    LabeledContent {
                        Picker("外观", selection: $appearance) {
                            Text("跟随系统").tag("system")
                            Text("浅色").tag("light")
                            Text("深色").tag("dark")
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    } label: {
                        Label("外观", systemImage: "circle.lefthalf.filled")
                    }
                    AttendanceDivider()
                    Toggle(isOn: $haptics) {
                        Label("App 内触感反馈", systemImage: "waveform.path")
                    }
                }
                storageSection
                aboutSection
            }
            .attendancePage()
        }
        .background { AttendanceBackdrop() }
        .navigationTitle("设置")
        .attendanceFeedback(.selection, trigger: appearance)
        .attendanceFeedback(trigger: confirmContainerSwitch) { _, showing in showing ? .warning : nil }
    }

    private func settingsLink<Detail: View>(_ title: String, symbol: String,
                                            @ViewBuilder detail: @escaping () -> Detail) -> some View {
        NavigationLink {
            List {
                detail()
                    .listRowBackground(AttendanceStyle.surface.opacity(0.86))
            }
            .scrollContentBackground(.hidden)
            .background { AttendanceBackdrop() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        } label: {
            HStack(spacing: 10) {
                SettingsIcon(symbol: symbol).equatable()
                Text(title).foregroundStyle(AttendanceStyle.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AttendanceStyle.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var copyIndicator: Color {
        switch model.copyStatus {
        case .current: AttendanceStyle.tint
        case .checking: AttendanceStyle.muted
        case .failed: AttendanceStyle.danger
        case .protected, .paused, .legacyRetained: .orange
        }
    }

    private var copySummary: some View {
        LabeledContent("本机应急副本") {
            HStack(spacing: 6) {
                Circle().fill(copyIndicator).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(model.copyStatus.rawValue)
            }
        }
    }

    private var holidaySection: some View {
        Section {
            if let snapshot = model.holidaySnapshot {
                if let first = snapshot.days.keys.min(), let last = snapshot.days.keys.max() {
                    LabeledContent("覆盖年份", value: "\(first.prefix(4)) – \(last.prefix(4))")
                }
                if let updated = snapshot.updated {
                    LabeledContent("上次更新") {
                        Text(updated, format: .dateTime.year().month().day().hour().minute())
                    }
                } else {
                    LabeledContent("当前数据", value: snapshot.days.isEmpty ? "按星期计算" : "内置安排")
                }
            }
            Button {
                Task { await model.checkHolidays(manual: true) }
            } label: {
                HStack {
                    Label(model.checkingHolidays ? "正在检查节假日" : "更新节假日", systemImage: "arrow.clockwise")
                    Spacer()
                    if model.checkingHolidays { ProgressView() }
                }
            }
            .disabled(model.checkingHolidays)
            .accessibilityIdentifier("update-holidays")
            .attendanceFeedback(trigger: model.holidayCheck) { _, check in check == .manual ? .selection : nil }
            if let message = model.holidayMessage {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        } footer: {
            Text("启动时优先使用本地安排，每 7 天自动检查一次。手动更新会立即检查所有年份，失败时保留原数据。")
        }
    }

    private var aboutSection: some View {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return SettingsGroup(title: "关于", symbol: "info.circle") {
            HStack(spacing: 14) {
                SettingsAppIcon()
                VStack(alignment: .leading, spacing: 5) {
                    Text("加班统计工具").font(.headline)
                    Text("\(version) (\(build))")
                        .font(.attendanceNumber(.subheadline))
                        .foregroundStyle(AttendanceStyle.muted)
                }
            }
            .padding(.vertical, 6)
            AttendanceDivider()
            Link(destination: URL(string: "https://github.com/NiceXHZ")!) {
                LabeledContent("作者", value: "NiceXHZ")
            }
            .frame(minHeight: 44)
            AttendanceDivider()
            projectLink("项目主页与使用说明", url: "https://github.com/NiceXHZ/calculate_overtime")
            AttendanceDivider()
            projectLink("反馈问题", url: "https://github.com/NiceXHZ/calculate_overtime/issues")
            AttendanceDivider()
            NavigationLink {
                List {
                    Link("项目许可证 · GPL-3.0", destination: URL(string: "https://github.com/NiceXHZ/calculate_overtime/blob/main/LICENSE")!)
                    Section("节假日与调休") {
                        Link("chinese-days · vsme", destination: URL(string: "https://github.com/vsme/chinese-days")!)
                        Text("优先通过 npmmirror 更新，备用来源为 jsDelivr。")
                        Link("holiday-cn · NateScarlet", destination: URL(string: "https://github.com/NateScarlet/holiday-cn")!)
                        Text("提供 2025、2026 年备用离线安排。")
                    }
                    ForEach(["chinese-days", "holiday-cn"], id: \.self) { name in
                        if let url = Bundle.main.url(forResource: name + "-MIT", withExtension: "txt"),
                           let license = try? String(contentsOf: url, encoding: .utf8) {
                            Section(name + " · MIT") {
                                Text(verbatim: license).font(.footnote).textSelection(.enabled)
                            }
                        }
                    }
                }
                .navigationTitle("开源许可与数据来源")
                .navigationBarTitleDisplayMode(.inline)
            } label: {
                HStack {
                    Text("开源许可与数据来源")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            Text("打卡记录保存在本机。更新节假日只下载公开日历，不上传打卡记录。")
                .font(.footnote).foregroundStyle(AttendanceStyle.muted)
        }
    }

    private func projectLink(_ title: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }

    private var backupSection: some View {
        Section {
            if model.route != .disconnected {
                Button("导入 JSON 备份", systemImage: "square.and.arrow.down") { importing = true }
                    .accessibilityIdentifier("import-backup")
                    .confirmationDialog("如何使用这份备份？", isPresented: Binding(
                        get: { recoveryFile != nil },
                        set: { if !$0 { recoveryFile = nil } }
                    ), titleVisibility: .visible, presenting: recoveryFile) { url in
                        if model.loaded {
                            Button("合并到本机记录") { Task { await model.importBackup(url) } }
                        }
                        Button("用所选文件替换", role: .destructive) {
                            Task { await model.restoreBackup(from: url) }
                        }
                        Button("取消", role: .cancel) {}
                    } message: { url in
                        if model.loaded {
                            Text("「\(url.lastPathComponent)」\n合并会保留本机记录。替换后，文件中没有的打卡将不再显示。")
                        } else {
                            Text("本机记录尚未载入，无法合并。用「\(url.lastPathComponent)」替换前，建议先导出原件。")
                        }
                    }
                    .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                        switch result {
                        case .success(let url): recoveryFile = url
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
                if !model.loaded {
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
                Button("恢复最近一次有效副本", systemImage: "clock.arrow.circlepath") {
                    confirmLatest = true
                }
                .accessibilityIdentifier("restore-latest")
                .attendanceFeedback(trigger: confirmLatest) { _, showing in showing ? .warning : nil }
                .confirmationDialog("恢复最近一次有效副本？", isPresented: $confirmLatest,
                                    titleVisibility: .visible) {
                    Button("用最近有效副本替换", role: .destructive) {
                        Task { await model.restoreBackup(from: nil) }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("将用最近有效副本替换本机记录。副本之后的新打卡将不再显示，建议先导出原件。")
                }
            } else {
                Text("请先恢复共享存储连接或选择当前存储。")
            }
            copySummary
            if model.copyStatus == .protected {
                Text("请将已有的 overtime_log.json 和 attendance.json 移到本 App 文件夹之外，按需导入合并，再重新检查。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if model.copyStatus == .legacyRetained {
                Text("旧文件 attendance.json 已保留。请先另存到 App 文件夹之外，再按需导入合并。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let checked = model.lastCopyCheck {
                LabeledContent("上次核对成功") {
                    Text(checked, format: .dateTime.year().month().day().hour().minute().second())
                }
            }
            Button("重新检查应急副本", systemImage: "arrow.clockwise") {
                playAttendanceSelectionFeedback()
                Task { await model.reload() }
            }
            .disabled(model.copyStatus == .checking)
        } footer: {
            Text("在「文件 → 我的 iPhone」的本 App 文件夹中查看 overtime_log.json。回到 App 后会核对副本。删除 App 会丢失此文件，请另存到其他文件夹。修改前最多保留 5 份本机历史副本。")
        }
        .disabled(model.working)
    }

    private var storageSection: some View {
        SettingsGroup(title: "本机存储", symbol: "internaldrive") {
            storageStatus.disabled(model.working)
            AttendanceDivider()
            settingsLink("备份与恢复", symbol: "externaldrive.badge.timemachine") {
                backupSection
            }
            .accessibilityIdentifier("settings-backup")
            copySummary.font(.subheadline)
        }
    }

    @ViewBuilder
    private var storageStatus: some View {
        Group {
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
                Button("重新载入") {
                    playAttendanceSelectionFeedback()
                    Task { await model.reload() }
                }
            }
        }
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

    func close() {
        item = nil
    }

    func closeEditor(_ result: EntryEditor.Result) {
        editorSaved = result == .saved
        close()
    }
}

private struct AttendanceSheetPresenter: View {
    @Bindable var router: AttendanceSheetRouter
    @Bindable var model: AttendanceModel
    let cutoff: Int

    var body: some View {
        // Only the presenter observes the sheet binding; the tab tree stays mounted.
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Tie feedback to the presentation request, not the end of its animation.
            .attendanceFeedback(trigger: router.item?.id) { _, item in
                if item != nil { return .selection }
                return router.editorSaved ? nil : .impact(weight: .light, intensity: 0.7)
            }
            #if DEBUG
            .onChange(of: router.item != nil) { _, showing in
                PunchAppearanceProbe.trace(showing ? "sheet presented" : "sheet dismissed")
            }
            #endif
            .sheet(item: $router.item) { sheet in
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
                      working: model.working, close: router.close,
                      add: { await model.add($0) },
                      remove: { date in Task { await model.remove(date) } })
        case .editor(let date):
            EntryEditorSheet(date: date, working: model.working, save: { await model.add($0) },
                             close: router.closeEditor)
        case .report(let report, let scheme):
            MonthlyReportShareView(report: report, scheme: scheme, close: router.close)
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
