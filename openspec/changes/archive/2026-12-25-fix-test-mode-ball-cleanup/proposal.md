# Proposal

## Why

飛行中按 F2 會重開一局，但場上的小豬沒有清掉。它們會留在新的一局裡繼續飛，落地時的聲勢也可能混進新局的第一投。

## What Changes

- 開新局時移除場上所有小豬，舊球不再結算、計分或分裂

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `ui-screen-flow`: F2 開關時清場

## Impact

`scripts/v4/game.gd`（`start_run`）、`scripts/v4/ball_mgr.gd`（`clear_all`，目前沒有任何地方呼叫）、`tests/verb_test.gd`。所有會呼叫 `start_run` 的入口都受惠。
