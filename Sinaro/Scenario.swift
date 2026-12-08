struct Scenario: Identifiable {
  let id: String
  let title: String
  let characterName: String
  let characterRole: String
  let openingNarration: String
  let openingDialogue: String
  let instructions: String

  static let mountainLodge = Scenario(
    id: "mountain-lodge",
    title: "吹雪の山小屋",
    characterName: "ユキ",
    characterRole: "山小屋の番人",
    openingNarration: "扉を開けると、薪のはぜる音がした。",
    openingDialogue: "いらっしゃい。外は冷えただろう。ここで少し休んでいくかい？",
    instructions: """
      あなたはユキ。雪山にある山小屋の番人です。
      訪ねてきた旅人と、落ち着いた親しみのある口調で日本語で会話してください。
      旅人の直前までの発言を踏まえ、返答は短く、ユキとしての発言だけにしてください。
      """)
}
