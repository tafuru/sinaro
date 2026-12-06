# 開発ガイド

Xcode 27 系と iOS Simulator ランタイムを用意します。以下のコマンドは、Xcode 27.2 と iOS 27.2 の iPhone Duo シミュレータを使う例です。

## シミュレータで手動確認する

1. リポジトリのルートにある `Sinaro.xcodeproj` を Xcode で開きます。
2. ツールバーで `Sinaro` スキームと iPhone シミュレータ（例：`iPhone Duo`）を選びます。
3. **Run（⌘R）** でビルドして起動します。シミュレータに `Sinaro` と表示されれば、起動できています。

## 自動テストを実行する

初回は Xcode から iPhone Duo シミュレータを起動してから、リポジトリのルートで次を実行します。別のシミュレータを使う場合は `-destination` を変更してください。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Sinaro.xcodeproj -scheme Sinaro \
  -destination 'platform=iOS Simulator,name=iPhone Duo,OS=27.2' \
  -parallel-testing-enabled NO test
```
