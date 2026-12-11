import Combine
import Foundation
import StoreKit

enum ProFeature: String, CaseIterable, Identifiable {
    case premiumSkins
    case icloudBackup
    case cheats
    case customCovers
    case advancedGraphics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .premiumSkins: return L10n.Pro.premiumSkins
        case .icloudBackup: return L10n.Pro.cloudBackup
        case .cheats: return L10n.Pro.cheats
        case .customCovers: return L10n.Pro.customCovers
        case .advancedGraphics: return L10n.Pro.advancedGraphics
        }
    }
}

@MainActor
final class StoreManager: ObservableObject {
    static let shared = StoreManager()
    static let proProductID = "com.minseo.piemu.pro"

    @Published private(set) var isPro: Bool
    @Published private(set) var proProduct: Product?
    @Published private(set) var isLoading = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var statusMessage: String?

    private static let cacheKey = "store.proEntitled"
    private var updatesTask: Task<Void, Never>?
    private var entitlementRefresh: Task<Bool, Never>?

    private init() {
        isPro = UserDefaults.standard.bool(forKey: Self.cacheKey)
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                guard case .verified(let transaction) = result,
                      transaction.productID == Self.proProductID,
                      transaction.productType == .nonConsumable else { continue }
                let entitled = await self.deliver(transaction)
                if !self.isPurchasing, !self.isRestoring {
                    if entitled {
                        self.errorMessage = nil
                        self.statusMessage = "PIEMU Pro가 활성화됐어요."
                    } else if transaction.revocationDate != nil {
                        self.statusMessage = nil
                    }
                }
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    // Save backup (ZIP/iCloud) is always free to avoid App Store Guideline 4.10 (no charging for iCloud storage).
    func isUnlocked(_ feature: ProFeature) -> Bool {
        if feature == .icloudBackup { return true }
        return isPro
    }

    func loadProduct() async {
        guard !isPro, proProduct == nil, !isLoading, !isPurchasing, !isRestoring else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let products = try await Product.products(for: [Self.proProductID])
            proProduct = products.first { $0.id == Self.proProductID && $0.type == .nonConsumable }
            if proProduct == nil {
                errorMessage = "App Store에서 Pro 상품을 찾을 수 없어요. 잠시 후 다시 시도해 주세요."
            }
        } catch {
            if !Task.isCancelled {
                errorMessage = "Pro 가격을 불러오지 못했어요. 연결을 확인하고 다시 시도해 주세요."
            }
        }
    }

    func purchasePro() async {
        guard !isPro, !isLoading, !isPurchasing, !isRestoring, let proProduct else { return }
        isPurchasing = true
        errorMessage = nil
        statusMessage = nil
        defer { isPurchasing = false }

        do {
            switch try await proProduct.purchase() {
            case .success(.verified(let transaction))
                where transaction.productID == Self.proProductID && transaction.productType == .nonConsumable:
                if await deliver(transaction) {
                    statusMessage = "PIEMU Pro가 활성화됐어요."
                } else {
                    errorMessage = "Pro 사용 권한을 확인하지 못했어요. 구매 복원을 시도해 주세요."
                }
            case .success:
                errorMessage = "구매를 확인하지 못했어요. 구매 복원을 시도해 주세요."
            case .pending:
                statusMessage = "구매 승인 대기 중이에요. 승인이 완료되면 Pro가 활성화돼요."
            case .userCancelled:
                break
            @unknown default:
                errorMessage = "구매 결과를 확인하지 못했어요. 구매 복원을 시도해 주세요."
            }
        } catch {
            errorMessage = "구매를 완료하지 못했어요. 잠시 후 다시 시도해 주세요."
        }
    }

    func restorePurchases() async {
        guard !isLoading, !isPurchasing, !isRestoring else { return }
        isRestoring = true
        errorMessage = nil
        statusMessage = nil
        defer { isRestoring = false }

        do {
            try await AppStore.sync()
            let restored = await refreshEntitlements()
            statusMessage = restored
                ? "PIEMU Pro 구매를 복원했어요."
                : "이 Apple 계정에서 복원할 Pro 구매를 찾지 못했어요."
        } catch {
            errorMessage = "구매를 복원하지 못했어요. Apple 계정과 연결을 확인하고 다시 시도해 주세요."
        }
    }

    private func deliver(_ transaction: Transaction) async -> Bool {
        let entitled = await refreshEntitlements()
        // A verified purchase stays unfinished if we couldn't confirm delivery. StoreKit can retry it.
        if entitled || transaction.revocationDate != nil {
            await transaction.finish()
        }
        return entitled
    }

    @discardableResult
    private func refreshEntitlements() async -> Bool {
        // Serialize snapshots so a startup check cannot overwrite a newer purchase or refund.
        let previous = entitlementRefresh
        let refresh = Task { [weak self] in
            _ = await previous?.value
            guard let self else { return false }
            let entitled = await self.hasVerifiedEntitlement()
            if self.isPro != entitled { self.isPro = entitled }
            UserDefaults.standard.set(entitled, forKey: Self.cacheKey)
            return entitled
        }
        entitlementRefresh = refresh
        return await refresh.value
    }

    private func hasVerifiedEntitlement() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == Self.proProductID,
                  transaction.productType == .nonConsumable,
                  transaction.revocationDate == nil else { continue }
            return true
        }
        return false
    }
}
