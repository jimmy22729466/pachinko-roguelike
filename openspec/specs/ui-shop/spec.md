# ui-shop Specification

## Purpose
描述每關解放後的地下補給站：貨架、價格、購買、翻垃圾桶、送走夥伴、離開。
實作位置：`scripts/v4/game.gd`（`_open_shop`、`_roll_shop`、`_buy`、`_part_price`、`_ball_price`、`reroll_cost`、`_draw_shop`、送走清單相關函式）。
道具貨架與道具架的畫面見 `ui-relics`，道具的抽選與價格規則見 `relic-system`，牌庫循環見 `part-deck`。

## Requirements

### Requirement: 開店與貨架內容
進入補給站時系統 SHALL 用 `shop_rng.seed = 5300 + level × 43` 抽出 6 格貨架：
已解鎖的特訓小豬少於 3 種時為 4 隻夥伴＋2 種未解鎖的特訓小豬，否則為 6 隻夥伴。
夥伴從 `DB.card_ids()` 抽出且同一貨架不重複。手上殘留的手牌 MUST 先歸入棄牌。

#### Scenario: 同一關重現
- **WHEN** 以相同的解鎖狀態在同一關開店
- **THEN** 初始貨架內容相同

#### Scenario: 特訓小豬已滿
- **WHEN** 已解鎖 3 種特訓小豬
- **THEN** 6 格全部是夥伴

### Requirement: 價格
系統 SHALL 以下列算式標價，畫面與扣款使用同一個函式：
夥伴 `max(8, round(cost × 0.5))`；特訓小豬 `round(BALL_COST × 0.8)`，未列在 `BALL_COST` 的以 160 計。

#### Scenario: 便宜的夥伴
- **WHEN** 夥伴 `cost = 10`
- **THEN** 售價為 8 代幣

#### Scenario: 特訓小豬
- **WHEN** 特訓小豬 `BALL_COST = 200`
- **THEN** 售價為 160 代幣

### Requirement: 補給站版面
`state == "shop"` 時系統 SHALL 以整頁背景由上而下畫：「地下補給站」標題、代幣膠囊、說明緞帶、
6 格貨架、道具貨架、道具架、阿撿的頭像與對話框、提示列、三顆按鈕、牌庫與特訓小豬摘要。
第 i 格貨架位置為 `Rect2(40 + (i%2)×340, 302 + (i/2)×152, 300, 148)`，繪圖與點擊共用同一個 Rect。

#### Scenario: 進入補給站
- **WHEN** 解放畫面結束後進入 `shop`
- **THEN** 看不到盤面、HUD 與手牌，阿撿說一句開場白

### Requirement: 貨架卡片
每張卡 SHALL 顯示稀有度色條、圖示、名稱、「稀有度・分類」、描述與價格膠囊；名稱太長時縮字，MUST NOT 被價格膠囊蓋住（含「大聲公小豬・倍率珠」）。
色條：普通銀、稀有藍、史詩桃紅、傳說黃、特訓小豬冷光青。
夥伴卡的描述 SHALL 只顯示第一段（「\n連動：」之前）；連動說明看說明視窗。

#### Scenario: 買不起
- **WHEN** `coin_total` 小於售價
- **THEN** 整張卡變暗，並顯示「差 N」

#### Scenario: 已售出
- **WHEN** 該格已買走
- **THEN** 卡片變暗並蓋上斜的「已售出」章，點擊沒有反應

### Requirement: 夥伴說明視窗
指標停在未售出的夥伴卡時系統 SHALL 在卡片上方顯示說明視窗，位置固定，不跟著指標移動。特訓小豬卡與已售出的卡不顯示。

#### Scenario: 懸停夥伴卡
- **WHEN** 指標停在未售出的夥伴卡上
- **THEN** 顯示該夥伴的說明視窗

### Requirement: 購買
點擊未售出且買得起的卡片時系統 SHALL 扣除售價並標記售出：夥伴加 1 張到牌庫；特訓小豬加入已解鎖清單，之後每關的小豬從中安排，每關最多 3 種。

#### Scenario: 買夥伴
- **WHEN** 點擊買得起的夥伴卡
- **THEN** 牌庫加 1 張，提示「○○加入陣線　牌庫 +1 張」

#### Scenario: 代幣不夠
- **WHEN** 點擊買不起的卡片
- **THEN** 不扣代幣、不售出，提示「代幣不夠，還差 N」

### Requirement: 翻垃圾桶
點擊 `SHOP_REROLL = Rect2(46, 1036, 190, 56)` 時系統 SHALL 扣除 `reroll_cost()`（基本 20 代幣，減去道具的 `reroll_off`，最低 0），並把 6 格貨架與道具貨架一起換新。
費用不隨次數增加。

#### Scenario: 代幣足夠
- **WHEN** 持有 20 代幣、沒有折扣道具，點「翻垃圾桶 20 代幣」
- **THEN** 代幣歸 0，兩排貨架換新

#### Scenario: 代幣不足
- **WHEN** 持有代幣少於費用
- **THEN** 按鈕轉灰並寫「翻垃圾桶（代幣不足）」，點擊只提示需要的代幣數

### Requirement: 送走夥伴
點擊 `SHOP_SELL = Rect2(250, 1036, 160, 56)` 時系統 SHALL 以 `SELL_PANEL = Rect2(30, 290, 660, 500)` 的牌組清單取代貨架與道具貨架，按鈕改寫「回到貨架」。
清單包含牌庫、棄牌與留在機台上的夥伴，同種合併並標張數，依種類數排成 4、5 或 6 欄。點一下 SHALL 付手續費送走 1 張。

#### Scenario: 手續費遞增
- **WHEN** 同一次補給站連續送走三張，沒有折扣道具
- **THEN** 手續費依序為 20、40、60 代幣；下一次進補給站從 20 重新起算

#### Scenario: 會員卡
- **WHEN** 持有 `sell_half` 效果的道具
- **THEN** 手續費減半

#### Scenario: 送走機台上的夥伴
- **WHEN** 送走的那張卡目前留在機台上
- **THEN** 下一關開始時不會回到牌庫

#### Scenario: 付不起
- **WHEN** 代幣少於手續費
- **THEN** 清單變暗，點擊提示「手續費 N 代幣，還差 M」，牌組不變

#### Scenario: 收起清單
- **WHEN** 清單開著時按 Esc 或點「回到貨架」
- **THEN** 回到貨架，不離開補給站

### Requirement: 離開補給站
`SHOP_LEAVE = Rect2(424, 1036, 250, 56)` SHALL 寫明下一站「出發：<園區名>」，最後一關後改寫「收工・解放全園」。

#### Scenario: 前往下一關
- **WHEN** 點擊按鈕，且 `level < LEVELS`
- **THEN** `level` 加 1 並進入下一關的 `build`

#### Scenario: 最後一關
- **WHEN** 第 9 關後點擊按鈕
- **THEN** 進入全破畫面 `clear`

### Requirement: 補給站內的回饋
操作結果 SHALL 顯示在補給站自己的提示列與阿撿的對話框，不依賴會被整頁蓋住的訊息膠囊。沒有操作提示時顯示預設說明。

#### Scenario: 預設提示
- **WHEN** 沒有進行中的操作提示，且貨架開著
- **THEN** 顯示「夥伴：牌庫 +1 張　特訓小豬：每關最多 3 種　ESC 離開」
