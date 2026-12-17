import Foundation

enum StorageRoute: Equatable, Sendable {
    case local, shared(String), disconnected

    init(previousGroup: String?, availableGroup: String?) {
        if let previousGroup, previousGroup != availableGroup {
            self = .disconnected
        } else if let availableGroup {
            self = .shared(availableGroup)
        } else {
            self = .local
        }
    }
}

extension AttendanceStore {
    private var widgetGroupFile: URL { directory.appendingPathComponent("widget-group") }

    func widgetEnabled(for group: String) -> Bool {
        (try? Data(contentsOf: widgetGroupFile)) == Data(group.utf8)
    }

    func enableWidget(for group: String) throws -> Bool {
        guard !widgetEnabled(for: group) else { return false }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(group.utf8).write(to: widgetGroupFile, options: .atomic)
        return true
    }
}
