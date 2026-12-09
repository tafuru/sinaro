import SwiftUI

@main
struct SinaroApp: App {
  @UIApplicationDelegateAdaptor(ModelDownloadAppDelegate.self) private var appDelegate
  #if DEBUG
    @State private var testReplies = UITestReplies()
    @State private var testLibrary: ModelLibrary? =
      ProcessInfo.processInfo.arguments.contains(
        "-ui-test-model-switch") ? .forUITests() : nil
  #endif

  var body: some Scene {
    WindowGroup {
      #if DEBUG
        if let testLibrary {
          ConversationView(scenario: .mountainLodge, library: testLibrary) {
            model, request, publish in
            if model == .apple {
              publish(.completed(.dialogue("Apple reply")))
              return
            }
            if ProcessInfo.processInfo.arguments.contains("-ui-test-gemma-insufficient-memory") {
              throw ReplyFailure.insufficientMemory
            }
            let first = request.history.first
            publish(
              .completed(
                .dialogue(
                  first?.prompt == "My name is Aoi" && first?.blocks == [.dialogue("Apple reply")]
                    ? "Gemma remembers Aoi" : "Gemma received no history")))
          }
        } else if testReplies.isActive {
          ConversationView(scenario: .mountainLodge) { _, request, publish in
            let showsPartial = ProcessInfo.processInfo.arguments.contains("-ui-test-partial-reply")
            if showsPartial {
              publish(.narrationPreview("雪が窓を"))
            }
            let response = try await testReplies.respond(to: request.prompt)
            if showsPartial {
              publish(.completed(.narration("雪が窓を打つ。")))
            }
            let previousReply: [ReplyBlock] = [
              .narration("雪が窓を打つ。"),
              .narration("薪がはぜる。"),
              .dialogue("ユキが答えた。"),
              .narration("風がやんだ。"),
            ]
            if request.history.last?.blocks == previousReply {
              publish(.completed(.dialogue("前の描写を引き継いだ。")))
            } else if showsPartial {
              publish(.completed(.narration("薪がはぜる。")))
              publish(.completed(.dialogue(response)))
              publish(.completed(.narration("風がやんだ。")))
            } else {
              publish(.completed(.dialogue(response)))
            }
          }
          .overlay(alignment: .topTrailing) {
            if testReplies.canFinish {
              Button("Finish test reply", action: testReplies.finish)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("finish-test-reply")
            }
          }
        } else {
          ConversationView(scenario: .mountainLodge)
        }
      #else
        ConversationView(scenario: .mountainLodge)
      #endif
    }
  }
}

#if DEBUG
  @MainActor
  @Observable
  private final class UITestReplies {
    private let arguments = ProcessInfo.processInfo.arguments
    private var pending: CheckedContinuation<Void, Never>?
    private var attempts = 0

    var isActive: Bool {
      arguments.contains("-ui-test-failed-reply") || arguments.contains("-ui-test-long-reply")
        || arguments.contains("-ui-test-partial-reply")
    }

    var canFinish: Bool { pending != nil }

    func respond(to prompt: String) async throws -> String {
      await withCheckedContinuation { pending = $0 }

      attempts += 1
      if arguments.contains("-ui-test-failed-reply")
        || (arguments.contains("-ui-test-partial-reply") && attempts == 1)
      {
        throw URLError(.cannotParseResponse)
      }
      if arguments.contains("-ui-test-partial-reply") {
        return "ユキが答えた。"
      }
      if prompt == "Is it easing?" {
        return "The storm is easing."
      }
      return String(repeating: "The storm is still raging outside.\n", count: 48)
    }

    func finish() {
      let reply = pending
      pending = nil
      reply?.resume()
    }
  }
#endif

private final class ModelDownloadAppDelegate: NSObject, UIApplicationDelegate {
  func application(
    _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    ModelLibrary.shared.restoreBackgroundEvents(
      identifier: identifier, completion: completionHandler)
  }
}
