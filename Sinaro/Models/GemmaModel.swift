import Foundation
import LiteRTLM

actor GemmaModel {
  // Duo の実機で検証したコンテキスト上限。入力と出力の両方を含む。
  private static let contextLimit = 10_240
  private var loaded: (file: URL, engine: Engine)?

  func unload(file: URL? = nil) {
    if file == nil || loaded?.file == file {
      loaded = nil
    }
  }

  func respond(
    _ request: ReplyRequest, file: URL, publish: @escaping PublishReplyEvent
  ) async throws {
    do {
      let engine = try await load(file: file)
      let conversation = try await engine.createConversation(
        with: ConversationConfig(
          systemMessage: Message(request.taggedInstructions),
          initialMessages: request.history.flatMap {
            [Message($0.prompt), Message($0.taggedReply, role: .model)]
          }))
      do {
        var decoder = ReplyDecoder()
        for try await chunk in conversation.sendMessageStream(
          Message(request.prompt), maxOutputTokens: 1_024,
          thinkingConfig: ThinkingConfig(enableThinking: false))
        {
          try Task.checkCancellation()
          for block in try decoder.append(chunk.toString) {
            await publish(.completed(block))
          }
          if let preview = decoder.narrationPreview {
            await publish(.narrationPreview(preview))
          }
        }
        try Task.checkCancellation()
        try decoder.finish()
      } catch {
        try? conversation.cancel()
        throw error
      }
    } catch let error as LiteRTLMError {
      // 0.20.1 の Swift API では、ネイティブ層の詳細は文字列で渡される。
      let detail = error.localizedDescription.lowercased()
      if detail.contains("maximum number of tokens") || detail.contains("exceeds max_num_tokens") {
        throw ReplyFailure.contextLimitExceeded
      }
      if detail.contains("cannot allocate memory") || detail.contains("out of memory") {
        throw ReplyFailure.insufficientMemory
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
    let cache = ModelStorage.app.cache(for: file.deletingLastPathComponent())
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
