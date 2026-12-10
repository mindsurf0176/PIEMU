import SwiftUI

struct OnboardingView: View {
    let onComplete: () -> Void

    @State private var selection = 0

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selection) {
                page(title: "PIEMU에 오신 것을 환영해요",
                     summary: "iPhone과 iPad에서 게임 화면과 터치 화면을 함께 즐기세요.") {
                    VStack(spacing: 0) {
                        RoundedRectangle(cornerRadius: Theme.tileRadius)
                            .fill(Theme.raised)
                            .frame(height: 66)
                            .overlay(Image(systemName: "gamecontroller").font(.title2))
                        Hinge(height: 9)
                        RoundedRectangle(cornerRadius: Theme.tileRadius)
                            .fill(Theme.raised)
                            .frame(height: 54)
                            .overlay(Image(systemName: "hand.tap").font(.title2))
                    }
                    .frame(maxWidth: 158)
                    .accessibilityHidden(true)
                }
                .tag(0)

                page(title: "게임 파일 추가하기",
                     summary: "파일 앱에서 ‘나의 iPhone’ 또는 ‘나의 iPad’의 PIEMU 폴더에 복사하거나, 보관함의 + 버튼을 눌러 가져오세요.") {
                    Image(systemName: "folder.badge.plus")
                        .font(.largeTitle)
                        .accessibilityHidden(true)
                } details: {
                    Text(".3ds · .cci · .cxi · .cia · .3dsx")
                        .font(.system(.subheadline, design: .monospaced))
                    Text("보유한 기기에서 직접 추출한 복호화 파일 중 사용할 권리가 있는 파일만 가져오세요.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }
                .tag(1)

                page(title: "내 방식으로 플레이",
                     summary: "게임을 시작한 뒤 메뉴에서 빠른 저장과 화면 설정을 찾을 수 있어요.") {
                    Image(systemName: "gamecontroller")
                        .font(.largeTitle)
                        .accessibilityHidden(true)
                } details: {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("빠른 저장으로 플레이 중인 장면 저장", systemImage: "square.and.arrow.down")
                        Label("연결된 게임패드로 조작", systemImage: "gamecontroller")
                        Label("커스텀 스킨으로 화면과 버튼 배치 변경", systemImage: "rectangle.on.rectangle")
                    }
                    .font(.subheadline)
                }
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 8) {
                ForEach(0..<3) { page in
                    Circle()
                        .fill(page == selection ? Theme.accent : Theme.secondaryText.opacity(0.45))
                        .frame(width: 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("3페이지 중 \(selection + 1)페이지")
            .padding(.vertical, 12)

            Button(selection == 2 ? "시작하기" : "다음") {
                if selection == 2 { onComplete() } else { selection += 1 }
            }
            .buttonStyle(PrimaryButtonStyle())
            .frame(maxWidth: 420)
            .padding([.horizontal, .bottom], 24)
        }
        .pageBackground()
    }

    private func page<Artwork: View>(title: String, summary: String,
                                    @ViewBuilder artwork: () -> Artwork) -> some View {
        page(title: title, summary: summary, artwork: artwork) { EmptyView() }
    }

    private func page<Artwork: View, Details: View>(title: String, summary: String,
                                                    @ViewBuilder artwork: () -> Artwork,
                                                    @ViewBuilder details: () -> Details) -> some View {
        let illustration = artwork()
        let instructions = details()
        return GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    illustration
                    Text(title)
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(summary)
                        .font(.body)
                        .foregroundStyle(Theme.secondaryText)
                    instructions
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }
}
