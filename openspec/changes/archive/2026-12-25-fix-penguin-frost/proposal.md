# Proposal

## Why

濕透的小豬穿過企鵝會結霜，設計是「下一次撞擊聲勢雙倍」。但判斷寫在鐵樁專用的程式區塊裡，撞到動物時既不加倍、也不消耗，效果幾乎感覺不到。

## What Changes

- 結霜後的下一次有效撞擊，不論撞動物或鐵樁，碰撞聲勢都 ×2，用掉即消失

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `part-catalog`: 結霜的適用對象

## Impact

`scripts/v4/ball_mgr.gd`（`_on_body`）、`tests/verb_test.gd`。會影響平衡：企鵝＋濕透的組合變強，需跑 `sim5`。
