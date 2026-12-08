import Foundation

struct ModelStorage: Sendable {
  static let app = Self(
    library: URL.applicationSupportDirectory.appending(path: "Models", directoryHint: .isDirectory),
    caches: URL.cachesDirectory)

  let library: URL
  let caches: URL

  func staging(_ batch: String) -> URL {
    library.appending(path: "incoming-\(batch)", directoryHint: .isDirectory)
  }

  func cache(for installed: URL) -> URL {
    caches.appending(path: "LiteRT-LM/\(installed.lastPathComponent)", directoryHint: .isDirectory)
  }

  func discardOrphanedTransfers(keeping batches: Set<String>) {
    let manager = FileManager.default
    guard
      let directories = try? manager.contentsOfDirectory(
        at: library, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    else { return }

    for directory in directories {
      let name = directory.lastPathComponent
      let prefix = "incoming-"
      guard name.hasPrefix(prefix) else { continue }
      let batch = String(name.dropFirst(prefix.count))
      guard UUID(uuidString: batch) != nil, !batches.contains(batch),
        let properties = try? directory.resourceValues(forKeys: [
          .isDirectoryKey, .isSymbolicLinkKey,
        ]),
        properties.isDirectory == true, properties.isSymbolicLink == false
      else { continue }
      // 削除できなかった一時フォルダは次回の復帰時に再試行する。
      try? manager.removeItem(at: directory)
    }
  }

  func removeModel(at installed: URL) throws {
    // キャッシュ削除に失敗した場合も、モデルを管理画面から再度削除できる。
    try removeIfPresent(cache(for: installed))
    try removeIfPresent(installed)
  }

  private func removeIfPresent(_ directory: URL) throws {
    do {
      try FileManager.default.removeItem(at: directory)
    } catch let error as NSError
      where error.domain == NSCocoaErrorDomain && error.code == NSFileNoSuchFileError
    {
      return
    }
  }
}
