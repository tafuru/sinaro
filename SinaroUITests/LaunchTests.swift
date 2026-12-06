import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsAppName() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Sinaro"].exists)
    }
}
