import Foundation
import MLXLLM
import MLXLMCommon
import os
import Tokenizers

struct ConversationTurn: Sendable {
  let prompt: String
  let reply: String
}

actor GemmaModel {
  enum LoadError: Error {
    case insufficientMemory
  }

  private let logger = Logger(subsystem: "com.github.tafuru.sinaro", category: "Gemma")
  private var loaded: (directory: URL, container: ModelContainer)?

  func unload(at directory: URL? = nil) {
    if directory == nil || loaded?.directory == directory {
      loaded = nil
    }
  }

  func respond(
    to prompt: String, instructions: String, history: [ConversationTurn], directory: URL,
    minimumAvailableBytes: Int
  ) async throws -> String {
    let container = try await load(at: directory, minimumAvailableBytes: minimumAvailableBytes)
    let messages: [Chat.Message] =
      [.system(instructions)]
      + history.flatMap {
        [.user($0.prompt), .assistant($0.reply)]
      }
    let session = ChatSession(
      container, history: messages, generateParameters: .init(maxTokens: 256),
      additionalContext: ["enable_thinking": false])
    return try await session.respond(to: prompt)
  }

  private func load(at directory: URL, minimumAvailableBytes: Int) async throws -> ModelContainer {
    if let loaded, loaded.directory == directory { return loaded.container }
    // 機種のメモリ枠に対して、二つのモデルの重みを同時に保持しない。
    loaded = nil
    let available = os_proc_available_memory()
    logger.notice("Gemma load memory budget: \(available, privacy: .public) bytes")
    guard available >= minimumAvailableBytes else {
      throw LoadError.insufficientMemory
    }
    let loaded = try await LLMModelFactory.shared.loadContainer(
      from: directory, using: LocalTokenizerLoader())
    logger.notice("Gemma weights loaded")
    self.loaded = (directory, loaded)
    return loaded
  }
}

private struct LocalTokenizerLoader: TokenizerLoader {
  func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
    LocalTokenizer(upstream: try await AutoTokenizer.from(modelFolder: directory))
  }
}

private struct LocalTokenizer: MLXLMCommon.Tokenizer {
  let upstream: any Tokenizers.Tokenizer

  var bosToken: String? { upstream.bosToken }
  var eosToken: String? { upstream.eosToken }
  var unknownToken: String? { upstream.unknownToken }
  func encode(text: String, addSpecialTokens: Bool) -> [Int] {
    upstream.encode(text: text, addSpecialTokens: addSpecialTokens)
  }
  func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
    upstream.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
  }
  func convertTokenToId(_ token: String) -> Int? { upstream.convertTokenToId(token) }
  func convertIdToToken(_ id: Int) -> String? { upstream.convertIdToToken(id) }

  func applyChatTemplate(
    messages: [[String: any Sendable]], tools: [[String: any Sendable]]?,
    additionalContext: [String: any Sendable]?
  ) throws -> [Int] {
    try upstream.applyChatTemplate(
      messages: messages, tools: tools, additionalContext: additionalContext)
  }
}
