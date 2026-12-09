import XCTest

final class ReplyStreamTests: XCTestCase {
  func testHistoryUsesPlainTextOrTaggedBlocksForTheSelectedModel() {
    let turn = ConversationTurn(
      prompt: "扉に近づく。",
      blocks: [.narration("風が鳴る。"), .dialogue("待って。"), .dialogue("「危ないよ。」")])

    XCTAssertEqual(turn.plainReply, "風が鳴る。\n\n「待って。」\n\n「危ないよ。」")
    XCTAssertEqual(turn.taggedReply, "N|風が鳴る。\nD|待って。\nD|「危ないよ。」\nEND")
  }

  func testOnlyCompleteBlocksArePublishedInOrder() throws {
    var decoder = ReplyDecoder()
    XCTAssertEqual(try decoder.append("N|扉の奥"), [])
    XCTAssertEqual(decoder.narrationPreview, "扉の奥")
    XCTAssertEqual(try decoder.append("で音がする。\nD|待って"), [.narration("扉の奥で音がする。")])
    XCTAssertNil(decoder.narrationPreview)
    XCTAssertEqual(try decoder.append("。\nEND"), [.dialogue("待って。")])
    try decoder.finish()
  }

  @MainActor
  func testStalledReplyFailsAfterPublishingNarration() async {
    var events: [ReplyEvent] = []
    do {
      try await withReplyInactivityTimeout(.milliseconds(150), publish: { events.append($0) }) {
        forward in
        await forward(.narrationPreview("外は"))
        try await Task.sleep(for: .seconds(10))
      }
      XCTFail("Expected a stalled stream to time out.")
    } catch ReplyFailure.timedOut {
      XCTAssertEqual(events, [.narrationPreview("外は")])
    } catch {
      XCTFail("Unexpected error: \(error)")
    }
  }

  func testTruncatedReplyDoesNotComplete() throws {
    var decoder = ReplyDecoder()
    XCTAssertEqual(try decoder.append("N|雪が舞う。\nD|途"), [.narration("雪が舞う。")])
    XCTAssertThrowsError(try decoder.finish())
  }

  func testEmptyBlockAndUnexpectedTextAreRejected() {
    var decoder = ReplyDecoder()
    XCTAssertThrowsError(try decoder.append("D|  \n"))
    var another = ReplyDecoder()
    XCTAssertThrowsError(try another.append("本文\n"))
  }
}
