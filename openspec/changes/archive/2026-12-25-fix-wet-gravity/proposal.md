# Proposal

## Why

濕透的設計是「略重」，但狀態用的基準重力 1.10 沒有乘上 `BALL_SPEED²`，正常值約 2.313。小豬一濕透重力就掉到約一半，到期或被企鵝消耗後也不會恢復，之後整顆球的軌跡都偏掉。

## What Changes

- 濕透期間重力改為正常值 × 1.12（約 2.590），比一般球略重
- 濕透到期或被消耗時恢復正常重力；超重被移除時同樣恢復質量
- 分身與海星援軍繼承濕透、超重時，重力與質量跟著生效
- 逆風扇結束時恢復成當下狀態應有的重力，不再蓋掉濕透

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `ball-states`: 濕透的重力數值與還原時機、繼承狀態時的物理副作用

## Impact

`scripts/v4/states.gd`、`scripts/v4/ball_mgr.gd`（逆風扇、分裂、海星援軍）、`tests/verb_test.gd`。會影響平衡：濕透的小豬會比現在落得快，需跑 `sim5`。
