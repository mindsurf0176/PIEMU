import SwiftUI

/// Minimal quick-guide sheet (available on demand, never forces itself on launch).
struct OnboardingView: View {
    let onComplete: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                PIEMULogoMark(size: 52, color: Theme.accent)
                    .frame(width: 88, height: 88)
                    .cleanSurface(radius: 22)

                VStack(spacing: 8) {
                    Text("PIEMU 시작하기")
                        .font(.title2.weight(.bold))
                    Text("보유한 복호화 게임 파일을 추가하고\n바로 플레이하세요.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 14) {
                    guideRow("plus.circle.fill", "게임 추가", ".3ds, .cci, .cxi, .cia 파일을 바로 가져올 수 있습니다.")
                    guideRow("gauge.with.dots.needle.67percent", "성능 프리셋", "기기에 맞는 해상도와 CPU 클럭을 한 번에 적용합니다.")
                    guideRow("gamecontroller.fill", "터치 스킨 및 컨트롤러", "세로·가로 스킨과 블루투스 게임패드를 지원합니다.")
                }
                .padding(18)
                .cleanSurface()
                .padding(.horizontal, 20)

                Spacer()

                Button("시작하기", action: onComplete)
                    .buttonStyle(PrimaryButtonStyle(height: 50))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
            }
            .pageBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", action: onComplete)
                }
            }
        }
    }

    private func guideRow(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(systemName: icon, color: Theme.accent, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Theme.secondaryText)
            }
        }
    }
}
