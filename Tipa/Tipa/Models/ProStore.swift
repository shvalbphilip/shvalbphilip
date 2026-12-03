import StoreKit
import SwiftUI

/// StoreKit 2 one-time unlock. No server: entitlement is read from the device's verified transactions.
@MainActor
final class ProStore: ObservableObject {
    static let productID = "app.tipa.pro.lifetime"

    @Published private(set) var product: Product?
    @Published private(set) var purchased = false
    @Published private(set) var loadFailed = false
    /// Technical reason for the last failed product load (diagnostics only, never shown as-is).
    private(set) var loadError: String?
    @Published var busy = false
    @Published var lastError: String?
    /// Launch-argument / debug override, never set in a store build.
    @Published var forced = false

    private var updates: Task<Void, Never>?

    var isPro: Bool { purchased || forced }
    var displayPrice: String { product?.displayPrice ?? "₪39.90" }

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result {
                    await t.finish()
                    await self?.refresh()
                }
            }
        }
        Task { await load(); await refresh() }
    }

    func load() async {
        do {
            product = try await Product.products(for: [Self.productID]).first
            loadFailed = product == nil
            if product == nil { loadError = "no product returned" }
        } catch {
            loadFailed = true
            loadError = String(describing: error)
        }
    }

    func refresh() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil { owned = true }
        }
        purchased = owned
    }

    @discardableResult
    func buy() async -> Bool {
        guard let product else {
            lastError = T("החנות לא זמינה כרגע. נסו שוב מאוחר יותר.", "The store is unavailable right now. Try again later.")
            return false
        }
        busy = true
        defer { busy = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let t) = verification {
                    await t.finish()
                    await refresh()
                    return purchased
                }
                lastError = T("לא הצלחנו לאמת את הרכישה.", "We couldn't verify the purchase.")
                return false
            case .userCancelled:
                return false
            case .pending:
                lastError = T("הרכישה ממתינה לאישור.", "The purchase is pending approval.")
                return false
            @unknown default:
                return false
            }
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do { try await AppStore.sync() } catch { lastError = error.localizedDescription }
        await refresh()
        if !purchased && lastError == nil {
            lastError = T("לא נמצאה רכישה קודמת בחשבון הזה.", "No previous purchase found for this account.")
        }
    }
}
