# アーキテクチャ決定記録

| 番号 | タイトル | 状態 | 決定日 |
| --- | --- | --- | --- |
| 0001 | [Gemma の推論に LiteRT-LM を使う](adr-0001-gemma-runtime.md) | Accepted | 2026-12-08 |

## 更新方法

- [テンプレート](template.md)を使い、次の空いている番号で `adr-NNNN-<名前>.md` を作る。採用前の決定日は「—」とする。
- 追加や状態変更と同じ変更で、この目次も更新する。状態は ADR 本文と front matter で揃える。
- 採用済みの判断を置き換える場合は、新しい ADR に旧 ADR を `supersedes` で記録する。旧 ADR の状態を `Superseded` にし、`superseded_by` に後継を記録する。本文にも双方へのリンクを置く。
