---
title: "ADR-0001: Gemma の推論に LiteRT-LM を使う"
status: "Accepted"
date: "2026-12-08"
authors: "Takahiro Furukawa (tafuru)"
tags: ["architecture", "decision", "inference"]
supersedes: ""
superseded_by: ""
---

# ADR-0001: Gemma の推論に LiteRT-LM を使う

## Status

**Accepted**

## Context

Sinaro では、日本語ロールプレイの途中で Apple Intelligence から Gemma に切り替えても、機内モードで会話を続けられるようにする。初回の実装と受け入れ検証の基準端末は **iPhone Duo** とする。開発時に継続して使える実機で、[Issue #20](https://github.com/tafuru/sinaro/issues/20) が求める右側ツールバーからモデル管理を開く導線と標準署名でのメモリ制約下の推論を同じ端末で検証できるためだ。対応機種を広げる際は、対象端末でも推論と会話の引き継ぎを確認する。

## Decision

- **推論エンジンは LiteRT-LM 0.20.1 の Metal GPU / FP16 を採用する。** iPhone Duo の標準署名で E4B を読み込めて、約1万トークンの入力をピーク約1.5 GBで処理できた。
- **E4B は非公式の RoPE 修正版を採用する。** 同じ条件で各版を1回ずつ比較したところ、約4,000トークンでは両版が照会番号に正答した。約1万トークンではピークメモリがほぼ同じで、番号を正確に転記できたのは修正版だけだった。現在地は両版とも正しく扱えた。採用の根拠は、この条件で履歴中の数値を正確に取り出せたことにある。[実機比較](https://github.com/tafuru/sinaro/issues/24)
- **採用判断時点の E2B の確認範囲は短い履歴での推論に限られていた。** E2B も RoPE 修正版を組み込み、iPhone Duo に転送したファイルを Sinaro と同じ推論経路で読み込むと、履歴中の名前を正しく回答した。この時点では、約1万トークンでの公式版との比較、アプリ内での実ファイル取得、中断後の復帰は未検証だった。[実装と検証](https://github.com/tafuru/sinaro/pull/26)

## Consequences

### Positive

- **POS-001** — iPhone Duo の Sinaro 本体で、機内モードのまま Apple Intelligence から Gemma 4 E4B に切り替えて会話を継続できた。

### Negative

- **NEG-001** — MLX 用のモデルファイルは別形式のため、新たにモデルを取得する必要がある。
- **NEG-002** — LiteRT-LM の配布バイナリに合わせ、iOS シミュレータのビルド対象は arm64 とする。
- **NEG-003** — 非公式配布物を使うため、更新ごとに入手元と差分を確認し、同じ実機条件で再検証する。

## Alternatives Considered

### MLX Swift

- **ALT-001** — iPhone Duo の標準署名で E4B の読み込みに必要なメモリを確保できず、採用を見送った。

### Gemma 4 E4B の公式配布モデル

- **ALT-002** — 約10Kトークンの比較で履歴中の番号を誤って転記したため、公式版の採用を見送った。

## Implementation Notes

- **IMP-001** — RoPE 修正版のリビジョンと SHA-256 をモデルごとに固定する。
- **IMP-002** — コンテキスト上限は入力と出力の合計で10,240トークンとする。これは実機で完走した設定値。上限20,480では履歴の処理前にメモリ確保に失敗した。
- **IMP-003** — 公式配布の E4B に上流修正が反映されたら、iPhone Duo、Metal GPU / FP16、同じ約1万トークンの履歴を使い、LiteRT-LM のバージョンと生成設定を両版で揃えて再比較する。番号が完全一致し、現在地を正しく扱い、ピークメモリが修正版と同程度なら、公式版への切り替えを再評価する。

## 追加検証（2026-12-09）

iPhone Duo 実機で、E2B・E4B の実ファイルを Sinaro の検証用ビルドから取得し、ファイル検証が完了することを確認した。転送のキャンセル後に再試行でき、ホーム画面から戻った後と転送中にアプリを再起動した後も取得を完了できた。取得済みモデルと選択は再起動後も保持された。[Issue #20 の検証記録](https://github.com/tafuru/sinaro/issues/20#検証記録)

この結果と短い履歴での推論確認により、E2B の採用条件を満たした。約1万トークンでの E2B 公式版との比較は未検証。

## References

- **REF-001** — [Issue #24 の実機比較](https://github.com/tafuru/sinaro/issues/24)
- **REF-002** — [PR #26 の実装と検証](https://github.com/tafuru/sinaro/pull/26)
- **REF-003** — [LiteRT-LM の FP16 位置精度に関する上流報告](https://github.com/google-ai-edge/LiteRT-LM/issues/3913)
