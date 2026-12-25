# Spec Delta

## MODIFIED Requirements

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
