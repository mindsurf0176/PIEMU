import SwiftUI
import UIKit

/// PIEMU 2.0 Spatial Handheld tokens: obsidian/alabaster canvas with subtle top light,
/// hairline glass surfaces, electric cobalt action accent, and warm amber hardware LED.
enum Theme {
    private static func dynamic(_ light: UInt32, _ dark: UInt32,
                                lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor {
            $0.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    static let background = dynamic(0xF3F5F9, 0x090B10)
    static let surface = dynamic(0xFFFFFF, 0x131720)
    static let surfaceElevated = dynamic(0xFFFFFF, 0x191F2C)
    static let raised = dynamic(0xE9EDF5, 0x1E2534)
    static let separator = dynamic(0x0F172A, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.09)
    static let hairline = dynamic(0x0F172A, 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.10)
    static let specular = dynamic(0xFFFFFF, 0xFFFFFF, lightAlpha: 0.85, darkAlpha: 0.14)

    static let accent = dynamic(0x1D5FF2, 0x4E8BFF)
    static let onAccent = Color.white
    static let actionFill = dynamic(0x1652D8, 0x2E6BFF)
    static let actionFillTop = dynamic(0x2D70FA, 0x4D8BFF)

    static let led = dynamic(0xF59E0B, 0xFBBF24)
    static let pro = led
    static let positive = dynamic(0x16A34A, 0x22C55E)
    static let danger = dynamic(0xDC2626, 0xF87171)
    static let secondaryText = dynamic(0x526075, 0x95A3BA)
    static let tertiaryText = dynamic(0x7B889E, 0x66748B)

    static let hingeTop = dynamic(0xCBD5E4, 0x303B4E)
    static let hingeBottom = dynamic(0xA6B3C7, 0x18202D)
    static let knuckleTop = dynamic(0xF4F6FA, 0x667792)
    static let knuckleBottom = dynamic(0xBBC8DA, 0x415069)

    static let cardRadius: CGFloat = 24
    static let tileRadius: CGFloat = 16
    static let buttonRadius: CGFloat = 15
    static let dockClearance: CGFloat = 96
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

/// Subtle architectural top-light canvas that replaces flat stock backgrounds.
struct SpatialCanvas: View {
    var accentGlow: Color = Theme.accent

    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [accentGlow.opacity(0.11), accentGlow.opacity(0.03), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

struct Hinge: View {
    var height: CGFloat = 10
    var knuckleInset: CGFloat = 0.18

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Theme.hingeTop, Theme.hingeBottom], startPoint: .top, endPoint: .bottom)
                let w = min(46, geo.size.width * 0.13)
                ForEach([knuckleInset, 1 - knuckleInset], id: \.self) { f in
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.knuckleTop, Theme.knuckleBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: w, height: height * 0.62)
                        .position(x: geo.size.width * f, y: height / 2)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 50
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                LinearGradient(colors: [Theme.actionFillTop, Theme.actionFill],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 0.6)
            }
            .shadow(color: Theme.actionFill.opacity(configuration.isPressed ? 0.08 : 0.28),
                    radius: configuration.isPressed ? 4 : 12, y: configuration.isPressed ? 2 : 6)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(configuration.isPressed ? 0.972 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 50
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.75)
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.972 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct TactileCardButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.965
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.76), value: configuration.isPressed)
    }
}

struct IconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 32
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct StatusLight: View {
    var color: Color = Theme.led
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7.5, height: 7.5)
            .shadow(color: color.opacity(0.55), radius: 3.5)
    }
}

extension View {
    func pageBackground() -> some View {
        background(SpatialCanvas())
    }

    func themedList() -> some View {
        scrollContentBackground(.hidden).background(SpatialCanvas())
    }

    func bentoSurface(radius: CGFloat = Theme.cardRadius, highlighted: Bool = false, tint: Color = Theme.accent) -> some View {
        self
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(highlighted ? tint : Theme.hairline, lineWidth: highlighted ? 1.8 : 0.75)
            }
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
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
