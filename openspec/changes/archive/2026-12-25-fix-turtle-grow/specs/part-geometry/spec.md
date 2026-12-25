# Spec Delta

## MODIFIED Requirements

### Requirement: 桿子加長
`board.grow_bar(idx, add_cells)` SHALL 把 `rect` 零件沿桿子方向加長 `add_cells` 級，最多 `BAR_GROW_MAX = 2` 級，已滿級時回傳 false。
長度倍率為 `len_mul = (資料長邊格數 + 級數) / 資料長邊格數`，跟旋轉角度無關；中心線半長為 `bar_half × len_mul`，碰撞膠囊與繪製 MUST 用同一個 `len_mul`。
目前只有烏龜吃鐵屑會用（見 `part-catalog`「鐵屑」）。

- `grow_bar` 可在物理回呼中呼叫：`len_mul` 立即更新，碰撞體 MUST 延後（`call_deferred`）更換；延後期間零件被移除就放棄，被搬走就照當時的角度更換。
- 搬動、旋轉、獅吼換位與歸位後 `len_mul` MUST 保留，再加長時從目前的級數往上加，不可縮短。重新放置與換關重建盤面時恢復原長。
- 多出來的長度不佔格：加長 MUST NOT 改變零件的 `cw`、`ch` 與佔格表，也不檢查越界或重疊。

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

註：加長後的桿子可能伸進旁邊的格子、別的零件或牆，屬已知行為。
