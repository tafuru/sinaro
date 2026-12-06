import FoundationModels
import SwiftUI

struct ConversationView: View {
    @State private var messages: [Message] = []
    @State private var draft = ""
    @State private var issue: String?
    @State private var isGenerating = false
    @State private var session: LanguageModelSession?

    private let model = SystemLanguageModel.default

    private var prompt: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    Text("ユキ · 山小屋の番人")
                        .font(.headline)
                    Text("いらっしゃい。外は冷えただろう。ここで少し休んでいくかい？")

                    ForEach(messages) { message in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(message.speaker)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(message.text)
                                .textSelection(.enabled)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if isGenerating {
                        ProgressView("返信を考えています")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .defaultScrollAnchor(.top, for: .alignment)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if let issue {
                        Text(issue)
                            .font(.footnote)
                            .accessibilityIdentifier("conversation-issue")
                    }
                    HStack(alignment: .bottom) {
                        TextField("メッセージ", text: $draft, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(1...4)
                            .accessibilityIdentifier("conversation-input")
                        Button("送信", action: send)
                            .buttonStyle(.borderedProminent)
                            .disabled(prompt.isEmpty)
                    }
                    .disabled(isGenerating)
                }
                .padding()
                .background(.bar)
            }
            .navigationTitle("Sinaro")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func send() {
        let submitted = prompt
        guard !submitted.isEmpty, !isGenerating else { return }

        if let unavailable = unavailableMessage() {
            issue = unavailable
            return
        }

        let session = self.session ?? LanguageModelSession(model: model, instructions: """
            あなたはユキ。雪山にある山小屋の番人です。
            訪ねてきた旅人と、落ち着いた親しみのある口調で日本語で会話してください。
            旅人の直前までの発言を踏まえ、返答は短く、ユキとしての発言だけにしてください。
            """)
        self.session = session

        let priorTranscript = session.transcript
        isGenerating = true
        issue = nil
        messages.append(Message(speaker: "あなた", text: submitted))
        let originalDraft = draft
        draft = ""

        Task {
            defer { isGenerating = false }

            do {
                let response = try await session.respond(to: submitted)
                messages.append(Message(speaker: "ユキ", text: response.content))
            } catch {
                self.session = LanguageModelSession(model: model, transcript: priorTranscript)
                messages.removeLast()
                draft = originalDraft
                issue = unavailableMessage() ?? generationMessage(for: error)
            }
        }
    }

    private func unavailableMessage() -> String? {
        switch model.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return "この端末では Apple Intelligence を利用できません。"
        case .unavailable(.appleIntelligenceNotEnabled):
            return "設定で Apple Intelligence をオンにしてください。"
        case .unavailable(.modelNotReady):
            return "オンデバイスモデルを準備中です。少し待ってから再試行してください。"
        case .unavailable(_):
            return "オンデバイスモデルを利用できません。"
        @unknown default:
            return "オンデバイスモデルを利用できません。"
        }
    }

    private func generationMessage(for error: any Error) -> String {
        if #available(iOS 27.0, *), let modelError = error as? LanguageModelError {
            switch modelError {
            case .guardrailViolation, .refusal:
                return "この内容には応答できませんでした。メッセージを書き換えてください。"
            case .contextSizeExceeded:
                return "会話が長くなりました。メッセージを短くするか、アプリを終了して開き直してください。"
            default:
                break
            }
        }

        if let generationError = error as? LanguageModelSession.GenerationError {
            switch generationError {
            case .guardrailViolation, .refusal:
                return "この内容には応答できませんでした。メッセージを書き換えてください。"
            case .exceededContextWindowSize:
                return "会話が長くなりました。メッセージを短くするか、アプリを終了して開き直してください。"
            default:
                break
            }
        }

        return "返信を生成できませんでした。もう一度お試しください。"
    }

    private struct Message: Identifiable {
        let id = UUID()
        let speaker: String
        let text: String
    }
}
