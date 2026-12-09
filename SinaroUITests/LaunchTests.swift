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
    XCTAssertTrue(keyboard.waitForExistence(timeout: 8))
    input.typeText("What about the storm?")
    let send = app.buttons["送信"]
    guard send.isEnabled else {
      XCTFail("Typed message did not enable the send button.")
      return
    }
    send.tap()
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
  func testPartialReplyRollsBackAndRetryCommitsTheCompleteTurn() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-partial-reply")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let keyboard = app.keyboards.firstMatch
    input.tap()
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    input.typeText("Open the door?")
    app.buttons["送信"].tap()

    let partial = app.descendants(matching: .any).matching(identifier: "scene-narration")
      .matching(NSPredicate(format: "label CONTAINS %@", "雪が窓を")).firstMatch
    XCTAssertTrue(partial.waitForExistence(timeout: 8))
    XCTAssertFalse(app.descendants(matching: .any)["conversation-waiting"].exists)
    XCTAssertEqual(partial.label, "雪が窓を")
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    finishTestReply(in: app)
    XCTAssertTrue(app.staticTexts["conversation-issue"].waitForExistence(timeout: 8))
    XCTAssertTrue(partial.waitForNonExistence(timeout: 5))
    XCTAssertEqual(input.value as? String, "Open the door?")
    XCTAssertFalse(keyboard.exists)

    app.buttons["送信"].tap()
    XCTAssertTrue(partial.waitForExistence(timeout: 8))
    finishTestReply(in: app)
    let replies = app.descendants(matching: .any).matching(identifier: "character-dialogue")
    XCTAssertTrue(
      replies.matching(NSPredicate(format: "label CONTAINS %@", "ユキが答えた。"))
        .firstMatch.waitForExistence(timeout: 8))

    XCTAssertTrue(partial.label.contains("雪が窓を打つ。"))
    XCTAssertTrue(partial.label.contains("薪がはぜる。"))
    XCTAssertFalse(partial.label.contains("風がやんだ。"))
    let laterNarration = app.descendants(matching: .any).matching(identifier: "scene-narration")
      .matching(NSPredicate(format: "label CONTAINS %@", "風がやんだ。")).firstMatch
    XCTAssertTrue(laterNarration.exists)
    XCTAssertFalse(keyboard.exists)

    input.tap()
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    input.typeText("What happens now?")
    app.buttons["送信"].tap()
    finishTestReply(in: app)
    XCTAssertTrue(
      replies.matching(NSPredicate(format: "label CONTAINS %@", "前の描写を引き継いだ。"))
        .firstMatch.waitForExistence(timeout: 8))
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

    XCTAssertTrue(openingReply.waitForExistence(timeout: 8))
    let openingLeadingEdge = openingReply.frame.minX

    input.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
    input.typeText("Retry this")
    XCTAssertTrue(send.isEnabled)
    send.tap()
    XCTAssertTrue(waiting.waitForExistence(timeout: 10))
    let leadingEdge = waiting.frame.minX
    XCTAssertGreaterThan(leadingEdge, 0)
    finishTestReply(in: app)
    XCTAssertTrue(error.waitForExistence(timeout: 10))
    XCTAssertEqual(input.value as? String, "Retry this")
    XCTAssertEqual(openingReply.frame.minX, openingLeadingEdge, accuracy: 1)

    send.tap()
    XCTAssertTrue(waiting.waitForExistence(timeout: 10))
    XCTAssertEqual(waiting.frame.minX, leadingEdge, accuracy: 1)
    XCTAssertEqual(openingReply.frame.minX, openingLeadingEdge, accuracy: 1)
    finishTestReply(in: app)
    XCTAssertTrue(error.waitForExistence(timeout: 10))
    XCTAssertEqual(input.value as? String, "Retry this")
    XCTAssertEqual(openingReply.frame.minX, openingLeadingEdge, accuracy: 1)
    XCTAssertFalse(app.descendants(matching: .any)["player-dialogue"].exists)
    XCTAssertTrue(send.isEnabled)
  }

  @MainActor
  func testLongReplyStartsInsideConversationViewport() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-long-reply")
    app.launch()

    let opening = app.descendants(matching: .any).matching(identifier: "scene-narration")
      .firstMatch
    XCTAssertTrue(opening.waitForExistence(timeout: 6))
    let initialContentTop = opening.frame.minY
    let player = app.descendants(matching: .any)["player-dialogue"]

    let input = app.descendants(matching: .any)["conversation-input"]
    input.tap()
    input.typeText("Tell me about the weather.")
    app.buttons["送信"].tap()
    finishTestReply(in: app)

    let replies = app.descendants(matching: .any).matching(identifier: "character-dialogue")
    let reply = replies.matching(NSPredicate(format: "label CONTAINS %@", "The storm is still"))
      .firstMatch
    XCTAssertTrue(reply.waitForExistence(timeout: 6))
    let visibleStart = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        let playerFrame = player.frame
        let replyTop = reply.frame.minY
        return abs(playerFrame.minY - initialContentTop) < 24
          && replyTop >= playerFrame.maxY
          && replyTop - playerFrame.maxY < 48
      }, object: nil)
    XCTAssertEqual(
      XCTWaiter.wait(for: [visibleStart], timeout: 6), .completed,
      "Reply: \(reply.frame), player: \(player.frame), initial content top: \(initialContentTop)")
  }

  @MainActor
  func testOpeningKeyboardKeepsTheLatestReplyVisibleAtTheBottom() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-long-reply")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let keyboard = app.keyboards.firstMatch
    let conversation = app.scrollViews["conversation-history"]
    let reply = sendLongReply(in: app)
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 8))
    for _ in 0..<4 {
      if reply.exists && abs(conversation.frame.maxY - reply.frame.maxY - 12) < 8 {
        break
      }
      conversation.swipeUp(velocity: .fast)
    }
    XCTAssertTrue(reply.exists)
    XCTAssertEqual(conversation.frame.maxY - reply.frame.maxY, 12, accuracy: 8)
    let previousHeight = conversation.frame.height

    input.tap()
    XCTAssertTrue(keyboard.waitForExistence(timeout: 8))
    let bottomVisible = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        conversation.frame.height < previousHeight
          && reply.exists && abs(conversation.frame.maxY - reply.frame.maxY - 12) < 8
      }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [bottomVisible], timeout: 6), .completed)
  }

  @MainActor
  func testOpeningKeyboardKeepsEarlierMessagesInPlace() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-long-reply")
    app.launch()

    let conversation = app.scrollViews["conversation-history"]
    let opening = app.descendants(matching: .any).matching(identifier: "character-dialogue")
      .matching(NSPredicate(format: "label CONTAINS %@", "いらっしゃい。")).firstMatch
    let reply = sendLongReply(in: app)
    conversation.swipeDown(velocity: .fast)
    XCTAssertTrue(opening.waitForExistence(timeout: 8))
    XCTAssertGreaterThan(reply.frame.maxY, conversation.frame.maxY)
    let readingPosition = opening.frame.minY - conversation.frame.minY
    let previousHeight = conversation.frame.height

    app.descendants(matching: .any)["conversation-input"].tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
    let positionPreserved = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        conversation.frame.height < previousHeight
          && opening.exists
          && abs(opening.frame.minY - conversation.frame.minY - readingPosition) < 8
          && reply.exists && reply.frame.maxY > conversation.frame.maxY
      }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [positionPreserved], timeout: 6), .completed)
  }

  @MainActor
  private func sendLongReply(in app: XCUIApplication) -> XCUIElement {
    let input = app.descendants(matching: .any)["conversation-input"]
    input.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
    input.typeText("Tell me about the weather.")
    let send = app.buttons["送信"]
    XCTAssertTrue(send.isEnabled)
    send.tap()
    finishTestReply(in: app)
    let reply = app.descendants(matching: .any).matching(identifier: "character-dialogue")
      .matching(NSPredicate(format: "label CONTAINS %@", "The storm is still")).firstMatch
    XCTAssertTrue(reply.waitForExistence(timeout: 8))
    return reply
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
  func testSidebarSwitchesScreensAndKeepsDraft() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-model-switch")
    app.launch()

    let models = app.buttons["モデル"]
    let conversation = app.buttons["会話"]
    XCTAssertTrue(models.waitForExistence(timeout: 8))
    models.tap()
    XCTAssertTrue(app.buttons["download-gemma-e2b"].waitForExistence(timeout: 8))
    XCTAssertTrue(models.exists)
    XCTAssertTrue(conversation.exists)

    conversation.tap()
    let input = app.descendants(matching: .any)["conversation-input"]
    XCTAssertTrue(input.waitForExistence(timeout: 8))
    input.tap()
    input.typeText("A draft")

    app.buttons["conversation-model-picker"].tap()
    app.buttons["Gemma 4 E2B"].tap()
    XCTAssertTrue(app.buttons["download-gemma-e2b"].waitForExistence(timeout: 8))
    XCTAssertFalse(app.keyboards.firstMatch.exists)
    conversation.tap()
    XCTAssertTrue(input.waitForExistence(timeout: 8))
    XCTAssertEqual(input.value as? String, "A draft")
  }

  @MainActor
  func testModelDownloadCanRecoverAndSwitchWithConversationHistory() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-model-switch")
    app.launch()

    let input = app.descendants(matching: .any)["conversation-input"]
    let picker = app.buttons["conversation-model-picker"]
    let send = app.buttons["送信"]
    input.tap()
    input.typeText("My name is Aoi")
    send.tap()
    let replies = app.descendants(matching: .any).matching(identifier: "character-dialogue")
    XCTAssertTrue(
      replies.matching(NSPredicate(format: "label CONTAINS %@", "Apple reply"))
        .firstMatch.waitForExistence(timeout: 10))

    picker.tap()
    app.buttons["Gemma 4 E4B"].tap()
    let download = app.buttons["download-gemma"]
    XCTAssertTrue(download.waitForExistence(timeout: 8))
    download.tap()
    XCTAssertTrue(app.descendants(matching: .any)["gemma-download-progress"].exists)
    app.buttons["キャンセル"].tap()
    XCTAssertTrue(download.waitForExistence(timeout: 8))

    download.tap()
    app.buttons["Fail test download"].tap()
    let retry = app.buttons["再試行"]
    XCTAssertTrue(retry.waitForExistence(timeout: 8))
    retry.tap()
    app.buttons["Complete test download"].tap()
    app.buttons["会話"].tap()
    XCTAssertTrue(picker.label.contains("Apple Intelligence"))

    input.tap()
    input.typeText("What is my name?")
    picker.tap()
    app.buttons["Gemma 4 E4B"].tap()
    XCTAssertTrue(picker.label.contains("Gemma 4 E4B"))
    XCTAssertEqual(input.value as? String, "What is my name?")
    send.tap()
    XCTAssertTrue(
      replies.matching(NSPredicate(format: "label CONTAINS %@", "Gemma remembers Aoi"))
        .firstMatch.waitForExistence(timeout: 10))
  }

  @MainActor
  func testE2BDownloadShowsSizeAndCanBeRemovedWithoutRemovingE4B() {
    let app = XCUIApplication()
    app.launchArguments.append("-ui-test-model-switch")
    app.launch()

    let picker = app.buttons["conversation-model-picker"]
    picker.tap()
    app.buttons["Gemma 4 E2B"].tap()
    let e2b = app.buttons["download-gemma-e2b"]
    let e4b = app.buttons["download-gemma"]
    XCTAssertTrue(e2b.waitForExistence(timeout: 8))
    e2b.tap()
    let progress = app.descendants(matching: .any)["gemma-e2b-download-progress"]
    XCTAssertTrue(progress.waitForExistence(timeout: 8))
    app.buttons["Complete test download"].tap()
    XCTAssertTrue(e4b.waitForExistence(timeout: 8))
    e4b.tap()
    app.buttons["Complete test download"].tap()

    app.buttons["会話"].tap()
    picker.tap()
    app.buttons["Gemma 4 E2B"].tap()
    XCTAssertTrue(picker.label.contains("Gemma 4 E2B"))
    app.buttons["モデル"].tap()
    app.buttons["remove-gemma-e2b"].tap()
    app.buttons["confirm-model-removal"].firstMatch.tap()
    XCTAssertTrue(e2b.waitForExistence(timeout: 8))
    XCTAssertTrue(app.buttons["remove-gemma"].exists)
    app.buttons["会話"].tap()
    XCTAssertTrue(picker.label.contains("Apple Intelligence"))
  }

  @MainActor
  func testGemmaInsufficientMemoryKeepsDraft() {
    let app = XCUIApplication()
    app.launchArguments += ["-ui-test-model-switch", "-ui-test-gemma-insufficient-memory"]
    app.launch()

    let picker = app.buttons["conversation-model-picker"]
    picker.tap()
    app.buttons["Gemma 4 E4B"].tap()
    let download = app.buttons["download-gemma"]
    XCTAssertTrue(download.waitForExistence(timeout: 8))
    download.tap()
    app.buttons["Complete test download"].tap()
    app.buttons["会話"].tap()
    picker.tap()
    app.buttons["Gemma 4 E4B"].tap()

    let input = app.descendants(matching: .any)["conversation-input"]
    input.tap()
    input.typeText("What is my name?")
    app.buttons["送信"].tap()
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(
          format: "label CONTAINS %@", "Gemma を読み込むためのメモリが不足しています")
      ).firstMatch.waitForExistence(timeout: 10))
    XCTAssertEqual(input.value as? String, "What is my name?")
    picker.tap()
    app.buttons["Apple Intelligence"].tap()
    XCTAssertTrue(picker.label.contains("Apple Intelligence"))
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
