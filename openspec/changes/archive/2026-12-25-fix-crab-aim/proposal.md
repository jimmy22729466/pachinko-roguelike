# Proposal

## Why

螃蟹應該把小豬橫丟向最近的終點站或河馬，但目前只看「是不是下層零件」，沙丁魚群和企鵝也被當成洞口。
另外起手位置用的是隨機左右、丟出方向卻是朝目標，約一半的時候小豬從另一側出發，撞到螃蟹自己彈回來。

## What Changes

- 只瞄準終點站動物與河馬；都沒有才隨機往左或右
- 起手位置跟丟出方向同一側
- 起手位置放不下小豬（牆、別的零件）時改丟另一側，兩側都不行就往上拋，不再卡進牆或別的動物

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `part-catalog`: 螃蟹接住小豬後的目標、起手位置與退路

## Impact

`scripts/v4/ball_mgr.gd`（`crab_aim`、新增 `_crab_throw`、`_catch_late` 的螃蟹段）、`scripts/v4/board.gd`（新增 `spot_free`）、`tests/verb_test.gd`。
其他接住型動物不受影響。
