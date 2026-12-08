import SwiftUI
import UniformTypeIdentifiers

@main
struct LiteRTComparisonApp: App {
  var body: some Scene {
    WindowGroup { ComparisonView() }
  }
}

private struct ComparisonView: View {
  @State private var files: [ModelVariant: URL] = [:]
  @State private var verifiedFiles: Set<ModelVariant> = []
  @State private var importing: ModelVariant?
  @State private var showingImporter = false
  @State private var running = false
  @State private var errorMessage: String?
  @AppStorage("comparisonResults") private var savedResults = Data()
  @AppStorage("locationScores") private var savedScores = Data()
  @AppStorage("pendingComparison") private var pendingComparison = ""

  private var results: [Comparison.Result] {
    (try? JSONDecoder().decode([Comparison.Result].self, from: savedResults)) ?? []
  }

  private var scores: [String: Bool] {
    (try? JSONDecoder().decode([String: Bool].self, from: savedScores)) ?? [:]
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          Text("LiteRT-LM \(Comparison.runtimeVersion) · Metal GPU · FP16")
          if !pendingComparison.isEmpty {
            Text(pendingComparison).font(.footnote).foregroundStyle(.secondary)
          }
          if let errorMessage {
            Text(errorMessage).foregroundStyle(.red)
          }
        }
        ForEach(ModelVariant.allCases) { variant in
          Section(variant.title) {
            Button(files[variant]?.lastPathComponent ?? "モデルファイルを選ぶ") {
              importing = variant
              showingImporter = true
            }
            .disabled(running)
            Button("数値転記を実行") { run(variant, test: .number) }
              .disabled(running || files[variant] == nil)
            Button("現在地の会話を実行") { run(variant, test: .location) }
              .disabled(running || files[variant] == nil)
          }
        }
        ForEach(Array(results.enumerated()), id: \.offset) { index, result in
          Section {
            if let match = result.matchesExpectedNumber {
              Text(match ? "完全一致" : "不一致")
            }
            if let response = result.response {
              Text(response).textSelection(.enabled)
              if result.test == ComparisonCase.location.rawValue {
                Picker("現在地が街", selection: locationScore(index)) {
                  Text("未採点").tag(Bool?.none)
                  Text("正しい").tag(Optional(true))
                  Text("誤り").tag(Optional(false))
                }
              }
            }
            if let error = result.error {
              Text(error).foregroundStyle(.red)
            }
            if let tokens = result.lastPrefillTokens {
              LabeledContent("直近の Prefill", value: "\(tokens) tokens")
            }
            if let bytes = result.peakFootprintBytes {
              LabeledContent(
                "ピークメモリ",
                value: ByteCountFormatter.string(
                  fromByteCount: Int64(bytes), countStyle: .memory))
            }
            LabeledContent("熱状態", value: "\(result.thermalAtStart) → \(result.peakThermalState)")
          } header: {
            let model = ModelVariant(rawValue: result.model)
            let test = result.test == ComparisonCase.number.rawValue ? "数値転記" : "現在地"
            Text("\(model?.title ?? result.model) · \(test)")
          }
        }
        if !results.isEmpty, let report = reportText() {
          ShareLink(item: report) {
            Label("JSON レポートを共有", systemImage: "square.and.arrow.up")
          }
        }
      }
      .navigationTitle("LiteRT-LM 比較")
      .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.data]) { result in
        guard let importing else { return }
        do {
          files[importing] = try result.get()
          verifiedFiles.remove(importing)
          errorMessage = nil
        } catch {
          errorMessage = error.localizedDescription
        }
      }
    }
  }

  private func run(_ variant: ModelVariant, test: ComparisonCase) {
    guard !running, let url = files[variant] else { return }
    running = true
    errorMessage = nil
    pendingComparison = "\(variant.title) を比較中。中断した場合はファイルを選び直してください。"

    Task {
      let accessed = url.startAccessingSecurityScopedResource()
      defer {
        if accessed { url.stopAccessingSecurityScopedResource() }
        running = false
        pendingComparison = ""
      }
      do {
        if !verifiedFiles.contains(variant) {
          try await Task.detached(priority: .utility) {
            try Comparison.verify(file: url, expectedHash: variant.sha256)
          }.value
          verifiedFiles.insert(variant)
        }

        let result = await Comparison.run(variant, file: url, test: test)
        savedResults = try JSONEncoder().encode(results + [result])
      } catch {
        errorMessage = "\(variant.title) のファイルを検証できませんでした。指定リビジョンのファイルを選んでください。"
      }
    }
  }

  private func locationScore(_ index: Int) -> Binding<Bool?> {
    Binding {
      scores[String(index)]
    } set: { score in
      var updated = scores
      updated[String(index)] = score
      if let data = try? JSONEncoder().encode(updated) { savedScores = data }
    }
  }

  private func reportText() -> String? {
    let report = Comparison.Report(results: results, locationScores: scores)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return (try? encoder.encode(report)).flatMap { String(data: $0, encoding: .utf8) }
  }
}
