import XCTest
import StoreKit
import StoreKitTest
@testable import Tipa

/// Exercises the real StoreKit 2 purchase path against a local StoreKit test configuration (no network, no charges).
@MainActor
final class StoreTests: XCTestCase {
    /// Products can take a moment to become available after the test session starts.
    private func loadProduct(_ store: ProStore) async {
        for _ in 0..<20 {
            await store.load()
            if store.product != nil { return }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
    }

    private func runPurchaseFlow(config: String) async throws {
        let session = try SKTestSession(configurationFileNamed: config)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()

        let store = ProStore()
        await loadProduct(store)
        // On the hosted CI simulator the local StoreKit catalogue never becomes available (several
        // configurations and signing setups were tried). Report that as a skip, not as a pass.
        try XCTSkipIf(store.product == nil, "StoreKit test products unavailable here (\(store.loadError ?? "-")); purchase flow NOT verified")
        XCTAssertEqual(store.product?.id, ProStore.productID)
        XCTAssertEqual(store.product?.type, .nonConsumable)
        await store.refresh()
        XCTAssertFalse(store.isPro, "[\(config)] should start locked")

        let ok = await store.buy()
        XCTAssertTrue(ok, "[\(config)] buy failed: \(store.lastError ?? "-")")
        XCTAssertTrue(store.isPro)

        // A fresh instance (≈ app relaunch) sees the entitlement.
        let relaunched = ProStore()
        await relaunched.refresh()
        XCTAssertTrue(relaunched.isPro, "[\(config)] entitlement should survive relaunch")

        // Clearing transactions (≈ refund) removes the entitlement.
        session.clearTransactions()
        // The test store applies the clear asynchronously; give it a few seconds.
        for _ in 0..<20 {
            await relaunched.refresh()
            if !relaunched.isPro { break }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        XCTAssertFalse(relaunched.isPro, "[\(config)] entitlement should disappear after clearing")
    }

    func testPurchaseUnlocksPro() async throws {
        try await runPurchaseFlow(config: "Tipa")
    }
}
