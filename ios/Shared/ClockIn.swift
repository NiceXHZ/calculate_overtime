import AppIntents
import Foundation
import CoreFoundation
import OSLog
import WidgetKit

enum SharedAttendance {
    static let widgetKind = "AttendanceClock"

    private static var groupIdentifier: String? {
        // AltStore 和 SideStore 会将重签后的共享组写入 ALTAppGroups。
        let altGroups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        let configured = Bundle.main.object(forInfoDictionaryKey: "OvertimeAppGroup") as? String
        return StorageRoute.sharedGroup(altGroups: altGroups, configured: configured,
                                        bundleID: Bundle.main.bundleIdentifier) {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
        }
    }

    static let changeName = "com.nicexhz.overtime.recordsChanged"
    private static let groupKey = "attendanceLastSharedGroup"

    static var route: StorageRoute {
        StorageRoute(previousGroup: UserDefaults.standard.string(forKey: groupKey), availableGroup: groupIdentifier)
    }

    static func acceptCurrentContainer() {
        UserDefaults.standard.set(groupIdentifier, forKey: groupKey)
    }

    // Resolve a previously selected store without migration, changing defaults
    // or enabling widgets. A copy check must never mutate the source.
    static func existingStore(for destination: StorageRoute) throws -> AttendanceStore {
        switch destination {
        case .disconnected: throw StorageIssue.disconnected
        case .local: return try privateStore()
        case .shared(let id):
            guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
            else { throw AttendanceError.unavailable }
            return AttendanceStore(directory: root.appendingPathComponent("Attendance", isDirectory: true))
        }
    }

    static func store(requireGroup: Bool, forRecovery: Bool = false) throws -> AttendanceStore {
        // Widgets have their own defaults and can only access their signed group.
        let destination = requireGroup ? StorageRoute(previousGroup: nil, availableGroup: groupIdentifier) : route
        switch destination {
        case .disconnected:
            throw StorageIssue.disconnected
        case .local:
            guard !requireGroup else { throw AttendanceError.unavailable }
            return try privateStore()
        case .shared(let id):
            let shared = try existingStore(for: destination)
            if requireGroup {
                guard shared.widgetEnabled(for: id) else { throw AttendanceError.unavailable }
                return shared
            }
            let local = try privateStore()
            if forRecovery { return try local.recoveryTarget(shared: shared) }
            do { try local.migrateRecords(into: shared) }
            catch { throw StorageIssue.migration(error.localizedDescription) }
            UserDefaults.standard.set(id, forKey: groupKey)
            if (try? shared.enableWidget(for: id)) == true { refreshWidgets() }
            return shared
        }
    }

    enum StorageIssue: LocalizedError {
        case disconnected, migration(String)

        var errorDescription: String? {
            switch self {
            case .disconnected: "原共享容器不可用，已暂停写入。请检查签名或在设置中选择当前存储。"
            case .migration(let reason): "迁移未完成，原记录仍保留。请检查备份与存储空间后重试。\(reason)"
            }
        }
    }

    static func originalData(privateSource: Bool) throws -> Data {
        try existingStore(for: privateSource ? .local : route).rawData()
    }

    private static func privateStore() throws -> AttendanceStore {
        let local = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true)
        return AttendanceStore(directory: local.appendingPathComponent("Attendance", isDirectory: true))
    }

    static func clockIn(at time: Date, requireGroup: Bool) throws -> AttendanceStore.Mutation {
        let result = try store(requireGroup: requireGroup).recordClockIn(at: time)
        if result.changed { didChange() }
        return result
    }

    static func didChange() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(rawValue: changeName as CFString),
                                             nil, nil, true)
        refreshWidgets()
    }

    static func refreshWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
}

struct WidgetClockInIntent: AppIntent {
    static let title: LocalizedStringResource = "记录打卡"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        do {
            let outcome = try SharedAttendance.store(requireGroup: true).recordFromWidget(at: .now)
            switch outcome {
            case .recorded: SharedAttendance.didChange()
            case .duplicate: SharedAttendance.refreshWidgets()
            case .failed: throw CocoaError(.fileWriteUnknown)
            }
        } catch {
            SharedAttendance.refreshWidgets()
            Logger(subsystem: "com.nicexhz.overtime", category: "Widget")
                .error("Could not persist widget result: \(error.localizedDescription, privacy: .private)")
            throw error
        }
        return .result()
    }
}
