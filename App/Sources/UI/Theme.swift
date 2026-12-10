import SwiftUI
import UIKit

/// PIEMU's cool surfaces, cobalt actions, and amber status indicators.
enum Theme {
    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    /// Page background.
    static let background = dynamic(0xF4F6FA, 0x0F141D)
    /// Cards, lists, sheets.
    static let surface = dynamic(0xFFFFFF, 0x171F2C)
    /// Secondary buttons and wells inside a surface.
    static let raised = dynamic(0xE9EEF7, 0x222E41)
    /// Separators inside a surface.
    static let separator = dynamic(0xDEE5F0, 0x314055)
    /// The one action colour: primary buttons, the selected tab, active toggles.
    static let accent = dynamic(0x3B6EF5, 0x6290FF)
    /// Text on the accent colour.
    static let onAccent = Color.white
    /// A deeper cobalt keeps the white button label legible in both appearances.
    static let actionFill = dynamic(0x315FD9, 0x345FD6)
    /// Status light (JIT on, connected).
    static let led = Color(UIColor(hex: 0xF5A623))
    static let pro = led
    static let danger = dynamic(0xB73038, 0xFF7F83)
    static let secondaryText = dynamic(0x505E74, 0xA4B0C4)

    /// Hinge metal: light and dark ends of its gradient.
    static let hingeTop = dynamic(0xCBD5E4, 0x354258)
    static let hingeBottom = dynamic(0xA6B3C7, 0x1C2535)
    static let knuckleTop = dynamic(0xF4F6FA, 0x7488A6)
    static let knuckleBottom = dynamic(0xBBC8DA, 0x4A5C77)

    static let cardRadius: CGFloat = 22
    static let tileRadius: CGFloat = 16
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// The fold between two screens: a metal strip with two knuckles.
struct Hinge: View {
    var height: CGFloat = 14
    var knuckleInset: CGFloat = 0.18

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Theme.hingeTop, Theme.hingeBottom], startPoint: .top, endPoint: .bottom)
                let w = min(54, geo.size.width * 0.14)
                ForEach([knuckleInset, 1 - knuckleInset], id: \.self) { f in
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.knuckleTop, Theme.knuckleBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: w, height: height * 0.68)
                        .position(x: geo.size.width * f, y: height / 2)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Full-width cobalt button for a primary action.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 50
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.actionFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 50
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A coloured square icon for settings rows.
struct IconTile: View {
    let systemName: String
    let color: Color
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Small status indicator.
struct StatusLight: View {
    var color: Color = Theme.led
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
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
