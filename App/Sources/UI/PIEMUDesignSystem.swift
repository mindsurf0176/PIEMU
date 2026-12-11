import SwiftUI

/// Two angled screens meeting at the fold. Shared with the app icon.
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

/// Custom floating frosted glass dock replacing the legacy stock iOS TabView.
struct PIEMUFloatingDock<Tab: Hashable>: View {
    struct Item: Identifiable {
        let tag: Tab
        let title: String
        let icon: String
        var id: Tab { tag }
    }

    @Binding var selection: Tab
    let items: [Item]
    var trailingIcon: String? = nil
    var trailingLabel: String = ""
    var trailingAction: (() -> Void)? = nil

    @Namespace private var dockNS

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(items) { item in
                    let active = selection == item.tag
                    Button {
                        guard !active else { return }
                        Haptics.select()
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                            selection = item.tag
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .semibold))
                            if active {
                                Text(item.title)
                                    .font(.system(.footnote, design: .rounded, weight: .bold))
                                    .lineLimit(1)
                                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                            }
                        }
                        .foregroundStyle(active ? Theme.onAccent : .primary.opacity(0.75))
                        .padding(.horizontal, active ? 16 : 14)
                        .frame(height: 46)
                        .background {
                            if active {
                                Capsule()
                                    .fill(LinearGradient(colors: [Theme.actionFillTop, Theme.actionFill],
                                                         startPoint: .top, endPoint: .bottom))
                                    .matchedGeometryEffect(id: "activeDockPill", in: dockNS)
                                    .shadow(color: Theme.actionFill.opacity(0.35), radius: 8, y: 3)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay {
                Capsule().strokeBorder(Theme.hairline, lineWidth: 0.85)
            }
            .shadow(color: .black.opacity(0.18), radius: 20, y: 10)

            if let trailingIcon, let trailingAction {
                Button {
                    Haptics.tap(.medium)
                    trailingAction()
                } label: {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 56, height: 56)
                        .background(
                            LinearGradient(colors: [Theme.actionFillTop, Theme.actionFill],
                                           startPoint: .top, endPoint: .bottom),
                            in: Circle()
                        )
                        .overlay {
                            Circle().strokeBorder(.white.opacity(0.24), lineWidth: 0.75)
                        }
                        .shadow(color: Theme.actionFill.opacity(0.38), radius: 14, y: 6)
                }
                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.90))
                .accessibilityLabel(trailingLabel)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

/// Smooth spring-sliding pill switcher replacing stock iOS SegmentedPicker.
struct PIEMUSegmentedPill<Option: Hashable & Identifiable>: View {
    @Binding var selection: Option
    let options: [Option]
    let title: (Option) -> String

    @Namespace private var pillNS

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let active = selection == option
                Button {
                    guard !active else { return }
                    Haptics.select()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(.caption, design: .rounded, weight: active ? .bold : .semibold))
                        .foregroundStyle(active ? Theme.onAccent : Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background {
                            if active {
                                Capsule()
                                    .fill(Theme.actionFill)
                                    .matchedGeometryEffect(id: "segPill", in: pillNS)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.surface, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Theme.hairline, lineWidth: 0.75)
        }
    }
}

/// Interactive animated dual-screen handheld illustration for onboarding.
struct PIEMUHandheldDiagram: View {
    var glowing: Bool = true
    @State private var pulse = false

    var body: some View {
        ZStack {
            if glowing {
                Circle()
                    .fill(Theme.accent.opacity(pulse ? 0.24 : 0.14))
                    .frame(width: 240, height: 240)
                    .blur(radius: 36)
            }

            VStack(spacing: 0) {
                // Upper anodized lid + widescreen display
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Color(UIColor(hex: 0x202736)), Color(UIColor(hex: 0x131822))],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
                        }
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(LinearGradient(colors: [Color(UIColor(hex: 0x111B30)), Color(UIColor(hex: 0x070B14))],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay {
                            PIEMULogoMark(size: 54, color: Theme.accent)
                                .shadow(color: Theme.accent.opacity(0.5), radius: 14)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(.white.opacity(0.12), lineWidth: 0.6)
                        }
                        .padding(12)
                }
                .frame(width: 220, height: 132)
                .shadow(color: .black.opacity(0.32), radius: 18, y: 8)

                // Slim metallic fold + hardware LED
                ZStack {
                    Capsule()
                        .fill(LinearGradient(colors: [Color(UIColor(hex: 0x3A465C)), Color(UIColor(hex: 0x1A212E))],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 204, height: 9)
                    HStack(spacing: 148) {
                        Capsule().fill(Theme.accent).frame(width: 18, height: 2.5)
                        Circle().fill(Theme.led).frame(width: 4.5, height: 4.5)
                    }
                }

                // Lower deck + touch display + tactile controls
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Color(UIColor(hex: 0x1B2230)), Color(UIColor(hex: 0x10141D))],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
                        }
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 2.5).frame(width: 26, height: 8.5)
                            RoundedRectangle(cornerRadius: 2.5).frame(width: 8.5, height: 26)
                        }
                        .foregroundStyle(.white.opacity(0.38))

                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(UIColor(hex: 0x0A0F1A)))
                            .overlay {
                                Image(systemName: "hand.tap.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(.white.opacity(0.10), lineWidth: 0.6)
                            }
                            .frame(width: 96, height: 74)

                        VStack(spacing: 4.5) {
                            Circle().fill(Color(UIColor(hex: 0x34D399))).frame(width: 7.5, height: 7.5)
                            HStack(spacing: 11) {
                                Circle().fill(.white.opacity(0.65)).frame(width: 7.5, height: 7.5)
                                Circle().fill(Theme.accent).frame(width: 7.5, height: 7.5)
                            }
                            Circle().fill(Theme.led).frame(width: 7.5, height: 7.5)
                        }
                    }
                }
                .frame(width: 220, height: 104)
                .shadow(color: .black.opacity(0.28), radius: 18, y: 10)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                pulse = true
            }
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
                    .font(.system(.subheadline, design: .rounded, weight: isSelected ? .bold : .medium))
                if let count {
                    Text("\(count)")
                        .font(.caption2.weight(.bold))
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
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoSurface()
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
                    .frame(height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.09), lineWidth: 0.6)
                    }
                    .accessibilityHidden(true)

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(skin.name).font(.system(.subheadline, design: .rounded, weight: .bold))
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
            .bentoSurface(highlighted: isSelected)
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.97))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var preview: some View {
        GeometryReader { proxy in
            let ink = Color(uiColor: UIColor(hex: 0x090B10))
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
                        .fill(Color(uiColor: UIColor(hex: 0x1D2B44)))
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
