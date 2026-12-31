# ui-hud Specification

## Purpose
描述對局中常駐的資訊介面：頂部 HUD、代幣膠囊、魔王橫幅、封鎖線標示、終點站倍率列、待命小豬托盤與說明、
發射區（彈射器／力道錶）、底部狀態列與訊息膠囊。
實作位置：`scripts/v4/game.gd`（`_draw_hud`、`_draw_boss_chips`、`_draw_ban_zones`、`_draw_landing`、`_draw_ball_row`、
`_draw_ball_tip`、`_draw_rail`、`_draw_status`、`_draw_message`、`_draw_debug`）。座標皆為 720×1430 設計座標。
頂部的道具架見 `ui-relics`，飛行中的算式條見 `ui-flight-feedback`，手牌見 `ui-build-controls`。

## Requirements

### Requirement: 頂部版面
頂部介面 SHALL 由上往下分列：資訊列 `HUD_BAR` → 代幣膠囊與道具架 → 魔王橫幅（只有魔王關）→ 訊息膠囊。
所有元件的右緣 MUST NOT 超過 `HUD_RIGHT = 584`，右上角留給發射軌道出口與小豬飛行。

#### Scenario: 魔王關
- **WHEN** 進入魔王關的擺盤階段
- **THEN** 資訊列、代幣列、魔王橫幅、訊息膠囊依序往下排，互不重疊，也不蓋住發射軌道

### Requirement: 頂部 HUD
對局畫面 SHALL 在 `HUD_BAR = Rect2(24, 14, 396, 76)` 畫霧白圓角窄卡，內容為：
左側「關卡」＋關卡數字；中段「本關分數」進度條（`level_score / target`，寬 176 px，最短 6 px），
標籤右側顯示「離突破線 N」（`N = ceil(target - level_score)`），達標後改顯示「已突破」；
右側大字目前分數（字級 30，太長時逐級縮小）與上方小字「/ 目標」。

#### Scenario: 一般關卡
- **WHEN** 非魔王關的 `build` 狀態
- **THEN** HUD 外框與關卡數字為墨紫黑 `#17142b`，目標字為丹寧藍 `C_SLATE`

#### Scenario: 魔王關配色
- **WHEN** `boss == true`
- **THEN** HUD 外框、關卡數字與「/ 目標」改為 `C_BOSS_RED #e8273a`

#### Scenario: 管理費提示
- **WHEN** `score_tax < 0.999`
- **THEN** 進度條下方以桃紅字顯示「管理費・分數 ×0.85」

#### Scenario: 離突破線分數
- **WHEN** `target = 6000`、`level_score = 4100`
- **THEN** 「本關分數」右側顯示「離突破線 1900」

### Requirement: 代幣膠囊
HUD 下方 `HUD_COIN = Rect2(26, 100, 122, 30)` SHALL 常駐顯示黃色膠囊「代幣 N」（`coin_total`，跨關累積）。

#### Scenario: 撿到代幣
- **WHEN** 小豬滾過盤面代幣、`coin_total` 增加
- **THEN** 撿取處飄出「+N 代幣」，膠囊數字同步更新

### Requirement: 魔王橫幅
魔王關的非飛行畫面 SHALL 在 `BOSS_BAR = Rect2(26, 138, 558, 74)` 畫深紅橫幅：左側「園方反撲」章（含「第 N 關・園區名」）、
「突破線」分數、右側「園方手段」膠囊。每個膠囊用一句話寫出效果，自動換行最多三列；超過 4 項時字級由 12 縮為 11、列距收緊。

| 手段 id | 膠囊文字 |
|---|---|
| `ban` | 封鎖線・斜線區禁擺夥伴 |
| `fewballs` | 宵禁・只有 N 隻小豬 |
| `tax` | 管理費・分數 ×0.85 |
| `pegs` | 加裝鐵樁・多 N 根 |
| `hazards` | 加裝設施・多 N 個 |
| `seal` | 終點站封條・封 N 格 |

#### Scenario: 進入魔王關
- **WHEN** 第 3／6／9 關的 `build` 狀態
- **THEN** 橫幅顯示，內框以 3.2 rad/s 呼吸閃爍，膠囊數字取自本關實際的限制

#### Scenario: 發射後
- **WHEN** `state == "flying"` 或鏡頭倍率 `>= 1.05`
- **THEN** 橫幅不畫

### Requirement: 封鎖線標示
有 `ban_rects` 時系統 SHALL 在每個禁放區畫血紅底（會呼吸）、整片 45° 斜紋、黑＋紅框，
中央放黑底標籤「封 鎖 線／禁止擺放夥伴」。夥伴實際佔用的格子碰到封鎖線時，該位置 MUST 判為不可放置。

#### Scenario: 拖曳到封鎖線
- **WHEN** 拖曳中的夥伴輪廓蓋到任一 `ban_rects` 的格子
- **THEN** `drag_valid = false`，預覽顯示紅色並標出原因（見 `ui-build-controls`）

#### Scenario: 斜放的空角
- **WHEN** 斜放夥伴只有邊界框的空角碰到封鎖線
- **THEN** 仍可放置

### Requirement: 終點站倍率列
盤面底部 `LAND_Y = 1086`、高 38 SHALL 畫 10 格終點站，每格寫出該格倍率（例如「×0.5」「×1」「×2」），
底色依倍率分級：≥ 2 桃紅、≥ 1.5 黃、≥ 1 銀、低於 1 灰紫。
槽牌從 `SLOT_TOP = LAND_Y - 10` 畫起，數字寫在 `SLOT_NUM_Y = LAND_Y + 3`：MUST 完整露在前緣橫木板與已進槽的小豬上方。
終點站夥伴只蓋住半格時，那格的倍率置中在露出來的部分，太窄就縮字。

#### Scenario: 終點站夥伴蓋住格子
- **WHEN** 有終點站夥伴放在某幾格上
- **THEN** 那幾格改畫該夥伴的站體，同一行寫牠的倍率（或「複製」「連鎖」）與「+pts」

#### Scenario: 被封條封住
- **WHEN** 某格被園方封條封住且沒有終點站夥伴蓋住
- **THEN** 整格畫警示斜紋與「封」牌，不寫倍率；滑過可看封條說明

### Requirement: 待命小豬托盤
鏡頭未放大的對局畫面 SHALL 在彈射器左側 `y = 986..1038` 畫深色托盤，由右往左排列剩餘的小豬
（`ball_index..balls_max-1`），第 i 隻中心為 `(608 - (i - ball_index) × 52, 1012)`。
目前這隻半徑 15.5 並加桃紅＋白雙環；其餘半徑 13。打完的直接移除，托盤跟著縮短。
托盤上方標「待命小豬（點選或滑過看說明）」。

#### Scenario: 打完一隻
- **WHEN** `ball_index` 從 1 變 2
- **THEN** 托盤少一格，原第 3 隻移到最靠彈射器的位置並成為目前這隻

#### Scenario: 測試關
- **WHEN** 隱藏測試關開啟、`balls_max = 999`
- **THEN** 托盤只畫接下來 8 隻

### Requirement: 小豬說明視窗
指標停在托盤某隻小豬 24 px 內、或點擊該小豬時，系統 SHALL 在 `y = 892` 畫 540×84 說明框：標題條為該小豬的顏色，
內容「名稱（第 N 隻・上膛中）」（只有目前這隻寫「上膛中」）與描述；被懸停的非目前小豬加冷光青外環。
點擊托盤 MUST NOT 直接拿起底下的盤面夥伴。

#### Scenario: 懸停第 3 隻
- **WHEN** 指標距第 3 隻中心 ≤ 24 px，且 `y` 在 986..1040
- **THEN** `hover_ball = 2`，顯示該小豬的名稱與說明，框體水平置中於該小豬並夾在畫面內 16 px

#### Scenario: 觸控點擊
- **WHEN** 觸控玩家在 `build` 狀態點第 3 隻小豬（沒有任何指標移動事件）
- **THEN** 顯示第 3 隻的說明，直到點擊其他地方

#### Scenario: 托盤底下有夥伴
- **WHEN** 托盤底下剛好有一隻盤面夥伴，玩家在小豬圖示上按下
- **THEN** 只點一下時顯示小豬說明；按住並拖動超過 10 px 才開始搬底下的夥伴

### Requirement: 發射區視覺
系統 SHALL 畫盤面上方的弧形軌道與右側發射通道（金屬外殼＋深槽＋白導軌＋出口冷光青警示嘴）、白色折角彈簧、桃紅拉把旋鈕與「彈射器」字樣。
拉把力道的輸入規則見 `ball-launch`。

#### Scenario: 待命
- **WHEN** `state` 不是 `aim` 也不是 `flying`
- **THEN** 在 `(RAIL_CH_X, LAUNCH_Y)` = `(657, 1046)` 畫目前這隻小豬

#### Scenario: 蓄力中
- **WHEN** `state == "aim"`
- **THEN** 旋鈕由 `KNOB_Y = 1006` 下移 `pull × PULL_MAX`（120 px），顏色由桃紅漸變到黃；彈簧跟著壓縮
- **AND** 在 `Rect2(630, 850, 22, 156)` 畫 10 格直式力道錶，亮 `pull_level()` 格，上方冷光青字「N格」

#### Scenario: 拉把沒拉開
- **WHEN** 抓拉把後幾乎沒拉就放手
- **THEN** 回到 `build`，訊息膠囊顯示「彈射器沒拉開——再抓一次」

### Requirement: 底部狀態列
擺盤可見時系統 SHALL 在 `y = 1236` 一列畫三塊：
左 `INFO_BOX`「牌庫 N　棄牌 M」與「機台 K 隻・派遣點 a/b」（派遣點為 0 時轉桃紅）；
中 `BTN_MAIN` 主按鈕；右 `SCORE_BOX` 上一投分數（`settle` 時收起）。下方 `y = 1312` 一行規則提示「每關 N 隻小豬　分數過突破線就解放園區　同關機台保留」，
其中 N 為 `balls_max`。主按鈕可按時 SHALL 有 hover 回饋（見 `ui-visual-style`）。

#### Scenario: 主按鈕文字與可按狀態
- **WHEN** 狀態分別為 `build`／`aim`／`settle`
- **THEN** 按鈕文字依序為「發射小豬」／「發射中…」／「結算中」
- **AND** 只有 `build` 時按鈕為冷光青 `#5fe3e8` 且可按，其餘為灰紫 `#8f86ad`

#### Scenario: 分數盒
- **WHEN** 狀態不是 `settle`
- **THEN** 標題「上一投分數」，數字為 `ball_scores` 最後一筆（沒有則 0）
- **AND** `settle` 時分數盒與規則提示都不畫，讓位給算式條的碰撞總分，同一個分數不出現兩次

#### Scenario: 宵禁
- **WHEN** 魔王關有「宵禁」，`balls_max = 3`
- **THEN** 規則提示寫「每關 3 隻小豬」

### Requirement: 訊息膠囊
`message_t > 0` 時系統 SHALL 畫冷光青膠囊顯示 `message`，`message_t` 每幀遞減。
平常畫在 `y = 160`，魔王關改畫在 `y = 218`（橫幅下方）；原則上水平置中，太長時縮字（12 → 9）並往左讓開發射軌道。
飛行中膠囊貼在放大視窗左上角的分數牌與道具架下方。整頁畫面會蓋住膠囊，那些畫面的回饋由頁面本身負責。

#### Scenario: 一般關開球
- **WHEN** 進入新一隻小豬的 `build`
- **THEN** 顯示「園區名　小豬 i/n｜名稱　派遣點 a/b」3.4 秒

#### Scenario: 魔王關開球
- **WHEN** 進入魔王關的一隻新小豬
- **THEN** 改顯示「★園方反撲★ 突破線 T｜手段名稱…」5 秒

#### Scenario: 夥伴就在膠囊底下
- **WHEN** 拖曳中的夥伴放不下，且牠的位置與膠囊重疊
- **THEN** 膠囊暫時不畫，讓放不下的標記與原因小牌看得見

### Requirement: Debug 面板
`debug == true` 時系統 SHALL 在 `Rect2(28, 146, 300, 76)` 畫半透明黑框，列出 fps、state、球數、零件數、hits、splits、combo、球倍率、
牌庫／棄牌／已放卡數，並以青色框標出每個零件的 `raw_rect_of` 佔格範圍。

#### Scenario: 按 F1
- **WHEN** 任意狀態按 `F1`
- **THEN** 切換 debug 面板顯示
