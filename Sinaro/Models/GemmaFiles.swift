import CryptoKit
import Foundation

struct GemmaFiles: Sendable {
  struct Asset: Sendable {
    let name: String
    let bytes: Int64
    let sha256: String
  }

  let repository: String
  let revision: String
  let assets: [Asset]

  static let e4b = Self(
    repository: "PowerBeef02/gemma-4-E4B-it-litert-lm-fp16-rope",
    revision: "c2758a36c0931fc96cd628a38492ffc759c06942",
    assets: [
      .init(
        name: "gemma-4-E4B-it-fp16-rope.litertlm", bytes: 3_660_726_272,
        sha256: "6353a23321e46624e0fa1b038d23370e8e0af84032d24d30ef53be3b116f655c")
    ])

  static let e2b = Self(
    repository: "Aescleah/gemma-4-E2B-it-litert-lm-rope-fix",
    revision: "39b7016272a07c6f5495f1f7dca79188174317c3",
    assets: [
      .init(
        name: "gemma-4-E2B-it.litertlm", bytes: 2_589_310_976,
        sha256: "a963992d901da9f2436ffdcea69e90b8c610a7c72000094787d2a18a69040b17")
    ])

  func modelURL(in directory: URL) -> URL {
    directory.appending(path: assets[0].name)
  }

  var byteCount: Int64 { assets.reduce(0) { $0 + $1.bytes } }

  func source(for asset: Asset) -> URL {
    URL(string: "https://huggingface.co/\(repository)")!
      .appending(path: "resolve/\(revision)/\(asset.name)")
  }

  func hasAllFiles(in directory: URL) -> Bool {
    assets.allSatisfy { asset in
      let file = directory.appending(path: asset.name)
      let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
      return size.map(Int64.init) == asset.bytes
    }
  }

  func verify(in directory: URL) throws {
    guard hasAllFiles(in: directory) else { throw URLError(.cannotDecodeContentData) }
    for asset in assets {
      try Task.checkCancellation()
      guard let stream = InputStream(url: directory.appending(path: asset.name)) else {
        throw URLError(.cannotOpenFile)
      }
      stream.open()
      defer { stream.close() }
      var hash = SHA256()
      // 数 GB の重みも、読み取りバッファを再利用して検証する。
      var buffer = [UInt8](repeating: 0, count: 1_048_576)
      while true {
        try Task.checkCancellation()
        let count = stream.read(&buffer, maxLength: buffer.count)
        guard count >= 0 else { throw stream.streamError ?? URLError(.cannotOpenFile) }
        guard count > 0 else { break }
        buffer.withUnsafeBytes { bytes in
          hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: bytes[..<count]))
        }
      }
      let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
      guard actual == asset.sha256 else { throw URLError(.cannotDecodeContentData) }
    }
  }
}
