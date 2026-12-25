# Tasks

## 1. 逐顆更新

- [x] 1.1 `_physics_process()` 改走步開始時的快照（由後往前，跳過失效與 `settled` 的球）；驗證：`verb_test` 新增獨立函式，用 `hn`、`nh`、`nnh`、`nnnh`、`fnh`、`fnnh` 六種順序各跑一步，被含住與遠處的小豬都剛好更新一次、吸走的數量正確、輸出沒有 `SCRIPT ERROR`；修正前 `nh`、`nnh`、`nnnh`、`fnh`、`fnnh` 要失敗
- [x] 1.2 確認退回拉把、出界與海星援軍在更新途中增減小豬時仍正確；驗證：`verb_test` 既有的 `plunger_*` 與 `sea_star_burst` 通過

## 2. 吸走即離場

- [x] 2.1 `_hippo_furnace()` 移除小豬前先標 `settled`；驗證：`verb_test` 新增檢查：排程分裂後同一步被吸走，下一幀場上只有 1 顆；合併後聲勢、層數與超重狀態跟修正前相同，修正前分身檢查要失敗

## 3. 回歸與文件

- [x] 3.1 `verb_test`、`catch_test`、`stuck_test`、`move_test` 通過，`ball_type_test` 通過且指紋與修正前相同
- [x] 3.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致（README 由主 session 撰寫）

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
