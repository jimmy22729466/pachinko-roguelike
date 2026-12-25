# Proposal

## Why

附近鐵樁碎裂時，刺蝟會顯示升級成鋼刺（撞碎鐵樁的獎勵 ×3），但小豬拿到的仍是原本的 30。升級值寫在盤面的刺蝟身上，計算時卻讀資料表，所以只有動畫沒有效果。

## What Changes

- 小豬觸發鋼刺刺蝟時，撞碎鐵樁的獎勵為 90（原本 30）
- 鋼刺只升級一次，附近再碎幾根鐵樁都不再往上乘
- 鋼刺與鐵屑升級是同一種強化，不疊乘

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `part-catalog`: 鋼刺刺蝟的實際獎勵與上限

## Impact

`scripts/v4/ball_mgr.gd`（`_on_stone_break`、`_part_effect`、鐵屑升級）、`tests/verb_test.gd`。會影響平衡：群獸流拆樁變強，需跑 `sim5`。
