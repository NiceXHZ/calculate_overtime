import SwiftUI
import UIKit

enum AttendanceStyle {
    static let tint = color(light: 0x236C52, dark: 0xA0DFBB)
    static let ink = color(light: 0x192E28, dark: 0xEDF6EF)
    static let muted = color(light: 0x52685F, dark: 0xBDCDC2)
    static let page = color(light: 0xF3F5F4, dark: 0x111B18)
    static let rim = color(light: 0xFFFFFF, dark: 0x7AA58A)
    static let line = color(light: 0xC6D7CB, dark: 0x385347)
    static let soft = color(light: 0xE1EEE6, dark: 0x294737)
    static let surface = color(light: 0xFFFFFF, dark: 0x1D2C25)
    static let heroTop = color(light: 0xD8ECDB, dark: 0x2C4E35)
    static let heroBottom = color(light: 0xEEF7EC, dark: 0x1C3427)
    static let strong = color(light: 0x226A4D, dark: 0xA0DFBB)
    static let onStrong = color(light: 0xFFFFFF, dark: 0x133022)
    static let heat = [
        color(light: 0xEDF1ED, dark: 0x25392D), color(light: 0xD5E7DA, dark: 0x36583F),
        color(light: 0xAFD1B9, dark: 0x4B7855), color(light: 0x6AAB87, dark: 0x72A67F),
        color(light: 0x267251, dark: 0xA7DCB3)
    ]
    static let heatDarkInk = Color(uiColor: UIColor(red: 0.07, green: 0.18, blue: 0.13, alpha: 1))
    static let heatDeepInk = color(light: 0xFFFFFF, dark: 0x133022)

    private static func color(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

struct AttendanceBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                AttendanceStyle.page
                if !reduceTransparency {
                    RadialGradient(colors: [AttendanceStyle.heroTop, .clear], center: .topTrailing,
                                   startRadius: 8, endRadius: proxy.size.width)
                    RadialGradient(colors: [Color.indigo.opacity(0.09), .clear], center: .leading,
                                   startRadius: 0, endRadius: proxy.size.width * 0.85)
                }
            }
            .overlay(alignment: .topTrailing) {
                if !reduceTransparency {
                    Circle()
                        .strokeBorder(AttendanceStyle.rim.opacity(0.24), lineWidth: 28)
                        .frame(width: proxy.size.width * 1.35, height: proxy.size.width * 1.35)
                        .offset(x: proxy.size.width * 0.46, y: -proxy.size.width * 0.42)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct AttendanceCard<Content: View>: View {
    let highlighted: Bool
    let horizontalPadding: CGFloat
    let usesMaterial: Bool
    let content: Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(highlighted: Bool = false, horizontalPadding: CGFloat = 16, usesMaterial: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.highlighted = highlighted
        self.horizontalPadding = horizontalPadding
        self.usesMaterial = usesMaterial
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 25, style: .continuous)
        content
            .padding(.vertical, 16)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    if highlighted {
                        shape.fill(LinearGradient(colors: [AttendanceStyle.heroTop, AttendanceStyle.heroBottom],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(alignment: .bottomTrailing) {
                                if !reduceTransparency {
                                    AttendanceRings()
                                        .frame(width: 180, height: 180)
                                        .offset(x: 46, y: 58)
                                }
                            }
                            .clipShape(shape)
                    } else {
                        shape.fill(AttendanceStyle.surface.opacity(reduceTransparency || !usesMaterial ? 1 : 0.73))
                        if !reduceTransparency && usesMaterial { shape.fill(.ultraThinMaterial).opacity(0.28) }
                    }
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [AttendanceStyle.rim.opacity(0.72), AttendanceStyle.line.opacity(0.72)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    .allowsHitTesting(false)
            }
            .shadow(color: AttendanceStyle.ink.opacity(reduceTransparency || !usesMaterial ? 0 : 0.07), radius: 16, x: 0, y: 8)
    }
}

private struct AttendanceRings: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(AttendanceStyle.tint.opacity(0.13), lineWidth: 20)
            Circle().strokeBorder(AttendanceStyle.rim.opacity(0.42), lineWidth: 12).padding(27)
            Circle().fill(AttendanceStyle.tint.opacity(0.06)).padding(47)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct AttendanceHeading: View {
    let title: String
    var accent: String? = nil
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    Text(title).foregroundStyle(AttendanceStyle.ink)
                    if let accent { Text(accent).foregroundStyle(AttendanceStyle.tint) }
                }
                Text(title + (accent ?? ""))
                    .foregroundStyle(AttendanceStyle.ink)
            }
            .font(.largeTitle.weight(.bold))
            .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail).font(.subheadline).foregroundStyle(AttendanceStyle.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }
}

struct AttendanceIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(AttendanceStyle.tint)
            .frame(width: 32, height: 32)
            .background(AttendanceStyle.soft, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

extension View {
    func attendancePage() -> some View {
        frame(maxWidth: 630)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
    }
}

func attendanceDate(_ date: Date, template: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_Hans_CN")
    formatter.calendar = WorkTime.calendar
    formatter.timeZone = WorkTime.zone
    formatter.setLocalizedDateFormatFromTemplate(template)
    return formatter.string(from: date)
}
