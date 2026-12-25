# Tasks

## 1. 狀態副作用

- [x] 1.1 `states.gd` 的基準重力改用 `G.BALL_GRAVITY`，把重力、質量的計算集中成「依目前狀態套用」的函式，`add`／`clear`／到期都走它；驗證：`verb_test` 新增檢查：掛上約 2.590、到期約 2.313、過企鵝消耗後約 2.313
- [x] 1.2 `_split` 與 `_star_burst` 繼承狀態後套用持續性副作用；驗證：`verb_test` 新增檢查：超重分身質量 0.945、到期 0.70，黏液分身速度沒有多乘 0.62
- [x] 1.3 逆風扇結束改用同一個函式恢復重力，吹起期間狀態變化不改重力；驗證：`hazard_test` 新增「濕透＋風扇」檢查

## 2. 回歸與文件

- [x] 2.1 `ball_type_test`（固定種子指紋不變）、`verb_test`、`hazard_test`、`stuck_test`、`catch_test` 全部通過；`sim5` 三流派各 3 關並回報修正前後分數
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
