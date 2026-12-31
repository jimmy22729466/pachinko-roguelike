# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: 零件物理本體
只有實體零件 SHALL 生成物理本體（`has_collider` 為 circle／badge／rect／poly／arc／rotor）。
所有零件本體 `collision_layer = 2`、`collision_mask = 0`，並以 meta `pi` 記錄零件 idx；摩擦力固定（靜態 0.04、rotor 0.06）。
等效彈性 MUST 由資料 `bounce` 的分級與小豬聲勢級換算，不直接使用資料值（見「彈性與固定推力分級」）。

#### Scenario: 中層零件生成碰撞體
- **WHEN** 在盤面放下一頭犀牛（poly，`bounce 0.9`）
- **THEN** 生成一個 StaticBody2D，掛一個由 `poly_points` 產生的凸多邊形，第 3 級小豬撞上時等效彈性約 0.982

### Requirement: 機械零件運動
`rotor` 本體 SHALL 以 `rot` 為初始角度，每物理幀 `rotation += ROTOR_OMEGA (2.0 rad/s) × spin × delta`；
資料有 `swing_amp` 時改為 `rotation = rot + swing_amp · sin(t · swing_speed)`（`t` 為遊戲時間秒數，隨接力速率與頓幀一起變快變慢，`swing_speed` 預設 2.4）。
`spin` 取自盤面零件的 `p.spin = 資料 spin（預設 1）×（(cx + cy) 為偶數 ? +1 : −1）`。

#### Scenario: 相鄰的蜂鳥
- **WHEN** 兩隻蜂鳥分別放在 `(cx + cy)` 為偶數與奇數的位置
- **THEN** 兩隻以相反方向旋轉

註：目前沒有動物使用 `swing_amp`。
