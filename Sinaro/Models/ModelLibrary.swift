import Foundation
import UIKit

enum ConversationModel: String, CaseIterable, Identifiable, Sendable {
  case apple
  case gemma
  case gemmaE2B

  static let downloadable: [Self] = [.gemmaE2B, .gemma]

  var id: Self { self }
  var title: String {
    switch self {
    case .apple: "Apple Intelligence"
    case .gemma: "Gemma 4 E4B"
    case .gemmaE2B: "Gemma 4 E2B"
    }
  }
}

@MainActor
@Observable
final class ModelLibrary {
  static let shared = ModelLibrary()

  private let preferences = UserDefaults.standard
  private let selectionKey = "conversation-model"
  private let engine = GemmaModel()
  private let downloads: [ConversationModel: ModelDownload] = [
    .gemma: ModelDownload(files: .e4b, backgroundIdentifier: "com.github.tafuru.sinaro.litert.e4b"),
    .gemmaE2B: ModelDownload(
      files: .e2b, backgroundIdentifier: "com.github.tafuru.sinaro.litert.e2b"),
  ]

  private(set) var selected: ConversationModel = .apple
  private var activeModel: ConversationModel?
  private var removingModels: Set<ConversationModel> = []
  #if DEBUG
    private var isTesting = false
  #endif

  private init() {
    if let raw = preferences.string(forKey: selectionKey),
      let saved = ConversationModel(rawValue: raw), download(for: saved)?.downloadState == .ready
    {
      selected = saved
    }
  }

  #if DEBUG
    static func forUITests() -> ModelLibrary {
      let library = ModelLibrary()
      library.isTesting = true
      library.selected = .apple
      for download in library.downloads.values { download.enableTestDownload() }
      return library
    }
  #endif

  func download(for model: ConversationModel) -> ModelDownload? {
    downloads[model]
  }

  func select(_ model: ConversationModel) {
    guard !removingModels.contains(model),
      model == .apple || download(for: model)?.downloadState == .ready
    else { return }
    selected = model
    #if DEBUG
      if isTesting { return }
    #endif
    preferences.set(model.rawValue, forKey: selectionKey)
  }

  func prepareForUse() async {
    for download in downloads.values { await download.prepareForUse() }
    #if DEBUG
      if isTesting { return }
    #endif
    // 各モデルの復元が済んだ時点で、転送中と検証待ちの両方を保護する。
    ModelStorage.app.discardOrphanedTransfers(
      keeping: Set(downloads.values.compactMap(\.activeBatch)))
  }

  func canRemove(_ model: ConversationModel) -> Bool {
    activeModel != model && !removingModels.contains(model)
  }

  func remove(_ model: ConversationModel) async throws {
    guard canRemove(model), let download = download(for: model) else { return }
    removingModels.insert(model)
    defer { removingModels.remove(model) }
    await engine.unload(file: download.files.modelURL(in: download.installed))
    try download.removeFiles()
    if selected == model { select(.apple) }
  }

  func replyGenerator(for model: ConversationModel) -> any ReplyGenerator {
    if model == .apple { return AppleModelReplyGenerator(library: self) }
    return GemmaReplyGenerator(library: self, model: model)
  }

  fileprivate func streamGemma(
    _ request: ReplyRequest, using model: ConversationModel, publish: @escaping PublishReplyEvent
  ) async throws {
    guard !removingModels.contains(model),
      let download = download(for: model), download.downloadState == .ready
    else {
      throw URLError(.fileDoesNotExist)
    }
    activeModel = model
    defer { activeModel = nil }
    try await engine.respond(
      request, file: download.files.modelURL(in: download.installed), publish: publish)
  }

  func releaseGemma() async {
    await engine.unload()
  }

  func restoreBackgroundEvents(identifier: String, completion: @escaping () -> Void) {
    if let download = downloads.values.first(where: { $0.backgroundIdentifier == identifier }) {
      download.restoreBackgroundEvents(completion: completion)
    } else {
      completion()
    }
  }
}

private struct AppleModelReplyGenerator: ReplyGenerator {
  let library: ModelLibrary

  func generate(_ request: ReplyRequest, publish: @escaping PublishReplyEvent) async throws {
    await library.releaseGemma()
    try await AppleReplyGenerator().generate(request, publish: publish)
  }
}

private struct GemmaReplyGenerator: ReplyGenerator {
  let library: ModelLibrary
  let model: ConversationModel

  func generate(_ request: ReplyRequest, publish: @escaping PublishReplyEvent) async throws {
    try await library.streamGemma(request, using: model, publish: publish)
  }
}

@MainActor
@Observable
final class ModelDownload: NSObject, URLSessionDownloadDelegate {
  enum DownloadState: Equatable {
    case notDownloaded
    case downloading(Int64)
    case verifying
    case ready
    case failed
  }

  #if DEBUG
    private(set) var usesTestDownload = false
  #endif

  let backgroundIdentifier: String
  let files: GemmaFiles
  private let preferences = UserDefaults.standard
  private var pendingKey: String { "gemma-download-\(files.revision)" }
  private(set) var activeBatch: String?
  private var bytesReceived: [String: Int64] = [:]
  private var verification: Task<Void, Never>?
  private var completionHandler: (() -> Void)?

  @ObservationIgnored private lazy var transfers: URLSession = {
    let configuration = URLSessionConfiguration.background(
      withIdentifier: backgroundIdentifier)
    configuration.sessionSendsLaunchEvents = true
    configuration.isDiscretionary = false
    return URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
  }()

  private(set) var downloadState: DownloadState = .notDownloaded

  private var libraryDirectory: URL {
    ModelStorage.app.library
  }

  var installed: URL {
    libraryDirectory.appending(path: files.revision, directoryHint: .isDirectory)
  }

  private func staging(_ batch: String) -> URL {
    ModelStorage.app.staging(batch)
  }

  init(files: GemmaFiles, backgroundIdentifier: String) {
    self.files = files
    self.backgroundIdentifier = backgroundIdentifier
    super.init()
    let installedModelExists = files.hasAllFiles(in: installed)
    if installedModelExists {
      downloadState = .ready
    } else if let batch = preferences.string(forKey: pendingKey) {
      activeBatch = batch
      downloadState = .downloading(0)
    }
  }

  #if DEBUG
    func enableTestDownload() {
      usesTestDownload = true
      downloadState = .notDownloaded
    }

    func finishTestDownload() {
      downloadState = .ready
    }

    func failTestDownload() {
      downloadState = .failed
    }
  #endif

  func prepareForUse() async {
    #if DEBUG
      if usesTestDownload { return }
    #endif
    guard let batch = activeBatch, verification == nil else { return }
    let tasks = await transfers.allTasks
    guard activeBatch == batch, verification == nil else { return }
    let directory = staging(batch)
    if files.hasAllFiles(in: directory) {
      verify(batch)
      return
    }
    let downloads = tasks.compactMap { task -> (GemmaFiles.Asset, Int64)? in
      guard let (_, asset) = matchingAsset(for: task) else { return nil }
      return (asset, task.countOfBytesReceived)
    }
    guard !downloads.isEmpty else {
      fail(batch)
      return
    }
    for asset in files.assets
    where FileManager.default.fileExists(
      atPath: directory.appending(path: asset.name).path())
    {
      bytesReceived[asset.name] = asset.bytes
    }
    for (asset, received) in downloads {
      bytesReceived[asset.name] = min(asset.bytes, max(bytesReceived[asset.name] ?? 0, received))
    }
    updateProgress()
  }

  func download() {
    guard downloadState == .notDownloaded || downloadState == .failed else { return }
    #if DEBUG
      if usesTestDownload {
        downloadState = .downloading(files.byteCount / 4)
        return
      }
    #endif
    let batch = UUID().uuidString
    do {
      let directory = staging(batch)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      var root = libraryDirectory
      try root.setResourceValues(URLResourceValues(excludingFromBackup: true))
    } catch {
      downloadState = .failed
      return
    }

    activeBatch = batch
    preferences.set(batch, forKey: pendingKey)
    bytesReceived = [:]
    downloadState = .downloading(0)
    for asset in files.assets {
      let task = transfers.downloadTask(with: files.source(for: asset))
      task.taskDescription = "\(batch)/\(asset.name)"
      task.resume()
    }
  }

  func cancel() {
    #if DEBUG
      if usesTestDownload {
        downloadState = .notDownloaded
        return
      }
    #endif
    guard let batch = activeBatch else { return }
    clearBatch()
    downloadState = .notDownloaded
    discard(batch)
  }

  func removeFiles() throws {
    guard downloadState == .ready else { return }
    #if DEBUG
      if usesTestDownload {
        downloadState = .notDownloaded
        return
      }
    #endif
    try ModelStorage.app.removeModel(at: installed)
    downloadState = .notDownloaded
  }

  func restoreBackgroundEvents(completion: @escaping () -> Void) {
    completionHandler = completion
    _ = transfers
  }

  private func verify(_ batch: String) {
    guard activeBatch == batch, verification == nil else { return }
    downloadState = .verifying
    // バックグラウンドでは転送だけを完了させ、ハッシュの確認はアプリが表示されてから行う。
    guard UIApplication.shared.applicationState == .active else { return }
    let directory = staging(batch)
    let files = self.files
    verification = Task {
      do {
        try await Task.detached(priority: .utility) { try files.verify(in: directory) }.value
        guard activeBatch == batch else { return }
        // 起動や復帰時にモデル全体を読み込むと、会話を始める前に OS に終了されることがある。
        let fileManager = FileManager.default
        // 破損した旧データは、置き換え用のモデルを検証できた時点で削除する。
        if fileManager.fileExists(atPath: installed.path()) {
          try fileManager.removeItem(at: installed)
        }
        try fileManager.moveItem(at: directory, to: installed)
        clearBatch()
        downloadState = .ready
      } catch {
        fail(batch)
      }
    }
  }

  private func clearBatch() {
    activeBatch = nil
    preferences.removeObject(forKey: pendingKey)
    verification = nil
    bytesReceived = [:]
  }

  private func fail(_ batch: String) {
    guard activeBatch == batch else { return }
    clearBatch()
    downloadState = .failed
    discard(batch)
  }

  private func discard(_ batch: String) {
    try? FileManager.default.removeItem(at: staging(batch))
    let session = transfers
    Task {
      for task in await session.allTasks where task.taskDescription?.hasPrefix("\(batch)/") == true
      {
        task.cancel()
      }
    }
  }

  private func matchingAsset(for task: URLSessionTask) -> (String, GemmaFiles.Asset)? {
    guard let batch = activeBatch,
      let description = task.taskDescription,
      let asset = files.assets.first(where: { "\(batch)/\($0.name)" == description })
    else { return nil }
    return (batch, asset)
  }

  nonisolated func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    MainActor.assumeIsolated {
      guard let (batch, asset) = matchingAsset(for: downloadTask) else { return }
      guard let response = downloadTask.response as? HTTPURLResponse,
        (200..<300).contains(response.statusCode)
      else {
        fail(batch)
        return
      }

      do {
        // 一時 URL は delegate が戻ると消えるため、このコールバック中に移動する。
        let directory = staging(batch)
        let downloaded = try location.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard downloaded.map(Int64.init) == asset.bytes else {
          fail(batch)
          return
        }
        try FileManager.default.moveItem(at: location, to: directory.appending(path: asset.name))
        if files.hasAllFiles(in: directory) {
          verify(batch)
        } else {
          bytesReceived[asset.name] = asset.bytes
          updateProgress()
        }
      } catch {
        fail(batch)
      }
    }
  }

  nonisolated func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    MainActor.assumeIsolated {
      guard let (_, asset) = matchingAsset(for: downloadTask) else { return }
      bytesReceived[asset.name] = min(totalBytesWritten, asset.bytes)
      updateProgress()
    }
  }

  private func updateProgress() {
    let bytes = bytesReceived.values.reduce(0, +)
    downloadState = .downloading(bytes)
  }

  nonisolated func urlSession(
    _ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?
  ) {
    MainActor.assumeIsolated {
      if error != nil, let (batch, _) = matchingAsset(for: task) {
        fail(batch)
      }
    }
  }

  nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    MainActor.assumeIsolated {
      let completion = completionHandler
      completionHandler = nil
      completion?()
    }
  }
}

private extension URLResourceValues {
  init(excludingFromBackup: Bool) {
    self.init()
    isExcludedFromBackup = excludingFromBackup
  }
}
