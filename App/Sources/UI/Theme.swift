import SwiftUI
import UIKit

/// PIEMU Tactile Handheld design tokens: crisp neutral canvas, elevated surfaces,
/// hairline borders, a single cobalt action accent, and warm amber status/Pro cues.
enum Theme {
    private static func dynamic(_ light: UInt32, _ dark: UInt32,
                                lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor {
            $0.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    /// Page canvas.
    static let background = dynamic(0xF5F6F8, 0x0B0D12)
    /// Elevated cards, grouped rows, sheets.
    static let surface = dynamic(0xFFFFFF, 0x141821)
    /// Secondary wells, chips, recessed inputs inside a surface.
    static let raised = dynamic(0xECEFF4, 0x1D2330)
    /// Subtle translucent hairline border / divider.
    static let separator = dynamic(0x0F172A, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)
    /// Crisp card outline.
    static let hairline = dynamic(0x0F172A, 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.09)
    /// Primary action accent.
    static let accent = dynamic(0x1E63F5, 0x4D8BFF)
    /// Text on accent fill.
    static let onAccent = Color.white
    /// Button fill with AA+ contrast for white labels in both appearances.
    static let actionFill = dynamic(0x1854D6, 0x2F6BFF)
    /// Subtle upper highlight for primary CTA depth.
    static let actionFillTop = dynamic(0x2B6EF7, 0x4884FF)
    /// Warm hardware LED / Pro tier cue.
    static let led = dynamic(0xF59E0B, 0xFBBF24)
    static let pro = led
    /// Healthy / nominal / connected state.
    static let positive = dynamic(0x16A34A, 0x22C55E)
    /// Destructive / critical thermal warning.
    static let danger = dynamic(0xDC2626, 0xF87171)
    /// Secondary label text.
    static let secondaryText = dynamic(0x526075, 0x94A1B8)
    /// Muted tertiary text.
    static let tertiaryText = dynamic(0x7A879C, 0x67758C)

    /// Subtle hardware seam tokens (used sparingly on dual-screen device art).
    static let hingeTop = dynamic(0xCBD5E4, 0x303B4E)
    static let hingeBottom = dynamic(0xA6B3C7, 0x18202D)
    static let knuckleTop = dynamic(0xF4F6FA, 0x667792)
    static let knuckleBottom = dynamic(0xBBC8DA, 0x415069)

    /// Concentric corner radii: outer 22pt, padding 8pt -> inner 14pt.
    static let cardRadius: CGFloat = 22
    static let tileRadius: CGFloat = 14
    static let buttonRadius: CGFloat = 14
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Tactile feedback helpers aligned with Apple HIG.
@MainActor
enum Haptics {
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }

    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}

/// Subtle hardware fold bar used on dual-screen hero illustrations.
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

/// Full-width tactile primary button with subtle top highlight and spring press.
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
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            }
            .shadow(color: Theme.actionFill.opacity(configuration.isPressed ? 0.08 : 0.24),
                    radius: configuration.isPressed ? 4 : 10, y: configuration.isPressed ? 2 : 5)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

/// Secondary tactile button with subtle hairline stroke and spring press.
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
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

/// Interactive press feedback for game tiles, cards, and quick-action pads.
struct TactileCardButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.965
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.76), value: configuration.isPressed)
    }
}

/// Restrained tonal icon badge for settings and menus (no rainbow square clutter).
struct IconTile: View {
    let systemName: String
    let color: Color
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
    }
}

/// Hardware LED status dot.
struct StatusLight: View {
    var color: Color = Theme.led
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7.5, height: 7.5)
            .shadow(color: color.opacity(0.45), radius: 3)
    }
}

extension View {
    /// Page background that runs under the safe areas.
    func pageBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    /// Hide the default grouped-list background (iOS 16+) so the page colour shows through.
    func themedList() -> some View {
        scrollContentBackground(.hidden).background(Theme.background.ignoresSafeArea())
    }
}

/// A grouped form on the page colour with rows on the surface colour.
struct ThemedForm<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Form { Group { content }.listRowBackground(Theme.surface) }
            .tint(Theme.accent)
            .themedList()
    }
}
