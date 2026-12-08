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
  func testTappingConversationDismissesKeyboardAndKeepsDraft() {
    let app = XCUIApplication()
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let keyboard = app.keyboards.firstMatch
    let conversation = app.scrollViews["conversation-history"]
    input.tap()
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    input.typeText("A draft")
    app.descendants(matching: .any)["character-dialogue"].tap()
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    XCTAssertEqual(input.value as? String, "A draft")

    input.tap()
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    conversation.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)).tap()
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    XCTAssertEqual(input.value as? String, "A draft")
  }

  @MainActor
  func testDraggingConversationDismissesKeyboardWithoutJumpingToLatest() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-long-reply")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let keyboard = app.keyboards.firstMatch
    let conversation = app.scrollViews["conversation-history"]
    input.tap()
    input.typeText("What about the storm?")
    app.buttons["送信"].tap()
    finishTestReply(in: app)
    let reply = app.descendants(matching: .any).matching(identifier: "character-dialogue")
      .matching(NSPredicate(format: "label CONTAINS %@", "The storm is still")).firstMatch
    XCTAssertTrue(reply.waitForExistence(timeout: 6))

    input.tap()
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    input.typeText("A draft")
    let previousReplyTop = reply.frame.minY
    let start = conversation.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
    let end = conversation.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
    start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    XCTAssertLessThan(reply.frame.minY, previousReplyTop)
    XCTAssertGreaterThan(reply.frame.maxY, conversation.frame.maxY)
    XCTAssertEqual(input.value as? String, "A draft")
  }

  @MainActor
  func testFailedReplyCanBeRetriedWithoutShiftingConversation() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-failed-reply")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let send = app.buttons["送信"]
    let openingReply = app.descendants(matching: .any)["character-dialogue"]
    let waiting = app.descendants(matching: .any)["conversation-waiting"]
    let error = app.staticTexts["conversation-issue"]

    input.tap()
    input.typeText("Retry this")
    send.tap()
    XCTAssertTrue(waiting.waitForExistence(timeout: 10))
    let leadingEdge = waiting.frame.minX
    XCTAssertGreaterThan(leadingEdge, 0)
    finishTestReply(in: app)
    XCTAssertTrue(error.waitForExistence(timeout: 10))
    XCTAssertEqual(input.value as? String, "Retry this")

    send.tap()
    XCTAssertTrue(waiting.waitForExistence(timeout: 10))
    XCTAssertEqual(waiting.frame.minX, leadingEdge, accuracy: 1)
    XCTAssertGreaterThanOrEqual(openingReply.frame.minX, 0)
    finishTestReply(in: app)
    XCTAssertTrue(error.waitForExistence(timeout: 10))
    XCTAssertEqual(input.value as? String, "Retry this")
    XCTAssertFalse(app.descendants(matching: .any)["player-dialogue"].exists)
    XCTAssertTrue(send.isEnabled)
  }

  @MainActor
  func testLongReplyStartsInsideConversationViewport() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-long-reply")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    input.tap()
    input.typeText("Tell me about the weather.")
    app.buttons["送信"].tap()
    finishTestReply(in: app)

    let replies = app.descendants(matching: .any).matching(identifier: "character-dialogue")
    let reply = replies.matching(NSPredicate(format: "label CONTAINS %@", "The storm is still"))
      .firstMatch
    XCTAssertTrue(reply.waitForExistence(timeout: 6))
    let conversation = app.scrollViews["conversation-history"]
    let visibleStart = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        let viewport = conversation.frame
        let frame = reply.frame
        return frame.height > viewport.height
          && frame.minY >= viewport.minY - 2
          && frame.minY < viewport.minY + 150
      }, object: nil)
    XCTAssertEqual(
      XCTWaiter.wait(for: [visibleStart], timeout: 6), .completed,
      "Reply: " + String(describing: reply.frame) + ", viewport: "
        + String(describing: conversation.frame))
  }

  @MainActor
  func testNewReplyDoesNotMoveReaderAwayFromEarlierMessages() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-long-reply")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let send = app.buttons["送信"]
    let conversation = app.scrollViews["conversation-history"]
    let opening = app.descendants(matching: .any).matching(identifier: "character-dialogue")
      .matching(NSPredicate(format: "label CONTAINS %@", "いらっしゃい。")).firstMatch

    input.tap()
    input.typeText("What about the storm?")
    send.tap()
    finishTestReply(in: app)
    let longReply = app.descendants(matching: .any).matching(identifier: "character-dialogue")
      .matching(NSPredicate(format: "label CONTAINS %@", "The storm is still")).firstMatch
    XCTAssertTrue(longReply.waitForExistence(timeout: 6))

    input.tap()
    input.typeText("Is it easing?")
    send.tap()
    let waiting = app.descendants(matching: .any)["conversation-waiting"]
    XCTAssertTrue(waiting.waitForExistence(timeout: 6))

    for _ in 0..<4 {
      if opening.exists && opening.frame.minY >= conversation.frame.minY {
        break
      }
      conversation.swipeDown(velocity: .fast)
    }
    XCTAssertTrue(opening.exists)
    let readingPosition = opening.frame.minY - conversation.frame.minY
    XCTAssertGreaterThanOrEqual(readingPosition, 0)
    XCTAssertLessThan(readingPosition, conversation.frame.height / 2)

    finishTestReply(in: app)
    let replyFinished = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in input.isEnabled }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [replyFinished], timeout: 20), .completed)
    XCTAssertTrue(opening.exists)
    XCTAssertEqual(opening.frame.minY - conversation.frame.minY, readingPosition, accuracy: 8)
  }

  @MainActor
  private func finishTestReply(in app: XCUIApplication) {
    // 遅い CI でも返信待ちを観測できるよう、画面の確認後に応答を完了させる。
    let finish = app.buttons["finish-test-reply"]
    XCTAssertTrue(finish.waitForExistence(timeout: 10))
    finish.tap()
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
