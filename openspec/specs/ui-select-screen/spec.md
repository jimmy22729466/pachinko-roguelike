# ui-select-screen Specification

## Purpose
描述開局封面：標題、三張派系卡、名冊入口與操作說明便條。
實作位置：`scripts/v4/game.gd`（`_draw_select`、`_school_rect`、`FACTIONS`、`_on_press` 的 `select` 分支）；
派系資料來自 `scripts/v4/part_db.gd` 的 `SCHOOLS`。

## Requirements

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

### Requirement: 派系卡片
系統 SHALL 為 `DB.SCHOOLS` 每一項畫一張卡，第 i 張位置 `Rect2(32 + i×220, 318, 204, 440)`。
卡片內容：派系色標題條＋名稱、桃紅「[i+1] tag・代表 ○○」、派系口號、描述（自動換行）、
牌組中**不重複**的夥伴清單（最多 8 項，每項有色點、名稱、派遣點徽章、區域小膠囊「空／陸／海」，跨區夥伴寫「跨」），
以及底部黃色膠囊「派遣點 開局A・每隻+B・上限C」。

#### Scenario: 點卡片開局
- **WHEN** 點擊第 i 張卡片範圍
- **THEN** 以 `SCHOOLS[i].id` 呼叫 `start_run()`

#### Scenario: 鍵盤選派系
- **WHEN** 按 `1`／`2`／`3`
- **THEN** 等同點第 1／2／3 張卡

#### Scenario: 牌組有重複卡
- **WHEN** 某派系 `deck` 含兩張同 id 夥伴
- **THEN** 清單只列一次

#### Scenario: 派遣點膠囊
- **WHEN** 派系資料為 `dispatch_start = 2`、`dispatch_gain = 2`、`dispatch = 5`
- **THEN** 膠囊寫「派遣點 開局2・每隻+2・上限5」

### Requirement: 名冊入口
封面 SHALL 在 `CDX_OPEN = Rect2(226, 792, 268, 46)` 畫奶油按鈕「陣線名冊　C」，點擊進入名冊（`codex_back = "select"`）。

#### Scenario: 點名冊按鈕
- **WHEN** 點擊 `CDX_OPEN`
- **THEN** `state = "codex"`、`codex_tab = 0`

### Requirement: 說明便條
封面 SHALL 在 `Rect2(60, 856, 600, 120)` 畫霧白便條，四行分別說明：
牌庫流程、過突破線與地下補給站、鳥園／草原區／水族館的放置規則（桃紅字）、擺放與旋轉操作。
便條中的抽牌數、小豬數、關數 MUST 由 `DRAW_PER_BALL`、`BALLS_PER_LEVEL`、`LEVELS` 產生；操作說明 MUST 只列出實際有作用的操作。

#### Scenario: 關數
- **WHEN** `LEVELS = 9`
- **THEN** 便條寫「共 9 關」

#### Scenario: 操作說明
- **WHEN** 顯示操作說明列
- **THEN** 列出點一下抓起再點一次放下（或按住拖曳）、滾輪↑順時針／↓逆時針、Q／E 5°、抓著原地點＝轉 45°、C 名冊
