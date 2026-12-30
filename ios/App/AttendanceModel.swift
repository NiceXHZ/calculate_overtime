import Foundation
import CoreFoundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class AttendanceModel {
    private struct Snapshot: Sendable {
        let log: AttendanceLog
        let history: AttendanceHistory

        init(log: AttendanceLog, previous: Self? = nil) {
            self.log = log
            history = AttendanceHistory(log: log, reusing: previous?.history)
        }

        static func updated(log: AttendanceLog, previous: Self) -> Self? {
            guard log != previous.log else { return nil }
            return Self(log: log, previous: previous)
        }
    }

    private struct PendingUndo: Equatable {
        let time: Date
        let deadline: ContinuousClock.Instant
    }

    private var snapshot = Snapshot(log: AttendanceLog())
    var log: AttendanceLog { snapshot.log }
    var history: AttendanceHistory { snapshot.history }

    private(set) var holidaySnapshot: HolidayData.Snapshot?
    enum HolidayCheck { case automatic, manual }
    private(set) var holidayCheck: HolidayCheck?
    var checkingHolidays: Bool { holidayCheck != nil }
    private(set) var holidayMessage: String?
    var holidays: [String: Bool] { holidaySnapshot?.days ?? [:] }
    private(set) var loaded = false
    private(set) var working = false
    private(set) var feedbackID = 0
    private(set) var feedback: SensoryFeedback = .success
    private(set) var noticeID = 0

    private let undoClock = ContinuousClock()
    private var pendingUndo: PendingUndo?
    var undoTime: Date? { pendingUndo?.time }
    var notice: String?
    var error: String?

    private(set) var route: StorageRoute = .local
    private(set) var migrationFailed = false
    enum CopyStatus: String {
        case checking = "正在核对"
        case current = "已核对"
        case legacyRetained = "已核对，另保留旧文件"
        case protected = "已保留旧副本"
        case failed = "更新失败，请重试或导出 JSON"
        case paused = "主记录不可用，已暂停更新"
    }

    private(set) var copyStatus: CopyStatus = .checking
    private(set) var lastCopyCheck = UserDefaults.standard.object(forKey: "overtimeLogCopyChecked") as? Date
    private static let protectCopyKey = "attendancePreservePreviousCopy"
    private struct CopyCheck: Sendable {
        let date: Date
        let legacyRetained: Bool
    }

    @ObservationIgnored private var copyTask: Task<CopyCheck, Error>?
    @ObservationIgnored private var reloading = false
    @ObservationIgnored private var reloadPending = false
    // One process-wide observer. No view or model pointer crosses the C callback boundary.
    static let recordsChanged = Notification.Name(SharedAttendance.changeName)
    private static let observeRecords: Void = {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: AttendanceModel.recordsChanged, object: nil)
            }
        }, SharedAttendance.changeName as CFString, nil, .deliverImmediately)
    }()

    init() {
        _ = Self.observeRecords
    }

    private func finishWork() {
        working = false
        schedulePendingReload()
    }

    private func schedulePendingReload() {
        guard reloadPending, !working, !reloading else { return }
        reloadPending = false
        Task { await reload() }
    }

    func switchContainer() async {
        guard !working else { return }
        copyTask?.cancel()
        // A new container may already contain other punches. Preserve the old
        // file across relaunches until moved aside or identical to the new log.
        UserDefaults.standard.set(true, forKey: Self.protectCopyKey)
        UserDefaults.standard.removeObject(forKey: "overtimeLogCopyChecked")
        lastCopyCheck = nil
        SharedAttendance.acceptCurrentContainer()
        pendingUndo = nil
        snapshot = Snapshot(log: AttendanceLog())
        loaded = false
        await reload()
        SharedAttendance.refreshWidgets()
    }

    private var loadGeneration = 0

    func reload() async {
        // A burst of notifications while reading needs only one trailing read.
        guard !working, !reloading else { reloadPending = true; return }
        reloading = true
        defer {
            reloading = false
            schedulePendingReload()
        }
        route = SharedAttendance.route
        copyStatus = .checking
        copyTask?.cancel()
        loadGeneration += 1
        let generation = loadGeneration
        let current = snapshot
        do {
            let update = try await Task.detached {
                let saved = try SharedAttendance.store(requireGroup: false).load()
                return Snapshot.updated(log: saved, previous: current)
            }.value
            guard generation == loadGeneration, !reloadPending else { return }
            if let update { snapshot = update }
            loaded = true
            migrationFailed = false
            refreshEmergencyCopy()
        } catch {
            guard generation == loadGeneration, !reloadPending else { return }
            markUnavailable(migration: error is SharedAttendance.StorageIssue)
            self.error = error.localizedDescription
        }
    }

    private func markUnavailable(migration: Bool) {
        loadGeneration += 1
        copyTask?.cancel()
        copyTask = nil
        route = SharedAttendance.route
        loaded = false
        pendingUndo = nil
        notice = nil
        copyStatus = .paused
        migrationFailed = migration && route != .disconnected
    }

    private func refreshEmergencyCopy() {
        let generation = loadGeneration
        let expected = log
        let source = route
        guard loaded, !migrationFailed, source != .disconnected else {
            copyStatus = .paused
            return
        }
        copyStatus = .checking
        let protect = UserDefaults.standard.bool(forKey: Self.protectCopyKey)
        let firstCheck = lastCopyCheck == nil
        let task = Task.detached(priority: .utility) {
            try Self.checkCopy(expected, source: source, protect: protect, firstCheck: firstCheck)
        }
        copyTask = task
        Task {
            let result = await task.result
            guard generation == loadGeneration else { return }
            copyTask = nil
            guard source == SharedAttendance.route else {
                await reload()
                return
            }
            switch result {
            case .success(let checked):
                copyStatus = checked.legacyRetained ? .legacyRetained : .current
                lastCopyCheck = checked.date
                UserDefaults.standard.set(checked.date, forKey: "overtimeLogCopyChecked")
                UserDefaults.standard.removeObject(forKey: Self.protectCopyKey)
            case .failure(AttendanceStore.CopyError.preserveExisting):
                UserDefaults.standard.set(true, forKey: Self.protectCopyKey)
                copyStatus = .protected
            case .failure(AttendanceStore.CopyError.stale):
                // A widget committed before the check, even if its notification was missed.
                await reload()
            case .failure:
                copyStatus = .failed
            }
        }
    }

    // Never wait for a file presenter while holding the cross-process store lock.
    nonisolated private static func checkCopy(_ log: AttendanceLog, source: StorageRoute, protect: Bool,
                                              firstCheck: Bool) throws -> CopyCheck {
        try Task.checkCancellation()
        let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true)
        let target = directory.appendingPathComponent(AttendanceStore.publicCopyName)
        let legacy = directory.appendingPathComponent(AttendanceStore.legacyCopyName)
        var coordinationError: NSError?
        var result: Result<CopyCheck, Error>?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing,
                                       writingItemAt: legacy, options: [],
                                       error: &coordinationError) { url, oldURL in
            result = Result {
                try Task.checkCancellation()
                guard url.standardizedFileURL == target.standardizedFileURL,
                      oldURL.standardizedFileURL == legacy.standardizedFileURL,
                      source == SharedAttendance.route else { throw AttendanceError.unavailable }
                let store = try SharedAttendance.existingStore(for: source)
                let retained = try store.syncPublicCopy(in: directory, matching: log, route: source,
                                                        firstCheck: firstCheck, protectExisting: protect)
                return CopyCheck(date: .now, legacyRetained: retained)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw AttendanceError.unavailable }
        return try result.get()
    }

    func clockIn() async {
        let now = Date.now
        await change {
            // The host already applies the committed snapshot. Only external
            // intents need a Darwin notification to wake the host.
            let result = try SharedAttendance.store(requireGroup: false).recordClockIn(at: now)
            if result.changed { SharedAttendance.refreshWidgets() }
            return result
        } apply: { changed in
            let time = changed ? WorkTime.date(WorkTime.milliseconds(now)) : nil
            if let time {
                pendingUndo = PendingUndo(time: time, deadline: undoClock.now.advanced(by: .seconds(5)))
            } else if let pendingUndo, pendingUndo.deadline <= undoClock.now {
                self.pendingUndo = nil
            }
            report(time.map { "已打卡 · \(WorkTime.time($0))" } ?? "刚刚已经打卡",
                   feedback: changed ? .success : .warning)
        }
    }

    func add(_ date: Date) async -> Bool {
        await change {
            let result = try SharedAttendance.store(requireGroup: false).add(date)
            SharedAttendance.refreshWidgets()
            return result
        } apply: { _ in
            pendingUndo = nil
            report("已补录 · \(WorkTime.time(date))", feedback: .success)
        }
    }

    func undoClockIn() async {
        guard let pendingUndo, pendingUndo.deadline > undoClock.now else {
            pendingUndo = nil
            report("撤销时间已过", feedback: .warning)
            return
        }
        await remove(pendingUndo.time)
    }

    func expireUndo() async {
        guard let pendingUndo else { return }
        do { try await undoClock.sleep(until: pendingUndo.deadline) }
        catch { return }
        if self.pendingUndo == pendingUndo { self.pendingUndo = nil }
    }

    enum ExportSource: Sendable { case backup, original, privateOriginal }

    func exportBackup(_ source: ExportSource = .backup) async -> Data? {
        guard !working else { return nil }
        working = true
        defer { finishWork() }
        do {
            return try await Task.detached {
                if source != .backup {
                    return try SharedAttendance.originalData(privateSource: source == .privateOriginal)
                }
                return try SharedAttendance.store(requireGroup: false).load().encoded()
            }.value
        } catch {
            if error is SharedAttendance.StorageIssue || SharedAttendance.route != route {
                markUnavailable(migration: error is SharedAttendance.StorageIssue)
            }
            reportFileError(error)
            return nil
        }
    }

    func reportFileError(_ error: Error) {
        guard (error as? CocoaError)?.code != .userCancelled else { return }
        reportFailure(error)
    }

    func remove(_ date: Date) async {
        await change {
            let result = try SharedAttendance.store(requireGroup: false).remove(date)
            if result.changed { SharedAttendance.refreshWidgets() }
            return result
        } apply: { changed in
            pendingUndo = nil
            report(changed ? "已删除打卡" : "这笔打卡已不存在",
                   feedback: changed ? .success : .warning)
        }
    }

    func importBackup(_ url: URL) async {
        await change {
            let store = try SharedAttendance.store(requireGroup: false)
            let result = try Self.readExternal(url) { try store.merge(contentsOf: $0) }
            if result.changed { SharedAttendance.refreshWidgets() }
            return result
        } apply: { changed in
            pendingUndo = nil
            report(changed ? "已合并打卡记录" : "没有需要合并的新记录", feedback: .success)
        }
    }

    private struct ReloadAfterRestoreError: LocalizedError {
        let reason: String
        let migrationFailed: Bool

        var errorDescription: String? {
            "备份已写入，但重新载入未完成。请先在设置中点「重新载入」，无需再次恢复。\(reason)"
        }
    }

    func restoreBackup(from url: URL?) async {
        await change(allowsRecovery: true) {
            let store = try SharedAttendance.store(requireGroup: false, forRecovery: true)
            let result: AttendanceStore.Mutation
            if let url {
                result = try Self.readExternal(url) { try store.restore(contentsOf: $0) }
            } else {
                result = try store.restoreLatest()
            }
            // Refresh only after retrying any migration of the repaired file.
            defer { SharedAttendance.refreshWidgets() }
            do {
                let saved = try SharedAttendance.store(requireGroup: false).load()
                return (result.changed, saved)
            } catch {
                guard result.changed else { throw error }
                throw ReloadAfterRestoreError(reason: error.localizedDescription,
                                              migrationFailed: error is SharedAttendance.StorageIssue)
            }
        } apply: { changed in
            pendingUndo = nil
            migrationFailed = false
            report(changed ? "已恢复打卡记录" : "备份与本机记录相同，未替换", feedback: .success)
        }
    }

    nonisolated private static func readExternal(
        _ url: URL, operation: (URL) throws -> AttendanceStore.Mutation
    ) throws -> AttendanceStore.Mutation {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<AttendanceStore.Mutation, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            result = Result { try operation(coordinatedURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw AttendanceError.invalidBackup }
        return try result.get()
    }

    func checkHolidays(manual: Bool = false) async {
        guard !checkingHolidays else { return }
        holidayCheck = manual ? .manual : .automatic
        defer { holidayCheck = nil }

        if holidaySnapshot == nil {
            holidaySnapshot = await Task.detached { HolidayData.local() }.value
        }
        guard let current = holidaySnapshot else { return }
        let defaults = UserDefaults.standard
        let key = "holidayCalendarLastAttempt"
        let attempted = defaults.object(forKey: key) as? Date
        guard manual || HolidayCalendar.shouldCheck(now: .now, updated: current.updated, attempted: attempted) else { return }

        holidayMessage = nil
        defaults.set(Date.now, forKey: key)
        do {
            let updated = try await HolidayData.refresh(minimumYear: current.lastYear)
            holidaySnapshot = updated
            if manual {
                holidayMessage = updated.days == current.days ? "已检查，节假日安排没有变化。" : "已更新，统计已按新安排重新计算。"
            }
        } catch {
            if Task.isCancelled {
                if let attempted { defaults.set(attempted, forKey: key) }
                else { defaults.removeObject(forKey: key) }
                return
            }
            let reason = error is URLError ? "暂时无法获取有效的节假日数据" : "无法保存节假日缓存"
            holidayMessage = reason + (current.days.isEmpty ? "，暂按星期计算。" : "，继续使用本地安排。")
        }
    }

    @discardableResult
    private func change(
        allowsRecovery: Bool = false,
        _ operation: @escaping @Sendable () throws -> AttendanceStore.Mutation,
        apply: (Bool) -> Void
    ) async -> Bool {
        guard !working else { return false }
        guard loaded || allowsRecovery else {
            error = "记录尚未载入，请先在设置中重新载入。"
            return false
        }
        working = true
        copyTask?.cancel()
        loadGeneration += 1
        defer { finishWork() }
        let current = snapshot
        do {
            let (changed, update) = try await Task.detached {
                let result = try operation()
                return (result.changed, Snapshot.updated(log: result.log, previous: current))
            }.value
            if let update { snapshot = update }
            loaded = true
            route = SharedAttendance.route
            migrationFailed = false
            apply(changed)
            if !reloadPending { refreshEmergencyCopy() }
            return true
        } catch {
            if let failure = error as? ReloadAfterRestoreError {
                markUnavailable(migration: failure.migrationFailed)
            } else if error is SharedAttendance.StorageIssue || SharedAttendance.route != route {
                markUnavailable(migration: error is SharedAttendance.StorageIssue)
            } else if loaded && copyStatus == .checking {
                // This operation invalidated a pending check without committing a new log.
                refreshEmergencyCopy()
            }
            reportFailure(error)
            return false
        }
    }

    private func reportFailure(_ error: Error) {
        self.error = error.localizedDescription
        feedback = .error
        feedbackID += 1
    }

    private func report(_ message: String, feedback: SensoryFeedback) {
        self.feedback = feedback
        notice = message
        noticeID += 1
        feedbackID += 1
        AccessibilityNotification.Announcement(message).post()
    }
}

struct AttendanceDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    let bytes: Data

    init(_ bytes: Data) { self.bytes = bytes }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw AttendanceError.invalidBackup }
        self.bytes = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}
