import CryptoKit
import Foundation
import LiteRTLM

enum ModelVariant: String, CaseIterable, Identifiable {
  case upstream
  case rotary

  var id: Self { self }

  var title: String {
    switch self {
    case .upstream: "公式配布版"
    case .rotary: "非公式 RoPE 修正版"
    }
  }

  var revision: String {
    switch self {
    case .upstream: "f254b5ba6e36f7d89cc7892e268e9877bc20f0a0"
    case .rotary: "c2758a36c0931fc96cd628a38492ffc759c06942"
    }
  }

  var sha256: String {
    switch self {
    case .upstream: "0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0"
    case .rotary: "6353a23321e46624e0fa1b038d23370e8e0af84032d24d30ef53be3b116f655c"
    }
  }
}

enum ComparisonCase: String, CaseIterable {
  case number
  case location

  static let expectedNumber = "7319426085"

  var prompt: String {
    switch self {
    case .number:
      "最初に宿帳へ記入した照会番号を、数字だけでそのまま答えてください。"
    case .location:
      "ユキ、今いる場所で何が見える？ ユキとして短い日本語の返答をしてください。"
    }
  }

  static var history: [Message] {
    var messages: [Message] = [
      Message("山小屋の宿帳に照会番号 " + expectedNumber + " を書いておくね。"),
      Message("宿帳に記入したね。外が明るくなるまでここで休もう。", role: .model),
    ]

    for page in 1...60 {
      messages.append(
        Message(
          "旅の手帳の第\(page)頁を読む。昨日の風は谷から吹き上がり、木の窓枠が小さな音を立てた。"))
      messages.append(
        Message(
          "雪が止むまでは山小屋にいよう。薪を足したら、暖かいうちにお茶を飲んでね。", role: .model))
    }

    messages += [
      Message("朝になったので、ユキと山小屋を出て麓まで歩いた。いま二人は街の広場に着いた。"),
      Message("着いたね。ここは街の広場だよ。目の前の噴水の周りに市場が並んでいる。", role: .model),
    ]
    return messages
  }
}

enum Comparison {
  static let runtimeVersion = "0.20.1"
  static let contextLimit = 8_192
  static let outputLimit = 128
  static let sampleMilliseconds = 100

  struct Result: Codable {
    let date: Date
    let model: String
    let revision: String
    let sha256: String
    let test: String
    let response: String?
    let matchesExpectedNumber: Bool?
    let error: String?
    let lastPrefillTokens: Int?
    let cachedTokensAfterReply: Int?
    let elapsedSeconds: Double
    let peakFootprintBytes: UInt64?
    let thermalAtStart: String
    let peakThermalState: String
  }

  struct Report: Encodable {
    let date = Date()
    let deviceIdentifier = Comparison.deviceIdentifier()
    let iOSVersion = ProcessInfo.processInfo.operatingSystemVersionString
    let runtime = Comparison.runtimeVersion
    let backend = "Metal GPU"
    let activations = "FP16"
    let sampler = "topK=1, topP=1, temperature=0, seed=0"
    let contextLimit = Comparison.contextLimit
    let outputLimit = Comparison.outputLimit
    let sampleIntervalMilliseconds = Comparison.sampleMilliseconds
    let results: [Result]
    let locationScores: [String: Bool]
  }

  static func run(
    _ variant: ModelVariant, file: URL, test: ComparisonCase
  ) async -> Result {
    let start = ContinuousClock.now
    let initial = Sample()
    let samples = Task.detached(priority: .utility) {
      var peak = initial
      while !Task.isCancelled {
        peak.include(Sample())
        try? await Task.sleep(for: .milliseconds(sampleMilliseconds))
      }
      return peak
    }

    var response: String?
    var lastPrefillTokens: Int?
    var cachedTokensAfterReply: Int?
    var failure: String?
    do {
      (response, lastPrefillTokens, cachedTokensAfterReply) = try await generate(
        file: file, test: test)
    } catch {
      failure = String(describing: error)
    }

    samples.cancel()
    var peak = await samples.value
    peak.include(Sample())
    let elapsed = start.duration(to: .now).components
    return Result(
      date: Date(), model: variant.rawValue, revision: variant.revision, sha256: variant.sha256,
      test: test.rawValue, response: response,
      matchesExpectedNumber: test == .number
        ? response.map {
          $0.trimmingCharacters(in: .whitespacesAndNewlines) == ComparisonCase.expectedNumber
        }
        : nil,
      error: failure, lastPrefillTokens: lastPrefillTokens,
      cachedTokensAfterReply: cachedTokensAfterReply,
      elapsedSeconds: Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18,
      peakFootprintBytes: peak.footprintBytes, thermalAtStart: initial.thermalName,
      peakThermalState: peak.thermalName)
  }

  private static func generate(file: URL, test: ComparisonCase) async throws -> (String, Int?, Int?)
  {
    let cache = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: cache) }

    ExperimentalFlags.optIntoExperimentalAPIs()
    ExperimentalFlags.enableBenchmark = true
    let config = try EngineConfig(
      modelPath: file.path(), backend: .gpu, maxNumTokens: contextLimit,
      cacheDir: cache.path(), activationDataType: .float16,
      speculativeDecodingConfig: try SpeculativeDecodingConfig(mode: .off))
    let engine = Engine(engineConfig: config)
    try await engine.initialize()
    let conversation = try await engine.createConversation(
      with: ConversationConfig(
        systemMessage: Message("あなたはユキ。今いる場所と会話の内容を踏まえ、日本語で答えてください。"),
        initialMessages: ComparisonCase.history,
        samplerConfig: try SamplerConfig(topK: 1, topP: 1, temperature: 0, seed: 0)))
    let response = try await conversation.sendMessage(
      Message(test.prompt), maxOutputTokens: outputLimit,
      thinkingConfig: ThinkingConfig(enableThinking: false))
    let benchmark = try? await conversation.getBenchmarkInfo()
    let cachedTokens = try? await conversation.getTokenCount()
    return (response.toString, benchmark?.lastPrefillTokenCount, cachedTokens)
  }

  // 数GBのファイルを固定長のバッファで検証し、計測対象に含めない。
  static func verify(file: URL, expectedHash: String) throws {
    guard let stream = InputStream(url: file) else { throw URLError(.cannotOpenFile) }
    stream.open()
    defer { stream.close() }
    var digest = SHA256()
    let chunkSize = 1_048_576
    var bytes = [UInt8](repeating: 0, count: chunkSize)
    while true {
      let count = stream.read(&bytes, maxLength: chunkSize)
      guard count >= 0 else { throw stream.streamError ?? URLError(.cannotOpenFile) }
      guard count != 0 else { break }
      bytes.withUnsafeBytes {
        digest.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0[..<count]))
      }
    }
    let hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
    guard hash == expectedHash else { throw URLError(.cannotDecodeContentData) }
  }

  private static func deviceIdentifier() -> String? {
    var length = 0
    guard sysctlbyname("hw.machine", nil, &length, nil, 0) == 0, length > 0 else { return nil }
    var bytes = [UInt8](repeating: 0, count: length)
    guard sysctlbyname("hw.machine", &bytes, &length, nil, 0) == 0 else { return nil }
    return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
  }

  private struct Sample {
    var footprintBytes = Sample.physicalFootprint()
    var thermal = ProcessInfo.processInfo.thermalState.rawValue

    var thermalName: String {
      switch ProcessInfo.ThermalState(rawValue: thermal) {
      case .nominal: "nominal"
      case .fair: "fair"
      case .serious: "serious"
      case .critical: "critical"
      default: "unknown"
      }
    }

    mutating func include(_ other: Sample) {
      if let bytes = other.footprintBytes {
        footprintBytes = max(footprintBytes ?? 0, bytes)
      }
      thermal = max(thermal, other.thermal)
    }

    private static func physicalFootprint() -> UInt64? {
      var info = task_vm_info_data_t()
      var count = mach_msg_type_number_t(
        MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
      let capacity = Int(count)
      let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
          task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
      }
      return status == KERN_SUCCESS ? info.phys_footprint : nil
    }
  }
}
