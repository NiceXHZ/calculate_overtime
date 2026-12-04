import AppIntents

struct AttendanceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordClockInIntent(),
            phrases: ["用\(\.applicationName)记录打卡"],
            shortTitle: "记录打卡",
            systemImageName: "clock.badge.checkmark"
        )
    }
}
