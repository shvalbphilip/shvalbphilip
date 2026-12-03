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
        guard store.product != nil else {
            return XCTFail("[\(config)] product did not load: \(store.loadError ?? "-")")
        }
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
        await relaunched.refresh()
        XCTAssertFalse(relaunched.isPro, "[\(config)] entitlement should disappear after clearing")
    }

    func testPurchaseUnlocksPro() async throws {
        try await runPurchaseFlow(config: "Tipa")
    }

    func testPurchaseUnlocksProAltConfig() async throws {
        try await runPurchaseFlow(config: "TipaAlt")
    }
}
