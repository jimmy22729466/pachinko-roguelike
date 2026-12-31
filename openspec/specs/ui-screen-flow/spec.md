# ui-screen-flow Specification

## Purpose
描述畫面狀態機：每個 `state` 畫什麼、接受哪些輸入、怎麼切換到下一個狀態，以及隱藏測試關。
實作位置：`scripts/v4/game.gd`（`state`、`_process`、`_unhandled_input`、`_on_press`、`_draw`、`paint_overlay`、`_toggle_test`）。
小豬本身的發射／結算規則見 `ball-launch`、`ball-lifecycle`；除了測試關以外，本規格只管畫面與輸入的路由。

## Requirements

### Requirement: 畫面狀態集合
系統 SHALL 以單一字串 `state` 表示目前畫面，合法值為：`prologue`（序章）、`select`（選派系封面）、`codex`（陣線名冊）、
`build`（擺盤）、`aim`（彈射器蓄力）、`flying`（小豬飛行）、`settle`（小豬全部離場、等待結算）、`tally`（結算演出）、`levelclear`（解放）、`loot`（魔王戰利品）、
`shop`（地下補給站）、`over`（起義失敗）、`clear`（全破）。畫布為 720×1430 直式。

#### Scenario: 直接執行遊戲
- **WHEN** `Game.tscn` 作為主場景載入，且還沒看過序章
- **THEN** `state` 為 `prologue`

#### Scenario: 由測試場景載入
- **WHEN** `Game.tscn` 被掛在其他節點底下
- **THEN** `state` 為 `select`，不播序章

### Requirement: 主流程切換
系統 SHALL 依下列順序推進狀態：
`prologue → select → build →（aim → flying → settle →（tally））× n → levelclear →（loot）→ shop → build …`，
最後一關離開補給站進 `clear`；任一關小豬用完仍未突破進 `over`。

#### Scenario: 選派系開局
- **WHEN** 在 `select` 點擊派系卡片或按 `1`／`2`／`3`
- **THEN** 呼叫 `start_run(school_id)`，進入第 1 關的 `build`

#### Scenario: 單投結算
- **WHEN** `flying` 狀態下場上存活的小豬歸零
- **THEN** 進入 `settle`；有小豬進站時停留 1.0 秒後進入 `tally`，演出全部播完才呼叫 `_after_shot()`
- **AND** 全部沒進站或在測試關時不進 `tally`，停留 1.2 秒後呼叫 `_after_shot()`

#### Scenario: 還有小豬在飛
- **WHEN** 一隻小豬進站，場上還有其他小豬
- **THEN** 維持 `flying`，不開始結算演出

#### Scenario: 達標提前過關
- **WHEN** `_after_shot()` 後 `level_score >= target`（不論剩幾隻小豬）
- **THEN** 進入 `levelclear`；停留 2.2 秒或點擊後呼叫 `_after_clear()`

#### Scenario: 打倒魔王
- **WHEN** 第 3 或第 6 關解放後前進，且還有沒拿過的戰利品
- **THEN** 先進入 `loot`，拿走一件或放棄後才進 `shop`

#### Scenario: 小豬用完未達標
- **WHEN** `ball_index >= balls_max` 且 `level_score < target`
- **THEN** 進入 `over`

#### Scenario: 離開補給站
- **WHEN** 在 `shop` 點出發按鈕、按 Enter 或 Space，或在沒開送走清單時按 Esc
- **THEN** 若 `level < LEVELS`：`level += 1` 並開始新關（`build`）；否則進入 `clear`

### Requirement: 序章
`prologue` 狀態系統 SHALL 以整頁畫面依序播放 4 張故事卡（插圖、標題、內文、頁碼點），按鈕為「跳過序章」與「下一張」，最後一張改為「開始起義」。
點畫面任何地方或按任何一般按鍵 MUST 翻下一張；點「跳過序章」或按 Esc 直接進封面。

#### Scenario: 翻完序章
- **WHEN** 在第 4 張卡點畫面
- **THEN** 進入 `select`

#### Scenario: 跳過
- **WHEN** 在任何一張卡按 Esc 或點「跳過序章」
- **THEN** 立刻進入 `select`

### Requirement: 名冊可從封面與補給站開啟
系統 SHALL 允許在 `select` 與 `shop` 開啟陣線名冊，並記住來源 `codex_back`，關閉時回到原畫面。

#### Scenario: 按 C 開關名冊
- **WHEN** 在 `select` 或 `shop` 按 `C`
- **THEN** `codex_back = state`、`codex_tab = 0`、夥伴頁捲回頂端、`state = "codex"`
- **AND** 在 `codex` 再按 `C` 時回到 `codex_back`

#### Scenario: 點返回按鈕
- **WHEN** 在 `codex` 點 `CDX_BACK`
- **THEN** `state = codex_back`

### Requirement: 鍵盤綁定依狀態路由
系統 SHALL 只在對應狀態處理按鍵，其餘狀態忽略。全域與擺盤操作的按鍵如下（畫面切換用的按鍵見「畫面切換按鍵」）：

| 按鍵 | 狀態 | 行為 |
|---|---|---|
| `F1` | 任何 | 切換 debug 面板 |
| `F2` | 任何 | 開關隱藏測試關 |
| `P` | `prologue` 以外 | 切換路線預覽 `show_path`，訊息膠囊提示開／關 |
| `Q`／`E` | 拿著夥伴時 | 逆／順時針旋轉 5°，長按每 0.045 秒連發（首次延遲 0.26 秒） |
| `R` | 拿著夥伴時 | 旋轉 90° |
| 滾輪上／下 | 拿著夥伴時 | 順／逆時針旋轉 5° |
| 滾輪上／下 | `codex` 夥伴頁 | 往上／往下捲動名冊（見 `ui-codex`） |
| Esc | 抓著夥伴時 | 放回手牌或原位 |
| `[`／`]`／Tab | 測試關 | 手牌換上一頁／下一頁 |
| 測試工具快捷鍵 | 測試關 | 見 `ui-test-mode` |

#### Scenario: 拖曳中旋轉
- **WHEN** 拖曳夥伴時按 `Q`
- **THEN** 夥伴逆時針旋轉 5°

#### Scenario: 手上沒有夥伴時按 Q
- **WHEN** `build` 狀態沒有拿著夥伴時按 `Q`
- **THEN** 沒有任何反應

### Requirement: 畫面切換按鍵
系統 SHALL 依狀態處理以下畫面切換按鍵，其餘狀態忽略：

| 按鍵 | 狀態 | 行為 |
|---|---|---|
| Esc | `prologue` | 跳過序章（其他鍵翻下一張） |
| `R` | `select`／`over`／`clear` | 以目前 `school` 重新開局 |
| `1`／`2`／`3` | `select` | 選對應派系開局 |
| Enter／Space | `build` | 呼叫 `fire()`（自動拉滿發射） |
| Enter／Space | `shop` | 離開補給站 |
| Esc | `codex` | 回到 `codex_back` |
| Esc | `shop` | 送走清單開著時先收起，否則離開補給站 |
| Esc | `loot` | 放棄戰利品，進補給站 |
| `C` | `select`／`shop`／`codex` | 開關名冊 |

#### Scenario: 非擺盤狀態按 Enter
- **WHEN** 在 `flying` 按 Enter
- **THEN** 沒有任何反應

#### Scenario: 名冊頁按 Esc
- **WHEN** 從補給站開啟名冊後按 Esc
- **THEN** 回到 `shop`，不會連帶離開補給站

#### Scenario: 從封面開名冊後按 Esc
- **WHEN** 從 `select` 開啟名冊後按 Esc
- **THEN** 回到 `select`

### Requirement: 點擊依狀態路由
左鍵按下時系統 SHALL 先以按下的位置更新 hover 狀態（讓沒有指標移動事件的觸控點擊也有正確目標），再依 `state` 判定：
`prologue` → `codex` → `select` → `over`／`clear` → `levelclear` → `loot` → `shop` → `flying`（蜘蛛絲）→ `build`。其他狀態不處理點擊。
名冊夥伴頁的卡片與捲動在放開時才判定輕點或拖曳（見 `ui-codex`）。
右鍵在任何狀態都 MUST NOT 有作用；所有流程操作 MUST 只靠點擊與拖曳就能完成。

#### Scenario: 擺盤時的判定順序
- **WHEN** `build` 狀態按下左鍵
- **THEN** 依序判定：抓著的手牌或夥伴要放下 → 待命小豬托盤 → 發射鈕 → 拉把 → 手牌 → 盤面夥伴 → 設施與鐵樁的「拔不動」回饋

#### Scenario: 飛行中點盤面
- **WHEN** `flying` 狀態點擊盤面範圍 `[FX0-12, FX1+12] × [FY0-12, LAND_Y]`
- **THEN** 呼叫 `balls.web_pull(pos)`；有還沒用過蜘蛛絲的繩索小豬時把牠拉向點擊處

#### Scenario: 解放畫面點擊
- **WHEN** `levelclear` 狀態在畫面任意位置按下左鍵
- **THEN** 立刻前進，不必等 2.2 秒

#### Scenario: 結果按鈕
- **WHEN** `over` 或 `clear` 狀態點重新開始的主按鈕
- **THEN** 以目前派系呼叫 `start_run`
- **AND** 點「換派系」時 `state = "select"`；點按鈕以外的地方沒有反應

#### Scenario: 右鍵
- **WHEN** 任何狀態按下右鍵
- **THEN** 沒有任何反應，手牌、盤面與牌庫都不變

### Requirement: 各狀態的繪製層
系統 SHALL 分兩層繪製：主節點 `_draw()` 畫機台、盤面與常駐 UI；`Overlay` 節點的 `paint_overlay()` 依序畫拖曳預覽、算式條、
浮字、音效字、HUD 道具架、訊息膠囊、開場卡、整頁畫面、說明視窗與 debug 面板。
名冊夥伴頁例外：卡片畫在 `Overlay` 底下會裁切的 `codex_list` 層，說明視窗與 debug 面板改畫在它上面的 `codex_tip` 層。
整頁畫面（`prologue`、`select`、`codex`、`shop`、`loot`、`levelclear`、`over`、`clear`）MUST 以 `_page_bg` 或封面背景整個蓋住盤面。

#### Scenario: 擺盤階段
- **WHEN** `state == "build"` 且鏡頭倍率 `< 1.05`
- **THEN** 畫 HUD、手牌、底部狀態列與待命小豬托盤

#### Scenario: 飛行中收起 UI
- **WHEN** `state == "flying"` 或鏡頭倍率 `>= 1.05`
- **THEN** HUD、手牌、底部狀態列、待命小豬托盤與魔王橫幅都不畫，只留盤面、飛行分數牌、道具架、訊息膠囊與算式條

### Requirement: 擺盤補牌保險
系統 SHALL 在 `build` 狀態發現手牌為空、但牌庫＋棄牌仍有卡時自動補牌，避免玩家空手卡住。

#### Scenario: 空手回到擺盤
- **WHEN** `state == "build"`、`hand.is_empty()` 且 `deck.total_cards() > 0`
- **THEN** 下一幀呼叫 `_refill_hand()`

### Requirement: 隱藏測試關的開關
系統 SHALL 在任何畫面（含序章與封面）以 `F2` 開關隱藏測試關 `test_mode`。開啟與關閉都 MUST 以目前派系從第 1 關重開一局，原本那局不保留。
飛行中切換時 MUST 先移除場上所有小豬，它們不得在新局結算、計分或產生分身。

#### Scenario: 開啟
- **WHEN** 在任何畫面按 `F2`，且測試關是關閉的
- **THEN** 進入第 1 關 `build`，訊息膠囊顯示「★隱藏測試關★ 無限發射・派遣點 ∞・全部動物（[ ] 或 Tab 換頁，F2 關閉）」
- **AND** HUD 代幣列右側以桃紅字標「★隱藏測試關（F2 關閉）・發射 ∞・派遣點 ∞」，小豬數顯示為 ∞

#### Scenario: 關閉
- **WHEN** 測試關開啟時按 `F2`
- **THEN** 重開一局普通局，小豬數、派遣點、手牌與盤面都回到正常規則

#### Scenario: 飛行中切換
- **WHEN** 場上有小豬在飛時按 `F2`
- **THEN** 新局開始時場上沒有任何小豬，本投聲勢、接力與關卡分數都是 0

### Requirement: 測試關規則
`test_mode` 開啟時系統 SHALL 把本關小豬數與派遣點都設為 `TEST_DISPATCH = 999`，每投結算後重新補滿，且 MUST NOT 判定過關或失敗，分數只會累加。
剛開啟時盤面不撒園方設施與代幣；起始鐵樁與終點站倍率照常。盤面夥伴在每投之間保留。
設施、代幣、鐵樁、關卡、小豬與道具可以用測試工具面板改（見 `ui-test-mode`）。

#### Scenario: 分數超過突破線
- **WHEN** 測試關累計分數超過 `target`
- **THEN** 仍回到 `build` 繼續下一隻，不進 `levelclear`

### Requirement: 測試關手牌分頁
測試關的手牌 SHALL 不從牌庫抽，改為列出所有可當卡片的夥伴（39 隻，含終點站夥伴，只排除園方設施），依 天空 → 陸地 → 海洋、同區由小到大排序，每頁 `TEST_HAND = 8` 張。
`[` 換上一頁、`]` 或 Tab 換下一頁，頁碼頭尾相接；手牌標題改寫目前頁碼。

#### Scenario: 換頁
- **WHEN** 測試關在最後一頁按 `]`
- **THEN** 回到第 1 頁，訊息膠囊顯示「測試關：第 1/N 頁手牌（[ ] 或 Tab 換頁）」

#### Scenario: 下一隻小豬
- **WHEN** 測試關打完一投
- **THEN** 同一頁手牌全部重新可用，牌庫與棄牌不受影響

#### Scenario: 牌組張數
- **WHEN** 測試關從手牌擺下一隻夥伴，發射前後查看牌組張數
- **THEN** 這隻只以機台上的夥伴算一次；測試關的手牌不計入牌組張數
