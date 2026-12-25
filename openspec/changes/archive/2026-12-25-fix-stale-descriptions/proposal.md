# Proposal

## Why

部分說明文字與實際效果不符，玩家會依錯誤資訊擺盤或買道具。最明顯的是孔雀與沙丁魚群顯示「聲勢 ×1.18／×1.10」，實際是 ×接力 1.25／1.12；旋轉椅仍宣稱放寬一個已經不存在的 ×2.2 上限。

## What Changes

- 介面：孔雀、沙丁魚群改顯示「×接力」與真正的數值；電擊柵欄標明每次撞到都觸發；封面的洗牌說明改成「抽完才洗」
- 動物說明：老鷹、蝸牛、翠鳥、水獺、海星、烏龜、孔雀改成與實際行為一致
- 老鷹資料上從未生效的接力 +1 移除
- 倍率珠拿掉「上限 ×2.2」
- 旋轉椅拿掉沒有作用的倍率上限加成，效果只剩起始倍率 +0.3；價格不變
- 除了以上兩個本來就沒作用的欄位，不改任何玩法數值

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `ui-build-controls`: 手牌短效果字與效果摘要
- `ui-select-screen`: 封面的牌庫說明
- `part-catalog`: 老鷹的接力欄位
- `relic-system`: 旋轉椅的資料與倍率上限

## Impact

`scripts/v4/part_db.gd`、`ball_db.gd`、`relic_db.gd`、`game.gd`、`tests/relic_test.gd`、`assets/ui_font.otf`（若有新字）。
