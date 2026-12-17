import Foundation
import SwiftUI

extension Font {
    static func attendanceNumber(_ style: TextStyle, weight: Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight).monospacedDigit()
    }
}

extension Locale {
    static let attendanceClock = Locale(identifier: "zh-Hans-CN-u-hc-h12")
}
