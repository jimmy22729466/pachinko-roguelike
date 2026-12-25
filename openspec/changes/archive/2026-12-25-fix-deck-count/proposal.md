# Proposal

## Why

把剛擺的夥伴收回手牌後，計算牌組張數時同一張會被算兩次。「拆下來的小籠子」（牌組 8 張以下）會因此失效；補給站的送走清單也會多出不存在的牌，送走它會白付手續費。

## What Changes

- 牌組張數只計算還在機台上的夥伴

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `part-deck`: 牌組張數的定義

## Impact

`scripts/v4/game.gd`（`_deck_counts`）、`tests/sell_test.gd`、`tests/relic_test.gd`。
