import Foundation
import XCTest

final class ModelStorageTests: XCTestCase {
  func testCleanupKeepsTransfersAwaitingVerificationAndInstalledModels() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let storage = ModelStorage(library: root, caches: root.appending(path: "Caches"))
    let downloading = UUID().uuidString
    let awaitingVerification = UUID().uuidString
    let abandoned = UUID().uuidString
    let retained = [
      storage.staging(downloading), storage.staging(awaitingVerification),
      root.appending(path: "installed"),
    ]
    let orphan = storage.staging(abandoned)
    for directory in retained + [orphan] { try writeFixture(in: directory) }

    storage.discardOrphanedTransfers(keeping: [downloading, awaitingVerification])

    XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path(percentEncoded: false)))
    for directory in retained {
      XCTAssertEqual(
        try Data(contentsOf: directory.appending(path: "fixture")), Data("model".utf8))
    }
  }

  func testRemovingModelRemovesOnlyItsCacheAndFiles() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let models = root.appending(path: "Models")
    let storage = ModelStorage(library: models, caches: root.appending(path: "Caches"))
    let e4b = models.appending(path: "e4b")
    let e2b = models.appending(path: "e2b")
    let e4bCache = storage.cache(for: e4b)
    let e2bCache = storage.cache(for: e2b)
    for directory in [e4b, e4bCache, e2b, e2bCache] { try writeFixture(in: directory) }

    try storage.removeModel(at: e4b)
    try storage.removeModel(at: e4b)

    for directory in [e4b, e4bCache] {
      XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)))
    }
    for directory in [e2b, e2bCache] {
      XCTAssertEqual(
        try Data(contentsOf: directory.appending(path: "fixture")), Data("model".utf8))
    }
  }

  private func writeFixture(in directory: URL) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data("model".utf8).write(to: directory.appending(path: "fixture"))
  }
}
