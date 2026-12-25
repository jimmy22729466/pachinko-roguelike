# Tasks

## 1. 結霜

- [x] 1.1 把結霜加倍從鐵樁區塊移到 `_on_body` 計算 `gain` 的共用段，讓浮字與 `raw` 用同一個數字；驗證：`verb_test` 新增檢查：撞動物 +48 後 +24、撞鐵樁也只加倍一次、撞園方設施不消耗

## 2. 回歸與文件

- [x] 2.1 `ball_type_test`（指紋不變）、`verb_test`、`hazard_test` 通過；`sim5` 三流派各 3 關並回報分數
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
