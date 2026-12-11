import SwiftUI

/// Minimal geometric dual-screen monogram shared with the app icon.
struct PIEMULogoMark: View {
    var size: CGFloat = 44
    var color: Color = Theme.ink

    var body: some View {
        Canvas { context, bounds in
            func panel(_ outer: [CGPoint], window: [CGPoint], fill: Color) {
                var path = Path()
                for contour in [outer, window] {
                    let points = contour.map { CGPoint(x: $0.x * bounds.width / 100, y: $0.y * bounds.height / 100) }
                    path.addLines(points)
                    path.closeSubpath()
                }
                context.fill(path, with: .color(fill), style: FillStyle(eoFill: true))
            }

            panel([.init(x: 14, y: 23), .init(x: 86, y: 15), .init(x: 80, y: 47), .init(x: 20, y: 47)],
                  window: [.init(x: 25, y: 31), .init(x: 75, y: 25), .init(x: 72, y: 38), .init(x: 28, y: 38)],
                  fill: color)
            panel([.init(x: 20, y: 53), .init(x: 80, y: 53), .init(x: 86, y: 77), .init(x: 14, y: 85)],
                  window: [.init(x: 28, y: 62), .init(x: 73, y: 62), .init(x: 75, y: 70), .init(x: 25, y: 75)],
                  fill: color.opacity(0.60))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PIEMUBadge: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Theme.secondaryText

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(tint).accessibilityHidden(true)
            }
            Text(title)
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(tint.opacity(0.11), in: Capsule())
    }
}

struct PIEMUFilterChip: View {
    let title: String
    var count: Int? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                if let count {
                    Text("\(count)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Theme.onInk.opacity(0.75) : Theme.secondaryText)
                }
            }
            .foregroundStyle(isSelected ? Theme.onInk : Theme.secondaryText)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(isSelected ? Theme.ink : Theme.surface, in: Capsule())
            .overlay {
                if !isSelected {
                    Capsule().strokeBorder(Theme.hairline, lineWidth: 0.6)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct PIEMUSectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.secondaryText)
                .textCase(.uppercase)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct PIEMUSectionCard<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                PIEMUSectionHeader(title: title)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cleanSurface()
    }
}

struct PIEMUStatusPill: View {
    let title: String
    var color: Color = Theme.positive

    var body: some View {
        HStack(spacing: 6) {
            StatusLight(color: color).accessibilityHidden(true)
            Text(title).font(.caption.weight(.medium)).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Theme.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.hairline, lineWidth: 0.6) }
    }
}

@MainActor
struct PIEMUSkinPreviewCard: View {
    let skin: ManicSkin
    var isSelected = false
    let action: () -> Void

    private var subtitle: String? {
        switch skin.id {
        case ManicSkin.standardID: return L10n.Skins.classicDescription
        case ManicSkin.flexID: return L10n.Skins.minimalFlexDescription
        default: return nil
        }
    }

    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                preview
                    .frame(height: 164)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skin.name).font(.subheadline.weight(.semibold))
                        if let subtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Theme.ink : Theme.tertiaryText)
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
            }
            .foregroundStyle(.primary)
            .padding(10)
            .cleanSurface(radius: 16, highlighted: isSelected)
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.98))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var preview: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let rep = skin.representation(for: .phone, isLandscape: false, isEdgeToEdge: true),
                   rep.mappingSize.width > 0, rep.mappingSize.height > 0 {
                    let scale = min(proxy.size.width / rep.mappingSize.width, proxy.size.height / rep.mappingSize.height) * 0.90
                    skinArtwork(rep, scale: scale)
                        .frame(width: rep.mappingSize.width * scale, height: rep.mappingSize.height * scale)
                } else {
                    PIEMULogoMark(size: 48, color: .white.opacity(0.6))
                }
            }
        }
    }

    private func skinArtwork(_ rep: ManicSkinRepresentation, scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            let size = rep.mappingSize.cgSize
            artwork(rep.assets?.primaryName, in: CGRect(origin: .zero, size: size), scale: scale)
            ForEach(Array((rep.screens ?? []).enumerated()), id: \.offset) { _, screen in
                if let frame = screen.outputFrame?.cgRect {
                    Rectangle()
                        .fill(Color(uiColor: UIColor(hex: 0x16171C)))
                        .frame(width: frame.width * scale, height: frame.height * scale)
                        .position(x: frame.midX * scale, y: frame.midY * scale)
                }
            }
            ForEach(Array(rep.items.enumerated()), id: \.offset) { _, item in
                let frame = item.frame.cgRect
                artwork(item.asset?.primaryName, in: frame, scale: scale)
                if let stick = item.thumbstick {
                    let width = stick.width ?? frame.width
                    let height = stick.height ?? frame.height
                    artwork(stick.name, in: CGRect(x: frame.midX - width / 2, y: frame.midY - height / 2,
                                                   width: width, height: height), scale: scale)
                }
            }
        }
    }

    @ViewBuilder
    private func artwork(_ asset: String?, in frame: CGRect, scale: CGFloat) -> some View {
        let size = CGSize(width: frame.width * scale, height: frame.height * scale)
        if let asset, size.width > 0, size.height > 0,
           let image = ManicSkinRenderer.shared.image(named: asset, in: skin.directoryURL, pointSize: size, scale: 2) {
            Image(uiImage: image).resizable()
                .frame(width: size.width, height: size.height)
                .position(x: frame.midX * scale, y: frame.midY * scale)
        }
    }
}
