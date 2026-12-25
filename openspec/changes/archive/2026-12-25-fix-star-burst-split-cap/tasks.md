# Tasks

## 1. 分裂上限

- [x] 1.1 `_settle()` 的海星條件改為一律要求 `splits < 2`；驗證：`verb_test` 新增檢查：`splits` 0／1／2 各帶 2 層進海星，分別生成 3／3／0 隻，場上任何球的 `splits` 都不超過 2

## 2. 回歸與文件

- [x] 2.1 `verb_test`、`catch_test`、`ball_type_test` 通過
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
