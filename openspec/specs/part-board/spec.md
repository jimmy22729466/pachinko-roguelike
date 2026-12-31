# part-board Specification

## Purpose
描述盤面上的零件狀態：零件陣列與索引、三層佔格、可放置判定與原因、放置／移動／移除、禁放區、園方鐵樁、
聚光燈強化、群居與地盤加成、獅吼換位、場與洞口查詢、終點站格子、擊退偏移、機台外框的牆。
實作位置：`scripts/v4/board.gd`，以及 `scripts/v4/game.gd` 的 `_seed_base_pegs`、`_seed_slots`、`_add_ban_zone`、`_ban_blocked`、
`_relocate_coins_under`、`_update_knockback`、`on_ball_hit`。拖曳操作的 UI 見 `ui-build-controls`，園方設施見 `part-hazard`，
佔格框與佔格遮罩的算法見 `part-geometry`。

## Requirements

### Requirement: 零件陣列與穩定索引
盤面上的每個零件 SHALL 是 `board.parts` 裡的一個字典：
`id idx layer cx cy cw ch rot card seed boost spin`。鐵樁與園方設施的 `seed = true`（設施另有 `hazard = true`），有耐久的另有 `hp hp_max hit_t`；
執行中依需要加上 `off hit_t`（擊退）、`flock_add grow_add combo_add`（加成快取）、`home`（獅吼前的原位）、
`hops shelled cap len_mul glue_t wet_t` 等動物效果的記帳。
`idx` 等於它在陣列中的位置，給定後 MUST NOT 改變；移除零件只把 `layer` 設為 −1（`alive()` 為 false），
不從陣列刪除，所以手牌、球的 `used`／`last_hit` 紀錄都能安全地指向同一個索引。
`board.reset()`（換關時）才清空整個陣列、佔格、物理本體與終點站封條。

#### Scenario: 移除後索引不變
- **WHEN** 移除 idx 3 的零件，再放一個新零件
- **THEN** 新零件的 idx 是 `parts.size()`（不重用 3），舊的 idx 3 仍在陣列中但 `layer = -1`

### Requirement: 三層獨立佔格
每層 SHALL 有自己的佔格表 `occ[layer]`（`Vector2i → idx`）。同一層的格子互斥，不同層可以重疊，
所以一個實體動物上可以同時蓋一隻貓頭鷹（光環）、底下再鋪一群雁群（穿過）。
零件佔用的格子 SHALL 由 `cells_of(p)` 決定：佔格遮罩 `PG.cell_mask` 有內容時是遮罩列出的格子，
遮罩為空時是以左上角 `(cx, cy)`、佔格框 `(cw, ch)` 構成的整個矩形（見 `part-geometry`「佔格遮罩」）。
園方設施照樣登記佔格；鐵樁不登記在 `occ`，由放置判定另外比對。

#### Scenario: 不同層疊放
- **WHEN** 在天空的同一塊區域依序放下雁群（穿過）、鸚鵡（實體）、貓頭鷹（光環）
- **THEN** 三個都放得下

#### Scenario: 同層重疊
- **WHEN** 想把麻雀放在另一隻實體動物佔用的格子上
- **THEN** 不可放置

#### Scenario: 斜擺的空角可以利用
- **WHEN** 一隻烏龜以 45° 擺放（佔格框 5×5，實際佔用 13 格）
- **THEN** 佔格框裡沒被蓋到的格子仍是空的，其他實體動物的佔格與碰撞體都不衝突時可以放進去

### Requirement: 可放置判定
放置判定 MUST 一律透過 `board.can_place(id, cx, cy, w, h, ignore, rot)`；它回傳 `place_check(...)` 的 `ok`，規則只寫在 `place_check` 一處。
斜擺時 `rot` MUST 傳入，否則佔格會以整個佔格框計算。`place_check` SHALL 依序檢查，只回報第一個不符的原因：

1. 佔格框超出 `[0, COLS) × [0, ROWS)`（28×41）
2. 佔格框的列範圍沒有完全落在該動物任何一個可放區域（`DB.region_fits`，見 `part-catalog`）
3. 實際佔用的格子碰到禁放區（呼叫端有傳 `bans` 時才檢查）
4. 實際佔用的格子已被同層其他零件佔用；實體動物另外 MUST NOT 蓋在還活著的鐵樁上
5. 實體動物中有一方是斜放（非 90° 倍數）的 `rect`／`poly` 時，兩者碰撞體的重疊深度超過 1 px（`PG.OVERLAP_TOL`）

`ignore` 指定的 idx 不算擋路。

#### Scenario: 右上角可以放
- **WHEN** 想把麻雀放在空盤面的 `cx = 25`、`cy = 3`
- **THEN** 可以放置

#### Scenario: 放錯區域
- **WHEN** 想把海豚（海區）放在第 2 列（天空）的空格
- **THEN** `can_place` 回傳 false，即使該層格子全空

#### Scenario: 蓋在鐵樁上
- **WHEN** 想把實體動物放在鐵樁佔的格子上
- **THEN** 不可放置
- **AND** 光環與穿過型動物可以跟鐵樁重疊

### Requirement: 盤面不檢查的條件
盤面 MUST NOT 有固定的禁放格：發射弧線在盤面上方，所有 28×41 格都能擺。
派遣點 SHALL 由 `game.gd` 另外判斷（見 `part-deck`「派遣點」），`place_check` 不檢查。

#### Scenario: 擺在盤面右上角
- **WHEN** 一般關把麻雀放在最上列、最右側的空格
- **THEN** 可以放置

### Requirement: 放不下的原因回報
`board.place_check(id, cx, cy, w, h, ignore, rot, bans, full)` SHALL 回傳字典，供介面說明為什麼放不下：
`ok`、`reason`、`idx`（擋住最多格的零件索引，不是被零件擋住時為 −1）、`blockers`（所有擋路零件的索引）、`cells`（出問題的格子）。
`full = false` 時找到第一個擋路物件就停，`cells` 不完整，只供 `can_place` 與 `move_to` 使用。

#### Scenario: 原因代碼
- **WHEN** 放置判定不通過
- **THEN** `reason` 為下列之一，依表列順序只回報第一個

| `reason` | 意思 |
|---|---|
| `bounds` | 超出盤面 |
| `region` | 不在自己的區域 |
| `ban` | 碰到魔王關禁放區 |
| `hazard` | 被園方設施擋住 |
| `peg` | 被園方鐵樁擋住 |
| `animal` | 被別的夥伴擋住 |

#### Scenario: 疊到烏龜
- **WHEN** 0° 的烏龜在 `(4, 20)`，想把獅子（4×4）放在 `(5, 20)`
- **THEN** `ok = false`、`reason = "animal"`、`idx` 是那隻烏龜，`cells` 是重疊的 8 格

### Requirement: 魔王關禁放區
魔王關抽到「封鎖線」時，系統 SHALL 以種子 `8200 + level × 17` 的 RNG 從四種形狀抽一種，加進 `game.ban_rects`；非魔王關 MUST 沒有禁放區。
玩家從手牌擺放、搬動、點擊旋轉時都把 `ban_rects` 傳給 `place_check`／`move_to`，只看實際佔用的格子，斜放時佔格框的空角碰到沒關係。
開局撒園方設施與金幣則用整個矩形比對（`_ban_blocked`）。以原角度放回原位時不檢查禁放區。

#### Scenario: 禁放區形狀
- **WHEN** 抽到封鎖線
- **THEN** 禁放區是下列其中一塊（實際格）

| 形狀 | 起點 (cx, cy) | 寬×高 |
|---|---|---|
| 上橫帶 | (0, 8) | 28×8 |
| 中橫帶 | (4, 18) | 20×8 |
| 左直條 | (0, 12) | 8×18 |
| 右直條 | (20, 12) | 8×18 |

註：動物自己移動的效果（青蛙跳、獅吼換位）與測試用 `auto_build` 不傳禁放區，不受封鎖線限制。

### Requirement: 洞口貼底
拖曳 `zone` 形狀的零件時，`cy` SHALL 強制為 `ROWS − ch`；自動擺盤也只考慮這一列。
貼底是拖曳與擺盤的規則，`place_check` 本身只檢查海區。

#### Scenario: 拖曳洞口到盤面中間
- **WHEN** 把蛤蜊拖到盤面中央
- **THEN** 預覽與放置位置都貼在最底列（`cy = 39`），只有 x 跟著游標

### Requirement: 放置
`board.place(id, cx, cy, rot, card)` SHALL 依序：以 `foot(id, rot)` 算佔格框、建立零件字典
（`spin = 資料 spin（預設 1）×（(cx + cy) 為偶數 ? +1 : −1）`）、寫入佔格、實體時生成物理本體、重算加成，最後回傳 idx。
`place()` 本身不檢查合法性，呼叫端 MUST 先用 `can_place`／`place_check` 判定；若仍有鐵樁在實體動物的佔格內，鐵樁會被移除，園方設施不會。
放下後 `game.gd` 把佔格框內的金幣挪到 6 格以內最近的空格，找不到空格就移除那枚金幣。

#### Scenario: 下層零件不清鐵樁
- **WHEN** 在鐵樁所在位置放一群雁群
- **THEN** 鐵樁保留，兩者共存

#### Scenario: 旋轉方向
- **WHEN** 蜂鳥（資料 `spin = 1`）放在 `(cx + cy)` 為奇數的位置
- **THEN** `p.spin = -1`，逆向旋轉

### Requirement: 移動
擺盤時拿起既有零件 SHALL 先 `place_unoccupy(idx)`：釋放佔格與物理本體，並把 `cx` 設為 −99。
放開時 `move_to(idx, cx, cy, rot, bans)` 以 `ignore = idx` 檢查新位置，合法就重新佔格、生成本體並重算加成；
不合法時回傳 false、零件狀態不變，呼叫端再用原位置放回，目前角度塞不回原位時用原本的角度放回。移動不消耗派遣點。
放開事件遺失、按 Esc、或抓著時直接發射，都 MUST 把零件放回原位，不得留在 `cx = −99`。
鐵樁與園方設施不能拿起。

#### Scenario: 在原地旋轉
- **WHEN** 拿起烏龜、轉 90° 後放回原位
- **THEN** 佔格框從 6×2 變成 2×6，零件以新角度留在原位（若新佔格合法）

#### Scenario: 新角度塞不回去
- **WHEN** 搬動中轉了角度、放開在不合法的位置，而且新角度在原位也放不下
- **THEN** 零件以原本的角度回到原位

### Requirement: 移除
`board.remove_idx(idx)` SHALL 釋放佔格、釋放物理本體（並從 `rotors` 移除）、把 `layer` 設為 −1，再重算加成。
已移除的零件再次呼叫沒有效果。使用時機：鐵樁或設施耐久歸零、寄居蟹吃掉設施。

#### Scenario: 移除貓頭鷹
- **WHEN** 移除一隻蓋在獅子上的貓頭鷹
- **THEN** 它的佔格被釋放，獅子的 `boost` 回到 1.0

### Requirement: 起始釘
每關開始時系統 SHALL 以種子 `7100 + level × 13` 的 RNG 撒 `randi_range(3, 7) + peg_extra` 根園方鐵樁
（魔王「加裝鐵樁」`peg_extra = 8`）：`cx ∈ [0, 27]`、`cy ∈ [10, 28]`，
彼此曼哈頓距離至少 6 格，最多嘗試 600 次。
鐵樁以 `place_seed("stone", cx, cy)` 放置（見 `part-catalog`「場地石頭」）：`seed = true`、耐久 `PEG_HP = 4`、生成碰撞體，
不登記佔格，但實體動物 MUST NOT 蓋在上面。玩家不能搬、不能轉、不能收，只能靠小豬撞碎。
鐵樁不屬於牌庫，換關時不回收；`game.gd` 以 `seed` 旗標（而非 id）判斷一個零件是不是卡片。
耐久扣點與碎裂計分見 `ball-lifecycle`，碎裂後的連鎖見 `part-catalog`「鐵樁碎裂連鎖」。

#### Scenario: 同一關重玩
- **WHEN** 重新開始同一關
- **THEN** 鐵樁的數量與位置完全相同（例如第 1 關固定 6 根、第 2 關固定 3 根）

註：`cx` 可以抽到 27，這時 2 格寬的鐵樁有一半在盤面右緣外（第 6 關的 `(27, 22)`）。

### Requirement: 聚光燈強化
每次放置、移動或移除零件後，系統 SHALL 重算所有零件的 `boost`：先全部設為 1.0，
再對每個存活的光環 `eff == "focus"` 零件（貓頭鷹），把與它佔格框矩形相交的每個存活實體零件 `boost ×= p`（1.8）。
多隻貓頭鷹重疊時效果相乘。`boost` 乘在碰撞分上（見 `ball-scoring`「碰撞分」）。
比對前把一方內縮 0.5 px，只有邊相貼不算重疊。

#### Scenario: 兩隻貓頭鷹蓋同一隻獅子
- **WHEN** 兩隻貓頭鷹的佔格框都和同一隻獅子重疊
- **THEN** 獅子 `boost = 1.8 × 1.8 = 3.24`

### Requirement: 群居與地盤加成
重算 `boost` 時系統 SHALL 同時重算兩種依盤面數量變動的加成，鐵樁與園方設施都不計入：
- **群居**（`eff = "flock"`，麻雀、海膽）：同一種動物有 n 隻（最多算 `FLOCK_MAX = 8` 隻）時，每隻 `flock_add = flock_step × (n − 1)`，加在碰撞的基本點數上。
- **地盤**（資料有 `herd_min`，犰狳）：`herd_region` 區的夥伴（含自己，以主要區域計）達 `herd_min` 隻時，接力改為 `herd_combo`，差額記在 `combo_add`。

各區夥伴數存在 `region_cache`，由 `region_counts()` 提供給抗爭道具。

#### Scenario: 三隻麻雀
- **WHEN** 盤面上有 3 隻麻雀（`pts 4`、`flock_step 2`）
- **THEN** 每隻 `flock_add = 4`，基本點數變成 8；移除一隻後變回 6

#### Scenario: 犰狳的地盤
- **WHEN** 盤面上陸區夥伴（含犰狳）達 4 隻
- **THEN** 撞犰狳的接力從 +1 變成 +2；少於 4 隻時恢復 +1

### Requirement: 獅吼換位
獅子吼叫時系統 SHALL 在下一幀呼叫 `board.scramble_animals(吼叫者 idx, 種子)`，把盤面上其他存活的實體動物各自搬到主要區域內的隨機空格：
維持原角度，每隻最多試 80 個位置，搬不動就留在原地。鐵樁、園方設施、光環、穿過型與終點站動物 MUST NOT 移動。
第一次被搬的動物記下 `home`（原本的 `cx cy rot`），之後再被搬也 MUST NOT 覆蓋。同一幀多次吼叫只搬一次。
新位置立即生效（佔格與碰撞體），滑行只是畫面效果。
種子由關卡、第幾投、這一投第幾次吼叫決定（`game.roar_seed`：`4700 + level × 1000003 + ball_index × 1009 + 次數`，次數從 0 起算、每投歸零）。
盤面相同時，同一關同一投同一次吼叫 MUST 搬到相同的位置，開新局後也一樣。

球落進沒被封條封住的底部終點站時，系統 SHALL 先呼叫 `restore_homes()`：釋放所有帶 `home` 的動物，再逐一放回原位並清掉 `home`，
在終點站吐回小豬與結算之前完成。
這一投的球全部離場時若仍有動物帶 `home`，也 MUST 呼叫 `restore_homes()`。

#### Scenario: 吼叫後落地
- **WHEN** 小豬撞到獅子，麻雀、兔子、螃蟹被搬到各自區域的別格，接著小豬落進終點站
- **THEN** 三隻都回到吼叫前的位置與角度，獅子從頭到尾沒有移動

#### Scenario: 跨區動物
- **WHEN** 擺在海區的青蛙（主要區域陸地）遇到獅吼
- **THEN** 牠會被搬到陸區的空格，還原時回到海區原位

#### Scenario: 全部出界
- **WHEN** 吼叫後這一投的球全部出界
- **THEN** 所有動物回到吼叫前的位置與角度，沒有任何動物還帶著 `home`

#### Scenario: 換位可以重現
- **WHEN** 同一關、同一投、盤面相同，第一次吼叫執行兩遍（中間歸位或開新局）
- **THEN** 兩遍每隻動物都搬到相同的位置

#### Scenario: 每次吼叫不同
- **WHEN** 同一投裡先後吼叫兩次，或在不同投、不同關吼叫
- **THEN** 使用不同的種子，換位的結果各自獨立

### Requirement: 場與洞口查詢
`board.fields()` SHALL 回傳所有存活、非實體層、`shape == "field"` 的零件（光環的老鷹、貓頭鷹，穿過型的雁群、蝸牛、沙丁魚群、企鵝、黏鼠板、逆風扇）。
`board.pocket_at(x)` SHALL 只在存活的下層 `shape == "zone"` 零件中，回傳第一個佔格框 x 範圍包含 `x` 的零件，沒有則回傳空字典；
`field` 形狀的效果帶 MUST NOT 被當成洞口。

#### Scenario: 沙丁魚群不是洞口
- **WHEN** 球落地的 x 位置正上方只有一群沙丁魚
- **THEN** `pocket_at` 回傳空字典，結算使用該格的基本倍率

### Requirement: 終點站格子倍率
盤面底部 SHALL 分成 `LAND_CELLS = 10` 個等寬格子，每關把 `SLOT_MULS = [0.5, 0.5, 0.75, 1, 1, 1, 1, 1.5, 1.5, 2]` 以種子 `6100 + level × 31` 洗牌後寫進 `board.slot_muls`。
`slot_mul_at(x)` 回傳該格倍率；格子被封條封住時為 0；`slot_muls` 沒有資料時為 1。
落點被終點站動物蓋住時，結算 MUST 改用該動物的點數與倍率，不使用格子倍率（公式見 `ball-scoring`）。
`slot_sealed(x)` 只在格子有封條、而且沒有終點站動物蓋住時為 true（見 `part-hazard`「終點站封條」）。

#### Scenario: 同一關的格子排列
- **WHEN** 重新開始同一關
- **THEN** 10 格的倍率排列相同，總和固定為 10.75

#### Scenario: 蛤蜊蓋住 ×2 格
- **WHEN** 蛤蜊蓋住一個 ×2 的格子，小豬落在上面
- **THEN** 使用蛤蜊的 +90 點與 ×1，不套用 ×2

### Requirement: 擊退偏移
零件被有效碰撞時，系統 SHALL 讓零件外觀沿小豬撞入的方向後退，距離依回饋級為 4／8／14／20／26 px（第 0～4 級，見 `ui-flight-feedback`），
長度上限 26 px，之後每幀以 `exp(−13 × delta)` 衰減，小於 0.4 px 歸零。獅吼換位的滑行也借用 `p.off`，滑行期間不衰減。這是純視覺效果：
物理、佔格、聚光燈、洞口、場判定與所有動物效果的方向和距離 MUST 使用不含偏移的 `raw_rect_of`／`raw_center_of`；
繪製使用含偏移的 `rect_of`／`center_of`。

#### Scenario: 連續被撞
- **WHEN** 一隻刺蝟在短時間內被撞很多次
- **THEN** 視覺上最多偏移 26 px，碰撞體位置完全不動

#### Scenario: 後退中觸發效果
- **WHEN** 動物正在後退時被另一隻小豬撞到並觸發效果
- **THEN** 效果的起點、方向與距離跟動物靜止時相同

### Requirement: 機台外框
`board._build_frame()` SHALL 在開局建立機台的牆，全部 `collision_layer = 2`、摩擦 0.02：左右牆彈性 0.70、天花板與底盤 0.30、
發射通道內外牆 0（內牆頂端在 `LANE_WALL_TOP = 229`，留出小豬飛出的空間）。左牆從天花板 `y = 12`、右牆從盤面頂端 `FY0 = 239` 延伸到 `LAND_Y = 1086`，盤面頂端不封頂。
牆不給固定推力。

#### Scenario: 撞到側牆
- **WHEN** 小豬正面撞上左牆
- **THEN** 依彈性 0.70 反彈，不加推力、不記碰撞分
