import Foundation

enum ReplyFailure: Error {
  case insufficientMemory
  case contextLimitExceeded
  case refused
  case timedOut
}

enum ReplyBlock: Equatable, Sendable {
  case narration(String)
  case dialogue(String)

  var encoded: String {
    switch self {
    case .narration(let text): "N|\(text.split(whereSeparator: \.isNewline).joined(separator: " "))"
    case .dialogue(let text): "D|\(text.split(whereSeparator: \.isNewline).joined(separator: " "))"
    }
  }
}

struct ConversationTurn: Sendable {
  let prompt: String
  let blocks: [ReplyBlock]

  var taggedReply: String { blocks.map(\.encoded).joined(separator: "\n") + "\nEND" }

  var plainReply: String {
    blocks.map { block in
      switch block {
      case .narration(let text):
        return text
      case .dialogue(let text):
        return text.hasPrefix("「") && text.hasSuffix("」") ? text : "「\(text)」"
      }
    }.joined(separator: "\n\n")
  }
}

enum ReplyEvent: Equatable, Sendable {
  case narrationPreview(String)
  case completed(ReplyBlock)
}

typealias PublishReplyEvent = @MainActor @Sendable (ReplyEvent) -> Void

struct ReplyRequest: Sendable {
  let prompt: String
  let instructions: String
  let history: [ConversationTurn]

  var systemInstructions: String {
    systemInstructions(
      sceneGuidance: "場面描写では、音や光、周囲の具体的な変化、担当する登場人物の反応を数段落にわたって描いてください。")
  }

  private func systemInstructions(sceneGuidance: String) -> String {
    instructions + """

      通常は日本語で地の文とセリフを合わせて200〜300文字程度を目安にしてください。短いやり取りが自然な場面では短く答えてかまいません。
      \(sceneGuidance)
      セリフは担当する登場人物自身の新しい発言です。ユーザーの入力をセリフとして繰り返さないでください。
      ユーザーの次の行動・セリフ・心情はユーザーに委ねてください。
      """
  }

  var taggedInstructions: String {
    let sceneGuidance = """
      ユーザーの直前の発言や行動に具体的に反応してください。
      場面を描写するときは、登場人物の反応、周囲の変化、新しく分かったことのいずれかを一つ加えてください。
      場面に合う描写やセリフで締め、直近の返信と同じ締め文を繰り返さないでください。
      """
    return systemInstructions(sceneGuidance: sceneGuidance) + """

      1行を1ブロックとして、地の文の行は N|、登場人物のセリフの行は D| から始めてください。
      各行の本文は空にせず、必要な順序で複数行を書いてください。最後は END だけの行で閉じてください。
      見出し、説明、コードフェンスは出力しないでください。
      """
  }
}

protocol ReplyGenerator: Sendable {
  /// 地の文の途中経過と確定ブロックを表示順に通知する。途中経過は次に確定する地の文に対応する。
  /// 失敗時は通知済みのブロックも破棄する。処理の終了後に通知は行わない。
  func generate(_ request: ReplyRequest, publish: @escaping PublishReplyEvent) async throws
}

/// 進捗が止まったら、モデルのキャンセル完了を待たずに呼び出し側へ失敗を返す。
@MainActor
func withReplyInactivityTimeout(
  _ timeout: Duration,
  publish: @escaping PublishReplyEvent,
  operation: @escaping @Sendable (@escaping PublishReplyEvent) async throws -> Void
) async throws {
  let (events, continuation) = AsyncThrowingStream<ReplyEvent, Error>.makeStream()
  let clock = ContinuousClock()
  var lastProgress = clock.now
  var previous: ReplyEvent?
  let forward: PublishReplyEvent = { event in
    if case .narrationPreview = event, event == previous { return }
    previous = event
    lastProgress = clock.now
    continuation.yield(event)
  }

  let producer = Task {
    do {
      try await operation(forward)
      continuation.finish()
    } catch {
      continuation.finish(throwing: error)
    }
  }
  let watchdog = Task {
    do {
      while true {
        try await clock.sleep(until: lastProgress.advanced(by: timeout))
        if clock.now >= lastProgress.advanced(by: timeout) {
          continuation.finish(throwing: ReplyFailure.timedOut)
          return
        }
      }
    } catch {
      // 正常終了したときは監視だけを取り消す。
    }
  }
  defer {
    producer.cancel()
    watchdog.cancel()
  }
  for try await event in events {
    try Task.checkCancellation()
    publish(event)
  }
  try Task.checkCancellation()
}

struct ReplyDecoder {
  private var pending = ""
  private var ended = false
  private var hasBlock = false

  var narrationPreview: String? {
    let line = pending.trimmingCharacters(in: .whitespaces)
    guard !ended, line.hasPrefix("N|") else { return nil }
    let text = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : text
  }

  mutating func append(_ text: String) throws -> [ReplyBlock] {
    pending += text
    var blocks: [ReplyBlock] = []
    while let newline = pending.firstIndex(where: \.isNewline) {
      let line = String(pending[..<newline])
      pending.removeSubrange(...newline)
      if let block = try decode(line) { blocks.append(block) }
    }
    return blocks
  }

  mutating func finish() throws {
    // 最終行は改行なしの END でも完了として扱う。
    if !ended && pending.trimmingCharacters(in: .whitespacesAndNewlines) == "END" {
      _ = try decode(pending)
      pending = ""
    }
    guard ended, pending.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw URLError(.cannotParseResponse)
    }
  }

  private mutating func decode(_ line: String) throws -> ReplyBlock? {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return nil }
    guard !ended else { throw URLError(.cannotParseResponse) }
    if trimmed == "END", hasBlock {
      ended = true
      return nil
    }
    let body = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
    guard !body.isEmpty else { throw URLError(.cannotParseResponse) }
    if trimmed.hasPrefix("N|") {
      hasBlock = true
      return .narration(body)
    }
    if trimmed.hasPrefix("D|") {
      hasBlock = true
      return .dialogue(body)
    }
    throw URLError(.cannotParseResponse)
  }
}
