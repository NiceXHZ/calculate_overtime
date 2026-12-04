import AppIntents
import Foundation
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
            return AttendanceStore(directory: groupDirectory.appendingPathComponent("Attendance", isDirectory: true))
        }
        guard !requireGroup else { throw AttendanceError.unavailable }
        let local = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true)
        return AttendanceStore(directory: local.appendingPathComponent("Attendance", isDirectory: true))
    }

    static func clockIn(at time: Date, requireGroup: Bool) throws -> Bool {
        let didClockIn = try store(requireGroup: requireGroup).clockIn(at: time)
        if didClockIn { refreshWidgets() }
        return didClockIn
    }

    private static var widgetPreferences: UserDefaults? {
        groupIdentifier.flatMap { UserDefaults(suiteName: $0) }
    }

    static func widgetStatus(at time: Date) -> String? {
        guard let status = widgetPreferences?.dictionary(forKey: "widgetClockStatus"),
              let expiry = status["expiry"] as? Date, expiry > time else { return nil }
        return status["message"] as? String
    }

    static func setWidgetStatus(_ message: String?) {
        if let message {
            widgetPreferences?.set(["message": message, "expiry": Date.now.addingTimeInterval(30)],
                                   forKey: "widgetClockStatus")
        } else {
            widgetPreferences?.removeObject(forKey: "widgetClockStatus")
        }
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
            return .result(dialog: "已打卡，\(WorkTime.time(now))。")
        }
        return .result(dialog: "刚刚已经打卡。")
    }
}

struct WidgetClockInIntent: AppIntent {
    static let title: LocalizedStringResource = "记录打卡"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        do {
            let store = try SharedAttendance.store(requireGroup: true)
            let didClockIn = try store.clockIn()
            SharedAttendance.setWidgetStatus(didClockIn ? nil : "刚刚已经打卡")
        } catch {
            SharedAttendance.setWidgetStatus("保存失败，请重试")
        }
        SharedAttendance.refreshWidgets()
        return .result()
    }
}
