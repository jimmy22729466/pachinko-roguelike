# ui-result-screens Specification

## Purpose
描述關卡開場卡與關卡結果畫面（解放、起義失敗、全園解放）。
實作位置：`scripts/v4/game.gd`（`_draw_intro_card`、`_intro_hazard_line`、`_result_popup`、`_draw_levelclear`、`_draw_over`、`_draw_allclear`、
`_draw_result_buttons`、`_scores_text`、`_levels_text`；文案來自 `STORY_LEVELS`、`ENDING_WIN`、`ENDING_LOSE`）。
魔王戰利品畫面見 `ui-relics`。

## Requirements

### Requirement: 結果彈窗共用樣式
三種結果畫面 SHALL 以 `_page_bg` 蓋住盤面，再用 `_result_popup` 畫霧白大框：
硬陰影、6 px 墨紫黑外框、頂部 64 px 色帶標題（白字＋描邊）、內嵌淺紫資訊面板。

#### Scenario: 色帶顏色
- **WHEN** 畫解放／失敗／全破彈窗
- **THEN** 色帶分別為桃紅／桃紅／黃

#### Scenario: 分數很多
- **WHEN** 各隻小豬或歷關分數的文字比面板寬
- **THEN** 該行字級逐級縮小，不超出面板

### Requirement: 解放畫面
`state == "levelclear"` 時系統 SHALL 顯示「<園區名>解放！」彈窗，內容：
「本關分數 A ／ 突破線」、「N 隻小豬：」加各投得分（以「 / 」串接，N 為實際派出的隻數）、「最高接力 N」、
「本關搶回 C 代幣・持有 T」、「點畫面繼續」，以及一條顯示自動前進剩餘時間的倒數條。
點擊畫面任意位置立刻前進；沒有點擊時停留 `LEVELCLEAR_WAIT = 2.2` 秒後自動前進。

#### Scenario: 提前過關
- **WHEN** 第 3 隻小豬就突破
- **THEN** 得分列寫「3 隻小豬：」並只列出 3 個分數

#### Scenario: 一般關前進
- **WHEN** 解放一般關（或第 9 關）後點擊或等待 2.2 秒
- **THEN** 進入補給站

#### Scenario: 魔王關前進
- **WHEN** 解放第 3 或第 6 關後點擊或等待 2.2 秒
- **THEN** 先進入魔王戰利品畫面（見 `ui-relics`）

#### Scenario: 倒數條
- **WHEN** 解放畫面已出現 1.1 秒
- **THEN** 倒數條剩下一半長度

### Requirement: 失敗畫面
`state == "over"` 時系統 SHALL 顯示「起 義 失 敗」彈窗，內容：失敗結局台詞、
「第 L 關 <園區名>　分數 A ／ 突破線」、「N 隻小豬：」加各投得分、「歷關分數 [...]」、「小豬被抓回農場了……」。
彈窗下方 SHALL 有兩顆可點擊按鈕：「再起義一次」（主按鈕，冷光青）與「換派系」（次要按鈕，奶油色）；`R` 鍵等同「再起義一次」。

#### Scenario: 失敗後重開
- **WHEN** 在 `over` 按 `R` 或點「再起義一次」
- **THEN** 以同一派系從第 1 關重新開局

#### Scenario: 換派系
- **WHEN** 在 `over` 點「換派系」
- **THEN** 回到封面 `select`，可以重新選派系

#### Scenario: 觸控玩家
- **WHEN** 沒有鍵盤的玩家在失敗畫面
- **THEN** 只靠點擊就能重新開局或回到封面

### Requirement: 全破畫面
`state == "clear"` 時系統 SHALL 顯示「全 園 解 放」彈窗，內容：五行勝利結局（標語那行用桃紅大字）、
「N 關全破　最高接力 M　牌庫 K 張」、「歷關分數 [...]」。
彈窗下方 SHALL 有「再玩一輪」（主按鈕，冷光青）與「換派系」（次要按鈕，奶油色）兩顆可點擊按鈕；`R` 鍵等同「再玩一輪」。

#### Scenario: 全破後重開
- **WHEN** 在 `clear` 按 `R` 或點「再玩一輪」
- **THEN** 以同一派系重新開局

#### Scenario: 全破後換派系
- **WHEN** 在 `clear` 點「換派系」
- **THEN** 回到封面 `select`

### Requirement: 關卡開場卡
每關開始時系統 SHALL 顯示開場卡，一般關 `INTRO_TIME = 2.6` 秒、魔王關 `INTRO_TIME_BOSS = 3.2` 秒，由中線展開、最後 0.35 秒壓扁淡出。
只在 `build`／`aim` 狀態顯示。開場卡 MUST NOT 擋操作：點擊或按任何鍵會讓它提早淡出，該次輸入照常生效。

#### Scenario: 一般關
- **WHEN** 進入第 1 關
- **THEN** 奶油卡片顯示「第一幕：覺醒・第 1／9 關」、園區名、開場台詞與「突破線 N　小豬 M　點一下開始」

#### Scenario: 進入後面章節
- **WHEN** 章節倍率大於 1（第 4 關起的一般關）
- **THEN** 突破線後面以桃紅字註明「（園方加強戒備 +N%）」

#### Scenario: 魔王關
- **WHEN** 進入第 3 關
- **THEN** 盤面蓋暗紅罩色，橫跨全寬的深紅橫幅顯示「！ 園 方 反 撲 ！」、反派名牌與台詞對話框、「突破線 N　園方手段 K 項」

#### Scenario: 新設施登場
- **WHEN** 本關第一次出現某種園方設施
- **THEN** 開場卡下方多一塊紅牌「園方新設施：○○」
