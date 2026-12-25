# Spec Delta

## MODIFIED Requirements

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
