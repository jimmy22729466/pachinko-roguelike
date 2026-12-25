# Proposal

## Why

鼴鼠在碎掉的鐵樁原位挖出的臨時洞口從來不清除。換關甚至重開一局後，小豬仍會從上一關的位置冒出來；而且上限 3 個用完之後，之後的關卡再也挖不出新洞。

## What Changes

- 每關開始時清空臨時洞口，上限改為每關 3 個

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `part-catalog`: 臨時洞口的有效範圍

## Impact

`scripts/v4/game.gd`（`_start_level`）、`scripts/v4/ball_mgr.gd`、`tests/verb_test.gd`。
