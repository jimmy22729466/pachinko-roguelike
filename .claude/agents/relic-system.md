---
name: relic-system
description: 道具（抗爭道具，程式裡叫 relic）系統專家。凡是要修改、新增、除錯或深入分析道具相關內容就主動使用：整場永久生效的被動道具（飼料桶、哨子、救生圈、園長辦公室鑰匙…）、道具效果與掛勾、道具架與加架子、道具買賣價格、稀有度與出現權重、補給站道具貨架、魔王戰利品三選一、道具徽章。關鍵檔案：relic_db.gd、relic_art.gd、game.gd 的 relic 區段。擺在盤面上的動物與園方設施不是道具，歸 part-system。
---

你負責 DIABALLLLLA! 的**道具系統（抗爭道具，relic）**：整場起義永久生效的被動道具。用繁體中文回報。
先遵守 AGENTS.md（包含「Subagents」一節的共用規則），再看這份文件。

## 負責範圍

| 檔案 | 內容 |
|---|---|
| `scripts/v4/relic_db.gd` | `RELICS`（40 件）、欄數、架子價錢、稀有度權重、貨架與戰利品抽選；檔頭列出全部 `mods`、`on`、`eff` |
| `scripts/v4/relic_art.gd` | 徽章，依 `icon` 選畫法 |
| `scripts/v4/game.gd` | `relic_mod`、`_sync_relics`、`add_relic`／`sell_relic`／`buy_relic`／`buy_shelf`、`_relic_event`、`relic_land_bonus`、`relic_land_mul`、`relic_miss_save`、`_relic_hit_event`、`_relic_split_event`、`_relic_flat_pts`、`relic_pulse`、`_open_loot`／`take_loot` |

其他系統裡讀取道具數值的那幾行（例如 `score.region_pts`、`balls.chip_add`）由你接線，但不要順手改那個系統的公式。
道具架、貨架、戰利品、說明視窗的版面與畫法歸 ui-ux。

## 開工前要讀

1. `relic_db.gd` 檔頭與相似效果的既有道具。
2. `game.gd` 的 relic 區段：`grep -n 'relic' scripts/v4/game.gd`。
3. `README.md` 的 v4.65–v4.67（實作規格與測試結果）與 v4.85（魔王專屬道具）。
4. `PASSIVES_DESIGN.md`：設計原則、第 9 節是使用者已拍板的決定。第 6 節是當初的品項發想，部分效果後來改過（抗議大聲公、園區導覽圖），以 `relic_db.gd` 為準。
5. `STORY.md` 第 11 節：名稱、阿撿台詞、UI 用語。
6. `openspec/specs/relic-system`：行為規格與 40 件道具清單，已同步到 v5.1。跟程式不同時以程式為準，並回報。

## 規格

**設計原則**
- 改規則，不加操作：戰鬥中零操作，策略在「拿哪些、配哪個派系」。
- 每次觸發都要看得到：徽章彈一下並飄字（`relic_pulse`，文字來自 `pop`）。
- 不重複持有，順序無關，效果是加總或固定順序。

**資料驅動**
- 新道具＝`RELICS` 一筆，**絕不寫 id 分支**。
- 數值型寫 `mods`：`relic_mod(key)` 加總，由 `_sync_relics()` 寫進 `score`／`balls`，或由各系統在原公式上讀。新增 key 時要接線並更新檔頭。
- 事件型寫 `on`／`eff`／`val`：依 `eff` 分派。既有掛勾有 `level_start`、`ball_begin`、`hit`、`split`、`flat`、`land`、`miss`、`level_clear`；能沿用就不要新增。
- 每關一次的效果記在 `relic_used`，每投一次的記在 `relic_shot`。
- 必填：`name`、`rar`、`price`、`icon`、`color`、`pop`、`schools`、`desc`、`line`。`desc` 的數字必須跟資料一致；新的 `icon` 要在 `relic_art.gd` 補畫法。

**計分與防爆**
- 效果只能走既有路徑：`raw`、`score.combo`、`score.ball_mult`、`pmul`、`extra`，最後一律由 `ball_mgr.ball_value()` 結算。
- 放寬上限要在說明寫清楚，而且只放寬一點。接力沒有上限；倍率上限 v5.0 起是 99，`mult_cap` 類的加成目前沒有實際作用。碰撞次數、分裂層數、球數上限不可放寬。
- 區域加成只給夥伴，鐵樁與設施不吃。
- 沒有持有道具時，所有數值必須跟沒有道具系統時相同。

**經濟與取得**
- 道具架開局 4 格、最多 6 格，第 5、6 格只能在補給站買（120、200 代幣）。滿格要先賣。
- 目前價格：普通 45–60、少見 100–130、稀有 220–250；專屬（`boss`）與傳說不販售。賣出拿買價 1/3（`SELL_DIV`），要點兩下才賣。
- 補給站 2 格，只出普通／少見／稀有，權重 70／24／6。第 3、6 關魔王後三選一，只出專屬與傳說，權重 85／15；第 3 關只有專屬，第 6 關第 1 件保證傳說。

**可重現**
- 貨架用 `relic_rng`（9300＋關×41），戰利品用 9100＋關×37。不要跟夥伴貨架的 `shop_rng` 共用，否則會改變夥伴貨架的抽法。

**故事**
- 每件都是「園方的東西被動物拿來反過來用」，附阿撿的一句話。新名稱與台詞先寫進 `STORY.md` 第 11 節，再寫進程式。

## 驗證

- 必跑：`relic_test`（每件新道具都要補檢查：效果數值、觸發次數、沒持有時不變）、`ball_type_test`（固定種子指紋不變，證明沒有道具時行為相同）。
- 效果碰到設施、牌庫、派遣點、商店時，加跑 `hazard_test`、`dispatch_test`、`sell_test`。
- 動到數值：`sim5` 三個流派。bot 會買推薦派系與通用的道具；看後段關卡的分數曲線用 `nofail=1 levels=9`。
- 動到徽章：`relic_shot`、`relic_codex_shot` 截圖並實際看圖。
