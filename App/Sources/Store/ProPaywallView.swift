import SwiftUI
import StoreKit

@MainActor
struct ProPaywallView: View {
    var highlightedFeature: ProFeature? = nil

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = StoreManager.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    featureList
                    purchaseActions
                    Text("PIEMU는 GPL-3.0-or-later 오픈소스 앱입니다. 추적과 분석을 하지 않으며, 결제는 Apple이 처리합니다.")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(SpatialCanvas(accentGlow: Theme.led))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.close) { dismiss() }
                }
            }
            .tint(Theme.accent)
        }
        .task { await store.loadProduct() }
    }

    private var header: some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .fill(Theme.led.opacity(0.24))
                .frame(width: 180, height: 180)
                .blur(radius: 36)
                .offset(x: 40, y: -44)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    PIEMULogoMark(size: 32, color: Theme.led)
                        .frame(width: 52, height: 52)
                        .background(Theme.led.opacity(0.16),
                                    in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Theme.led.opacity(0.35), lineWidth: 0.75)
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.Pro.title)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .accessibilityAddTraits(.isHeader)
                        PIEMUBadge(title: L10n.Pro.oneTimePurchase, systemImage: "crown.fill", tint: Theme.led)
                    }
                }

                Text("게임 불러오기와 기본 플레이는 평생 무료입니다. 광고나 정기 구독 없이 1회 구매로 편의 기능을 모두 열 수 있습니다.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.76))
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            LinearGradient(colors: [Color(UIColor(hex: 0x1E2534)), Color(UIColor(hex: 0x10141D))],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.led.opacity(0.32), lineWidth: 0.9)
        }
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
    }

    private var featureList: some View {
        VStack(spacing: 0) {
            ForEach(ProFeature.allCases) { feature in
                let isHighlighted = feature == highlightedFeature
                HStack(spacing: 12) {
                    IconTile(systemName: feature.symbol, color: isHighlighted ? Theme.led : Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(feature.detail)
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer(minLength: 0)
                    if store.isPro {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.positive)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(isHighlighted ? Theme.led.opacity(0.10) : Color.clear)
                if feature != ProFeature.allCases.last {
                    Divider().overlay(Theme.separator).padding(.leading, 56)
                }
            }
        }
        .bentoSurface()
    }

    private var purchaseActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isPro {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.positive)
                    Text("PIEMU Pro가 활성화되어 있습니다")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(Theme.positive.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            } else {
                let priceText = store.proProduct.map { "Pro 구매 · \($0.displayPrice)" } ?? "Pro 구매"
                let canPurchase = store.proProduct != nil && !store.isPurchasing && !store.isRestoring
                Button {
                    Haptics.tap(.medium)
                    Task { await store.purchasePro() }
                } label: {
                    Text(store.isPurchasing ? "구매 처리 중…" : priceText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .buttonStyle(PrimaryButtonStyle(height: 52))
                .disabled(!canPurchase)
                .opacity(canPurchase ? 1 : 0.55)

                if store.isLoading {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("App Store 가격 확인 중…").font(.footnote).foregroundStyle(Theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                } else if store.proProduct == nil {
                    Text("App Store에서 지역별 가격을 불러와야 구매할 수 있습니다.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                    Button("가격 다시 불러오기") {
                        Haptics.tap(.light)
                        Task { await store.loadProduct() }
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 46))
                    .disabled(store.isRestoring)
                }
            }

            Button(store.isRestoring ? "구매 복원 중…" : L10n.Pro.restorePurchases) {
                Haptics.tap(.light)
                Task { await store.restorePurchases() }
            }
            .buttonStyle(SecondaryButtonStyle(height: 46))
            .disabled(store.isLoading || store.isPurchasing || store.isRestoring)

            if let message = store.errorMessage {
                Label(message, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.danger)
            }
            if let message = store.statusMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

struct ProLockBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "crown.fill").font(.system(size: 9.5, weight: .bold))
            Text("PRO").font(.system(size: 10.5, weight: .bold))
        }
        .foregroundStyle(Theme.led)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.led.opacity(0.15), in: Capsule())
        .accessibilityLabel("PIEMU Pro 기능")
    }
}

@MainActor
struct ProStatusBanner: View {
    var highlightedFeature: ProFeature? = nil

    @ObservedObject private var store = StoreManager.shared
    @State private var showsPaywall = false

    var body: some View {
        Group {
            if store.isPro {
                HStack(spacing: 12) {
                    IconTile(systemName: "crown.fill", color: Theme.led)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PIEMU Pro 사용 중").font(.subheadline.weight(.semibold))
                        Text("모든 프리미엄 기능이 활성화되었습니다").font(.caption).foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.positive)
                }
            } else {
                Button {
                    Haptics.tap(.light)
                    showsPaywall = true
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemName: "crown.fill", color: Theme.led)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("PIEMU Pro").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text("추가 스킨 · 고급 그래픽 · 치트 · 백업 (1회 구매)")
                                .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                        Spacer()
                        ProLockBadge().accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showsPaywall) {
            ProPaywallView(highlightedFeature: highlightedFeature)
        }
    }
}

private extension ProFeature {
    var symbol: String {
        switch self {
        case .premiumSkins: return "paintbrush.pointed.fill"
        case .icloudBackup: return "icloud.and.arrow.up.fill"
        case .cheats: return "slider.horizontal.3"
        case .customCovers: return "photo.fill"
        case .advancedGraphics: return "sparkles.tv.fill"
        }
    }

    var detail: String {
        switch self {
        case .premiumSkins: return "미니멀 플렉스 스킨과 외부 .manicskin/.deltaskin 가져오기"
        case .icloudBackup: return "ZIP 내보내기 및 iCloud Drive 자동 백업·복원"
        case .cheats: return "Gateway 치트 코드 등록 및 플레이 중 실시간 반영"
        case .customCovers: return "보관함 게임 타일에 원하는 표지 아트워크 지정"
        case .advancedGraphics: return "고배율 내부 해상도 및 텍스처 업스케일 필터"
        }
    }
}
