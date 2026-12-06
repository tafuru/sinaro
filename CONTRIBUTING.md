# 開発ガイド

Xcode 27 系と iOS Simulator ランタイムを用意します。以下のコマンドは、インストール済みの最新の iPhone Duo 対応ランタイムを使います。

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

## Swift の書式を確認する

[Swift コーディング規約](CODING_STANDARDS.md) に沿って変更します。リポジトリのルートで次のコマンドを実行します。CI は GitHub Actions の `xcode-27` ランナーで既定の Xcode を使います。使用したバージョンは実行ログで確認できます。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift-format format --in-place --recursive Sinaro SinaroUITests
xcrun swift-format lint --strict --recursive Sinaro SinaroUITests
```
