#if DEBUG
import SwiftUI
import UIKit
import OSLog

// A non-interactive sibling of the glass control. It samples the local environment,
// not private UIKit subviews or the pixels rendered by the compositor.
struct PunchAppearanceProbe: UIViewRepresentable {
    static let tracing = ProcessInfo.processInfo.arguments.contains("-TracePunchAppearance")
    private static let log = Logger(subsystem: "com.nicexhz.overtime", category: "PunchAppearance")

    static func trace(_ event: String) {
        if tracing { log.info("\(event, privacy: .public)") }
    }

    let name: String
    let working: Bool

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.name = name
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.enabled = context.environment.isEnabled
        view.working = working
        view.sample("update")
    }

    final class ProbeView: UIView {
        var name = ""
        var enabled = true
        var working = false
        private var last = ""

        override func didMoveToWindow() {
            super.didMoveToWindow()
            sample("window")
        }

        override func tintColorDidChange() {
            super.tintColorDidChange()
            sample("tint")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            sample("layout")
        }

        func sample(_ event: String) {
            guard !name.isEmpty else { return }
            let state = "attached=\(window != nil) dimmed=\(tintAdjustmentMode == .dimmed) enabled=\(enabled) working=\(working) size=\(bounds.size)"
            guard state != last else { return }
            last = state
            let line = "\(name) #\(ObjectIdentifier(self).hashValue) \(event) \(state)"
            PunchAppearanceProbe.trace(line)
        }
    }
}
#endif
