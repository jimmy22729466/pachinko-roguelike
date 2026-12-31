# ball-scoring Specification

## Purpose
描述彈珠帶來的分數：碰撞聲勢、接力、小豬倍率、落地聲勢與一投的入帳。
整投分數＝有效接力 × 聲勢。
實作位置：`scripts/v4/score_mgr.gd`、`scripts/v4/ball_mgr.gd`（`_on_body`、`ball_value`、`shot_state`、`_settle`）、
`scripts/v4/game.gd`（`_begin_ball`、`_after_shot`、`_live_shot`）。

## Requirements

### Requirement: 一投的計分狀態
接力 `combo`、×接力 `relay_mul`、小豬倍率 `ball_mult`、已進站聲勢 `hype_pool` 與本投碰撞數 `hits_total`
由同一投的所有球（含分身）共用，SHALL 在每顆新球開始（`_begin_ball`）與每投結算後（`_after_shot`）重置：
`combo`、`hype_pool`、`hits_total` 歸 0，`relay_mul` 與 `ball_mult` 回到 1.0。
道具的起始接力與起始倍率在 `_begin_ball` 重置之後才加上（見 `relic-system`）。
系統 MUST NOT 有整局累積的機台倍率；跨投的成長只來自盤面零件、球種與道具。

#### Scenario: 下一顆球重新累積接力
- **WHEN** 上一投結束時接力 35、×接力 1.25，且沒有任何道具
- **THEN** 下一顆球開始時接力為 0，×接力與 `ball_mult` 都是 1.0

### Requirement: 整投分數
整投分數 SHALL 在這一投的所有球都結算後才計算一次：

```
relay = max(1, round(max(combo, 1) × relay_mul))
shot  = round(relay × hype_pool)
```

接力與 ×接力 MUST NOT 有上限；接力取這一投結束當下的值，所以先進站的球也吃得到之後累積的接力。
分數爆量由碰撞次數上限、每零件每球一次、分身折扣與連鎖深度控制（見 `ball-lifecycle`）。

#### Scenario: 接力乘上 ×接力
- **WHEN** 一投結束時 `combo = 8`、`relay_mul = 1.5625`、`hype_pool = 500`
- **THEN** 有效接力為 `round(12.5) = 13`，整投分數為 6500

#### Scenario: 沒有累積接力
- **WHEN** 一投結束時 `combo = 0`、`relay_mul = 1.0`、`hype_pool = 70`
- **THEN** 有效接力為 1，整投分數為 70

#### Scenario: 全部沒進站
- **WHEN** 這一投的所有球都沒落進終點站
- **THEN** `hype_pool = 0`，不論接力多高，整投分數都是 0

### Requirement: ×接力
`relay_mul` SHALL 以乘法累積，與加法的 `combo` 分開計算，下限 0.05、沒有上限。
來源是零件資料的 `relay_mul`（孔雀、沙丁魚群等，見 `part-catalog`）與滑道接駁。
帶 `slide` 標籤的動物觸發時，若距離這顆球上一次觸發滑道不超過 1.2 秒，`relay_mul` MUST 乘 1.25。

#### Scenario: 滑道接駁
- **WHEN** 同一顆球在 1.2 秒內先後觸發兩隻帶 `slide` 標籤的動物，`relay_mul` 原為 1.0
- **THEN** 第二隻觸發時 `relay_mul` 變成 1.25

#### Scenario: 間隔太久
- **WHEN** 兩隻滑道動物的觸發間隔為 2 秒
- **THEN** `relay_mul` 不變，但第二隻成為下一次接駁的起點

### Requirement: 碰撞分
每次有效的中層零件碰撞 SHALL 計算碰撞聲勢：

```
點數 = 零件 pts + 群居加成 + 本關成長 + 道具加成（起始釘不吃道具加成）
gain = round(點數 × 道具聲勢倍率 × part.boost × HIT_SCALE = 2.4) × 球種 gain_mul
```

接力 MUST NOT 乘在碰撞聲勢上，只在整投分數乘一次。
接力加上零件 `combo`、零件的附加接力，以及道具的 `combo_hit`（起始釘不吃 `combo_hit`）。
合體層數 `layers = n > 0` 的球撞到動物（起始釘除外）時，`gain` 再乘 `1 + n`；層數不會消耗。
其他由動物造成的單次加成（傳球命中、俯衝、珍珠）見 `part-catalog`。
`gain` 累加到這顆球的 `raw`，並使 `hits + 1`。事件紀錄最多 400 筆。

#### Scenario: 倍率珠撞 10 點零件
- **WHEN** 沒有道具與加成、聚光燈加成 1.0 時，倍率珠撞到 `pts = 10` 的零件
- **THEN** 不論目前接力多少，`gain = round(10 × 2.4) × 0.7 = 16.8`

#### Scenario: 帶兩層的球
- **WHEN** 一顆 `layers = 2` 的基本珠撞到 `pts = 10` 的動物，沒有其他加成
- **THEN** `gain = 24 × 3 = 72`

### Requirement: 彈珠倍率上限
提高 `ball_mult` 的來源（倍率珠、幸運珠、道具、沒有 `relay_mul` 的倍率型零件）SHALL 夾在 `score.mult_cap` 以下。
`mult_cap` 是 `BALL_MULT_CAP = 99` 加上道具的加成，實際遊玩等於沒有上限；程式 MUST 讀 `mult_cap`，不得直接用常數。
園方設施的倍率減益最低只能把 `ball_mult` 降到 0.5（見 `part-hazard`）。

#### Scenario: 倍率超過舊上限仍會累積
- **WHEN** `ball_mult = 2.2`，倍率珠再撞到一個零件
- **THEN** `ball_mult` 變成 `2.2 × 1.06 = 2.332`

### Requirement: 落地結算
球落進終點站格子時 SHALL 計算落地聲勢，並加進 `hype_pool`：

```
base   = 70 × (1 + 0.06 × hits)
extra  = 洞口零件 pts × 球種 pocket_pts_mul（沒有洞口為 0）+ 道具落地加成
pmul   = 有洞口：洞口零件 pocket_mult + 球種 pocket_mult_add + 動物給海區洞口的加成
         沒有洞口：該格的終點站倍率
         以上再乘道具落地倍率
total  = (raw + base + extra) × ball_mult × pmul
         × 球種 settle_mul × (0.45 + 道具加成) ^ splits × carry_mul
```

公式 MUST 只存在於 `ball_mgr.value_parts()`（回傳各因子與 `total`；`ball_value()` 只取 `total`），結算、飛行中的即時值與結算演出共用。
已被動物搬運的球另乘 `carry_mul = 1.2 ^ 搬運次數`（最多 6 次）。
底部分成 10 格，每格的基本倍率由關卡種子排列；洞口以 `board.pocket_at(x)` 判定（只認 `shape == "zone"` 的底層零件），
x 先夾在 `[FX0+1, FX1-1]`。洞口蓋住的格子改用洞口的倍率。
`pocket_pts_mul` 預設 1、`pocket_mult_add` 預設 0；只有落進洞口時才套用（福袋珠為 3 與 0.5）。
`ball_mult` 取結算當下的值，所以先落地的球吃不到之後才疊上的倍率。

#### Scenario: 第一層分身落地
- **WHEN** 一顆 `splits == 1`、`raw = 100`、`hits = 5` 的分身落在 ×1 的格子，`ball_mult = 1.0`，沒有道具
- **THEN** `total = (100 + 70 × 1.3) × 0.45 = 85.95`

#### Scenario: 第二層分身落地
- **WHEN** 一顆 `splits == 2`、`raw = 0`、`hits = 0` 的分身落在 ×1 的格子，`ball_mult = 1.0`，沒有道具
- **THEN** `total = 70 × 0.45² = 14.175`

#### Scenario: 福袋珠落進洞口
- **WHEN** 福袋珠以 `raw = 0`、`hits = 0` 在 `pts = 110`、`pocket_mult = 1.0` 的洞口結算，`ball_mult = 1.0`，沒有其他加成
- **THEN** `total = (0 + 70 + 110 × 3) × (1.0 + 0.5) = 600`

#### Scenario: 福袋珠沒進洞口
- **WHEN** 福袋珠以 `raw = 0`、`hits = 0` 落在 ×2 的格子，`ball_mult = 1.0`
- **THEN** `total = 70 × 2 = 140`，與基本珠相同

### Requirement: 沒進終點站 0 分
出界、停止與封條結算的球 SHALL 不加任何聲勢，這顆球累積的 `raw` 全部作廢；它已經貢獻的接力與倍率 MUST 保留給同一投的其他球。
道具「救生圈」生效時改以指定倍率計分（見 `relic-system`），不算沒進站。
沒進站時系統 MUST 在移除這顆球之前記下牠的暫估聲勢 `ball_value(ball)`，並透過 `host.on_ball_missed(pos, reason, lost_hype, lost_shot)` 傳出：
`lost_hype` 為暫估聲勢，`lost_shot` 為移除前後 `_live_shot()` 的差（接力 × 聲勢 × 管理費）。
扣掉的只是暫估，MUST NOT 動到 `hype_pool` 與 `level_score`。

#### Scenario: 卡住一隻時扣掉的數字
- **WHEN** 有效接力 7、管理費 ×0.85，已有小豬進站、另一隻還在飛，此時一隻暫估聲勢 419.8 的小豬被判「停止」
- **THEN** 即時分數由 4137 變成 1640，傳出的 `lost_hype = 419.8`、`lost_shot = 2497`，`hype_pool` 不變

#### Scenario: 分身出界
- **WHEN** 一投有兩顆球，`raw = 300` 的分身出界，另一顆正常進站
- **THEN** 只有進站那顆的聲勢進入 `hype_pool`，分身撞出的接力仍然算數

### Requirement: 洞口特殊效果
球在終點站動物正式結算（不是被吐回）時，洞口零件的 `eff` SHALL 生效，並在落地聲勢算完之後執行：
`pocket_chain` 接力 +6；`pocket_copy` 生成援軍，條件是 `splits < 2`，而且場上未滿 6 顆（含結算中的這顆）或這顆球帶有合體層數。
合體層數 MUST NOT 放寬 2 層的分裂上限。
援軍 MUST 繼承進洞球的球種與小豬狀態，`splits` 為進洞球 +1，但不繼承 `used`。
數量為 `1 + 層數`，最多補到場上 6 顆；生成位置與其他動物效果見 `part-catalog`。

#### Scenario: 進海星洞口
- **WHEN** 拉把發射、沒有合體層數的球落進海星
- **THEN** 生成一顆 `splits = 1` 的援軍往上彈出，其落地聲勢 ×0.45

#### Scenario: 第 2 層合體小豬進海星
- **WHEN** 一顆 `splits = 2`、合體 2 層的球落進海星
- **THEN** 不生成援軍，照常結算

#### Scenario: 金幣珠進海星洞口
- **WHEN** 金幣珠落進海星
- **THEN** 援軍也是金幣珠：碰撞聲勢 ×0.6、落地 ×2.0、撿金幣雙倍，外觀相同

#### Scenario: 電鰻的接力
- **WHEN** 球在電鰻洞口正式結算
- **THEN** 接力 +6，並在整投結算時乘進分數

### Requirement: 結算演出資料
發射流程中（`flying`、`settle`）每隻得分的小豬 SHALL 在 `tally_queue` 留下一筆資料，救生圈撈回來的也要（`saved = true`）；測試關不留。
每筆 MUST 滿足 `(raw + base + extra) × ball_mult × pmul × settle_mul × split_mul × carry_mul = total`，且 `raw = Σ tally[].add + other`。
`other` 是沒有逐次記帳的撞擊聲勢（動物效果、超過 40 筆的碰撞、設施扣分），可以是負的。各筆 `total` 相加 MUST 等於 `hype_pool`。
開播時 `tally_shot` SHALL 帶有整投的 `combo`、`relay_mul`、`relay`、`hype`、`gross`（扣管理費前）、`score_tax`、`shot` 與全部小豬的 `balls`；
它與入帳 MUST 用同一個 `_shot_final()`。

#### Scenario: 被設施扣分的小豬
- **WHEN** 小豬撞擊記帳共 +200，之後被設施扣到 `raw = 80` 才進站
- **THEN** 那一筆的 `other = -120`，各因子乘回等於 `total`

#### Scenario: 兩隻都進站
- **WHEN** 兩隻小豬的 `total` 為 291 與 255，有效接力 10，沒有管理費
- **THEN** `tally_shot.hype = 546`、`tally_shot.shot = 5460`，入帳也是 5460

### Requirement: 一投入帳與過關
`_after_shot()` 每投 SHALL 只入帳一次，在結算演出全部播完後才執行（流程見 `ball-lifecycle`「一投的結束」）。
它計算整投分數，再乘得分稅 `score_tax`（一般 1.0，魔王「管理費」0.85）並取整，
加進 `level_score` 並記錄到 `ball_scores`，`ball_index + 1`。
`level_score >= target` 或球用完（`ball_index >= balls_max`）時 MUST 結束關卡，否則開始下一顆球。
隱藏測試關不判定過關，每投後直接開始下一顆球。

#### Scenario: 第 2 顆球就達標
- **WHEN** 第 2 顆球結算後 `level_score >= target`，本關有 5 顆球
- **THEN** 立刻過關，並顯示「只派出 2/5 隻小豬」

#### Scenario: 管理費
- **WHEN** 魔王「管理費」生效，整投分數為 6500
- **THEN** 入帳 `round(6500 × 0.85) = 5525`

### Requirement: 飛行中即時分數
HUD 在飛行中 SHALL 透過 `ball_mgr.shot_state()` 取得即時值：目前聲勢為 `hype_pool` 加上場上每顆球的暫估聲勢，
即時分數為有效接力 × 目前聲勢，再扣得分稅。暫估聲勢 MUST 用 `ball_value()` 以 `extra = 0`、`pmul = 1` 計算，
等於該球「現在落在 ×1、沒有洞口的格子」會得到的聲勢。
算式條顯示的「碰撞總分」另把已進站小豬的洞口加成與終點站倍率也扣除（見 `ui-flight-feedback`「算式條」），`shot_state()` 與 `_live_shot()` 本身不變。

#### Scenario: 球還在飛
- **WHEN** 場上有一顆 `raw = 200`、`hits = 10` 的基本珠（`splits = 0`），`ball_mult = 1.5`、`hype_pool = 0`、有效接力 10
- **THEN** 暫估聲勢為 `(200 + 70 × 1.6) × 1.5 = 468`，即時分數為 4680

#### Scenario: 落在 ×1 格子時與暫估一致
- **WHEN** 沒有道具落地加成，一顆球落在 ×1、沒有洞口的格子，且落地前最後一幀到結算之間 `raw`、`hits`、`ball_mult` 都沒有變化
- **THEN** 那一幀的暫估聲勢與實際加進 `hype_pool` 的聲勢相同
