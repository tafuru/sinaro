import Foundation
import FoundationModels

struct AppleReplyGenerator: ReplyGenerator {
  @Generable
  fileprivate enum Kind {
    case narration
    case dialogue
  }

  @Generable
  fileprivate struct Block {
    @Guide(description: "地の文か、あなたが演じる登場人物のセリフか")
    let kind: Kind
    @Guide(description: "日本語の本文。セリフにはあなたが演じる登場人物の新しい発言だけを書く")
    let text: String

    func replyBlock() throws -> ReplyBlock {
      let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !body.isEmpty else { throw URLError(.cannotParseResponse) }
      switch kind {
      case .narration: return .narration(body)
      case .dialogue: return .dialogue(body)
      }
    }
  }

  @Generable
  fileprivate struct Response {
    @Guide(
      description: "地の文と、あなたが演じる登場人物のセリフを、表示順に並べた描写。通常は合計200〜300文字程度",
      .maximumCount(8))
    let blocks: [Block]
  }

  func generate(_ request: ReplyRequest, publish: @escaping PublishReplyEvent) async throws {
    do {
      try await withReplyInactivityTimeout(.seconds(45), publish: publish) { forward in
        try await stream(request, publish: forward)
      }
    } catch {
      if #available(iOS 27, *), let error = error as? LanguageModelError {
        switch error {
        case .guardrailViolation, .refusal: throw ReplyFailure.refused
        case .contextSizeExceeded: throw ReplyFailure.contextLimitExceeded
        default: break
        }
      }
      if let error = error as? LanguageModelSession.GenerationError {
        switch error {
        case .guardrailViolation, .refusal: throw ReplyFailure.refused
        case .exceededContextWindowSize: throw ReplyFailure.contextLimitExceeded
        default: break
        }
      }
      throw error
    }
  }

  private func stream(_ request: ReplyRequest, publish: @escaping PublishReplyEvent) async throws {
    let roleplayInstructions =
      request.systemInstructions + """

        kind が narration のブロックには情景や動作だけを書いてください。
        kind が dialogue のブロックには登場人物が口にするセリフだけを書いてください。
        場面を描写する返答では、まず narration を書き、発言は別の dialogue ブロックにしてください。
        ブロックの本文に JSON やコードフェンスを書かないでください。
        """
    let instructions = Transcript.Entry.instructions(
      .init(segments: [.text(.init(content: roleplayInstructions))], toolDefinitions: []))
    let turns = request.history.flatMap { turn -> [Transcript.Entry] in
      [
        .prompt(.init(segments: [.text(.init(content: turn.prompt))])),
        .response(.init(assetIDs: [], segments: [.text(.init(content: turn.plainReply))])),
      ]
    }
    let session = LanguageModelSession(
      model: .default, transcript: Transcript(entries: [instructions] + turns))
    var published = 0
    // プロンプトにスキーマを挿入すると、制御文字がセリフの本文に入り込むことがある。
    for try await snapshot in session.streamResponse(
      to: request.prompt, generating: Response.self, includeSchemaInPrompt: false,
      options: GenerationOptions(maximumResponseTokens: 1_024))
    {
      try Task.checkCancellation()
      let content = snapshot.rawContent
      guard case .structure(let fields, _) = content.kind,
        let blocks = fields["blocks"], case .array(let elements) = blocks.kind
      else { continue }

      // スナップショットは確定済みのブロックも毎回含む。
      for element in elements.dropFirst(published).prefix(while: \.isComplete) {
        try await publish(.completed(Block(element).replyBlock()))
        published += 1
      }
      if published < elements.count,
        case .structure(let partial, _) = elements[published].kind,
        let kind = partial["kind"], kind.isComplete, case .narration = try? Kind(kind),
        let text = partial["text"], case .string(let preview) = text.kind, !preview.isEmpty
      {
        await publish(.narrationPreview(preview))
      }
      if content.isComplete, published > 0, published == elements.count {
        return
      }
    }
    try Task.checkCancellation()
    throw URLError(.cannotParseResponse)
  }
}
