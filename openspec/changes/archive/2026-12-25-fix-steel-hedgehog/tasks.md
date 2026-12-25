# Tasks

## 1. 鋼刺

- [x] 1.1 `_on_stone_break` 只在還不是鋼刺時升級並播回饋；驗證：`verb_test` 新增檢查：連碎兩根後 `thorn_bonus` 仍為 90
- [x] 1.2 `_part_effect` 的 `thorn` 優先讀盤面零件的值；鐵屑升級遇到鋼刺刺蝟時只加刺、不乘 3；驗證：`verb_test` 新增檢查：普通 30、鋼刺 90、普通＋鐵屑 90、鋼刺＋鐵屑 90

## 2. 回歸與文件

- [x] 2.1 `verb_test`、`hazard_test`、`catch_test` 通過；`sim5` 三流派各 3 關並回報分數
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
