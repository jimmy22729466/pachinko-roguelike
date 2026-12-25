# Tasks

## 1. 清場

- [x] 1.1 `clear_all()` 先把每顆球標成已結算再釋放，讓已排程的延後行為（分裂、接住、傳送）全部放棄；`start_run()` 呼叫它；驗證：`verb_test` 新增檢查：場上 3 顆球（其中一顆剛排程分裂）時切換，下一幀場上 0 顆、`hype_pool` 與 `level_score` 為 0
- [x] 1.2 確認第一次開局（還沒有任何球）與結果畫面重開不受影響；驗證：`ui_ux_test`、`ui_fix_test` 通過

## 2. 回歸與文件

- [x] 2.1 `verb_test`、`consume_test`、`dispatch_test` 通過
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
