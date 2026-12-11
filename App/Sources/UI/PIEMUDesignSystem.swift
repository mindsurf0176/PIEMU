import SwiftUI

/// Two angled screens meeting at the fold. The same contours are used by the app icon.
struct PIEMULogoMark: View {
    var size: CGFloat = 44
    var color: Color = Theme.accent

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
                  fill: color.opacity(0.74))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Sleek tactile dual-screen handheld illustration for onboarding and hero states.
struct PIEMUHandheldDiagram: View {
    var body: some View {
        VStack(spacing: 0) {
            // Top lid + widescreen display
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Theme.hairline, lineWidth: 1)
                    }
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(UIColor(hex: 0x162238)), Color(UIColor(hex: 0x0C1220))],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        PIEMULogoMark(size: 46, color: Theme.accent)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
                    }
                    .padding(11)
            }
            .frame(width: 196, height: 118)
            .shadow(color: .black.opacity(0.14), radius: 14, y: 6)

            Hinge(height: 9, knuckleInset: 0.2)
                .frame(width: 184)
                .clipShape(Capsule())

            // Bottom deck + touch display + D-pad & ABXY silhouette
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Theme.hairline, lineWidth: 1)
                    }
                HStack(spacing: 12) {
                    // Left D-pad
                    ZStack {
                        RoundedRectangle(cornerRadius: 2.5).frame(width: 24, height: 8)
                        RoundedRectangle(cornerRadius: 2.5).frame(width: 8, height: 24)
                    }
                    .foregroundStyle(Theme.secondaryText.opacity(0.55))

                    // Bottom touch screen
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(UIColor(hex: 0x111927)))
                        .overlay {
                            Image(systemName: "hand.tap.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.accent.opacity(0.85))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(.white.opacity(0.10), lineWidth: 0.5)
                        }
                        .frame(width: 88, height: 68)

                    // Right ABXY cluster
                    VStack(spacing: 4) {
                        Circle().fill(Theme.secondaryText.opacity(0.55)).frame(width: 7, height: 7)
                        HStack(spacing: 10) {
                            Circle().fill(Theme.secondaryText.opacity(0.55)).frame(width: 7, height: 7)
                            Circle().fill(Theme.accent).frame(width: 7, height: 7)
                        }
                        Circle().fill(Theme.led).frame(width: 7, height: 7)
                    }
                }
            }
            .frame(width: 196, height: 96)
            .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
        }
        .accessibilityHidden(true)
    }
}

struct PIEMUBadge: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(tint).accessibilityHidden(true)
            }
            Text(title)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14), in: Capsule())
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
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Theme.onAccent.opacity(0.85) : Theme.secondaryText)
                }
            }
            .foregroundStyle(isSelected ? Theme.onAccent : .primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isSelected ? Theme.actionFill : Theme.surface, in: Capsule())
            .overlay {
                if !isSelected {
                    Capsule().strokeBorder(Theme.hairline, lineWidth: 0.75)
                }
            }
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.95))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct PIEMUSectionCard<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        }
    }
}

struct PIEMUStatusPill: View {
    let title: String
    var color: Color = Theme.led

    var body: some View {
        HStack(spacing: 6) {
            StatusLight(color: color).accessibilityHidden(true)
            Text(title).font(.caption.weight(.semibold)).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Theme.raised, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5)
        }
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
                    .frame(height: 152)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.08), lineWidth: 0.5)
                    }
                    .accessibilityHidden(true)

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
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
                        .foregroundStyle(isSelected ? Theme.accent : Theme.tertiaryText)
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 2)
            }
            .foregroundStyle(.primary)
            .padding(10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(isSelected ? Theme.accent : Theme.hairline, lineWidth: isSelected ? 2 : 0.75)
            }
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.97))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var preview: some View {
        GeometryReader { proxy in
            let ink = Color(uiColor: UIColor(hex: 0x0B0D12))
            ZStack {
                ink
                if let rep = skin.representation(for: .phone, isLandscape: false, isEdgeToEdge: true),
                   rep.mappingSize.width > 0, rep.mappingSize.height > 0 {
                    let scale = min(proxy.size.width / rep.mappingSize.width, proxy.size.height / rep.mappingSize.height) * 0.90
                    skinArtwork(rep, scale: scale)
                        .frame(width: rep.mappingSize.width * scale, height: rep.mappingSize.height * scale)
                } else {
                    PIEMULogoMark(size: 56)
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
                        .fill(Color(uiColor: UIColor(hex: 0x1E2D45)))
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
