# Gemma の推論に LiteRT-LM を使う

MLX Swift では Duo の標準署名で E4B の読み込みに必要なメモリを確保できなかった。LiteRT-LM 0.20.1 の Metal GPU / FP16 では、同じ端末で E4B が約10Kトークンの入力をピーク約1.5 GBで処理した。公式配布版は履歴中の番号を誤り、RoPE 修正版は正確に転記した。[実機比較](https://github.com/tafuru/sinaro/issues/24)

Gemma のテキスト推論に LiteRT-LM を使用する。配布元が異なる RoPE 修正版はモデルごとにリビジョンと SHA-256 を固定する。コンテキスト上限は10,240トークンとする。上限20,480ではモデル初期化時のメモリ確保に失敗した。

MLX 用のファイルは別形式のため、LiteRT-LM 用のモデルを新たに取得する。LiteRT-LM の配布バイナリに合わせ、iOS シミュレータでのビルドは arm64 を対象とする。
