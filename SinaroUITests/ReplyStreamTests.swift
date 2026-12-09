import XCTest

final class ReplyStreamTests: XCTestCase {
  func testOnlyCompleteBlocksArePublishedInOrder() throws {
    var decoder = ReplyDecoder()
    XCTAssertEqual(try decoder.append("N|扉の奥"), [])
    XCTAssertEqual(decoder.narrationPreview, "扉の奥")
    XCTAssertEqual(try decoder.append("で音がする。\nD|待って"), [.narration("扉の奥で音がする。")])
    XCTAssertNil(decoder.narrationPreview)
    XCTAssertEqual(try decoder.append("。\nEND"), [.dialogue("待って。")])
    try decoder.finish()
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
