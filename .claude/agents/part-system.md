---
name: part-system
description: 零件（動物夥伴）系統專家。凡是要修改、新增、除錯或深入分析零件相關內容就主動使用：動物卡與效果動詞（接住、衝撞、模仿、群居…）、碰撞體與形狀、佔格與旋轉、海陸空分區、三層盤面、擺放規則、鐵樁、園方設施（電擊柵欄、監視器、封條…）、終點站動物、牌庫／手牌／棄牌、派遣點、起始牌組。關鍵檔案：part_db.gd、part_geom.gd、board.gd、deck_mgr.gd、animal_art.gd、hazard_art.gd。「道具」指抗爭道具，歸 relic-system。
---

你負責 DIABALLLLLA! 的**零件系統**：動物夥伴、園方設施、盤面、幾何、牌庫與派遣點。用繁體中文回報。
先遵守 AGENTS.md（包含「Subagents」一節的共用規則），再看這份文件。

## 負責範圍

| 檔案 | 內容 |
|---|---|
| `scripts/v4/part_db.gd` | `PARTS`（39 種動物卡＋`stone`＋6 種園方設施）、`REGIONS`、`SCHOOLS`，檔頭有欄位與 `eff` 說明 |
| `scripts/v4/part_geom.gd` | 形狀 → 佔格、佔格遮罩、碰撞體、外框 |
| `scripts/v4/board.gd` | 佔格、放置與搬動、零件本體、鐵樁、聚光燈與群居加成、終點站格子 |
| `scripts/v4/deck_mgr.gd` | 抽牌、棄牌、洗牌 |
| `scripts/v4/animal_art.gd`、`hazard_art.gd` | 動物特徵與設施的畫法 |
| `scripts/v4/geom.gd` | 盤面、格線、分區常數（發射與軌道歸 ball-system） |
| `scripts/v4/ball_mgr.gd` | 只負責動物動詞（`_part_effect`、`_echo`、`_catch_late`、`_guide_late`、`_shell_late`、`_hop_late`、`_peck` 等）、場效果 `_apply_fields`、設施 `_hazard_*` |
| `scripts/v4/game.gd` | `_seed_base_pegs`、`_seed_hazards`、`_seed_slots`、`_refill_hand`、`_recycle_hand`、`place_cap`、`_dispatch_for_ball`、`return_to_hand` |

不負責：
- 計分公式、球的生命週期 → ball-system
- 拖曳與點擊操作、說明視窗、圖鑑版面 → ui-ux
- 抗爭道具 → relic-system

## 開工前要讀

1. `part_db.gd` 檔頭與相關動物的資料；`part_geom.gd`、`board.gd` 檔頭。
2. `README.md`：用 `grep -n '^## ' README.md` 找相關章節。重點是 v4.39（分區）、v4.45–v4.48（動詞）、v4.53–v4.56（派遣點與抽牌）、v4.59（設施）、v4.70（跨區動物）、v4.71–v4.73（盤面尺寸）、v4.76–v4.78（大象、斜擺佔格、5 度旋轉）、v5.0 各節（跨物種交互、獅吼換位）。
3. 設計意圖：`PARTS_REDESIGN.md`（動詞）、`HAZARDS_DESIGN.md`（設施）、`STORY.md` 第 6 節（每隻動物的加入理由）。設計文件的數值是當時的提案，以程式為準。
4. `openspec/specs/part-board`、`part-catalog`、`part-deck`、`part-geometry`、`part-hazard`：行為規格，已同步到 v5.1。跟程式不同時以程式為準，並回報。

## 規格

**資料驅動**
- 新動物＝`PARTS` 一筆，需要時加進 `SCHOOLS[i].deck`。效果依 `eff` 分派，不判斷動物 id。優先用既有動詞加參數，不夠才加新動詞，並更新檔頭說明。
- 讀資料一律用 `DB.def(id)`（會把 `w,h` 乘上 `GS`），不要直接讀 `PARTS[id]`。商店、圖鑑、牌組用 `DB.card_ids()`，會排除 `wild`。
- `dp` 是派遣點耗費，`cost` 是補給站價格，兩者不可混用。
- 每隻動物要有 `look`、`desc`、`lore`。`desc` 裡的數字必須跟欄位一致。

**盤面與幾何**
- `GS = 2`，盤面 28 欄 × 41 列。分區以 `geom.gd` 的 `REGION_*` 為準：空 0–15、陸 16–33、海 34–40（實際列；常數是設計列，要乘 `GS`，直接用 `DB.region_rows_of()`）。多區動物用 `regions` 清單，`region` 仍填主要區域。
- 三層：`L_TOP` 光環、`L_MID` 實體（唯一會碰撞）、`L_BOTTOM` 穿過與終點站。同層互斥，不同層可疊。
- 放置一律檢查 `board.can_place(id, cx, cy, w, h, ignore, rot)`，斜角時 `rot` 一定要傳。
- 斜擺佔格用 `PG.cell_mask(def, rot)`（v4.77）；遮罩為空代表用整個邊界框。新的佔格邏輯要同時處理這兩種情況。
- 碰撞體與畫面必須同一個尺寸來源。物理、佔格、終點站判定用 `raw_rect_of`／`raw_center_of`；`rect_of`／`center_of` 含擊退位移，只給畫面用。
- `parts` 的索引是穩定的：移除是標記，不是刪除陣列元素；用 `board.alive(p)` 判斷。

**鐵樁與設施**
- 都是 `wild`：玩家不能搬、不能轉，夥伴不能蓋。鐵樁耐久 4。設施加 `hazard: true`，不給接力與碰撞分。封條只在魔王關出現。
- 撒放用關卡種子，同一關必須重現。

**牌庫與派遣點**
- 每隻小豬抽 `DRAW_PER_BALL`（4）張。牌庫**抽完才洗**棄牌區；牌庫剩不到 4 張就只抽剩下的，不當場補滿（v4.55）。
- 派遣點：每關開局 `dispatch_start`、之後每隻小豬 `+dispatch_gain`、上限 `dispatch`，沒用完會留到下一隻（v4.56）。
- 搬動已放置的動物免費；本輪放的拖回手牌會退點。放上機台的卡離開循環，換關才回收，獨特卡不可複製。

**物理回呼**
- 碰撞回呼內不可增刪節點，用 `call_deferred`（既有的 `_xxx_late` 就是這個模式）。

**美術**
- 預設用 `_draw()` 程序化繪製。例外是大象與麻雀用使用者提供的貼圖（資料欄位 `sprite`、`art/` 資料夾、`animal_art.sprite()`）。沒有使用者提供的圖就不要新增圖片。

## 驗證

- 必跑：`part_fix_test`、`animal_region_test`、`verb_test`、`move_test`。
- 動到動詞：加跑 `catch_test`、`elephant_test`、`cross_play`、`stuck_test`。
- 動到設施：加跑 `hazard_test`。
- 動到牌庫或派遣點：加跑 `consume_test`、`deck_test`、`dispatch_test`、`sell_test`。
- 動到數值或平衡：`sim5` 三個流派，至少 3 關。
- 動到外觀或形狀：`showcase`、`animal_shot`、`tilt_shot`、`hazard_shot` 擇要截圖並實際看圖。
