import SwiftUI

struct OnboardingView: View {
    let onComplete: () -> Void

    @State private var selection = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    PIEMULogoMark(size: 24)
                    Text("PIEMU")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                }
                Spacer()
                if selection < 2 {
                    Button(L10n.Onboarding.skip) {
                        Haptics.tap(.light)
                        onComplete()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)

            TabView(selection: $selection) {
                page(title: L10n.Onboarding.welcome,
                     summary: L10n.Onboarding.welcomeMessage) {
                    PIEMUHandheldDiagram()
                } details: {
                    HStack(spacing: 8) {
                        PIEMUBadge(title: "비-JIT 최적화", systemImage: "bolt.fill", tint: Theme.accent)
                        PIEMUBadge(title: "오리지널 스킨", systemImage: "ipad.landscape", tint: Theme.secondaryText)
                        PIEMUBadge(title: "오픈소스", systemImage: "lock.open.fill", tint: Theme.positive)
                    }
                    .padding(.top, 6)
                }
                .tag(0)

                page(title: L10n.Onboarding.importTitle,
                     summary: L10n.Onboarding.importMessage) {
                    importArtwork
                } details: {
                    VStack(spacing: 10) {
                        Text(".3ds · .cci · .cxi · .cia · .3dsx")
                            .font(.system(.footnote, design: .monospaced, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Theme.accent.opacity(0.12), in: Capsule())
                        Text("보유한 기기에서 직접 추출한 복호화 파일만 가져오세요. 기본 탑재 홈브류 6종은 바로 실행할 수 있습니다.")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 4)
                }
                .tag(1)

                page(title: L10n.Onboarding.controlsTitle,
                     summary: L10n.Onboarding.controlsMessage) {
                    controlsArtwork
                } details: {
                    VStack(spacing: 0) {
                        featureRow("bolt.fill", Theme.accent, "비-JIT 성능 프리셋", "배터리 절약부터 최고 화질까지 원터치 전환")
                        Divider().overlay(Theme.separator).padding(.leading, 54)
                        featureRow("gamecontroller.fill", Theme.accent, "게임패드 & 터치 스킨", "MFi·Xbox·PS 컨트롤러 및 세로·가로 스킨")
                        Divider().overlay(Theme.separator).padding(.leading, 54)
                        featureRow("square.and.arrow.down.fill", Theme.led, "빠른 저장 & ZIP 백업", "언제든 저장·복원하고 세이브를 안전하게 보관")
                    }
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                            .strokeBorder(Theme.hairline, lineWidth: 0.75)
                    }
                    .padding(.top, 4)
                }
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.spring(response: 0.34, dampingFraction: 0.84), value: selection)

            // Morphing capsule page indicator
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index == selection ? Theme.accent : Theme.secondaryText.opacity(0.28))
                        .frame(width: index == selection ? 24 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: selection)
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
            .buttonStyle(PrimaryButtonStyle(height: 52))
            .frame(maxWidth: 420)
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
        .pageBackground()
    }

    private var importArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.surface)
                .frame(width: 148, height: 148)
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.08), radius: 16, y: 8)
            Image(systemName: "folder.fill.badge.plus")
                .font(.system(size: 56, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Theme.accent)
        }
        .accessibilityHidden(true)
    }

    private var controlsArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.surface)
                .frame(width: 132, height: 132)
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.08), radius: 16, y: 8)
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 52, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Theme.accent)
        }
        .accessibilityHidden(true)
    }

    private func featureRow(_ icon: String, _ color: Color, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            IconTile(systemName: icon, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func page<Artwork: View, Details: View>(title: String, summary: String,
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
                        Text(title)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText)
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
