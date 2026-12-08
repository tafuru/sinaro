import FoundationModels
import SwiftUI

struct ConversationView: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var entries: [ConversationEntry] = [
    ConversationEntry(content: .narration("扉を開けると、薪のはぜる音がした。")),
    ConversationEntry(
      content: .dialogue(.character, "いらっしゃい。外は冷えただろう。ここで少し休んでいくかい？")),
  ]
  @State private var scrollPosition = ScrollPosition(idType: UUID.self)
  @State private var isNearConversationEnd = true
  @State private var draft = ""
  @FocusState private var composerFocused: Bool
  @State private var editing: MessageEdit?
  @State private var confirmsReplacement = false
  @State private var issue: ConversationIssue?
  @State private var repeatedIssueCount = 0
  @State private var isGenerating = false
  @State private var session: LanguageModelSession?

  private static let typingIndicatorID = UUID()

  private let model = SystemLanguageModel.default
  private let testResponse: ((String, [String]) async throws -> String)?

  init(testResponse: ((String, [String]) async throws -> String)? = nil) {
    self.testResponse = testResponse
  }

  // macOS の標準コントロールアクセントを iPhone でも再現する。
  private let sendAccent = Color(red: 0, green: 122 / 255, blue: 1)

  private var prompt: String {
    draft.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var characterBubble: Color {
    colorScheme == .dark
      ? Color(red: 22 / 255, green: 44 / 255, blue: 72 / 255)
      : Color(red: 228 / 255, green: 239 / 255, blue: 252 / 255)
  }

  private var characterText: Color {
    colorScheme == .dark
      ? Color(red: 216 / 255, green: 234 / 255, blue: 1)
      : Color(red: 23 / 255, green: 54 / 255, blue: 93 / 255)
  }

  private var playerBubble: Color {
    colorScheme == .dark
      ? Color(red: 48 / 255, green: 52 / 255, blue: 59 / 255)
      : Color(red: 233 / 255, green: 237 / 255, blue: 242 / 255)
  }

  private var secondaryText: Color {
    colorScheme == .dark
      ? Color(red: 173 / 255, green: 181 / 255, blue: 194 / 255)
      : Color(red: 92 / 255, green: 99 / 255, blue: 112 / 255)
  }

  private var canSend: Bool {
    !isGenerating && !prompt.isEmpty
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 16) {
            ForEach(entries) { entry in
              entryView(entry)
            }
            if isGenerating {
              typingIndicator
                .id(Self.typingIndicatorID)
            }
          }
          .scrollTargetLayout()
          .frame(maxWidth: .infinity, alignment: .leading)
          .frame(maxWidth: 560, alignment: .leading)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("conversation-history")
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: Bool.self) { geometry in
          geometry.contentSize.height - geometry.visibleRect.maxY <= 32
        } action: { _, isNearEnd in
          isNearConversationEnd = isNearEnd
        }
        .defaultScrollAnchor(.top, for: .alignment)
        composer
      }
      .background(Color(uiColor: .systemBackground))
      .navigationTitle("吹雪の山小屋")
      .navigationBarTitleDisplayMode(.inline)
      .alert("この発言から会話をやり直しますか？", isPresented: $confirmsReplacement) {
        Button("戻る", role: .cancel) {}
        Button("再送して置き換える", role: .destructive, action: send)
      } message: {
        Text("新しい返答が届くと、この発言から先のやり取りが置き換わります。")
      }
      .toolbar {
        ToolbarItem(placement: .principal) {
          VStack(spacing: 1) {
            Text("吹雪の山小屋")
              .font(.headline)
              .accessibilityAddTraits(.isHeader)
            Text("ユキ · 山小屋の番人")
              .font(.caption)
              .foregroundStyle(secondaryText)
          }
        }
      }
    }
  }

  private var typingIndicator: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(Speaker.character.rawValue)
        .font(.caption)
        .foregroundStyle(secondaryText)

      TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
        let time = context.date.timeIntervalSinceReferenceDate
        HStack(spacing: 5) {
          ForEach(0..<3) { index in
            let phase = time * 6 - Double(index) * 1.2
            Circle()
              .fill(characterText)
              .frame(width: 6, height: 6)
              .opacity(reduceMotion ? 0.75 : 0.70 + 0.30 * cos(phase))
          }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(characterBubble, in: .rect(cornerRadius: 14))
      }
      .fixedSize(horizontal: true, vertical: false)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("ユキが返信を考えています")
    .accessibilityIdentifier("conversation-waiting")
  }

  private var composer: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let issue {
        issueBanner(issue)
      }

      if editing != nil {
        HStack {
          Label("発言を編集中", systemImage: "pencil")
            .font(.footnote.weight(.semibold))
          Spacer()
          Button("編集を取り消す", action: cancelEditing)
            .font(.footnote)
            .disabled(isGenerating)
        }
        .foregroundStyle(secondaryText)
      }

      HStack(alignment: .bottom, spacing: 8) {
        TextField("メッセージ", text: $draft, axis: .vertical)
          .lineLimit(1...4)
          .focused($composerFocused)
          .padding(.vertical, 11)
          .tint(sendAccent)
          .accessibilityIdentifier("conversation-input")

        Button {
          if editing == nil {
            send()
          } else {
            confirmsReplacement = true
          }
        } label: {
          Image(systemName: "arrow.up")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(canSend ? Color.white : secondaryText)
            .frame(width: 36, height: 36)
            .background(canSend ? sendAccent : playerBubble, in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(editing == nil ? "送信" : "再送")
        .disabled(!canSend)
      }
      .padding(.leading, 14)
      .padding([.trailing, .vertical], 5)
      .glassEffect(.regular, in: .rect(cornerRadius: 27))
      .disabled(isGenerating)
    }
    .frame(maxWidth: 560)
    .padding(.horizontal, 16)
    .padding(.top, 8)
    .padding(.bottom, 2)
    .frame(maxWidth: .infinity)
  }

  private func issueBanner(_ issue: ConversationIssue) -> some View {
    let message = issue.message
    let tint: Color = issue == .preparingModel ? .blue : .red

    return HStack(alignment: .top, spacing: 10) {
      Image(systemName: issue == .preparingModel ? "info.circle" : "exclamationmark.circle")
        .font(.body)
        .foregroundStyle(tint)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 3) {
        Text(message.title)
          .font(.subheadline.weight(.semibold))
          .accessibilityIdentifier("conversation-issue")
        Text(message.detail)
          .font(.footnote)
          .foregroundStyle(secondaryText)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background {
      RoundedRectangle(cornerRadius: 16)
        .fill(tint)
        .keyframeAnimator(initialValue: 0.10, trigger: repeatedIssueCount) { shape, opacity in
          shape.opacity(opacity)
        } keyframes: { _ in
          LinearKeyframe(0.24, duration: 0.08)
          LinearKeyframe(0.10, duration: 0.27)
        }
    }
  }

  @ViewBuilder
  private func entryView(_ entry: ConversationEntry) -> some View {
    switch entry.content {
    case .narration(let text):
      Text(text)
        .font(.subheadline)
        .foregroundStyle(secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 10)
        .padding(.vertical, 8)
        .overlay(alignment: .leading) {
          Capsule()
            .fill(sendAccent.opacity(0.65))
            .frame(width: 2)
            .padding(.vertical, 8)
            .accessibilityHidden(true)
        }
        .accessibilityIdentifier("scene-narration")
    case .dialogue(let speaker, let text):
      let isPlayer = speaker == .player
      HStack {
        if isPlayer {
          Spacer(minLength: 36)
        }

        VStack(alignment: isPlayer ? .trailing : .leading, spacing: 4) {
          VStack(alignment: isPlayer ? .trailing : .leading, spacing: 4) {
            Text(speaker.rawValue)
              .font(.caption)
              .foregroundStyle(secondaryText)
            Text(text)
              .foregroundStyle(isPlayer ? Color.primary : characterText)
              .textSelection(.enabled)
              .padding(.horizontal, 12)
              .padding(.vertical, 9)
              .background(isPlayer ? playerBubble : characterBubble, in: .rect(cornerRadius: 14))
          }
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier(isPlayer ? "player-dialogue" : "character-dialogue")

          if isPlayer {
            HStack(spacing: 0) {
              messageAction("コピー", icon: "document.on.document") {
                UIPasteboard.general.string = text
                AccessibilityNotification.Announcement("発言をコピーしました").post()
              }
              .accessibilityIdentifier("copy-player-message")

              messageAction("編集", icon: "pencil") {
                beginEditing(entry.id, text: text)
              }
              .accessibilityIdentifier("edit-player-message")
              .disabled(isGenerating)
            }
          }
        }

        if !isPlayer {
          Spacer(minLength: 36)
        }
      }
    }
  }

  private func messageAction(
    _ title: String, icon: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.footnote)
        .foregroundStyle(secondaryText)
        .frame(width: 44, height: 36)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
  }

  private func beginEditing(_ id: UUID, text: String) {
    editing = MessageEdit(id: id, previousDraft: editing?.previousDraft ?? draft)
    issue = nil
    draft = text
    composerFocused = true
  }

  private func cancelEditing() {
    guard let editing else { return }
    draft = editing.previousDraft
    self.editing = nil
    issue = nil
    composerFocused = false
  }

  private func send() {
    let submitted = prompt
    guard !submitted.isEmpty, !isGenerating else { return }

    if let unavailable = unavailableMessage() {
      if issue == unavailable {
        repeatedIssueCount += 1
        AccessibilityNotification.Announcement(unavailable.message.title).post()
      }
      issue = unavailable
      return
    }

    if let editing, let index = entries.firstIndex(where: { $0.id == editing.id }) {
      resend(submitted, replacingAt: index, after: Array(entries.prefix(index)), edit: editing)
      return
    }

    isGenerating = true
    issue = nil
    composerFocused = false
    entries.append(ConversationEntry(content: .dialogue(.player, submitted)))
    let originalDraft = draft
    draft = ""
    scrollPosition.scrollTo(id: Self.typingIndicatorID, anchor: .bottom)

    Task {
      defer { isGenerating = false }

      do {
        let response = try await respond(to: submitted)
        let reply = ConversationEntry(content: .dialogue(.character, response))
        entries.append(reply)
        if isNearConversationEnd {
          // 短い返信は末尾で止まり、画面に収まらない返信は先頭から読める。
          scrollPosition.scrollTo(id: reply.id, anchor: .top)
        }
      } catch {
        entries.removeLast()
        draft = originalDraft
        issue = unavailableMessage() ?? generationMessage(for: error)
      }
    }
  }

  private func resend(
    _ submitted: String, replacingAt index: Int, after prefix: [ConversationEntry],
    edit: MessageEdit
  ) {
    isGenerating = true
    issue = nil
    composerFocused = false

    Task {
      defer { isGenerating = false }
      do {
        let response: String
        if let testResponse {
          response = try await testResponse(submitted, prefix.compactMap(\.playerText))
        } else {
          let instructions = Transcript.Entry.instructions(
            .init(segments: [.text(.init(content: Self.instructions))], toolDefinitions: []))
          let priorTurns = prefix.drop(while: { $0.playerText == nil }).compactMap(\.turnEntry)
          let editedSession = LanguageModelSession(
            model: model, transcript: Transcript(entries: [instructions] + priorTurns))
          response = try await editedSession.respond(to: submitted).content
          session = editedSession
        }

        let reply = ConversationEntry(content: .dialogue(.character, response))
        entries.replaceSubrange(
          index..., with: [ConversationEntry(content: .dialogue(.player, submitted)), reply])
        draft = edit.previousDraft
        editing = nil
        scrollPosition.scrollTo(id: reply.id, anchor: .top)
      } catch {
        issue = unavailableMessage() ?? generationMessage(for: error)
      }
    }
  }

  private static let instructions = """
    あなたはユキ。雪山にある山小屋の番人です。
    訪ねてきた旅人と、落ち着いた親しみのある口調で日本語で会話してください。
    旅人の直前までの発言を踏まえ、返答は短く、ユキとしての発言だけにしてください。
    """

  private func respond(to submitted: String) async throws -> String {
    if let testResponse {
      return try await testResponse(submitted, entries.dropLast().compactMap(\.playerText))
    }

    let session =
      self.session ?? LanguageModelSession(model: model, instructions: Self.instructions)
    self.session = session

    let priorTranscript = session.transcript
    do {
      return try await session.respond(to: submitted).content
    } catch {
      // 失敗した発言が再送時に重複しないよう、送信前の履歴に戻す。
      self.session = LanguageModelSession(model: model, transcript: priorTranscript)
      throw error
    }
  }

  private func unavailableMessage() -> ConversationIssue? {
    if testResponse != nil {
      return nil
    }

    switch model.availability {
    case .available:
      return nil
    case .unavailable(.deviceNotEligible):
      return .unsupportedDevice
    case .unavailable(.appleIntelligenceNotEnabled):
      return .intelligenceDisabled
    case .unavailable(.modelNotReady):
      return .preparingModel
    case .unavailable(_):
      return .modelUnavailable
    @unknown default:
      return .modelUnavailable
    }
  }

  private func generationMessage(for error: any Error) -> ConversationIssue {
    if #available(iOS 27.0, *), let modelError = error as? LanguageModelError {
      switch modelError {
      case .guardrailViolation, .refusal:
        return .refused
      case .contextSizeExceeded:
        return .conversationTooLong
      default:
        break
      }
    }

    if let generationError = error as? LanguageModelSession.GenerationError {
      switch generationError {
      case .guardrailViolation, .refusal:
        return .refused
      case .exceededContextWindowSize:
        return .conversationTooLong
      default:
        break
      }
    }

    return .generationFailed
  }

  private enum ConversationIssue {
    case unsupportedDevice
    case intelligenceDisabled
    case preparingModel
    case modelUnavailable
    case refused
    case conversationTooLong
    case generationFailed

    var message: (title: String, detail: String) {
      switch self {
      case .unsupportedDevice:
        ("この端末は Apple Intelligence に非対応です", "対応する iPhone でお試しください。")
      case .intelligenceDisabled:
        ("Apple Intelligence がオフです", "設定で Apple Intelligence をオンにしてください。")
      case .preparingModel:
        ("モデルを準備中です", "少し待ってからお試しください。")
      case .modelUnavailable:
        ("オンデバイスモデルを利用できません", "Apple Intelligence の利用状況を確認してください。")
      case .refused:
        ("この内容には応答できませんでした", "文面を変えてお試しください。")
      case .conversationTooLong:
        ("会話が長くなりました", "メッセージを短くするか、アプリを開き直してください。")
      case .generationFailed:
        ("返信を生成できませんでした", "もう一度お試しください。")
      }
    }
  }

  private enum Speaker: String {
    case character = "ユキ"
    case player = "あなた"
  }

  private struct MessageEdit {
    let id: UUID
    let previousDraft: String
  }

  private struct ConversationEntry: Identifiable {
    enum Content {
      case narration(String)
      case dialogue(Speaker, String)
    }

    let id = UUID()
    let content: Content

    var playerText: String? {
      if case .dialogue(.player, let text) = content { return text }
      return nil
    }

    var turnEntry: Transcript.Entry? {
      switch content {
      case .dialogue(.player, let text):
        .prompt(.init(segments: [.text(.init(content: text))]))
      case .dialogue(.character, let text):
        .response(.init(assetIDs: [], segments: [.text(.init(content: text))]))
      case .narration:
        nil
      }
    }

  }
}
