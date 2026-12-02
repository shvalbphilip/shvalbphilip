import XCTest

final class SmokeUITests: XCTestCase {
    func testLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest"]
        app.launch()
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 20))
        shot("probe-01")
        app.buttons["Glass"].tap()
        shot("probe-02")
    }
}
