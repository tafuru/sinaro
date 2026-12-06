import FoundationModels
import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsAppName() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Sinaro"].exists)
        XCTAssertTrue(app.staticTexts["ユキ · 山小屋の番人"].exists)
    }

    @MainActor
    func testSendBecomesAvailableAfterEnteringMessage() {
        let app = XCUIApplication()
        app.launch()

        let sendButton = app.buttons["送信"]
        XCTAssertFalse(sendButton.isEnabled)

        let input = app.descendants(matching: .any)["conversation-input"]
        input.tap()
        input.typeText("Hello")

        XCTAssertTrue(sendButton.isEnabled)
    }

    @MainActor
    func testUnavailableModelShowsGuidanceAndKeepsInput() throws {
        guard case .unavailable = SystemLanguageModel.default.availability else {
            throw XCTSkip("This check requires an unavailable system model.")
        }

        let app = XCUIApplication()
        app.launch()

        let input = app.descendants(matching: .any)["conversation-input"]
        input.tap()
        input.typeText("Hello")
        let sendButton = app.buttons["送信"]
        sendButton.tap()

        XCTAssertTrue(app.staticTexts["conversation-issue"].waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, "Hello")
        XCTAssertTrue(sendButton.isEnabled)
    }
}
