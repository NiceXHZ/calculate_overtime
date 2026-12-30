import Foundation
import SwiftUI
import UIKit

enum AttendanceStyle {
    static let tint = color(light: 0x20664E, dark: 0xA0DFBB)
    static let ink = color(light: 0x192E28, dark: 0xEDF6EF)
    static let muted = color(light: 0x495F56, dark: 0xBDCDC2)
    static let page = color(light: 0xE8F2ED, dark: 0x101C1C)
    static let pageShadow = color(light: 0xCCDDEB, dark: 0x121D2B)
    static let pageLight = color(light: 0xB7DFCE, dark: 0x24483F)
    static let pearl = color(light: 0xFBFDF9, dark: 0x1B3239)
    static let shadow = color(light: 0x153D32, dark: 0x000000)
    static let rim = color(light: 0xFFFFFF, dark: 0x9CBFC1)
    static let line = color(light: 0xB7CCC0, dark: 0x425C4E)
    static let soft = color(light: 0xDCEDE5, dark: 0x2B443D)
    static let surface = color(light: 0xF3F9F6, dark: 0x233533)
    static let heroTop = color(light: 0xCCE8D9, dark: 0x2B4C42)
    static let heroBottom = color(light: 0xE7F3EF, dark: 0x203539)
    static let controlFill = color(light: 0xA8D5B9, dark: 0x9ACCB0)
    static let controlInk = color(light: 0x173C2C, dark: 0x142F23)
    static let danger = color(light: 0x9C4F49, dark: 0xE2AAA4)
    static let heat = [
        color(light: 0xEDF1ED, dark: 0x25392D), color(light: 0xD5E7DA, dark: 0x36583F),
        color(light: 0xAFD1B9, dark: 0x416B4E), color(light: 0x6AAB87, dark: 0x72A67F),
        color(light: 0x267251, dark: 0xA7DCB3)
    ]
    static let heatDarkInk = Color(uiColor: UIColor(red: 0.07, green: 0.18, blue: 0.13, alpha: 1))
    static let heatDeepInk = color(light: 0xFFFFFF, dark: 0x133022)

    static let edge = LinearGradient(colors: [rim.opacity(0.86), rim.opacity(0.32), line.opacity(0.42)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)

    static func heatFill(_ level: Int) -> LinearGradient {
        let base = heat[level]
        return LinearGradient(colors: [base, base.opacity(0.95)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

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
                LinearGradient(colors: [AttendanceStyle.page, AttendanceStyle.pearl, AttendanceStyle.pageShadow],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                if !reduceTransparency {
                    RadialGradient(colors: [AttendanceStyle.pageLight, AttendanceStyle.pageLight.opacity(0)],
                                   center: .topTrailing, startRadius: 20, endRadius: proxy.size.width * 1.25)
                    RadialGradient(colors: [AttendanceStyle.pageShadow, AttendanceStyle.pageShadow.opacity(0)],
                                   center: .leading, startRadius: 0, endRadius: proxy.size.width * 0.95)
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
                        .offset(x: proxy.size.width * 0.48, y: -proxy.size.width * 0.39)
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        AttendanceBackdrop()
            .opacity(reduceTransparency ? 1 : scheme == .dark ? 0.40 : 0.35)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// Lightweight fills for scrolling rows and controls inside sheets. No per-row blur.
struct AttendancePanel: View {
    let radius: CGFloat
    var editor = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let alpha = editor ? 0.82 : scheme == .dark ? 0.70 : 0.64
        shape.fill(AttendanceStyle.surface.opacity(reduceTransparency ? 1 : alpha))
            .overlay { shape.strokeBorder(AttendanceStyle.edge, lineWidth: 0.75).opacity(0.62) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// The glass persists independently of the changing label, arrows and menu. Keep
// the tint override on this background only, as on the home punch controls.
struct MonthSelectorGlass: UIViewRepresentable {
    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: nil)
        view.tintAdjustmentMode = .normal
        view.cornerConfiguration = .capsule()
        view.effect = UIGlassEffect(style: .regular)
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        #if DEBUG
        if PunchAppearanceProbe.tracing {
            let probe = PunchAppearanceProbe.ProbeView(frame: view.contentView.bounds)
            probe.name = "month-selector"
            probe.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.contentView.addSubview(probe)
        }
        #endif
        return view
    }

    func updateUIView(_ view: UIVisualEffectView, context: Context) {
        // Retain the native effect across tab, report and selection updates.
    }
}

struct AttendanceDivider: View {
    var body: some View {
        let separator = Color(uiColor: .separator)
        Divider().hidden().overlay {
            LinearGradient(colors: [separator.opacity(0), separator, separator, separator, separator.opacity(0)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct AttendanceCard<Content: View>: View {
    let highlighted: Bool
    let horizontalPadding: CGFloat
    let usesMaterial: Bool
    @Environment(\.colorScheme) private var scheme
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
        let dark = scheme == .dark
        let translucent = usesMaterial && !reduceTransparency
        let shadow = AttendanceStyle.shadow.opacity(reduceTransparency ? 0 : dark ? 0.23 : 0.075)
        content
            .padding(.vertical, 16)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    if translucent && !highlighted {
                        shape.fill(.thinMaterial).opacity(dark ? 0.46 : 0.52)
                    }
                    if highlighted {
                        shape.fill(LinearGradient(colors: [AttendanceStyle.heroTop, AttendanceStyle.heroBottom],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                            .opacity(translucent ? (dark ? 0.88 : 0.82) : 1)
                            .overlay(alignment: .bottomTrailing) {
                                if !reduceTransparency {
                                    AttendanceRings()
                                        .frame(width: 180, height: 180)
                                        .offset(x: 46, y: 58)
                                }
                            }
                            .clipShape(shape)
                            .shadow(color: shadow, radius: 13, x: 0, y: 6)
                    } else {
                        // Only the rounded fill casts a shadow, not the blur or the light overlay.
                        shape.fill(AttendanceStyle.surface.opacity(translucent ? (dark ? 0.60 : 0.48) : 1))
                            .shadow(color: shadow, radius: 13, x: 0, y: 6)
                    }
                    if !reduceTransparency {
                        shape.fill(LinearGradient(colors: [AttendanceStyle.rim.opacity(dark ? 0.08 : 0.23), .clear],
                                                  startPoint: .topLeading, endPoint: .center))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(AttendanceStyle.edge).opacity(dark ? 0.48 : 1)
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
