import AppIntents
import Foundation

struct RecordClockInIntent: AppIntent {
    static let title: LocalizedStringResource = "记录打卡"
    static let description: IntentDescription? = IntentDescription("按北京时间记下当前打卡时间。")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date.now
        if try SharedAttendance.clockIn(at: now, requireGroup: false).changed {
            let recordedTime = WorkTime.date(WorkTime.milliseconds(now))
            return .result(dialog: "已打卡，\(WorkTime.time(recordedTime))。")
        }
        return .result(dialog: "刚刚已经打卡。")
    }
}

struct AttendanceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordClockInIntent(),
            phrases: ["用\(.applicationName)记录打卡"],
            shortTitle: "记录打卡",
            systemImageName: "clock.badge.checkmark"
        )
    }
}
