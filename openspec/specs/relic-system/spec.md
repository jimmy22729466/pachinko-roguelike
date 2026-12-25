# relic-system Specification

## Purpose
描述抗爭道具（程式裡叫 relic）：整場起義持續生效的被動道具，包含資料表、持有與道具架、買賣、補給站貨架、魔王戰利品、效果掛勾與對計分的接線。
資料與抽選在 `scripts/v4/relic_db.gd`，持有、掛勾與買賣在 `scripts/v4/game.gd`，
數值型加成由 `scripts/v4/score_mgr.gd`、`scripts/v4/ball_mgr.gd` 讀取，徽章在 `scripts/v4/relic_art.gd`。
計分公式本身見 `ball-scoring`；貨架、道具架、戰利品與說明視窗的版面和操作見 `ui-shop`、`ui-hud`、`ui-screen-flow`、`ui-codex`。

本文的「夥伴」指玩家擺的動物，不含園方鐵樁與園方設施。

## Requirements

### Requirement: 資料驅動的道具表
每件道具 SHALL 是 `relic_db.gd` `RELICS` 裡的一筆資料，效果依 `mods` 的 key 或 `eff` 分派，程式 MUST NOT 依道具 id 分支。

- 共同欄位：`name`、`rar`、`price`、`icon`、`color`、`pop`（觸發飄字）、`schools`（推薦派系，空＝通用）、`desc`、`line`（阿撿的一句話）。
- 數值型：`mods`（key → 數值）。
- 事件型：`on`（掛勾）、`eff`（效果）與參數 `val`、`cap`、`min`、`n`、`uses`、`region`、`need`、`ord`。
- `icon` 決定徽章畫法，`relic_art.gd` MUST 有對應的圖案。
- `schools` 只是推薦標示，不限制取得，也不影響抽選與效果。

#### Scenario: 查詢未知道具
- **WHEN** 以不存在的 id 呼叫 `RDB.def()`
- **THEN** 回傳空字典，而且 `add_relic()` 拒絕加入這個 id

### Requirement: 道具清單
系統 SHALL 提供下表 40 件道具：普通 12、少見 12、稀有 6、專屬 6、傳說 4。
賣價為買價除以 3、無條件捨去；專屬與傳說不販售，買價只用來計算賣價。
「資料效果」欄的 key 與 `eff` 意義見後面兩張表。

#### Scenario: 道具資料表
- **WHEN** 讀取 `RELICS`
- **THEN** 每件道具的數值如下表

| id | 名稱 | 稀有度 | 買價 | 賣價 | 資料效果 | 推薦派系 |
|---|---|---|---|---|---|---|
| feed_bucket | 飼料桶 | 普通 | 55 | 18 | mods：`pts_land 2` | nail |
| sunshade | 拆下來的遮陽棚 | 普通 | 50 | 16 | mods：`pts_sky 3` | split、mult |
| fish_net | 水族館撈網 | 普通 | 50 | 16 | mods：`pts_sea 3` | 通用 |
| opening_ribbon | 開幕彩帶 | 普通 | 45 | 15 | land：`first_land_pts` val 30 | 通用 |
| piggy_bank | 園區撲滿 | 普通 | 60 | 20 | level_clear：`interest` val 20、cap 5 | 通用 |
| rubber_gloves | 絕緣手套 | 普通 | 45 | 15 | mods：`no_drain_pts 1` | 通用 |
| lost_found | 失物招領箱 | 普通 | 50 | 16 | mods：`stone_coins 2` | nail |
| nonslip_sock | 止滑襪 | 普通 | 45 | 15 | mods：`slow_resist 0.5` | 通用 |
| small_cage | 拆下來的小籠子 | 普通 | 55 | 18 | flat：`thin_deck_pts` val 2、min 8 | mult |
| last_ticket | 末班車票 | 普通 | 50 | 16 | ball_begin：`last_mult` val 0.15、ord 1 | mult |
| name_tag | 員工名牌 | 普通 | 60 | 20 | mods：`dispatch_start 1` | 通用 |
| scar_badge | 傷疤徽章 | 普通 | 45 | 15 | flat：`scar_pts` val 1、cap 4 | 通用 |
| whistle | 沒收的哨子 | 少見 | 115 | 38 | mods：`combo_start 5` | nail |
| incubator | 育嬰室保溫燈 | 少見 | 120 | 40 | mods：`split_decay 0.15` | split |
| paper_crown | 紙糊皇冠 | 少見 | 130 | 43 | mods：`mult_start 0.2` | mult |
| paint_bucket | 油漆桶 | 少見 | 110 | 36 | level_start：`paint_low` val 1、n 2 | 通用 |
| relay_baton | 接力棒 | 少見 | 120 | 40 | hit：`combo_mult` val 0.3、min 12 | nail |
| herd_flag | 草原旗幟 | 少見 | 120 | 40 | flat：`herd_pts` val 4、min 5、region land | nail |
| tri_ticket | 三區聯票 | 少見 | 120 | 40 | flat：`herd_pts` val 3、min 1、region any、need [sky, land, sea] | 通用 |
| hoof_stamp | 象腳印章 | 少見 | 110 | 36 | mods：`charge_mul 0.15`、`charge_combo 3` | nail |
| box_cutter | 美工刀 | 少見 | 100 | 33 | mods：`seal_less 2` | 通用 |
| bolt_cutter | 鐵剪 | 少見 | 110 | 36 | mods：`chip_add 1` | 通用 |
| member_card | 阿撿的會員卡 | 少見 | 100 | 33 | mods：`reroll_off 10`、`sell_half 1` | 通用 |
| extra_bowl | 多一個飯碗 | 少見 | 130 | 43 | mods：`dispatch_cap 1` | split |
| protest_horn | 抗議大聲公 | 稀有 | 240 | 80 | land：`land_combo_pts` val 1、cap 150 | nail、split |
| swivel_chair | 園長的旋轉椅 | 稀有 | 250 | 83 | mods：`mult_start 0.3` | mult |
| family_photo | 全家福 | 稀有 | 225 | 75 | split：`crowd_pts` val 60、min 3 | split |
| life_ring | 救生圈 | 稀有 | 235 | 78 | miss：`miss_save` val 1、uses 2 | 通用 |
| wishing_coin | 許願池硬幣 | 稀有 | 230 | 76 | level_start：`paint_high` val 1.5、ord 2 | mult |
| petition | 連署書 | 稀有 | 220 | 73 | land：`boss_land_mul` val 0.15 | 通用 |
| coin_vault | 園長的金庫 | 專屬 | 270 | 90 | mods：`coin_mul 1` | 通用 |
| handover_log | 夜班交接簿 | 專屬 | 270 | 90 | ball_begin：`combo_keep` val 0.5、cap 15 | nail |
| overtime_sheet | 加班簽到表 | 專屬 | 270 | 90 | ball_begin：`ball_ramp` val 0.15 | mult |
| floor_plan | 園區平面圖 | 專屬 | 270 | 90 | level_start：`paint_spread` ord 1 | 通用 |
| ground_hammer | 動土典禮鐵鎚 | 專屬 | 270 | 90 | mods：`haz_break_pts 200` | 通用 |
| transfer_order | 人事調動令 | 專屬 | 270 | 90 | mods：`dispatch_gain 1`、`dispatch_cap 1` | nail、split |
| office_key | 園長辦公室鑰匙 | 傳說 | 330 | 110 | mods：`balls 1` | 通用 |
| golden_trough | 金飼料盆 | 傳說 | 330 | 110 | mods：`pts_mul 0.5` | 通用 |
| photocopier | 園長的影印機 | 傳說 | 330 | 110 | hit：`hit_split` | split |
| broadcast_desk | 全園廣播台 | 傳說 | 330 | 110 | mods：`combo_hit 1` | nail |

### Requirement: 數值型效果
持有道具的同名 `mods` SHALL 由 `relic_mod(key)` 直接加總，因此結果與取得順序無關。
持有清單改變時 MUST 立刻呼叫 `_sync_relics()`，把加總寫進計分與小豬管理；其他 key 由使用的系統當場讀取。

#### Scenario: 數值型效果表
- **WHEN** 持有道具的某個 key 加總為 N
- **THEN** 效果如下表

| key | 效果 |
|---|---|
| `pts_land`／`pts_sky`／`pts_sea` | 該區夥伴被撞時，夥伴點數 +N |
| `pts_mul` | 夥伴被撞時，點數（含道具加成）×(1+N) |
| `combo_start` | 每隻小豬開始時接力 +N |
| `combo_hit` | 每次計分撞到夥伴時，接力再 +N |
| `mult_start` | 每隻小豬的起始倍率為 1+N |
| `mult_cap` | 小豬倍率上限為 `BALL_MULT_CAP`（99）+N |
| `split_decay` | 援軍每層的保留比例為 0.45+N |
| `no_drain_pts` | 大於 0 時，電擊柵欄不扣聲勢，接力照扣 |
| `slow_resist` | 吸震墊、黏鼠板的減速只吃 (1−N)，N 夾在 0～1；黏鼠板的接力打折不變 |
| `chip_add` | 小豬撞鐵樁、有耐久的園方設施時，多削 N 點耐久；啄木鳥叩擊與犀牛震碎不加 |
| `charge_mul`、`charge_combo` | `eff` 為 `charge` 的夥伴（犀牛、蝙蝠）與帶 `kick` 的接住型夥伴（大象），甩出速度 ×(1+N)、接力 +N |
| `haz_break_pts` | 拆掉園方設施時，這隻小豬的 `raw` 再 +N；鐵樁不算 |
| `balls` | 每關小豬 +N，宵禁也 +N；突破線不變 |
| `seal_less` | 魔王關終點站封條少 N 張，最少 0 |
| `dispatch_start` | 每關第 1 隻小豬的派遣點 +N |
| `dispatch_gain` | 第 2 隻起，每隻小豬補充的派遣點 +N |
| `dispatch_cap` | 派遣點上限 +N |
| `stone_coins` | 小豬撞碎或啄木鳥叩碎鐵樁時 +N 代幣；犀牛震碎不算 |
| `coin_mul` | 撿到盤面上的代幣 ×(1+N)，與球種的撿代幣倍率相乘；其他來源的代幣不受影響 |
| `reroll_off` | 翻垃圾桶（20 代幣）便宜 N，最少 0 |
| `sell_half` | 大於 0 時，送走夥伴的手續費減半 |

#### Scenario: 派遣點加成
- **WHEN** 群獸流（開局 2、補充 2、上限 5）持有員工名牌與人事調動令，沒有其他額外派遣點
- **THEN** 上限是 6，每關第 1 隻小豬有 3 點
- **AND** 剩 1 點進入下一隻小豬時，變成 1 + 2 + 1 = 4 點

#### Scenario: 止滑襪
- **WHEN** 持有止滑襪的小豬撞到吸震墊（原本速度 ×0.45）
- **THEN** 速度 ×0.725

#### Scenario: 金庫與金幣珠
- **WHEN** 持有園長的金庫，金幣珠（撿代幣 ×2）撿到面額 10 的代幣
- **THEN** 得到 10 × 2 × 2 = 40 代幣

#### Scenario: 動土典禮鐵鎚
- **WHEN** 小豬拆掉電擊柵欄（拆除獎勵 40 聲勢）
- **THEN** 這隻小豬的 `raw` 增加 240

#### Scenario: 美工刀割光封條
- **WHEN** 持有美工刀進入第 6 關（1 張封條）或第 9 關（2 張封條）
- **THEN** 封條數為 0，園方手段清單也不列出封條

### Requirement: 事件掛勾與效果
事件型道具 SHALL 在下表的時機依 `eff` 處理。
同一件道具只掛在一個時機；沒有持有對應道具時，該時機不做任何事，MUST NOT 影響原本流程。

#### Scenario: 事件效果表
- **WHEN** 遊戲進行到某個掛勾的時機
- **THEN** 掛在上面的道具依 `eff` 生效，如下表

| `on` | 時機 | `eff` 與效果 |
|---|---|---|
| `level_start` | 撒完鐵樁、終點站倍率、園方設施與封條之後，第 1 隻小豬開始之前 | `paint_low`：重複最多 `n` 次，把目前倍率最低的格子漆成 `val`，最低格已達 `val` 就停。`paint_spread`：最高格的左右鄰格提高到同樣倍率。`paint_high`：最高格 +`val` |
| `ball_begin` | 每隻小豬開始，套用 `combo_start`、`mult_start` 之後 | `combo_keep`：接力 + min(`cap`, 上一隻小豬結束時接力 × `val` 無條件捨去)。`ball_ramp`：倍率 +`val` × 本關已派出的小豬數。`last_mult`：本關最後 1 隻小豬，倍率 ×(1+`val`) |
| `flat` | 夥伴被撞，加在夥伴點數 | `thin_deck_pts`：牌組不超過 `min` 張時 +`val`。`scar_pts`：+min(`cap`, 本場沒進站的小豬數 × `val`)。`herd_pts`：`need` 每一區都有至少 `min` 隻夥伴時，`region` 區的夥伴 +`val` |
| `hit` | 每次計分碰撞加完聲勢與接力之後、夥伴效果之前 | `combo_mult`：接力達 `min` 時倍率 ×(1+`val`)。`hit_split`：撞到夥伴時分裂 1 隻援軍 |
| `split` | 援軍經一般分裂路徑（`on_ball_split`）生成之後 | `crowd_pts`：機台上至少 `min` 隻小豬時，每隻未結算的小豬 `raw` +`val` |
| `land` | 小豬落進終點站、確定結算時 | `first_land_pts`：每關第 1 隻小豬第一次進站 +`val` 聲勢。`land_combo_pts`：+min(`cap`, `val` × 接力) 聲勢。`boss_land_mul`：落地倍率 ×(1 + `val` × 已打倒的魔王數) |
| `miss` | 小豬沒進終點站時 | `miss_save`：改算落在 ×`val` 的格子 |
| `level_clear` | 過關當下，進補給站或戰利品之前 | `interest`：手上每 `val` 代幣多給 1 代幣，最多 `cap` |

#### Scenario: 連署書
- **WHEN** 打倒第 6 關魔王後才在補給站買到連署書，第 7 關小豬落進終點站
- **THEN** 落地倍率 ×(1 + 0.15 × 2) = ×1.3，取得之前打倒的魔王也算（魔王數為 `(level − 1) / 3` 取整）

#### Scenario: 海星的拆分炸彈
- **WHEN** 援軍由海星的拆分炸彈生成，而不是經過 `on_ball_split`
- **THEN** 不觸發 `split` 掛勾，全家福不加分

#### Scenario: 園區撲滿
- **WHEN** 持有園區撲滿，手上 95 代幣時過關
- **THEN** 多得 4 代幣，變成 99
- **AND** 手上 300 代幣時只多得 5

#### Scenario: 沒過關
- **WHEN** 小豬用完而沒有達到突破線
- **THEN** 不觸發 `level_clear`

### Requirement: 夥伴點數的條件加成
`flat` 掛勾的加成 SHALL 加在夥伴點數上：`thin_deck_pts` 與 `scar_pts` MUST 在每隻小豬開始時算一次，整投不變；
`herd_pts` 在每次碰撞時看當下的盤面。
`herd_pts` 的 `need` 沒填時只看 `region` 那一區；`region` 為 `any` 時所有夥伴都加。隻數不含鐵樁與園方設施，終點站動物算海洋。

#### Scenario: 草原旗幟
- **WHEN** 機台上有 5 隻陸地夥伴，持有草原旗幟
- **THEN** 陸地夥伴被撞時點數 +4，天空與海洋夥伴不加

#### Scenario: 三區聯票
- **WHEN** 持有三區聯票，機台上有天空、陸地夥伴與一隻終點站動物各 1 隻
- **THEN** 三區都算有夥伴，所有夥伴被撞時點數 +3

#### Scenario: 傷疤徽章
- **WHEN** 持有傷疤徽章，本場累計 6 隻小豬沒進終點站
- **THEN** 下一隻小豬開始起，夥伴被撞時點數 +4

### Requirement: 開局改終點站倍率
`level_start` 的終點站效果 SHALL 只改 `board.slot_muls`，在封條抽選之後才處理，MUST NOT 影響封條的位置。
找「最高格」時跳過被封條封住的格子，同倍率取最左邊；`paint_low` 不跳過封住的格子。改過倍率的封條格仍然是 0 聲勢。

#### Scenario: 油漆桶
- **WHEN** 持有油漆桶開始新關卡（10 格倍率中有兩格 ×0.5、一格 ×0.75）
- **THEN** 兩格 ×0.5 變成 ×1，×0.75 那格不變

### Requirement: 固定的處理順序
`level_start`、`ball_begin`、`level_clear` 掛勾 SHALL 依 `ord` 由小到大處理（預設 0），結果 MUST NOT 受道具取得順序影響。

- 開局終點站：`paint_low`（0）→ `paint_spread`（1）→ `paint_high`（2）。
- 起始倍率：`mult_start` → `ball_ramp`（0）→ `last_mult`（1），每一步都夾在倍率上限以下。

#### Scenario: 平面圖與許願池硬幣
- **WHEN** 同時持有園區平面圖與許願池硬幣，最高的 ×2 格在中間，左右鄰格都沒有封條
- **THEN** 先讓連續三格都變成 ×2，再把其中最左邊那格加到 ×3.5

#### Scenario: 起始倍率疊加
- **WHEN** 持有紙糊皇冠、園長的旋轉椅、加班簽到表與末班車票，5 隻小豬的關卡輪到第 5 隻
- **THEN** 起始倍率為 (1 + 0.2 + 0.3 + 0.15 × 4) × 1.15 = 2.415

### Requirement: 觸發次數限制
有次數限制的效果 SHALL 記在 `relic_used`（每關）或 `relic_shot`（每投）。

- `relic_used` 在每關開始時清空：`first_land_pts` 每關 1 次、`miss_save` 每關 `uses` 次。
- `relic_shot` 在每隻小豬開始時清空：`combo_mult`、`hit_split`、`crowd_pts` 每投各 1 次，同一投的援軍共用次數。
- `relic_last_combo`（交接的接力）在每關開始時歸零。
- `hit_split` 只在場上少於 6 隻小豬、而且撞擊的小豬分裂層數小於 2 時觸發；條件不符時不消耗次數。
- `first_land_pts` 只看第 1 隻小豬那一投；整投都沒進站就沒有這筆加成，不會留給第 2 隻。

#### Scenario: 救生圈
- **WHEN** 持有救生圈，同一關有 3 隻小豬沒進終點站
- **THEN** 前 2 隻改算落在 ×1 的格子，第 3 隻 0 聲勢

#### Scenario: 夜班交接簿
- **WHEN** 上一隻小豬結束時接力 21，下一隻在同一關開始
- **THEN** 接力 +10
- **AND** 上一隻結束時接力 40 則只 +15；換關後的第 1 隻不加

#### Scenario: 影印機撞到鐵樁
- **WHEN** 小豬先撞到鐵樁、再撞到夥伴
- **THEN** 撞鐵樁不分裂也不消耗次數，撞到夥伴時才分裂 1 隻援軍

### Requirement: 計分接線
道具對分數的影響 SHALL 只透過既有的計分輸入，最後 MUST 由 `ball_mgr.ball_value()` 算出落地聲勢、由 `relay()` 乘上接力，道具不能直接改關卡分數。

```
撞擊聲勢 = round((夥伴點數 + 區域加成 + flat + herd) × pts_mul × 聚光燈加成 × 2.4) × 球種 gain_mul（之後的狀態加成見 ball-scoring）
落地聲勢 = (raw + 基礎 + 終點站點數 + 落地加成) × 小豬倍率 × 終點站倍率 × boss_land_mul
           × 球種 settle_mul × (0.45 + split_decay) ^ 分裂層數
```

- 區域加成、`flat`、`herd`、`pts_mul`、`combo_hit` MUST 只給夥伴，鐵樁與園方設施不吃。
- 這些加成只算在撞擊；小豬落進終點站動物時，終點站點數不吃區域加成與 `pts_mul`。
- 鸚鵡等重播效果用的是夥伴本身點數，不含道具加成。
- `land_combo_pts` 用的是未乘「×接力」的接力值 `combo`。
- `miss_save` 救起的小豬以 `ball_value(ball, 0, val)` 計分：沒有終點站點數、落地加成與 `boss_land_mul`，也不計入沒進站數。
- 小豬倍率上限為 99 + `mult_cap`。目前沒有道具提供 `mult_cap`。
- 道具 MUST NOT 放寬碰撞次數、分裂層數與小豬數量的上限。

#### Scenario: 飼料桶與金飼料盆
- **WHEN** 小豬（基本珠）撞到點數 4 的陸地夥伴，聚光燈加成 1.0，沒有其他加成
- **THEN** 沒有道具時聲勢 +round(4 × 2.4) = 10
- **AND** 持有飼料桶時 +round(6 × 2.4) = 14
- **AND** 再持有金飼料盆時 +round(6 × 1.5 × 2.4) = 22

#### Scenario: 抗議大聲公
- **WHEN** 基本珠以 `raw = 100`、5 次碰撞、接力 10、倍率 1.2 落進沒有動物的 ×1.5 格，只觸發抗議大聲公
- **THEN** 落地聲勢為 (100 + 70 × 1.3 + 10) × 1.2 × 1.5 = 361.8

#### Scenario: 保溫燈
- **WHEN** 持有育嬰室保溫燈，第 2 層援軍落地
- **THEN** 分裂折扣為 0.6² = 0.36，沒有道具時為 0.45² = 0.2025

#### Scenario: 旋轉椅的倍率上限
- **WHEN** 持有園長的旋轉椅
- **THEN** 每隻小豬起始倍率為 1.3，倍率上限維持 99

### Requirement: 沒有道具時行為不變
沒有持有道具時，所有道具加成 SHALL 等於不影響公式的值：加法為 0、乘法為 1、倍率上限為 `BALL_MULT_CAP`、援軍保留比例為 0.45。
道具系統 MUST NOT 因此多消耗亂數或改變任何數值。

#### Scenario: 空的道具架
- **WHEN** 整場沒有持有任何道具
- **THEN** 起始接力 0、起始倍率 1.0，終點站倍率、派遣點、小豬數與計分都等於各系統的原始規則

### Requirement: 持有與道具架
每件道具同時 SHALL 最多持有一件，從取得起整場有效，直到賣掉或開新局。
道具架開局 4 格、最多 6 格；`add_relic()` MUST 拒絕未知的 id、已持有的道具與滿格時的加入。
開新局時道具清空、道具架回到 4 格，沒進站數歸零。

#### Scenario: 滿格
- **WHEN** 4 格道具架已有 4 件，再加入第 5 件
- **THEN** 加入失敗，持有清單不變

#### Scenario: 重複取得
- **WHEN** 加入已持有的道具
- **THEN** 加入失敗，效果不疊加

### Requirement: 加買架子
第 5、6 格架子 SHALL 只能在補給站購買，價格依序為 120、200 代幣。
代幣不足或已有 6 格時 MUST 拒絕購買，而且不扣代幣。

#### Scenario: 買滿架子
- **WHEN** 帶 1000 代幣在補給站連買兩層架子
- **THEN** 道具架變成 6 格，剩下 680 代幣，第三次購買被拒絕

### Requirement: 賣出道具
在補給站與戰利品畫面，玩家 SHALL 可以賣掉道具架上的道具，得到 `price / SELL_DIV`（`SELL_DIV = 3`，無條件捨去）代幣，效果立刻移除。
玩家操作 MUST 點兩下才賣：第一下選取並詢問，提示還在時再點同一件才賣出；提示消失或被取代後要重新詢問。

#### Scenario: 賣掉飼料桶
- **WHEN** 玩家對飼料桶（買價 55）連點兩下
- **THEN** 得到 18 代幣，空出一格，陸地加成消失

#### Scenario: 逾時再點
- **WHEN** 第一下的提示已經消失才點第二下
- **THEN** 只重新詢問，不賣出

### Requirement: 補給站道具貨架
每次進補給站，系統 SHALL 上架 2 件道具：先依權重抽稀有度，再從該稀有度等機率抽一件。

| 稀有度 | 權重 |
|---|---|
| 普通 | 70 |
| 少見 | 24 |
| 稀有 | 6 |

- 貨架 MUST NOT 出現專屬、傳說、已持有的道具，或同一批重複的道具。
- 抽到的稀有度沒有貨時，依普通、少見、稀有的順序找第一個還有貨的；全部沒貨就少上架。
- 翻垃圾桶時，道具貨架與夥伴貨架一起換。
- 購買時已持有、滿格或代幣不足 MUST 拒絕，而且不扣代幣；成功時扣代幣、標記售出並放上道具架。

#### Scenario: 滿格時購買
- **WHEN** 道具架已滿，玩家點貨架上的道具
- **THEN** 購買失敗，代幣與貨架不變

#### Scenario: 買不到魔王專屬
- **WHEN** 補給站的道具都已持有
- **THEN** 道具貨架是空的，不拿專屬或傳說補位

### Requirement: 魔王戰利品
打倒第 3、6 關魔王後、進補給站之前，系統 SHALL 提供最多 3 件不重複的戰利品，讓玩家免費拿 1 件或放棄。
戰利品 MUST 只出專屬與傳說，並排除已持有的道具；不夠 3 件就少給，一件都沒有就直接進補給站。

- 第 3 關：只出專屬。
- 第 6 關：第 1 件保證是傳說（還有未持有的傳說時），其餘依專屬 85、傳說 15 的權重抽；抽到的稀有度沒貨時，依專屬、傳說的順序找。
- 滿格時拿不走，要先在同一畫面賣掉一件；賣出不會重抽戰利品。
- 第 9 關是最後一關，沒有戰利品，過關後直接進補給站再破關。

#### Scenario: 第 3 關戰利品
- **WHEN** 打倒第 3 關魔王
- **THEN** 三選一全部是專屬道具

#### Scenario: 第 6 關戰利品
- **WHEN** 打倒第 6 關魔王，而且還沒持有任何傳說
- **THEN** 三選一的第 1 件是傳說

#### Scenario: 放棄
- **WHEN** 玩家放棄戰利品
- **THEN** 持有清單不變，直接進入補給站

### Requirement: 可重現的抽選
道具抽選 SHALL 使用自己的種子，MUST NOT 使用夥伴貨架的 `shop_rng`，所以道具不會改變夥伴貨架的抽法。

- 貨架：`relic_rng` 的種子為 `9300 + 關卡 × 41`，每次進補給站重設；翻垃圾桶沿用同一個 RNG 往下抽。
- 戰利品：種子為 `9100 + 關卡 × 37 + hash(派系 + "|" + 排序後的持有清單)`。

#### Scenario: 貨架重現
- **WHEN** 同一關、同樣的持有道具、同樣的翻垃圾桶次數
- **THEN** 道具貨架相同

#### Scenario: 戰利品與取得順序無關
- **WHEN** 同一關、同派系，以不同順序取得同一組道具
- **THEN** 三選一相同

### Requirement: 觸發回饋
道具觸發時 SHALL 呼叫 `relic_pulse()`，讓徽章彈一下並飄字；沒有指定文字時用 `pop`。
同一件道具 0.25 秒內 MUST 只回饋一次；這個限制只影響畫面，不影響效果。

#### Scenario: 連續撞擊
- **WHEN** 持有飼料桶，0.25 秒內撞到兩隻陸地夥伴
- **THEN** 兩次都有 +2 點數，徽章只彈一次
