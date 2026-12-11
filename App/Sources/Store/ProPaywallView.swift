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
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
            .pageBackground()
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PIEMULogoMark(size: 30, color: Theme.ink)
                    .frame(width: 48, height: 48)
                    .cleanSurface(radius: 14)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.Pro.title)
                        .font(.title2.weight(.bold))
                        .tracking(-0.4)
                        .accessibilityAddTraits(.isHeader)
                    PIEMUBadge(title: L10n.Pro.oneTimePurchase, tint: Theme.led)
                }
            }

            Text("게임 불러오기, 기본 플레이, 세이브 백업은 모두 무료입니다. 정기 구독 없이 1회 구매로 추가 커스터마이즈 기능을 사용할 수 있습니다.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var featureList: some View {
        let paidFeatures = ProFeature.allCases.filter { $0 != .icloudBackup }
        return VStack(spacing: 0) {
            ForEach(paidFeatures) { feature in
                let isHighlighted = feature == highlightedFeature
                HStack(spacing: 12) {
                    Image(systemName: feature.symbol)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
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
                .padding(.vertical, 13)
                .background(isHighlighted ? Theme.raised.opacity(0.85) : Color.clear)
                if feature != paidFeatures.last {
                    Divider().overlay(Theme.separator).padding(.leading, 52)
                }
            }
        }
        .cleanSurface(radius: 18)
    }

    private var purchaseActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isPro {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Theme.positive)
                    Text("PIEMU Pro가 활성화되어 있습니다")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(Theme.positive.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            } else {
                let priceText = store.proProduct.map { "Pro 구매 · \($0.displayPrice)" } ?? "Pro 구매"
                let canPurchase = store.proProduct != nil && !store.isPurchasing && !store.isRestoring
                Button {
                    Haptics.tap(.medium)
                    Task { await store.purchasePro() }
                } label: {
                    Text(store.isPurchasing ? "구매 처리 중…" : priceText)
                }
                .buttonStyle(PrimaryButtonStyle(height: 50))
                .disabled(!canPurchase)
                .opacity(canPurchase ? 1 : 0.5)

                if store.isLoading {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("가격 확인 중…").font(.footnote).foregroundStyle(Theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                } else if store.proProduct == nil {
                    Text("App Store에서 지역별 가격을 불러와야 구매할 수 있습니다.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                    Button("가격 다시 불러오기") {
                        Task { await store.loadProduct() }
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 44))
                    .disabled(store.isRestoring)
                }
            }

            Button(store.isRestoring ? "구매 복원 중…" : L10n.Pro.restorePurchases) {
                Task { await store.restorePurchases() }
            }
            .buttonStyle(SecondaryButtonStyle(height: 44))
            .disabled(store.isLoading || store.isPurchasing || store.isRestoring)

            if let message = store.errorMessage {
                Text(message).font(.footnote).foregroundStyle(Theme.danger)
            }
            if let message = store.statusMessage {
                Text(message).font(.footnote).foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

struct ProLockBadge: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.led)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.led.opacity(0.14), in: Capsule())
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
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.positive)
                    Text("PIEMU Pro 사용 중").font(.subheadline.weight(.medium))
                    Spacer()
                }
            } else {
                Button {
                    Haptics.tap(.light)
                    showsPaywall = true
                } label: {
                    HStack(spacing: 10) {
                        Text("PIEMU Pro").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Spacer()
                        ProLockBadge()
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
        case .premiumSkins: return "ipad.landscape"
        case .icloudBackup: return "icloud.and.arrow.up"
        case .cheats: return "slider.horizontal.3"
        case .customCovers: return "photo"
        case .advancedGraphics: return "sparkles.tv"
        }
    }

    var detail: String {
        switch self {
        case .premiumSkins: return "미니멀 플렉스 스킨과 외부 .manicskin/.deltaskin 가져오기"
        case .icloudBackup: return "ZIP 내보내기 및 iCloud Drive 백업·복원"
        case .cheats: return "Gateway 치트 코드 등록 및 실시간 반영"
        case .customCovers: return "보관함 게임에 원하는 표지 이미지 지정"
        case .advancedGraphics: return "고배율 내부 해상도 및 텍스처 필터"
        }
    }
}
