import SwiftUI
import UIKit

/// PIEMU modern minimal tokens: monochrome ink-on-paper architecture (OLED obsidian in dark mode),
/// restrained hairline surfaces, high-contrast primary actions, and semantic-only status accents.
enum Theme {
    private static func dynamic(_ light: UInt32, _ dark: UInt32,
                                lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor {
            $0.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    // Neutral surfaces
    static let background = dynamic(0xF6F6F5, 0x09090B)
    static let surface = dynamic(0xFFFFFF, 0x141417)
    static let surfaceElevated = dynamic(0xFFFFFF, 0x1C1C21)
    static let raised = dynamic(0xEBEBEA, 0x202026)
    static let separator = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.09)
    static let hairline = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.10)

    // Monochrome primary ink + inverted action fill
    static let ink = dynamic(0x111113, 0xF5F5F7)
    static let onInk = dynamic(0xFFFFFF, 0x09090B)
    static let accent = ink
    static let onAccent = onInk
    static let actionFill = ink

    // Restrained semantic accents (only for active telemetry, Pro, positive, danger)
    static let signal = dynamic(0x2563EB, 0x60A5FA)
    static let led = dynamic(0xD97706, 0xF59E0B)
    static let pro = led
    static let positive = dynamic(0x16A34A, 0x34D399)
    static let danger = dynamic(0xDC2626, 0xF87171)

    static let secondaryText = dynamic(0x6E6E73, 0x98989F)
    static let tertiaryText = dynamic(0x9A9AA0, 0x63636A)

    static let cardRadius: CGFloat = 18
    static let tileRadius: CGFloat = 16
    static let buttonRadius: CGFloat = 14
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
    var height: CGFloat = 50
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.actionFill, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.84 : 1)
            .scaleEffect(configuration.isPressed ? 0.982 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 48
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.6)
            }
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed ? 0.982 : 1)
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
    var color: Color = Theme.ink
    var size: CGFloat = 32
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.44, weight: .medium))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

struct StatusLight: View {
    var color: Color = Theme.positive
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6.5, height: 6.5)
    }
}

extension View {
    func pageBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    func themedList() -> some View {
        scrollContentBackground(.hidden).background(Theme.background.ignoresSafeArea())
    }

    func cleanSurface(radius: CGFloat = Theme.cardRadius, highlighted: Bool = false, tint: Color = Theme.ink) -> some View {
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
            .tint(Theme.ink)
            .themedList()
    }
}
