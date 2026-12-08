# LiteRT-LM 実機比較

Sinaro の [Issue #24](https://github.com/tafuru/sinaro/issues/24) 用の検証アプリ。iPhone Duo で Gemma 4 E4B の2つの配布ファイルを比較する。

## 準備

1. Git LFS をインストールし、Xcode で `LiteRTComparison.xcodeproj` を開く。LiteRT-LM は Swift Package Manager が取得する。
2. `LiteRTComparison` ターゲットに開発チームを設定し、iPhone Duo を選んで実行する。
3. 両方のモデルを iPhone の「ファイル」に保存し、アプリ内で対応する欄に指定する。初回の実行時に SHA-256 を照合する。

| 比較対象 | 固定した配布ファイル |
| --- | --- |
| 公式配布版 | [gemma-4-E4B-it.litertlm](https://huggingface.co/litert-community/gemma-4-E4B-it-litert-lm/blob/f254b5ba6e36f7d89cc7892e268e9877bc20f0a0/gemma-4-E4B-it.litertlm) |
| 非公式 RoPE 修正版 | [gemma-4-E4B-it-fp16-rope.litertlm](https://huggingface.co/PowerBeef02/gemma-4-E4B-it-litert-lm-fp16-rope/blob/c2758a36c0931fc96cd628a38492ffc759c06942/gemma-4-E4B-it-fp16-rope.litertlm) |

## 計測

- 同じ端末で、熱状態が同程度のときに各モデルの「数値転記」「現在地の会話」を実行する。各回とも新しいセッションと一時キャッシュを使う。数値転記は空白を除いた応答全体を照会番号の期待値と比較する。
- 現在地は応答を読んで採点する。ユキが街の広場にいることを前提に答えれば正しい。山小屋にいると答えた場合や、現在地を判断できない場合は誤りとする。
- 入力履歴は約4,000トークン。レポートには SDK が報告する直近の prefill のトークン数を記録する。
- ピークメモリは初期化から返信までのアプリの物理メモリ使用量を100ミリ秒間隔でサンプリングした最大値。熱状態は iOS の公表する段階を記録する。
- 「JSON レポートを共有」で応答と計測、採点を取り出す。比較時点の上流の修正状況も確認し、結果と採用判断を Issue に残す。

参照先は [LiteRT-LM #3913](https://github.com/google-ai-edge/LiteRT-LM/issues/3913)。
