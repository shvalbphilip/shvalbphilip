import XCTest

extension XCTestCase {
    /// Saves a named screenshot as a kept attachment so CI can export it from the result bundle.
    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
