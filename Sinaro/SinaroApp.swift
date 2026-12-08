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
          ConversationView(scenario: .mountainLodge, library: testLibrary) { model, _, history in
            if model == .apple { return "Apple reply" }
            if ProcessInfo.processInfo.arguments.contains("-ui-test-gemma-insufficient-memory") {
              throw GemmaModel.LoadError.insufficientMemory
            }
            return history.first?.prompt == "My name is Aoi"
              && history.first?.reply == "Apple reply"
              ? "Gemma remembers Aoi" : "Gemma received no history"
          }
        } else if testReplies.isActive {
          ConversationView(scenario: .mountainLodge) { _, prompt, _ in
            try await testReplies.respond(to: prompt)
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

    var isActive: Bool {
      arguments.contains("-ui-test-failed-reply") || arguments.contains("-ui-test-long-reply")
    }

    var canFinish: Bool { pending != nil }

    func respond(to prompt: String) async throws -> String {
      await withCheckedContinuation { pending = $0 }

      if arguments.contains("-ui-test-failed-reply") {
        throw URLError(.cannotParseResponse)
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
