import Foundation
import SwiftUI
import UIKit

enum AttendanceStyle {
    static let tint = color(light: 0x19745A, dark: 0x65E3B4)
    static let ink = color(light: 0x172D26, dark: 0xE8F7F0)
    static let muted = color(light: 0x455F58, dark: 0xB1CEC4)
    static let page = color(light: 0xEFF8F5, dark: 0x071310)
    static let pageShadow = color(light: 0xE3F1F5, dark: 0x0B2024)
    static let pageLight = color(light: 0xB2E5D6, dark: 0x17544A)
    static let mist = color(light: 0xB6DDEB, dark: 0x12415B)
    static let rim = color(light: 0xFFFFFF, dark: 0x8FB39C)
    static let line = color(light: 0xB7CCC0, dark: 0x425C4E)
    static let soft = color(light: 0xDAE9DF, dark: 0x2B493A)
    static let surface = color(light: 0xF7FCFA, dark: 0x132D2A)
    static let heroTop = color(light: 0xC0EBDD, dark: 0x174D42)
    static let heroBottom = color(light: 0xE5F6F4, dark: 0x0D292E)
    static let controlFill = color(light: 0x72DBB8, dark: 0x65E3B4)
    static let controlInk = color(light: 0x173C2C, dark: 0x142F23)
    static let danger = color(light: 0x9C4F49, dark: 0xE2AAA4)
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    var drift: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            Group {
                if reduceTransparency {
                    AttendanceStyle.page
                } else if reduceMotion || scene != .active {
                    Aurora(phase: 0)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 20)) { tick in
                        Aurora(phase: tick.date.timeIntervalSinceReferenceDate / 7)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if !reduceTransparency {
                    let width = proxy.size.width * 1.35
                    Circle()
                        .strokeBorder(
                            LinearGradient(colors: [AttendanceStyle.rim.opacity(0.55), AttendanceStyle.rim.opacity(0.08)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 27
                        )
                        .frame(width: width, height: width)
                        .offset(x: proxy.size.width * 0.48, y: -proxy.size.width * 0.39 - drift)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// 弹层内的半透明装饰层。保留主页面的大圆环、渐变和实时渲染，
/// 同时让系统 sheet 的 Liquid Glass 材质透出来。
struct SheetBackdrop: View {
    var body: some View {
        AttendanceBackdrop()
            .opacity(0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct AttendanceCard<Content: View>: View {
    let highlighted: Bool
    let horizontalPadding: CGFloat
    let usesMaterial: Bool
    let content: Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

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
                    if !reduceTransparency {
                        shape.fill(AttendanceStyle.surface)
                            .shadow(color: Color.black.opacity(scheme == .dark ? 0.42 : 0.13), radius: 18, x: 0, y: 9)
                            .opacity(usesMaterial ? 0.30 : 0.22)
                    }
                    if highlighted {
                        shape.fill(LinearGradient(colors: [AttendanceStyle.heroTop, AttendanceStyle.heroBottom],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                            .opacity(reduceTransparency || !usesMaterial ? 1 : 0.80)
                            .overlay {
                                if usesMaterial && !reduceMotion && !reduceTransparency { TiltLight().allowsHitTesting(false) }
                            }
                            .overlay(alignment: .bottomTrailing) {
                                if !reduceTransparency {
                                    AttendanceRings()
                                        .frame(width: 180, height: 180)
                                        .offset(x: 46, y: 58)
                                }
                            }
                            .clipShape(shape)
                    } else {
                        if usesMaterial && !reduceTransparency { shape.fill(.thinMaterial).opacity(0.62) }
                        shape.fill(AttendanceStyle.surface.opacity(reduceTransparency ? 1 : usesMaterial ? 0.43 : 0.86))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [AttendanceStyle.rim.opacity(0.9), AttendanceStyle.line.opacity(0.24), AttendanceStyle.rim.opacity(scheme == .dark ? 0.34 : 0.75)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    .allowsHitTesting(false)
            }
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
    var kicker: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let kicker {
                AttendanceKicker(text: kicker)
                    .padding(.bottom, 2)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    Text(title).foregroundStyle(AttendanceStyle.ink)
                    if let accent { Text(accent).foregroundStyle(AttendanceStyle.tint) }
                }
                Text(title + (accent ?? ""))
                    .foregroundStyle(AttendanceStyle.ink)
            }
            .font(.system(.largeTitle, design: .serif, weight: .bold))
            .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail).font(.subheadline).foregroundStyle(AttendanceStyle.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }
}

struct AttendanceKicker: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(AttendanceStyle.tint)
                .frame(width: 5, height: 5)
            Text(text)
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .tracking(1.5)
        }
        .foregroundStyle(AttendanceStyle.tint)
        .accessibilityHidden(true)
    }
}

struct AttendanceIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(AttendanceStyle.tint)
            .frame(width: 32, height: 32)
            .background(AttendanceStyle.soft.gradient, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(AttendanceStyle.rim.opacity(0.5)) }
            .accessibilityHidden(true)
    }
}

extension View {
    func attendancePage(expanded: Bool = false) -> some View {
        frame(maxWidth: expanded ? 880 : 630)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
    }
}

private final class AttendanceDateFormatterCache: @unchecked Sendable {
    private let lock = NSLock()
    private var formatters: [String: DateFormatter] = [:]

    func string(from date: Date, template: String) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let formatter = formatters[template] {
            return formatter.string(from: date)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.calendar = WorkTime.calendar
        formatter.timeZone = WorkTime.zone
        formatter.setLocalizedDateFormatFromTemplate(template)
        formatters[template] = formatter
        return formatter.string(from: date)
    }
}

private let attendanceDateFormatterCache = AttendanceDateFormatterCache()

func attendanceDate(_ date: Date, template: String) -> String {
    attendanceDateFormatterCache.string(from: date, template: template)
}
