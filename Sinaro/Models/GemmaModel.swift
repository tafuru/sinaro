import Foundation
import LiteRTLM

struct ConversationTurn: Sendable {
  let prompt: String
  let reply: String
}

actor GemmaModel {
  enum LoadError: Error {
    case insufficientMemory
    case contextLimitExceeded
  }

  // Duo の実機で検証したコンテキスト上限。入力と出力の両方を含む。
  private static let contextLimit = 10_240
  private var loaded: (file: URL, engine: Engine)?

  func unload(file: URL? = nil) {
    if file == nil || loaded?.file == file {
      loaded = nil
    }
  }

  func respond(
    to prompt: String, instructions: String, history: [ConversationTurn], file: URL
  ) async throws -> String {
    do {
      let engine = try await load(file: file)
      let conversation = try await engine.createConversation(
        with: ConversationConfig(
          systemMessage: Message(instructions),
          initialMessages: history.flatMap {
            [Message($0.prompt), Message($0.reply, role: .model)]
          }))
      let response = try await conversation.sendMessage(
        Message(prompt), maxOutputTokens: 256,
        thinkingConfig: ThinkingConfig(enableThinking: false))
      try Task.checkCancellation()
      return response.toString
    } catch let error as LiteRTLMError {
      // 0.20.1 の Swift API では、ネイティブ層の詳細は文字列で渡される。
      let detail = error.localizedDescription.lowercased()
      if detail.contains("maximum number of tokens") || detail.contains("exceeds max_num_tokens") {
        throw LoadError.contextLimitExceeded
      }
      if detail.contains("cannot allocate memory") || detail.contains("out of memory") {
        throw LoadError.insufficientMemory
      }
      throw error
    }
  }

  private func load(file: URL) async throws -> Engine {
    if let loaded, loaded.file == file { return loaded.engine }
    // 重みを同時に保持しないよう、別のモデルを読み込む前に解放する。
    loaded = nil
    try Task.checkCancellation()
    ExperimentalFlags.optIntoExperimentalAPIs()
    let cache = URL.cachesDirectory.appending(
      path: "LiteRT-LM/\(file.deletingLastPathComponent().lastPathComponent)")
    try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
    let config = try EngineConfig(
      modelPath: file.path(percentEncoded: false), backend: .gpu, maxNumTokens: Self.contextLimit,
      cacheDir: cache.path(percentEncoded: false), activationDataType: .float16,
      speculativeDecodingConfig: try SpeculativeDecodingConfig(mode: .off))
    let engine = Engine(engineConfig: config)
    try await engine.initialize()
    try Task.checkCancellation()
    loaded = (file, engine)
    return engine
  }
}
