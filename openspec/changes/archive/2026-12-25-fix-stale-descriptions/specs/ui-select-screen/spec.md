# Spec Delta

## MODIFIED Requirements

### Requirement: 封面版面
`state == "select"` 時系統 SHALL 以整頁深紫洞穴背景蓋住盤面，由上而下畫：
白色大標「DIABALLLLLA！」、冷光青膠囊「ROGUELIKE」、副標「金幣動物園・機台解放陣線」、兩行玩法簡述、
一行 `F2` 測試關小字、三張派系卡、名冊按鈕、說明便條、底部三顆裝飾水晶與一行提示。
玩法簡述中的每關小豬數與每隻抽牌數 MUST 由 `BALLS_PER_LEVEL`、`DRAW_PER_BALL` 產生。

#### Scenario: 進入封面
- **WHEN** 序章結束或由結果畫面選「換派系」
- **THEN** 封面完整顯示，盤面、HUD、手牌皆不可見

#### Scenario: 玩法簡述
- **WHEN** `BALLS_PER_LEVEL = 5`、`DRAW_PER_BALL = 4`
- **THEN** 簡述寫「一關 5 隻小豬．每隻抽 4 張，花派遣點派夥伴上機台」；常數改變時文字跟著改變

#### Scenario: 洗牌說明
- **WHEN** 玩家閱讀封面的說明便條
- **THEN** 便條說明牌庫抽完才把棄牌洗回，不寫「不足就洗回」
