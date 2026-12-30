import SwiftUI
import UIKit

struct SettingsGroup<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        AttendanceCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    SettingsIcon(symbol: symbol).equatable()
                    Text(title).font(.headline).foregroundStyle(AttendanceStyle.ink)
                }
                .accessibilityAddTraits(.isHeader)
                content
            }
        }
    }
}

struct SettingsIcon: View, Equatable {
    let symbol: String
    @Environment(\.accessibilityReduceTransparency) private var opaque

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.symbol == rhs.symbol }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(AttendanceStyle.tint)
            .frame(width: 34, height: 34)
            .background(AttendanceStyle.tint.opacity(0.14).gradient, in: shape)
            .background {
                if !opaque { shape.fill(.thinMaterial) }
            }
            .overlay { shape.strokeBorder(AttendanceStyle.edge) }
            .accessibilityHidden(true)
    }
}

struct SettingsAppIcon: View {
    private static let image: UIImage? = {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        let files = primary?["CFBundleIconFiles"] as? [String]
        return UIImage(named: files?.last ?? "AppIcon60x60")
    }()

    var body: some View {
        Group {
            if let image = Self.image {
                Image(uiImage: image).resizable()
            } else {
                Image(systemName: "clock.badge.checkmark")
                    .font(.title)
                    .foregroundStyle(AttendanceStyle.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AttendanceStyle.soft)
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: AttendanceStyle.shadow.opacity(0.16), radius: 5, y: 3)
        .accessibilityHidden(true)
    }
}
