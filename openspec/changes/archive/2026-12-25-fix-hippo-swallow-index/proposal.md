# Proposal

## Why

河馬含住小豬時會吸走附近的其他小豬，但這發生在逐顆更新小豬的迴圈裡，會讓迴圈的索引錯位。實測結果：吸走 1 隻時，含在嘴裡的小豬同一步被更新兩次；一次吸走 2 隻以上時出現 `Out of bounds` 錯誤，其餘小豬那一步完全沒更新。

被吸走的小豬也沒有標成已結算。牠若剛好排程了分裂，被吸走後仍會生出一隻分身。

## What Changes

- 河馬吸走任意數量的小豬時，場上每隻小豬每個物理步都剛好更新一次，不再出錯
- 被吸走的小豬立即視為離場，已排程的分裂、接住、傳送等效果全部放棄
- 吸球的範圍、聲勢合併、合體層數、狀態與發酵倍率都不變

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `ball-lifecycle`: 新增「每步只更新一次」與「被河馬吸走即離場」兩條規則

## Impact

`scripts/v4/ball_mgr.gd`（`_physics_process`、`_hippo_furnace`）、`tests/verb_test.gd`。
