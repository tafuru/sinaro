import CryptoKit
import Foundation

struct GemmaFiles: Sendable {
  struct Asset: Sendable {
    let name: String
    let bytes: Int64
    let sha256: String
  }

  // 重み・トークナイザー・チャットテンプレートは同じリビジョンを使う。
  let repository: String
  let revision: String
  let assets: [Asset]
  let minimumAvailableBytes: Int

  static let e4b = Self(
    repository: "gemma-4-e4b-it-4bit", revision: "475b9088d29754a3379866cf5aeb6b41acd313c2",
    assets: [
      .init(
        name: "config.json", bytes: 6_628,
        sha256: "780ccb3a514a5f1ced161d383f948fc22eca9b84b752ca19494f625bd9bad7a6"),
      .init(
        name: "generation_config.json", bytes: 208,
        sha256: "d4226bbe3117d2d253ba4609720ba82c6c4ce4627a9a6ae05387c78983ac03de"),
      .init(
        name: "chat_template.jinja", bytes: 17_336,
        sha256: "2f1b4d75d067bae3fe44e676721c7f077d243bc007156cb9c2f8b5836613d082"),
      .init(
        name: "model.safetensors", bytes: 5_146_800_534,
        sha256: "932b8271fc3fe65adcc78b96c10c6268bbfb13e8f67d1358727c0d6ee97e1eff"),
      .init(
        name: "model.safetensors.index.json", bytes: 240_961,
        sha256: "f8accac59ee7efe87e0c298c854610b262c3cadd477407503147c71209ff0093"),
      .init(
        name: "tokenizer.json", bytes: 32_169_626,
        sha256: "cc8d3a0ce36466ccc1278bf987df5f71db1719b9ca6b4118264f45cb627bfe0f"),
      .init(
        name: "tokenizer_config.json", bytes: 2_740,
        sha256: "080d9e1aff284e2f6043889cd05367966f7c7b80e025fbc0b06745e218158656"),
    ], minimumAvailableBytes: 5 * 1_024 * 1_024 * 1_024)

  static let e2b = Self(
    repository: "gemma-4-e2b-it-4bit", revision: "238767527555cb75a05732a84dff5d6ba0dd6809",
    assets: [
      .init(
        name: "config.json", bytes: 6_395,
        sha256: "6397cb6eca41b911d1dcab74e17941351057bd759284052a2331918ff6f9246c"),
      .init(
        name: "generation_config.json", bytes: 208,
        sha256: "d4226bbe3117d2d253ba4609720ba82c6c4ce4627a9a6ae05387c78983ac03de"),
      .init(
        name: "chat_template.jinja", bytes: 17_336,
        sha256: "2f1b4d75d067bae3fe44e676721c7f077d243bc007156cb9c2f8b5836613d082"),
      .init(
        name: "model.safetensors", bytes: 3_550_670_554,
        sha256: "038e39a37a7667373d2c3991375446b10c96ae1d717a68674870343db376b76e"),
      .init(
        name: "model.safetensors.index.json", bytes: 218_323,
        sha256: "edb157dbf495e23f37377af4a628a9ad13c4ee7937f93ccb36ec9e9a19940f16"),
      .init(
        name: "tokenizer.json", bytes: 32_169_626,
        sha256: "cc8d3a0ce36466ccc1278bf987df5f71db1719b9ca6b4118264f45cb627bfe0f"),
      .init(
        name: "tokenizer_config.json", bytes: 2_740,
        sha256: "080d9e1aff284e2f6043889cd05367966f7c7b80e025fbc0b06745e218158656"),
    ], minimumAvailableBytes: 3 * 1_024 * 1_024 * 1_024)

  var byteCount: Int64 { assets.reduce(0) { $0 + $1.bytes } }

  func source(for asset: Asset) -> URL {
    URL(string: "https://huggingface.co/mlx-community/\(repository)")!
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
