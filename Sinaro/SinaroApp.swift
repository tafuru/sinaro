import SwiftUI

@main
struct SinaroApp: App {
  var body: some Scene {
    WindowGroup {
      #if DEBUG
        ConversationView(testResponse: testResponse)
      #else
        ConversationView()
      #endif
    }
  }

  #if DEBUG
    private var testResponse: ((String) async throws -> String)? {
      let arguments = ProcessInfo.processInfo.arguments
      if arguments.contains("-ui-test-failed-reply") {
        return { _ in
          try await Task.sleep(for: .seconds(2))
          throw URLError(.cannotParseResponse)
        }
      }
      if arguments.contains("-ui-test-long-reply") {
        return { prompt in
          if prompt == "Is it easing?" {
            try await Task.sleep(for: .seconds(15))
            return "The storm is easing."
          }
          try await Task.sleep(for: .seconds(2))
          return String(repeating: "The storm is still raging outside.\n", count: 48)
        }
      }
      return nil
    }
  #endif
}
