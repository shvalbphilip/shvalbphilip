import XCTest
import StoreKit
import StoreKitTest
@testable import Tipa

/// Exercises the real StoreKit 2 purchase path against the local StoreKit test configuration (no network, no charges).
@MainActor
final class StoreTests: XCTestCase {
    func testPurchaseUnlocksPro() async throws {
        let session = try SKTestSession(configurationFileNamed: "Tipa")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()

        let store = ProStore()
        await store.load()
        XCTAssertNotNil(store.product, "product should load from Tipa.storekit")
        XCTAssertEqual(store.product?.id, ProStore.productID)
        XCTAssertEqual(store.product?.type, .nonConsumable)
        await store.refresh()
        XCTAssertFalse(store.isPro)

        let ok = await store.buy()
        XCTAssertTrue(ok)
        XCTAssertTrue(store.isPro)

        // A fresh instance (≈ app relaunch) sees the entitlement.
        let relaunched = ProStore()
        await relaunched.refresh()
        XCTAssertTrue(relaunched.isPro)

        // Refund → entitlement disappears.
        session.clearTransactions()
        await relaunched.refresh()
        XCTAssertFalse(relaunched.isPro)
    }
}
