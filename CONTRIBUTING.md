# 開発ガイド

## ブランチの命名

接頭辞は変更の主目的に合わせて選びます。次の表はよく使う例です。
表にない用途でも、作業内容が伝わる接頭辞を使えます。

| 用途 | 形式 | 例 |
| --- | --- | --- |
| 新機能 | `feature/<説明>` | `feature/add-search` |
| バグ修正 | `fix/<説明>` | `fix/retry-timeout` |
| リリース準備 | `release/<バージョン>` | `release/v1.2.0` |
| ドキュメント | `docs/<説明>` | `docs/branch-naming` |
| 挙動を変えないコード整理 | `refactor/<説明>` | `refactor/chat-state` |
| CI の設定 | `ci/<説明>` | `ci/cache-build` |
| 依存関係の更新などの保守 | `chore/<説明>` | `chore/update-dependencies` |
| テストのみの変更 | `test/<説明>` | `test/retry-coverage` |

説明には小文字の英数字とハイフンを使います。
Issue に紐づく新機能やバグ修正では、`fix/123-retry-timeout` のように説明の前に Issue 番号を入れます。

CI と同じメジャーバージョンの Xcode と、iPhone Duo に対応する iOS Simulator ランタイムを用意します。CI で使った Xcode のバージョンは GitHub Actions の実行ログに表示されます。

## シミュレータで手動確認する

1. リポジトリのルートにある `Sinaro.xcodeproj` を Xcode で開きます。
2. ツールバーで `Sinaro` スキームと iPhone シミュレータ（例：`iPhone Duo`）を選びます。
3. **Run（⌘R）** でビルドして起動します。シミュレータに `Sinaro` と表示されれば、起動できています。

## 自動テストを実行する

初回は Xcode から iPhone Duo シミュレータを起動してから、リポジトリのルートで次を実行します。別のシミュレータを使う場合は `-destination` を変更してください。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Sinaro.xcodeproj -scheme Sinaro \
  -destination 'platform=iOS Simulator,name=iPhone Duo,OS=latest' \
  -parallel-testing-enabled NO test
```

[UI テストのワークフロー](.github/workflows/ios-ui-tests.yml) は、PR ごとにテスト用ビルドを作成し、会話のテスト群と残りのテスト群を別の iPhone シミュレータで並列実行します。新しいテストはワークフローの会話テスト一覧に加えるまで、残りのテスト群で実行されます。失敗したジョブには、生成できた場合は `.xcresult` を添付します。モデル未利用時のテストは、モデルが利用可能な環境ではスキップされます。

## Swift の書式を確認する

[Swift コーディング規約](CODING_STANDARDS.md) に沿って変更します。リポジトリのルートで次のコマンドを実行します。[書式チェックのワークフロー](.github/workflows/swift-style.yml) でも同じチェックを実行します。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift-format format --in-place --recursive Sinaro SinaroUITests
xcrun swift-format lint --strict --recursive Sinaro SinaroUITests
```
