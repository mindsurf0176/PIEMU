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
                VStack(alignment: .leading, spacing: 24) {
                    header
                    featureList
                    purchaseActions
                    Text("PIEMU는 GPL-3.0-or-later 오픈소스 앱이에요. 추적과 분석을 하지 않으며, 결제는 Apple이 처리해요.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.close) { dismiss() }
                }
            }
            .tint(.primary)
        }
        .task { await store.loadProduct() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.Pro.title)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            Text(L10n.Pro.oneTimePurchase)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.raised, in: Capsule())
            Text("게임 불러오기와 플레이는 무료예요.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var featureList: some View {
        VStack(spacing: 0) {
            ForEach(ProFeature.allCases) { feature in
                Label {
                    Text(feature.title)
                        .fontWeight(feature == highlightedFeature ? .semibold : .regular)
                } icon: {
                    Image(systemName: feature.symbol)
                        .frame(width: 26)
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(feature == highlightedFeature ? Theme.accent.opacity(0.18) : Color.clear)
                if feature != ProFeature.allCases.last {
                    Divider().overlay(Theme.separator).padding(.leading, 14)
                }
            }
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
    }

    private var purchaseActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isPro {
                Label("PIEMU Pro 사용 중", systemImage: "checkmark.circle.fill")
                    .font(.headline)
            } else {
                let priceText = store.proProduct.map { "Pro 구매 · \($0.displayPrice)" } ?? "Pro 구매"
                let canPurchase = store.proProduct != nil && !store.isPurchasing && !store.isRestoring
                Button {
                    Task { await store.purchasePro() }
                } label: {
                    Text(store.isPurchasing ? "구매 처리 중…" : priceText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canPurchase)
                .opacity(canPurchase ? 1 : 0.55)

                if store.isLoading {
                    ProgressView("App Store 가격 확인 중…")
                } else if store.proProduct == nil {
                    Text("App Store에서 지역별 가격을 불러와야 구매할 수 있어요.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                    Button("가격 다시 불러오기") {
                        Task { await store.loadProduct() }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(store.isRestoring)
                }
            }

            Button(store.isRestoring ? "구매 복원 중…" : L10n.Pro.restorePurchases) {
                Task { await store.restorePurchases() }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(store.isLoading || store.isPurchasing || store.isRestoring)

            if let message = store.errorMessage {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.footnote)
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
        Label("Pro", systemImage: "lock.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.accent, in: Capsule())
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
                Label("PIEMU Pro 사용 중", systemImage: "checkmark.circle.fill")
            } else {
                Button {
                    showsPaywall = true
                } label: {
                    HStack {
                        Text("PIEMU Pro 알아보기")
                        Spacer()
                        ProLockBadge()
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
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
        case .premiumSkins: return "paintbrush.pointed"
        case .icloudBackup: return "icloud"
        case .cheats: return "slider.horizontal.3"
        case .customCovers: return "photo"
        case .advancedGraphics: return "gauge"
        }
    }
}
