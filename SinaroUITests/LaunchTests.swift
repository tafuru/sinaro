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
  func testEditedMessageOnlyReplacesLaterTurnsAfterSuccessfulReply() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-message-edit")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let replies = app.descendants(matching: .any).matching(identifier: "character-dialogue")
    func reply(containing text: String) -> XCUIElement {
      replies.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    for prompt in ["First prompt", "Second prompt", "Later prompt"] {
      input.tap()
      input.typeText(prompt)
      app.buttons["送信"].tap()
      finishTestReply(in: app)
      XCTAssertTrue(reply(containing: "Reply to " + prompt).waitForExistence(timeout: 6))
    }

    XCTAssertFalse(app.buttons.matching(identifier: "copy-character-message").firstMatch.exists)
    XCTAssertTrue(app.buttons.matching(identifier: "copy-player-message").firstMatch.exists)

    let edits = app.buttons.matching(identifier: "edit-player-message")
    let secondEdit = edits.element(boundBy: 1)
    input.tap()
    input.typeText("Unsent draft")
    secondEdit.tap()
    XCTAssertEqual(input.value as? String, "Second prompt")
    app.buttons["編集を取り消す"].tap()
    XCTAssertEqual(input.value as? String, "Unsent draft")
    XCTAssertTrue(reply(containing: "Reply to Later prompt").exists)

    secondEdit.tap()
    input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Second prompt".count))
    input.typeText("Revised prompt")
    app.buttons["再送"].tap()
    app.alerts.buttons["戻る"].tap()
    XCTAssertEqual(input.value as? String, "Revised prompt")
    XCTAssertTrue(reply(containing: "Reply to Later prompt").exists)

    app.buttons["再送"].tap()
    app.alerts.buttons["再送して置き換える"].tap()
    finishTestReply(in: app)
    XCTAssertTrue(app.staticTexts["conversation-issue"].waitForExistence(timeout: 6))
    XCTAssertTrue(reply(containing: "Reply to Later prompt").exists)
    XCTAssertEqual(input.value as? String, "Revised prompt")

    app.buttons["再送"].tap()
    app.alerts.buttons["再送して置き換える"].tap()
    finishTestReply(in: app)
    XCTAssertTrue(reply(containing: "Revised reply").waitForExistence(timeout: 6))
    XCTAssertTrue(reply(containing: "Reply to First prompt").exists)
    XCTAssertFalse(reply(containing: "Reply to Second prompt").exists)
    XCTAssertFalse(reply(containing: "Reply to Later prompt").exists)
    XCTAssertEqual(input.value as? String, "Unsent draft")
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
