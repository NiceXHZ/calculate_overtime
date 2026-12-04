import AppIntents
import Foundation
import OSLog
import WidgetKit

enum SharedAttendance {
    static let widgetKind = "AttendanceClock"

    private static var groupIdentifier: String? {
        // AltStore writes the provisioned identifiers after re-signing the IPA.
        let altGroups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        let configured = Bundle.main.object(forInfoDictionaryKey: "OvertimeAppGroup") as? String
        let candidates = altGroups + [configured].compactMap { $0 }
        return candidates.first {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
        }
    }

    static func store(requireGroup: Bool) throws -> AttendanceStore {
        if let groupIdentifier,
           let groupDirectory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier) {
            let shared = AttendanceStore(directory: groupDirectory.appendingPathComponent("Attendance", isDirectory: true))
            if !requireGroup { try privateStore().migrateRecords(into: shared) }
            return shared
        }
        guard !requireGroup else { throw AttendanceError.unavailable }
        return try privateStore()
    }

    private static func privateStore() throws -> AttendanceStore {
        let local = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true)
        return AttendanceStore(directory: local.appendingPathComponent("Attendance", isDirectory: true))
    }

    static func clockIn(at time: Date, requireGroup: Bool) throws -> Bool {
        let didClockIn = try store(requireGroup: requireGroup).clockIn(at: time)
        if didClockIn { refreshWidgets() }
        return didClockIn
    }

    static func refreshWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
}

struct RecordClockInIntent: AppIntent {
    static let title: LocalizedStringResource = "记录打卡"
    static let description: IntentDescription? = IntentDescription("按北京时间记下当前打卡时间。")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date.now
        if try SharedAttendance.clockIn(at: now, requireGroup: false) {
            let recordedTime = WorkTime.date(WorkTime.milliseconds(now))
            return .result(dialog: "已打卡，\(WorkTime.time(recordedTime))。")
        }
        return .result(dialog: "刚刚已经打卡。")
    }
}

struct WidgetClockInIntent: AppIntent {
    static let title: LocalizedStringResource = "记录打卡"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        do {
            try SharedAttendance.store(requireGroup: true).recordFromWidget(at: .now)
        } catch {
            Logger(subsystem: "com.nicexhz.overtime", category: "Widget")
                .error("Could not persist widget result: \(error.localizedDescription, privacy: .private)")
        }
        // WidgetKit refreshes this widget after the intent completes.
        SharedAttendance.refreshWidgets()
        return .result()
    }
}
