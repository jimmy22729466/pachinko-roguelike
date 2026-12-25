# part-deck Specification

## Purpose
描述夥伴卡（圖紙）的循環與派遣點：起始牌庫、每隻小豬抽牌、派遣點預算、收回手牌、棄牌與洗牌、換關回收、補給站加牌與送走夥伴。
實作位置：`scripts/v4/deck_mgr.gd`（`draw_pile`、`discard_pile`、`discard`、`add`、`remove_one`、`reseed`、`reshuffle`），
`scripts/v4/game.gd`（`start_run`、`_start_level`、`_begin_ball`、`_refill_hand`、`_recycle_hand`、`place_cap`、`_dispatch_for_ball`、
`_mark_placed`、`return_to_hand`、`_buy_shop`、`_sell_card`）。
迴歸測試：`tests/consume_test.tscn`（預期 `CHECK1..6 OK`）、`tests/dispatch_test.tscn`、`tests/sell_test.tscn`。
手牌列與拖曳 UI 見 `ui-build-controls`，補給站畫面見 `ui-shop`。隱藏測試關的手牌與點數見 `ui-screen-flow`，不適用本規格。

## Requirements

### Requirement: 卡片位置
每張夥伴卡在任一時刻 SHALL 恰好位於一個地方：牌庫 `draw_pile`、棄牌區 `discard_pile`、手牌 `hand`，
或以零件的形式擺在機台上。任何流程 MUST NOT 讓同一張卡同時出現在兩處、憑空消失或被複製；
卡片數量只會因為補給站購買而增加、因為送走夥伴而減少。

#### Scenario: 一關內的總數
- **WHEN** 一關進行中
- **THEN** 牌庫 + 棄牌 + 未放置手牌 + 機台上的夥伴數，等於開局牌庫張數加上已購買張數、減去已送走張數

### Requirement: 起始牌庫
開新局時 SHALL 清空上一局的手牌，以 `DB.deck_for(school_id)` 建立牌庫（見 `part-catalog`「起始流派牌庫」），棄牌區為空。
每關開始時（含第 1 關），在換關回收之後、補牌之前，系統 MUST 呼叫 `deck.reseed(8300 + level × 41)`：
以這個種子重設牌庫 RNG，把牌庫排成固定順序後再洗一次。關內之後的洗牌沿用同一個 RNG 序列，
所以同一關、同樣的牌庫內容與操作順序會抽到相同的手牌。

#### Scenario: 群獸流開局
- **WHEN** 選群獸流開新局
- **THEN** 牌庫 8 張、棄牌區 0 張，第 1 隻小豬抽到其中 4 張

#### Scenario: 重開同一局
- **WHEN** 以同一流派開兩次新局
- **THEN** 兩次第 1 關第 1 隻小豬的手牌完全相同

### Requirement: 每顆球抽 4 張
每隻小豬進入擺盤前（關卡開始、上一投結算後），系統 SHALL 呼叫 `_refill_hand()`：
先把手上殘留的未放置卡丟進棄牌區；牌庫**已經空了**才把棄牌區洗回牌庫；
再從牌庫頂端抽 `min(DRAW_PER_BALL = 4, 牌庫張數)` 張。
牌庫還有牌但不足 4 張時 MUST 只抽剩下的，不當場洗牌補滿。

#### Scenario: 牌庫只剩 1 張
- **WHEN** 牌庫剩 1 張、棄牌區 3 張時補牌
- **THEN** 手牌只有 1 張，棄牌區仍是 3 張
- **AND** 下一隻小豬補牌時牌庫是空的，才把棄牌區洗回牌庫再抽

#### Scenario: 空手保險
- **WHEN** `build` 狀態手牌為空但牌庫＋棄牌還有卡
- **THEN** 自動補牌（見 `ui-screen-flow`「擺盤補牌保險」）

### Requirement: 派遣點
每隻小豬擺新夥伴 SHALL 受派遣點限制，一隻小豬可以擺多隻夥伴，只要點數夠。每隻夥伴的耗費是 `DB.dp(id)`（見 `part-catalog`「派遣點耗費」）。
- 上限 `place_cap()` = 流派 `dispatch` ＋ 額外派遣點 `place_extra` ＋ 抗爭道具 `dispatch_cap`
- 每關第 1 隻小豬：`min(上限, 流派 dispatch_start ＋ place_extra ＋ 道具 dispatch_start)`
- 之後每隻小豬：`min(上限, 剩下的點數 ＋ 流派 dispatch_gain ＋ 道具 dispatch_gain)`

沒用完的點數 MUST 留到下一隻小豬，但不超過上限，也不跨關。
從手牌擺上機台時扣點，並記下實際花的點數；搬動、旋轉已在機台上的夥伴 MUST NOT 扣點，不論是哪一隻小豬時擺的。
點數不足的手牌不能擺放。放上機台的卡標記 `placed`，它的零件留在機台，這一關內不再回到循環。

#### Scenario: 各流派的點數
- **WHEN** 沒有任何抗爭道具
- **THEN** 每關開局、每隻補充、上限如下

| 流派 | 開局 | 每隻補充 | 上限 |
|---|---|---|---|
| 群獸流 nail | 2 | 2 | 5 |
| 繁殖流 split | 2 | 1 | 4 |
| 王者流 mult | 2 | 2 | 4 |

#### Scenario: 累積到上限
- **WHEN** 群獸流第 1 隻小豬花 1 點擺刺蝟，之後兩隻小豬都不擺
- **THEN** 三隻小豬開始時的點數依序是 2、3、5

#### Scenario: 點數不夠
- **WHEN** 剩 2 點時想擺獅子（3 點）
- **THEN** 不能放置，並提示派遣點不夠

註：`place_extra` 目前沒有任何地方會增加。

### Requirement: 收回手牌
這隻小豬剛從手牌擺上機台的夥伴，在發射前 SHALL 可以拖回手牌區收回（`return_to_hand`）：
從機台移除、手牌恢復未放置、退還擺放時實際花的點數（不超過上限）。
之前的小豬擺的夥伴 MUST NOT 收回。

#### Scenario: 收回剛擺的獅子
- **WHEN** 剩 4 點時擺下獅子（剩 1 點），再把牠拖回手牌區
- **THEN** 獅子回到手牌、派遣點回到 4，卡片總數不變

### Requirement: 發射時棄牌
按發射鈕時系統 SHALL 呼叫 `_recycle_hand()`：所有未放置的手牌進棄牌區，手牌清空。
直接拉把發射時手牌留著，到下一次補牌或進補給站時 MUST 以同樣規則把未放置的卡丟進棄牌區。

#### Scenario: 放 1 丟 3
- **WHEN** 手牌 4 張、放了其中 1 張後按發射鈕
- **THEN** 其餘 3 張進棄牌區，放上去的那張不在牌庫、棄牌區或手牌中

### Requirement: 換關回收
進入下一關時（`level > 1`），系統 SHALL 先把機台上所有存活的**夥伴**（非 `seed`）的 id 加回牌庫，
再把棄牌區洗回牌庫，然後才清空盤面。鐵樁與園方設施 MUST NOT 被加進牌庫；
在補給站送走的機台圖紙（`sell_board_skip`）也 MUST NOT 加回。

#### Scenario: 兔子回到循環
- **WHEN** 第 1 關把唯一一張兔子放上機台，然後進入第 2 關
- **THEN** 牌庫＋棄牌＋手牌中恰好有 1 張兔子（`consume_test` CHECK6）

註：回收依據是「機台上的零件」而不是卡片紀錄，所以任何非 `seed` 零件都會變成一張卡回到牌庫，
包括自動擺盤（測試用 `auto_build`）放下的零件。

### Requirement: 商店加牌
在補給站買下夥伴 SHALL 把**一張**該夥伴加入牌庫並重新洗牌（`deck.add([id])`）。同一種夥伴可以重複購買。

#### Scenario: 買下孔雀
- **WHEN** 在補給站以 90 代幣（`round(180 × 0.5)`）買下孔雀
- **THEN** 牌庫多 1 張孔雀，牌庫順序重新洗過

### Requirement: 送走夥伴
在補給站 SHALL 可以付手續費把一張夥伴永久移出牌組。手續費為 `20 + 20 × 本次進店已送張數`，
持有減半的抗爭道具（`sell_half`）時再除以 2；每次進店重新從 20 起算。牌組沒有張數下限，可以送到一張不剩。
系統先從牌庫拿，沒有再從棄牌區拿；都沒有（卡在機台上）時記進 `sell_board_skip`，進下一關回收時跳過那一張。
代幣不足或牌組已空時 MUST NOT 執行。
牌組張數為牌庫、棄牌區、未放置的手牌與仍在機台上的夥伴合計，每張卡 MUST 只算一次；已收回手牌的夥伴不算在機台上。

#### Scenario: 連續送走三張
- **WHEN** 同一次進店送走 3 張夥伴
- **THEN** 手續費依序是 20、40、60 代幣，牌組少 3 張

#### Scenario: 送走機台上的夥伴
- **WHEN** 唯一一張犀牛擺在機台上，過關後在補給站送走犀牛
- **THEN** 進下一關時犀牛不回牌庫，牌組裡沒有犀牛

#### Scenario: 收回手牌後的張數
- **WHEN** 牌組 8 張，擺下一隻獅子再收回手牌，反覆兩次
- **THEN** 牌組張數仍是 8，持有小籠子時加成照常生效
