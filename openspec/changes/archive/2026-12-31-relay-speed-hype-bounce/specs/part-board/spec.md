# Spec Delta

## MODIFIED Requirements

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
