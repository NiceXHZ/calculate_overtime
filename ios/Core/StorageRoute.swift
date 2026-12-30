import Foundation

enum StorageRoute: Equatable, Sendable {
    case local, shared(String), disconnected

    static func sharedGroup(altGroups: [String], configured: String?, bundleID: String?,
                            isAccessible: (String) -> Bool) -> String? {
        // The two profiles may list their groups in different orders.
        // Prefer this app's signed group and never fall through to an unrelated
        // group when the signer explicitly identified an Overtime group.
        var candidates = altGroups.filter { $0.hasPrefix("group.") && $0 != "group." }.sorted()
        if let configured {
            let signed = candidates.filter { $0.hasPrefix(configured + ".") }
            if !signed.isEmpty || candidates.contains(configured) { candidates = signed }
            candidates.append(configured)
        }
        // iLoader signs the host as <bundle>.<team> and the extension as
        // <bundle>.<team>.widget. Both use the signed host's group.
        if let bundleID {
            let suffix = ".widget"
            let host = bundleID.hasSuffix(suffix) ? String(bundleID.dropLast(suffix.count)) : bundleID
            let derived = "group." + host
            if !host.isEmpty, !candidates.contains(derived) { candidates.append(derived) }
        }
        return candidates.first(where: isAccessible)
    }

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
