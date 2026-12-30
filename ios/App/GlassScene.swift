import SwiftUI
import UIKit

// Keep the animation clock on the decorative layer, outside the lists and reports.
struct Aurora: View {
    let phase: Double
    var body: some View {
        let x = Float(0.5 + 0.22 * sin(phase))
        let y = Float(0.48 + 0.19 * cos(phase * 0.73))
        let points: [SIMD2<Float>] = [
            [0, 0], [x, 0], [1, 0], [0, y], [x, y], [1, 1-y], [0, 1], [1-x, 1], [1, 1]
        ]
        MeshGradient(width: 3, height: 3, points: points, colors: [
            AttendanceStyle.pageShadow, AttendanceStyle.page, AttendanceStyle.pageLight,
            AttendanceStyle.pageLight, AttendanceStyle.page, AttendanceStyle.mist,
            AttendanceStyle.page, AttendanceStyle.pageShadow, AttendanceStyle.pageLight
        ])
    }
}

private struct ScrollLight: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = 0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Int.self) { geometry in
                let offset = geometry.contentOffset.y + geometry.contentInsets.top
                return reduceMotion ? 0 : Int(min(48, max(-12, offset / 8)))
            } action: { _, next in drift = next }
            .background { AttendanceBackdrop(drift: CGFloat(drift)) }
    }
}

extension View {
    func scrollLight() -> some View { modifier(ScrollLight()) }
}

// UIKit applies the highlight displacement without publishing sensor samples to SwiftUI.
struct TiltLight: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        let layer = CAGradientLayer()
        layer.type = .radial
        layer.startPoint = CGPoint(x: 0.5, y: 0.5)
        layer.endPoint = CGPoint(x: 1, y: 1)
        layer.colors = [UIColor.white.withAlphaComponent(0.32).cgColor, UIColor.clear.cgColor]
        layer.frame = CGRect(x: -50, y: -75, width: 260, height: 160)
        view.layer.addSublayer(layer)
        let effects = [
            UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis),
            UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        ]
        for effect in effects {
            effect.minimumRelativeValue = -22
            effect.maximumRelativeValue = 22
            view.addMotionEffect(effect)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct DayDial: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    var pulse = false

    private func light(_ period: PunchPeriod) -> Color {
        switch period {
        case .overnight: return .indigo
        case .morning: return .mint
        case .noon: return .orange
        case .afternoon: return .teal
        case .evening: return .cyan
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion || phase != .active ? 60 : 1)) { frame in
            let dial = PresentationMath.dial(at: frame.date)
            let hue = light(dial.period)
            Canvas { context, size in
                let radius = min(size.width, size.height) / 2
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.scaleBy(x: radius / 60, y: radius / 60)
                let face = Path(ellipseIn: CGRect(x: -57, y: -57, width: 114, height: 114))
                context.fill(face, with: .linearGradient(Gradient(colors: [hue.opacity(0.35), .white.opacity(0.05)]),
                                                        startPoint: CGPoint(x: 40, y: -40), endPoint: CGPoint(x: -35, y: 35)))
                context.stroke(face, with: .color(AttendanceStyle.rim.opacity(0.75)), lineWidth: 1.6)
                for index in 0..<60 {
                    let major = index.isMultiple(of: 5)
                    var tick = context
                    tick.rotate(by: .degrees(Double(index) * 6))
                    let rect = CGRect(x: -0.8, y: -52, width: major ? 2 : 1, height: major ? 6 : 2)
                    tick.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(AttendanceStyle.tint.opacity(major ? 0.78 : 0.38)))
                }
                for (angle, length) in [(dial.hour, CGFloat(24)), (dial.minute, CGFloat(38))] {
                    var hand = context
                    hand.rotate(by: .degrees(angle))
                    hand.fill(Path(roundedRect: CGRect(x: -1.8, y: -length, width: 3.6, height: length + 4), cornerRadius: 2),
                              with: .color(AttendanceStyle.tint))
                }
                context.fill(Path(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8)), with: .color(AttendanceStyle.tint))
            }
            .background(Circle().fill(hue.opacity(0.18)).blur(radius: 14))
            .scaleEffect(pulse && !reduceMotion ? 1.08 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.4), value: pulse)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct PunchLight: ViewModifier {
    let success: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var origin: CGPoint?
    @State private var shining = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                origin = tap.location
                shining = true
            })
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        let point = origin ?? CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        Circle().fill(RadialGradient(colors: [.white.opacity(0.56), .clear],
                                                    center: .center, startRadius: 0, endRadius: 52))
                            .frame(width: 104, height: 104).position(point)
                            .opacity(shining ? 1 : 0)
                        Circle().stroke(.white.opacity(0.68), lineWidth: 2)
                            .frame(width: 32, height: 32)
                            .scaleEffect(success ? 14 : 0).opacity(success ? 0 : 1).position(point)
                            .animation(success ? .easeOut(duration: 0.58) : nil, value: success)
                    }
                    .clipShape(Capsule())
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .task(id: shining) {
                guard shining else { return }
                do { try await Task.sleep(for: .milliseconds(65)) } catch { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.34)) { shining = false }
            }
    }
}

extension EnvironmentValues {
    @Entry var attendanceNamespace: Namespace.ID? = nil
}

extension View {
    @ViewBuilder
    func zoomSource(_ id: String) -> some View {
        modifier(ZoomSource(id: id))
    }
}

private struct ZoomSource: ViewModifier {
    @Environment(\.attendanceNamespace) private var namespace
    let id: String
    @ViewBuilder func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
}

struct SettingsLabel: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 11) {
            configuration.icon
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.13).gradient, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(AttendanceStyle.rim.opacity(0.55)) }
            configuration.title
        }
    }
}

struct AppBadge: View {
    private var icon: UIImage? {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        let names = primary?["CFBundleIconFiles"] as? [String]
        guard let name = names?.last else { return nil }
        return UIImage(named: name)
    }

    var body: some View {
        Group {
            if let icon { Image(uiImage: icon).resizable() }
            else { DayDial().background(AttendanceStyle.heroTop) }
        }
        .frame(width: 50, height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: AttendanceStyle.tint.opacity(0.18), radius: 6, y: 4)
        .accessibilityHidden(true)
    }
}
