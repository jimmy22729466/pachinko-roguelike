# Proposal

## Why

烏龜吃鐵屑加長的量是用旋轉後的框寬算的：平擺滿級 154 px，直擺卻變成 218 px。
加長後搬動會把級數歸零、長度不變，再吃一次鐵屑反而縮短。
加長時還會在物理回呼裡直接重建碰撞體，噴「Can't change this state while flushing queries」錯誤；`cw` 也被改掉，跟佔格表不同步。

## What Changes

- 任何角度加長的量都一樣，滿級全長 154 px（以平擺現值為準）
- 搬動、旋轉、獅吼換位與歸位後長度保留，再吃只會變長或維持上限
- 碰撞體改成延後更換，不再噴錯
- 加長不再改動 `cw`

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `part-geometry`: 桿子加長的公式、保留規則與更換時機
- `part-catalog`: 烏龜吃鐵屑的加長量

## Impact

`scripts/v4/board.gd`（`grow_bar`、新增 `_refit_bar`）、`scripts/v4/ball_mgr.gd`（`_tag_effects` 的烏龜段）、`tests/verb_test.gd`。
直擺與斜擺的烏龜滿級會比以前短（218、160 → 154 px）。
