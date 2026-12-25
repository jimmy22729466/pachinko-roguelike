# Tasks

## 1. 張數計算

- [x] 1.1 `_deck_counts()` 略過已不在機台上的零件；驗證：`sell_test` 新增檢查：擺下再收回兩次後總張數與各夥伴張數不變、送走清單沒有多出的牌；`relic_test` 新增檢查：小籠子在 8 張時收回手牌後仍生效

## 2. 回歸與文件

- [x] 2.1 `sell_test`、`relic_test`（只剩既有的 `chair_cap`）、`consume_test`、`dispatch_test`、`deck_test` 通過
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
