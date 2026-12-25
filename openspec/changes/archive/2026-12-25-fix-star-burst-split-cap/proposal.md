# Proposal

## Why

防爆上限規定分裂最多 2 層，但帶合體層數的小豬進海星時會跳過這個檢查，可以生出第 3 層以上的分身。

## What Changes

- 第 2 層分身進海星時一律不生援軍，不論有沒有合體層數

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `ball-scoring`: 海星援軍的生成條件
- `part-catalog`: 海星援軍的生成條件

## Impact

`scripts/v4/ball_mgr.gd`（`_settle`）、`tests/verb_test.gd`。
