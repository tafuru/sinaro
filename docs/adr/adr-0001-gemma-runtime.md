---
title: "ADR-0001: Gemma の推論に LiteRT-LM を使う"
status: "Accepted"
date: "2026-12-08"
authors: "Sinaro メンテナー"
tags: ["architecture", "decision", "inference"]
supersedes: ""
superseded_by: ""
---

# ADR-0001: Gemma の推論に LiteRT-LM を使う

## Status

**Accepted**

## Context

Duo の標準署名では、MLX Swift の Gemma 4 E4B を読み込むためのメモリを確保できなかった。LiteRT-LM 0.20.1 の Metal GPU / FP16 では、同じ端末で E4B が約10Kトークンの入力をピーク約1.5 GBで処理した。[実機比較](https://github.com/tafuru/sinaro/issues/24)

## Decision

Gemma のテキスト推論に LiteRT-LM を使用する。E4B は RoPE 修正版を採用する。約10Kトークンの実機比較では、同程度のメモリで修正版だけが履歴中の番号を正確に転記できた。

## Consequences

### Positive

- **POS-001** — Duo で Gemma 4 E4B に切り替え、端末上で会話を継続できる。

### Negative

- **NEG-001** — MLX 用のモデルファイルは別形式のため、新たにモデルを取得する必要がある。
- **NEG-002** — LiteRT-LM の配布バイナリに合わせ、iOS シミュレータのビルド対象は arm64 とする。

## Alternatives Considered

### MLX Swift

- **ALT-001** — Duo の標準署名で E4B の読み込みに必要なメモリを確保できず、採用を見送った。

### LiteRT-LM の標準配布版

- **ALT-002** — 約10Kトークンの比較で履歴中の番号を誤って転記したため、E4B の採用を見送った。

## Implementation Notes

- **IMP-001** — RoPE 修正版のリビジョンと SHA-256 をモデルごとに固定する。
- **IMP-002** — コンテキスト上限は実機で検証した10,240トークンとする。上限20,480では初期化時のメモリ確保に失敗した。

## References

- **REF-001** — [Issue #24 の実機比較](https://github.com/tafuru/sinaro/issues/24)
- **REF-002** — [PR #26 の実装と検証](https://github.com/tafuru/sinaro/pull/26)
