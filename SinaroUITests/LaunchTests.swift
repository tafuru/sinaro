import FoundationModels
import XCTest

final class LaunchTests: XCTestCase {
  @MainActor
  func testLaunchShowsStoryAndSeparatesNarrationFromDialogue() {
    let app = XCUIApplication()
    app.launch()

    XCTAssertTrue(app.staticTexts["吹雪の山小屋"].exists)
    XCTAssertTrue(app.staticTexts["ユキ · 山小屋の番人"].exists)
    XCTAssertEqual(app.staticTexts["scene-narration"].label, "扉を開けると、薪のはぜる音がした。")
    let openingDialogue = app.descendants(matching: .any)["character-dialogue"]
    XCTAssertTrue(openingDialogue.label.contains("いらっしゃい。"))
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
