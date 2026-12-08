import FoundationModels
import SwiftUI

struct ModelManagementView: View {
  let library: ModelLibrary
  @State private var modelToRemove: ConversationModel?
  @State private var showsRemoval = false
  @State private var showsRemovalError = false

  var body: some View {
    List {
      appleRow
      ForEach(ConversationModel.downloadable) { model in
        if let download = library.download(for: model) {
          downloadRow(for: model, download: download)
        }
      }
    }
    .listStyle(.insetGrouped)
    .confirmationDialog(
      "ダウンロードを削除しますか？", isPresented: $showsRemoval,
      titleVisibility: .visible, presenting: modelToRemove
    ) { model in
      Button("ダウンロードを削除", role: .destructive) {
        Task {
          do {
            try await library.remove(model)
          } catch {
            showsRemovalError = true
          }
        }
      }
      .accessibilityIdentifier("confirm-model-removal")
    } message: { model in
      if let download = library.download(for: model) {
        let size = formatSize(download.files.byteCount)
        if library.selected == model {
          Text(
            "\(model.title) の約\(size)を解放します。削除後は Apple Intelligenceに切り替わります。再び使うには再ダウンロードが必要です。")
        } else {
          Text("\(model.title) の約\(size)を解放します。再び使うには再ダウンロードが必要です。")
        }
      }
    }
    .alert("ダウンロードを削除できませんでした", isPresented: $showsRemovalError) {
      Button("OK", role: .cancel) {}
    }
  }

  private var appleRow: some View {
    let available = SystemLanguageModel.default.isAvailable
    return selectionRow(.apple, detail: available ? appleModelDetail : "利用できません")
      .disabled(!available)
  }

  private var appleModelDetail: String? {
    if #available(iOS 27, *) {
      let name = SystemLanguageModel.default.variant.displayName
      if !name.isEmpty { return name }
    }
    return nil
  }

  private func formatSize(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }

  @ViewBuilder
  private func downloadRow(for model: ConversationModel, download: ModelDownload) -> some View {
    let total = download.files.byteCount
    let size = formatSize(total)
    switch download.downloadState {
    case .notDownloaded:
      HStack {
        modelLabel(model, detail: size)
        Button(action: download.download) {
          Text("ダウンロード")
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier(model == .gemma ? "download-gemma" : "download-gemma-e2b")
      }
    case .downloading(let received):
      HStack {
        VStack(alignment: .leading, spacing: 5) {
          modelLabel(model, detail: nil)
          ProgressView(value: Double(received), total: Double(total))
            .accessibilityLabel("ダウンロード中")
            .accessibilityValue("\(formatSize(received)) / \(size)")
            .accessibilityIdentifier(
              model == .gemma ? "gemma-download-progress" : "gemma-e2b-download-progress")
          Text("\(formatSize(received)) / \(size)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        iconButton("キャンセル", icon: "xmark.circle", action: download.cancel)
      }
      #if DEBUG
        if download.usesTestDownload {
          Button("Complete test download", action: download.finishTestDownload)
          Button("Fail test download", action: download.failTestDownload)
        }
      #endif
    case .verifying:
      HStack {
        modelLabel(model, detail: "ファイルを確認中")
        ProgressView()
          .accessibilityLabel("ファイルを確認中")
      }
    case .ready:
      HStack(spacing: 0) {
        selectionRow(model, detail: size)
        iconButton("ダウンロードを削除", icon: "trash", role: .destructive) {
          modelToRemove = model
          showsRemoval = true
        }
        .disabled(!library.canRemove(model))
        .accessibilityIdentifier(model == .gemma ? "remove-gemma" : "remove-gemma-e2b")
      }
    case .failed:
      HStack {
        modelLabel(model, detail: "ダウンロードに失敗")
        iconButton("再試行", icon: "arrow.clockwise.circle", action: download.download)
      }
    }
  }

  private func modelLabel(_ model: ConversationModel, detail: String?) -> some View {
    HStack(spacing: 10) {
      Group {
        if model == .apple {
          Image(systemName: "apple.logo")
            .font(.system(size: 19))
        } else {
          Image("GoogleLogo")
            .resizable()
            .renderingMode(.original)
            .scaledToFit()
            .frame(width: 18, height: 18)
        }
      }
      .frame(width: 24)
      .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text(model.title).font(.headline)
        if let detail {
          Text(detail)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    }
    .foregroundStyle(.primary)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func selectionRow(_ model: ConversationModel, detail: String?) -> some View {
    let selected = library.selected == model
    return Button {
      library.select(model)
    } label: {
      HStack(spacing: 0) {
        modelLabel(model, detail: detail)
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
          .contentTransition(.identity)
          .font(.title3)
          .foregroundStyle(selected ? Color.accentColor : Color.secondary)
          .frame(width: 44, height: 44)
          .accessibilityHidden(true)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.borderless)
    .animation(nil, value: selected)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func iconButton(
    _ title: String, icon: String, role: ButtonRole? = nil, action: @escaping () -> Void
  ) -> some View {
    Button(role: role, action: action) {
      Image(systemName: icon)
        .font(.title3)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.borderless)
    .accessibilityLabel(title)
  }
}
