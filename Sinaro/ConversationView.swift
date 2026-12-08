import FoundationModels
import SwiftUI

struct ConversationView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var entries: [ConversationEntry]
  @State private var scrollPosition = ScrollPosition(idType: UUID.self)
  @State private var isNearConversationEnd = true
  @State private var draft = ""
  @State private var issue: ConversationIssue?
  @State private var repeatedIssueCount = 0
  @State private var isGenerating = false
  @State private var session: LanguageModelSession?
  @State private var appleTurnCount = 0
  @State private var history: [ConversationTurn] = []
  @State private var showsModelManagement = false
  @FocusState private var composerFocused: Bool
  @State private var library: ModelLibrary

  private static let typingIndicatorID = UUID()

  private let scenario: Scenario
  private let model = SystemLanguageModel.default
  private let testResponse:
    ((ConversationModel, String, [ConversationTurn]) async throws -> String)?

  init(
    scenario: Scenario, library: ModelLibrary = .shared,
    testResponse: ((ConversationModel, String, [ConversationTurn]) async throws -> String)? = nil
  ) {
    self.scenario = scenario
    _entries = State(initialValue: [
      ConversationEntry(content: .narration(scenario.openingNarration)),
      ConversationEntry(content: .dialogue(.character, scenario.openingDialogue)),
    ])
    _library = State(initialValue: library)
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
    TabView(selection: $showsModelManagement) {
      Tab("会話", systemImage: "bubble.left", value: false) {
        NavigationStack {
          conversation
            .background(Color(uiColor: .systemBackground))
            .navigationTitle(scenario.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                  Text(scenario.title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                  Text("\(scenario.characterName) · \(scenario.characterRole)")
                    .font(.caption)
                    .foregroundStyle(secondaryText)
                }
              }
            }
        }
      }

      Tab("モデル", systemImage: "square.stack", value: true) {
        NavigationStack {
          ModelManagementView(library: library)
            .navigationTitle("モデル管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .principal) {
                Text("モデル管理")
                  .font(.headline)
                  .accessibilityAddTraits(.isHeader)
              }
            }
        }
      }
    }
    .onChange(of: showsModelManagement) { _, showModels in
      if showModels { composerFocused = false }
    }
    .task(id: scenePhase) {
      if scenePhase == .active, testResponse == nil {
        await library.prepareForUse()
      }
    }
  }

  private func openModelManagement() {
    composerFocused = false
    showsModelManagement = true
  }

  // 画面を切り替えても会話のスクロール位置と入力欄を保持する。
  private var conversation: some View {
    VStack(spacing: 0) {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 16) {
          ForEach(entries) { entry in
            entryView(entry.content)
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
      .contentShape(Rectangle())
      .simultaneousGesture(TapGesture().onEnded { composerFocused = false })
      .onScrollPhaseChange { _, phase in
        if phase == .interacting { composerFocused = false }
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
  }

  private var typingIndicator: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(scenario.characterName)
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
    .accessibilityLabel("\(scenario.characterName)が返信を考えています")
    .accessibilityIdentifier("conversation-waiting")
  }

  private var composer: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let issue {
        issueBanner(issue)
      }

      Menu {
        Button(ConversationModel.apple.title) { library.select(.apple) }
          .disabled(unavailableMessage() != nil)
        ForEach(ConversationModel.downloadable) { choice in
          Button(choice.title) {
            if library.download(for: choice)?.downloadState == .ready {
              library.select(choice)
            } else {
              openModelManagement()
            }
          }
        }
        Button("モデル管理", systemImage: "square.stack", action: openModelManagement)
      } label: {
        Label(library.selected.title, systemImage: "chevron.up.chevron.down")
          .font(.footnote)
      }
      .accessibilityIdentifier("conversation-model-picker")

      HStack(alignment: .bottom, spacing: 8) {
        TextField("メッセージ", text: $draft, axis: .vertical)
          .lineLimit(1...4)
          .focused($composerFocused)
          .padding(.vertical, 11)
          .tint(sendAccent)
          .accessibilityIdentifier("conversation-input")

        Button(action: send) {
          Image(systemName: "arrow.up")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(canSend ? Color.white : secondaryText)
            .frame(width: 36, height: 36)
            .background(canSend ? sendAccent : playerBubble, in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("送信")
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
  private func entryView(_ content: ConversationEntry.Content) -> some View {
    switch content {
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
          Text(isPlayer ? "あなた" : scenario.characterName)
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

        if !isPlayer {
          Spacer(minLength: 36)
        }
      }
    }
  }

  private func send() {
    let submitted = prompt
    guard !submitted.isEmpty, !isGenerating else { return }

    let selectedModel = library.selected
    if selectedModel == .apple, let unavailable = unavailableMessage() {
      if issue == unavailable {
        repeatedIssueCount += 1
        AccessibilityNotification.Announcement(unavailable.message.title).post()
      }
      issue = unavailable
      return
    }

    isGenerating = true
    issue = nil
    entries.append(ConversationEntry(content: .dialogue(.player, submitted)))
    let originalDraft = draft
    draft = ""
    scrollPosition.scrollTo(id: Self.typingIndicatorID, anchor: .bottom)

    Task {
      defer { isGenerating = false }

      do {
        let response = try await respond(to: submitted, using: selectedModel)
        history.append(ConversationTurn(prompt: submitted, reply: response))
        let reply = ConversationEntry(content: .dialogue(.character, response))
        entries.append(reply)
        if isNearConversationEnd {
          // 短い返信は末尾で止まり、画面に収まらない返信は先頭から読める。
          scrollPosition.scrollTo(id: reply.id, anchor: .top)
        }
      } catch {
        entries.removeLast()
        draft = originalDraft
        issue =
          (selectedModel == .apple ? unavailableMessage() : nil)
          ?? generationMessage(for: error)
      }
    }
  }

  private func respond(to submitted: String, using selected: ConversationModel) async throws
    -> String
  {
    if let testResponse {
      return try await testResponse(selected, submitted, history)
    }
    if selected != .apple {
      // モデルを切り替えるときは、最後に確定した会話履歴から文脈を作る。
      session = nil
      return try await library.respond(
        to: submitted, using: selected, instructions: scenario.instructions, history: history)
    }

    await library.releaseGemma()
    let appleSession: LanguageModelSession
    if let session, appleTurnCount == history.count {
      appleSession = session
    } else {
      let instructions = Transcript.Entry.instructions(
        .init(segments: [.text(.init(content: scenario.instructions))], toolDefinitions: []))
      let turns = history.flatMap { turn -> [Transcript.Entry] in
        [
          .prompt(.init(segments: [.text(.init(content: turn.prompt))])),
          .response(.init(assetIDs: [], segments: [.text(.init(content: turn.reply))])),
        ]
      }
      appleSession = LanguageModelSession(
        model: model, transcript: Transcript(entries: [instructions] + turns))
    }
    do {
      let reply = try await appleSession.respond(to: submitted).content
      session = appleSession
      appleTurnCount = history.count + 1
      return reply
    } catch {
      // 失敗した発言は確定済みの履歴に追加されないため、次の送信で履歴から復元する。
      session = nil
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
    if case GemmaModel.LoadError.contextLimitExceeded = error {
      return .gemmaContextLimitExceeded
    }
    if case GemmaModel.LoadError.insufficientMemory = error {
      return .gemmaInsufficientMemory
    }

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
    case gemmaContextLimitExceeded
    case gemmaInsufficientMemory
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
      case .gemmaContextLimitExceeded:
        ("Gemma の会話の上限に達しました", "メッセージを短くするか、モデルを切り替えてください。")
      case .gemmaInsufficientMemory:
        ("Gemma を読み込むためのメモリが不足しています", "入力欄のモデルメニューから Apple Intelligenceに切り替えられます。")
      case .generationFailed:
        ("返信を生成できませんでした", "もう一度お試しください。")
      }
    }
  }

  private enum Speaker {
    case character
    case player
  }

  private struct ConversationEntry: Identifiable {
    enum Content {
      case narration(String)
      case dialogue(Speaker, String)
    }

    let id = UUID()
    let content: Content
  }
}
