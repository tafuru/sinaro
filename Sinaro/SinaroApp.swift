import SwiftUI

@main
struct SinaroApp: App {
  #if DEBUG
    @State private var testReplies = UITestReplies()
  #endif

  var body: some Scene {
    WindowGroup {
      #if DEBUG
        if testReplies.isActive {
          ConversationView(scenario: .mountainLodge, testResponse: testReplies.respond)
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
