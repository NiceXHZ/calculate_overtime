import SwiftUI

private struct AttendanceHapticFeedback<Value: Equatable>: ViewModifier {
    @AppStorage("attendanceHaptics") private var enabled = true
    let trigger: Value
    let feedback: (Value, Value) -> SensoryFeedback?

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: trigger) { old, new in
            enabled ? feedback(old, new) : nil
        }
    }
}

extension View {
    func attendanceFeedback<Value: Equatable>(
        trigger: Value, _ feedback: @escaping (Value, Value) -> SensoryFeedback?
    ) -> some View {
        modifier(AttendanceHapticFeedback(trigger: trigger, feedback: feedback))
    }

    func attendanceFeedback<Value: Equatable>(_ feedback: SensoryFeedback, trigger: Value) -> some View {
        attendanceFeedback(trigger: trigger) { _, _ in feedback }
    }
}
