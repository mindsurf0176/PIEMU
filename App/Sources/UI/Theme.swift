import SwiftUI
import UIKit

/// PIEMU minimal design tokens: calm neutral surfaces, crisp hierarchy, zero decorative clutter.
enum Theme {
    private static func dynamic(_ light: UInt32, _ dark: UInt32,
                                lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor {
            $0.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    static let background = dynamic(0xF5F6F8, 0x0B0C0E)
    static let surface = dynamic(0xFFFFFF, 0x16171B)
    static let surfaceElevated = dynamic(0xFFFFFF, 0x1C1E24)
    static let raised = dynamic(0xECEEF2, 0x22242B)
    static let separator = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)
    static let hairline = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.09)

    static let accent = dynamic(0x007AFF, 0x0A84FF)
    static let onAccent = Color.white
    static let actionFill = accent

    static let led = dynamic(0xD97706, 0xF59E0B)
    static let pro = led
    static let positive = dynamic(0x16A34A, 0x30D158)
    static let danger = dynamic(0xDC2626, 0xFF453A)
    static let secondaryText = dynamic(0x6B7280, 0x9CA3AF)
    static let tertiaryText = dynamic(0x9CA3AF, 0x6B7280)

    static let cardRadius: CGFloat = 16
    static let tileRadius: CGFloat = 14
    static let buttonRadius: CGFloat = 12
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

@MainActor
enum Haptics {
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 48
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.actionFill, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.84 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 48
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct TactileCardButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.975
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct IconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
    }
}

struct StatusLight: View {
    var color: Color = Theme.positive
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }
}

extension View {
    func pageBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    func themedList() -> some View {
        scrollContentBackground(.hidden).background(Theme.background.ignoresSafeArea())
    }

    func cleanSurface(radius: CGFloat = Theme.cardRadius, highlighted: Bool = false, tint: Color = Theme.accent) -> some View {
        self
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(highlighted ? tint : Theme.hairline, lineWidth: highlighted ? 1.5 : 0.6)
            }
    }
}

struct ThemedForm<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Form { Group { content }.listRowBackground(Theme.surface) }
            .tint(Theme.accent)
            .themedList()
    }
}
