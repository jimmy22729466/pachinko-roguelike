# part-geometry Specification

## Purpose
描述零件的形狀系統：形狀種類、旋轉、佔格框（footprint）與佔格遮罩、碰撞體、彈性與固定推力、機械零件的運動，以及繪製輪廓與碰撞體的一致性。
實作位置：`scripts/v4/part_geom.gd`（`box`、`foot`、`pivot`、`cell_mask`、`radius_of`、`bar_points`、`poly_points`、`arc_points`、`arc_slices`、
`rotor_radius`、`rotor_height`、`collider`、`collider_polys`、`overlap_depth`、`has_collider`）、
`scripts/v4/board.gd`（`_spawn_body`、`bounce_coef`、`push_speed`、`grow_bar`、`_physics_process`）、`scripts/v4/game.gd`（`_draw_parts` 與各 `_draw_*_part`）。
格線常數在 `scripts/v4/geom.gd`：`CELL = 610 / 30 ≈ 20.33 px`、盤面 `COLS × ROWS = 28 × 41`，左上角 `(FX0, FY0) = (55, 239)`。

## Requirements

### Requirement: 形狀種類
每個零件的 `shape` SHALL 是下列之一，形狀決定碰撞體與繪製方式；同一份形狀函式 MUST 同時供物理與繪圖使用，
新增零件不需要改 `board` 或繪圖程式。形狀與碰撞體的對應見下方情境。

#### Scenario: 形狀對照
- **WHEN** 依 `shape` 建立零件
- **THEN** 用途、碰撞體與物理本體如下

| shape | 用途（例） | 碰撞體 | 物理本體 |
|---|---|---|---|
| circle | 圓形小動物（麻雀、刺蝟、犰狳、海膽）、鐵樁、監視器機身 | `CircleShape2D`，半徑 `radius_of` | StaticBody2D |
| badge | 徽章動物（獅子、孔雀、兔子、海豚、鴨子…） | 同 circle | StaticBody2D |
| rect | 長條動物（烏龜、長頸鹿、袋鼠、螃蟹、鱷魚、水獺）、柵欄、吸震墊 | 已旋轉的膠囊輪廓 `ConvexPolygonShape2D` | StaticBody2D |
| poly | 多邊形動物（犀牛、蝙蝠、大象、河馬） | `poly` 輪廓的 `ConvexPolygonShape2D` | StaticBody2D |
| arc | 弧形導板（蛇） | 切成 4 段凸四邊形 | StaticBody2D |
| rotor | 旋轉機械（蜂鳥、倉鼠） | `blades` 根膠囊 | AnimatableBody2D |
| field | 光環與穿過效果場（老鷹、貓頭鷹、雁群、蝸牛、沙丁魚群、企鵝、黏鼠板、逆風扇） | 無 | 無 |
| zone | 終點站（蛤蜊、海星、電鰻、鯨魚） | 無 | 無 |
| seal | 終點站封條，只存在於底部格子，不放上盤面 | 無 | 無 |

### Requirement: 零件物理本體
只有實體零件 SHALL 生成物理本體（`has_collider` 為 circle／badge／rect／poly／arc／rotor）。
所有零件本體 `collision_layer = 2`、`collision_mask = 0`，並以 meta `pi` 記錄零件 idx；摩擦力固定（靜態 0.04、rotor 0.06）。
等效彈性 MUST 由資料 `bounce` 的分級與小豬聲勢級換算，不直接使用資料值（見「彈性與固定推力分級」）。

#### Scenario: 中層零件生成碰撞體
- **WHEN** 在盤面放下一頭犀牛（poly，`bounce 0.9`）
- **THEN** 生成一個 StaticBody2D，掛一個由 `poly_points` 產生的凸多邊形，第 3 級小豬撞上時等效彈性約 0.982

### Requirement: 彈性與固定推力分級
實體零件的彈跳 SHALL 依資料 `bounce` 落在哪一級，加上撞上來的小豬的聲勢級決定（見 `ball-momentum`）。等效彈性為 `sqrt(彈回高度 / 0.985)`；
固定推力是小豬碰到零件後沿法線離開的最低速度，套用規則見 `ball-lifecycle`。

#### Scenario: 分級表
- **WHEN** 查詢任一實體零件
- **THEN** 第 0 級 ～ 第 4 級的彈回高度（落下高度的比例）、等效彈性與推力如下

| 資料 `bounce` | 彈回高度 | 等效彈性 | 固定推力 | 零件 |
|---|---|---|---|---|
| ≥ 0.85 | 0.80 ～ 0.97 | 0.901 ～ 0.992 | 560 ～ 1450 px/s | 蝙蝠、犀牛、蛇、大象、青蛙 |
| 0.30 ～ 0.85（不含） | 0.65 ～ 0.92 | 0.812 ～ 0.966 | 420 ～ 1300 px/s | 其他實體動物、鐵樁、柵欄、監視器機身 |
| < 0.30 | `bounce²`（0.1 → 0.01） | 0.101 | 0（不推） | 吸震墊 |

### Requirement: 自由旋轉
零件 SHALL 以整數角度 `rot ∈ [0, 360)` 存放，鍵盤與滾輪以 5° 為一格，點擊盤面夥伴一次轉 45°（操作見 `ui-build-controls`「旋轉」）。
碰撞體與輪廓都依 `rot` 旋轉；`rotor` 則把 `rot` 當作本體的初始角度。
點擊旋轉時形狀中心留在原地；因格線對齊會差半格時，去程與回程的取整方向相反，連續點擊不會越移越遠。

#### Scenario: 犀牛轉 90°
- **WHEN** 犀牛以 `rot = 90` 放置
- **THEN** 碰撞多邊形與繪製輪廓都是原始直角三角形繞形狀中心轉 90°，斜邊與衝撞面向一起改變

### Requirement: 佔格框（footprint）
零件的佔格框與形狀中心 SHALL 由 `PG.box(d, rot)` 計算，`PG.foot` 回傳格數、`PG.pivot` 回傳形狀中心在框內的位置（格）：
- `rect`、`poly`、`arc`：取實際碰撞輪廓轉到 `rot` 後的邊界，對齊格線；超出格線不到 1 px 不算佔到下一格
- `rotor`：取葉片掃過的圓，但不超過整塊 w×h 轉好的邊界框
- `circle`、`badge`：固定為資料尺寸，不受 `rot` 影響；圓比資料尺寸大時四邊各加一格直到包得住（犰狳 2×2 → 4×4）
- `field`、`zone`：整塊 w×h 轉好的邊界框

形狀中心不一定在框的正中間（三角形、弧形），由框換算像素中心 MUST 用 `pivot`（`board.raw_center_of`），不得用框的一半。

#### Scenario: 各角度的佔格（GS = 2）
- **WHEN** 計算以下零件在 0°／30°／45°／90° 的佔格框
- **THEN** 結果如下

| 零件 | 資料 w×h（實際格） | 0° | 30° | 45° | 90° |
|---|---|---|---|---|---|
| 麻雀（circle） | 2×2 | 2×2 | 2×2 | 2×2 | 2×2 |
| 犰狳（circle，r 27） | 2×2 | 4×4 | 4×4 | 4×4 | 4×4 |
| 獅子（badge） | 4×4 | 4×4 | 4×4 | 4×4 | 4×4 |
| 犀牛（poly） | 4×4 | 4×4 | 6×4 | 6×3 | 4×4 |
| 大象（poly） | 6×4 | 6×4 | 7×6 | 6×6 | 4×6 |
| 蛇（arc） | 4×4 | 4×2 | 4×3 | 3×3 | 2×4 |
| 蜂鳥（rotor） | 6×2 | 6×2 | 6×5 | 6×6 | 2×6 |
| 倉鼠（rotor） | 4×4 | 4×4 | 4×4 | 4×4 | 4×4 |
| 烏龜（rect） | 6×2 | 6×2 | 6×4 | 5×5 | 2×6 |
| 長頸鹿（rect） | 8×2 | 8×2 | 7×5 | 6×6 | 2×8 |
| 螃蟹（rect） | 4×2 | 4×2 | 4×3 | 4×4 | 2×4 |
| 貓頭鷹（field） | 6×6 | 6×6 | 9×9 | 9×9 | 6×6 |
| 鯨魚（zone） | 6×2 | 6×2 | 7×5 | 6×6 | 2×6 |

#### Scenario: 斜擺圓釘
- **WHEN** 刺蝟以 45° 拖曳到盤面
- **THEN** 佔格仍是 2×2，可以放進 2×2 的空隙

### Requirement: 佔格遮罩
斜擺零件實際佔用的格子 SHALL 由 `PG.cell_mask(d, rot)` 決定，回傳相對佔格框左上角的格子清單；空清單代表佔用整個佔格框。
呼叫端 MUST 同時處理這兩種情況（`board.cells_at` 已統一處理）。
- 0°、`zone`／`field`／`rotor`／`arc`、為了包住圓而放大的圓形（犰狳）：空清單
- `rect`：90° 的倍數為空清單；其他角度取膠囊輪廓蓋住面積達一格 10% 以上的格子
- `poly`：取格子中心落在旋轉後多邊形內的格子
- `circle`／`badge`：取格子中心到圓心距離在 `r + 0.35 格` 以內的格子

#### Scenario: 斜擺實際佔用格數
- **WHEN** 以 45° 放置下列零件
- **THEN** 佔用格數如下，框內其餘格子留給別的零件

| 零件 | 佔格框 | 佔用格數 |
|---|---|---|
| 烏龜 | 5×5 | 13 |
| 長頸鹿 | 6×6 | 16 |
| 大象 | 6×6 | 22 |
| 犀牛 | 6×3 | 6 |

註：多邊形在 90°、180°、270° 也使用遮罩，只有 0° 佔滿整個框；所以犀牛 0° 佔 16 格、90° 佔 8 格。

### Requirement: 斜放碰撞體重疊檢查
放置時若要放的或盤面上的實體零件有一方是斜放（非 90° 倍數）的 `rect`／`poly`，系統 SHALL 在格子檢查之外，
以 `PG.overlap_depth`（分離軸法）比對兩者的凸碰撞體；重疊深度超過 `OVERLAP_TOL = 1 px` 就算擋住。

#### Scenario: 桿端伸出佔格
- **WHEN** 兩根斜放的長條沒有共用格子，但碰撞體互相插入超過 1 px
- **THEN** 不可放置，原因回報為被那個零件擋住

### Requirement: 圓形半徑
`circle`／`badge` 的碰撞半徑 SHALL 為 `min(r, min(w, h)·CELL/2 + 4)`，`w`、`h` 為**資料尺寸**，不受佔格框影響；`r ≤ 0` 時用 `min(w, h)·CELL/2`。

#### Scenario: 孔雀
- **WHEN** 孔雀（`r = 40`、資料 4×4）放置
- **THEN** 半徑 `min(40, 40.67 + 4) = 40`

#### Scenario: 犰狳
- **WHEN** 犰狳（`r = 27`、資料 2×2）放置
- **THEN** 碰撞半徑 `min(27, 20.33 + 4) ≈ 24.33`，畫出來的圓是 27

### Requirement: 長條桿碰撞體
`rect` 的碰撞體 SHALL 是兩端半圓的膠囊輪廓（每端 6 段）：桿厚半徑 `bar_radius = clamp(bar_r, 4, 19.5)`，
中心線半長 `bar_half = max(w, h)·CELL/2 − bar_radius`，都由**資料尺寸**決定，再旋轉 `rot`。繪製 MUST 使用同一組數值，任何角度長度都不變。

#### Scenario: 烏龜
- **WHEN** 烏龜（`bar_r = 13`、資料 6×2）以任何角度放置
- **THEN** 中心線半長 `61 − 13 = 48`、半徑 13，全長 122 px

### Requirement: 桿子加長
`board.grow_bar(idx, add_cells)` SHALL 把 `rect` 零件沿桿子方向加長 `add_cells` 級，最多 `BAR_GROW_MAX = 2` 級，已滿級時回傳 false。
長度倍率為 `len_mul = (資料長邊格數 + 級數) / 資料長邊格數`，跟旋轉角度無關；中心線半長為 `bar_half × len_mul`，碰撞膠囊與繪製 MUST 用同一個 `len_mul`。
目前只有烏龜吃鐵屑會用（見 `part-catalog`「鐵屑」）。

- `grow_bar` 可在物理回呼中呼叫：`len_mul` 立即更新，碰撞體 MUST 延後（`call_deferred`）更換；延後期間零件被移除就放棄，被搬走就照當時的角度更換。
- 搬動、旋轉、獅吼換位與歸位後 `len_mul` MUST 保留，再加長時從目前的級數往上加，不可縮短。重新放置與換關重建盤面時恢復原長。
- 多出來的長度不佔格：加長 MUST NOT 改變零件的 `cw`、`ch` 與佔格表，也不檢查跟其他零件重疊；放置判定用沒加長時的中心。
- 加長後某一端會超出盤面左右界時，整根 SHALL 沿桿子方向往內側移，等於改往內側長：全長不變，碰撞體與畫面的中心（`raw_center_of`）一起移。
  移動量最多是單邊加長的量，所以原本就貼著邊界的那一端留在原處。搬動、旋轉、獅吼換位與歸位後 MUST 依新的位置重算。直擺（90°）不會移動。

#### Scenario: 烏龜吃鐵變長
- **WHEN** 0°、45° 或 90° 的烏龜加長兩次、每次 1 級
- **THEN** `len_mul` 依序為 `7/6`、`8/6 ≈ 1.33`，中心線半長從 48 變成 64、全長從 122 px 變成 154 px，`cw`、`ch` 不變；第三次回傳 false

#### Scenario: 加長後搬動
- **WHEN** 加長 1 級的 90° 烏龜被搬到別處並轉成 0°，之後再加長 1 級
- **THEN** 搬動後全長仍是 138 px，再加長後是 154 px

#### Scenario: 加長後遇到獅吼
- **WHEN** 滿級的烏龜被獅吼換位，之後歸位
- **THEN** 換位後與歸位後碰撞體與畫面全長都是 154 px，歸位後回到原本的格子與角度

#### Scenario: 撞擊當下加長
- **WHEN** 帶鐵屑的小豬在物理模擬中撞上烏龜
- **THEN** 碰撞體在回呼結束後換成新長度，不產生「Can't change this state while flushing queries」錯誤

#### Scenario: 貼牆加長
- **WHEN** 0° 的烏龜貼著盤面左緣或右緣，加長到滿級
- **THEN** 靠牆的那一端留在加長前的位置，另一端往盤面內多伸 32 px，全長仍是 154 px；搬到盤面中央後兩端恢復對稱

註：加長後的桿子可能伸進旁邊的格子或別的零件，屬已知行為。

### Requirement: 多邊形板
`poly` 的輪廓 SHALL 由資料的單位座標（−1..1）乘上 `(w·CELL/2 − 2, h·CELL/2 − 2)`（**資料尺寸**，未旋轉），再旋轉 `rot`。
沒填 `poly` 時預設直角三角 `POLY_TRI`；`tri == "iso"` 時用等腰三角 `POLY_ISO`。輪廓 MUST 是凸多邊形。

#### Scenario: 蝙蝠 45°
- **WHEN** 蝙蝠以 45° 放置
- **THEN** 輪廓大小不變、只是轉 45°，佔格框為 5×5

### Requirement: 弧形導板
`arc` SHALL 以 `{r0, r1, deg}` 描述一條圓弧帶：弧帶中心朝 `rot − 90°`，張角 `deg`，內外緣半徑為 `half × r0`、`half × r1`，
`half = min(w, h)·CELL/2 − 2`（**資料尺寸**）。繪製（`arc_points`）與碰撞（`arc_slices`）MUST 使用同一個 `half`，
所以任何角度下碰撞弧帶都和畫面相同。因為整條弧帶是凹形，碰撞體切成 4 段近似凸四邊形分別掛上（退化切片略過）。

#### Scenario: 弧形板碰撞
- **WHEN** 蛇以 0° 放置
- **THEN** StaticBody2D 底下有 4 個 `ConvexPolygonShape2D`，球可以沿凹面滑過

#### Scenario: 弧形板斜擺
- **WHEN** 蛇以 45° 放置（佔格框 3×3）
- **THEN** 碰撞切片外緣半徑約 38.7 px，與畫出來的外緣相同

### Requirement: 機械零件（rotor）
`rotor` 形狀 SHALL 生成 `AnimatableBody2D`（`sync_to_physics = true`），掛 `blades` 根（預設 1）膠囊：
半徑 `min(bar_r, 19.5)`，長度 `max(2·半徑 + 4, (L − 1)·CELL + 0.72·CELL)`，`L = max(w, h)`（**資料尺寸**，不隨旋轉變化）。
每根膠囊 MUST 沿本體的 X 軸擺放（`CollisionShape2D.rotation = π/2 + π·k / blades`），和繪製的葉片方向一致。

#### Scenario: 蜂鳥 0°
- **WHEN** 蜂鳥以 `rot = 0` 放置
- **THEN** 碰撞膠囊是橫的、長約 116.3 px，和畫出來的橫桿重疊

#### Scenario: 倉鼠
- **WHEN** 倉鼠（`blades = 2`、`spin = 1`）放在 `(cx + cy)` 為奇數的位置
- **THEN** 兩根交叉的膠囊（四支葉片，各長約 75.6 px）以每秒 2 rad 逆向旋轉，斜擺時長度不變

### Requirement: 機械零件運動
`rotor` 本體 SHALL 以 `rot` 為初始角度，每物理幀 `rotation += ROTOR_OMEGA (2.0 rad/s) × spin × delta`；
資料有 `swing_amp` 時改為 `rotation = rot + swing_amp · sin(t · swing_speed)`（`t` 為遊戲時間秒數，隨接力速率與頓幀一起變快變慢，`swing_speed` 預設 2.4）。
`spin` 取自盤面零件的 `p.spin = 資料 spin（預設 1）×（(cx + cy) 為偶數 ? +1 : −1）`。

#### Scenario: 相鄰的蜂鳥
- **WHEN** 兩隻蜂鳥分別放在 `(cx + cy)` 為偶數與奇數的位置
- **THEN** 兩隻以相反方向旋轉

註：目前沒有動物使用 `swing_amp`。

### Requirement: 繪製順序與對應
`_draw_parts` SHALL 依「穿過 → 光環 → 實體」繪製，讓碰撞件永遠疊在效果帶上。
`field` 畫成場、`rotor` 依本體目前角度、以與碰撞體相同的資料尺寸畫葉片、`poly`／`arc` 畫輪廓、`zone` 不在這裡畫（畫在結算帶）、
園方設施由 `hazard_art.gd` 依 `eff` 畫、其餘畫成圓釘、長條或徽章；實體零件被撞後 0.17 秒內疊一層白色閃光。
繪製位置使用含擊退偏移的 `center_of`／`rect_of`（見 `part-board`「擊退偏移」）。

#### Scenario: 貓頭鷹蓋在蜂鳥上
- **WHEN** 蜂鳥被貓頭鷹強化（`boost > 1`）
- **THEN** 蜂鳥外圍畫一圈暖色圓弧

### Requirement: 動物特徵繪製
形狀本體（＝碰撞剪影）畫完後，動物特徵 SHALL 由 `scripts/v4/animal_art.gd` 依資料的 `look` 疊上：
`back()` 畫在本體後面，`front()` 畫在本體上面，`flock()` 畫群體剪影，`pocket()` 在結算杯上畫洞口動物，
`facing()` 畫朝面向作用的動物（犀牛、河馬、老鷹）的方向記號。
有群居或成長加成的動物右上角顯示「+N」（N 為一撞實際多拿的聲勢，已乘 `HIT_SCALE`），地盤達成的左上角顯示「接+N」。
特徵只裝飾，MUST NOT 改變碰撞體；徽章下方的小標依 `eff` 或 `combo`、`pts` 產生，不比對 id。

#### Scenario: 特徵位置
- **WHEN** 畫各種形狀的動物
- **THEN** 圓釘與徽章在中心畫臉、長條桿在桿的一端畫頭、轉子在軸心、多邊形在重心、弧形板在弧的一端畫蛇頭
- **AND** 雁群在天空畫 V 字小鳥、沙丁魚群在海裡畫小魚

#### Scenario: 動物特徵不改碰撞體
- **WHEN** 刺蝟的尖刺畫到半徑外
- **THEN** 碰撞體仍是半徑 `r` 的圓，球只在圓周反彈

### Requirement: 貼圖動物
資料有 `sprite` 欄位的動物（麻雀、大象）SHALL 用 `art/<sprite>_<狀態>.png` 貼圖取代程序化的本體與特徵，跟著 `rot` 旋轉；
碰撞體、佔格與規則 MUST 仍由 `shape` 決定，與貼圖無關。圖寬為 0° 佔格框寬的倍數：大象 1.12、麻雀 1.65。
指定狀態沒有圖時退回 `idle`。

#### Scenario: 狀態切換
- **WHEN** 大象吸到小豬、或麻雀被撞
- **THEN** 大象在 0.42 秒內顯示 `fire`；麻雀在 0.24 秒內顯示 `hit` 並擠壓變形，平時每 1.15 秒張翅（`open`）0.28 秒

### Requirement: 啾啾眼
`animal_art.gd` SHALL 能用同一個 `look` 畫出緊閉的眼睛：呼叫端給 `ow` 時，`front()`、`flock()`、`pocket()` 把眼睛換成 `squint()` 畫的「> <」，尖端朝臉的中央，
墨色 `#17142b` 粗線、平塗；膚色太深、或眼睛可能畫到身體外面時，線條外圍墊一圈奶油色。側面只有一隻眼的動物（沙丁魚、電鰻）畫一個「>」。
MUST NOT 比對動物 id。盤面上沒畫眼睛的動物（雁群、蛤蜊、鯨魚）外觀不變。

貼圖動物的眼睛位置寫在資料欄位 `sprite_eyes`（膚色、半寬、各狀態的位置與蓋掉的半徑，以畫布寬為 1），由 `sprite()` 先用膚色平塗蓋掉原本的眼睛再畫，
並跟著貼圖一起旋轉、翻轉、壓扁；沒列出的狀態不蓋（麻雀的 `hit` 圖本來就是「> <」）。圖檔 MUST NOT 修改。

#### Scenario: 貼圖動物
- **WHEN** 大象轉 125° 時被撞
- **THEN** 「> <」畫在原本眼睛的位置、跟著轉 125°，看不到原本的眼睛

#### Scenario: 深色動物
- **WHEN** 啄木鳥、鼴鼠或企鵝閉眼
- **THEN** 墨線外有一圈奶油色，看得出是「> <」
