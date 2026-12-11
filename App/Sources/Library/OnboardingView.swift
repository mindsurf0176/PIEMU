import SwiftUI

/// PIEMU 2.0 Theatrical Onboarding: obsidian-cobalt hardware showcase stage.
struct OnboardingView: View {
    let onComplete: () -> Void

    @State private var selection = 0

    var body: some View {
        ZStack {
            // Dedicated obsidian showcase canvas with dynamic ambient glow
            Color(UIColor(hex: 0x07090E)).ignoresSafeArea()
            RadialGradient(
                colors: [
                    (selection == 2 ? Theme.led : Theme.accent).opacity(0.20),
                    (selection == 2 ? Theme.led : Theme.accent).opacity(0.04),
                    .clear
                ],
                center: .top,
                startRadius: 24,
                endRadius: 460
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.45), value: selection)

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        PIEMULogoMark(size: 24, color: Theme.accent)
                        Text("PIEMU")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    if selection < 2 {
                        Button(L10n.Onboarding.skip) {
                            Haptics.tap(.light)
                            onComplete()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.62))
                        .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)

                TabView(selection: $selection) {
                    page(
                        eyebrow: "DUAL-SCREEN CONSOLE",
                        title: L10n.Onboarding.welcome,
                        summary: L10n.Onboarding.welcomeMessage
                    ) {
                        PIEMUHandheldDiagram()
                    } details: {
                        HStack(spacing: 8) {
                            stagePill("비-JIT 최적화", icon: "bolt.fill", tint: Theme.accent)
                            stagePill("오리지널 스킨", icon: "ipad.landscape", tint: .white)
                            stagePill("오픈소스", icon: "lock.open.fill", tint: Theme.positive)
                        }
                        .padding(.top, 4)
                    }
                    .tag(0)

                    page(
                        eyebrow: "LOCAL LIBRARY",
                        title: L10n.Onboarding.importTitle,
                        summary: L10n.Onboarding.importMessage
                    ) {
                        importArtwork
                    } details: {
                        VStack(spacing: 12) {
                            Text(".3ds · .cci · .cxi · .cia · .3dsx")
                                .font(.system(.footnote, design: .monospaced, weight: .bold))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Theme.accent.opacity(0.14), in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(Theme.accent.opacity(0.32), lineWidth: 0.75)
                                }
                            Text("보유한 기기에서 직접 추출한 복호화 파일만 가져오세요. 기본 탑재 홈브류 6종은 바로 실행할 수 있습니다.")
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.66))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 4)
                    }
                    .tag(1)

                    page(
                        eyebrow: "BUILT FOR IPHONE",
                        title: L10n.Onboarding.controlsTitle,
                        summary: L10n.Onboarding.controlsMessage
                    ) {
                        controlsArtwork
                    } details: {
                        VStack(spacing: 0) {
                            featureRow("bolt.fill", Theme.accent, "비-JIT 성능 프리셋", "배터리 절약부터 최고 화질까지 원터치 전환")
                            Divider().overlay(.white.opacity(0.08)).padding(.leading, 56)
                            featureRow("gamecontroller.fill", Theme.accent, "게임패드 & 터치 스킨", "MFi·Xbox·PS 컨트롤러 및 세로·가로 스킨")
                            Divider().overlay(.white.opacity(0.08)).padding(.leading, 56)
                            featureRow("square.and.arrow.down.fill", Theme.led, "빠른 저장 & ZIP 백업", "언제든 저장·복원하고 세이브를 안전하게 보관")
                        }
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(.white.opacity(0.12), lineWidth: 0.75)
                        }
                        .padding(.top, 4)
                    }
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.spring(response: 0.34, dampingFraction: 0.84), value: selection)

                // Morphing capsule indicator
                HStack(spacing: 7) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(index == selection ? Theme.accent : .white.opacity(0.22))
                            .frame(width: index == selection ? 28 : 7, height: 7)
                    }
                }
                .animation(.spring(response: 0.28, dampingFraction: 0.80), value: selection)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("3페이지 중 \(selection + 1)페이지")
                .padding(.vertical, 14)

                Button(selection == 2 ? L10n.Onboarding.getStarted : L10n.Onboarding.next) {
                    Haptics.tap(.medium)
                    if selection == 2 {
                        onComplete()
                    } else {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            selection += 1
                        }
                    }
                }
                .buttonStyle(PrimaryButtonStyle(height: 54))
                .frame(maxWidth: 420)
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func stagePill(_ title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold))
            Text(title).font(.system(size: 11, weight: .bold, design: .rounded))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(0.07), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.6) }
    }

    private var importArtwork: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(0.22))
                .frame(width: 180, height: 180)
                .blur(radius: 34)
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(LinearGradient(colors: [Color(UIColor(hex: 0x1E2534)), Color(UIColor(hex: 0x111621))],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 152, height: 152)
                .overlay {
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .strokeBorder(.white.opacity(0.16), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
            Image(systemName: "folder.fill.badge.plus")
                .font(.system(size: 56, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Theme.accent)
        }
        .accessibilityHidden(true)
    }

    private var controlsArtwork: some View {
        ZStack {
            Circle()
                .fill(Theme.led.opacity(0.20))
                .frame(width: 180, height: 180)
                .blur(radius: 34)
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(LinearGradient(colors: [Color(UIColor(hex: 0x1E2534)), Color(UIColor(hex: 0x111621))],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 140, height: 140)
                .overlay {
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .strokeBorder(.white.opacity(0.16), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 54, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Theme.led)
        }
        .accessibilityHidden(true)
    }

    private func featureRow(_ icon: String, _ color: Color, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            IconTile(systemName: icon, color: color, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func page<Artwork: View, Details: View>(eyebrow: String, title: String, summary: String,
                                                    @ViewBuilder artwork: () -> Artwork,
                                                    @ViewBuilder details: () -> Details) -> some View {
        let illustration = artwork()
        let instructions = details()
        return GeometryReader { geometry in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    illustration
                        .padding(.bottom, 6)
                    VStack(spacing: 8) {
                        Text(eyebrow)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(Theme.accent)
                        Text(title)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .accessibilityAddTraits(.isHeader)
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.70))
                    }
                    .multilineTextAlignment(.center)
                    instructions
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }
}
