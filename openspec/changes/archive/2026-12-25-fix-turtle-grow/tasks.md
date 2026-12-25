# Tasks

## 1. 加長

- [x] 1.1 `grow_bar()` 依資料長邊計算、不改 `cw`；驗證：`verb_test` 的 `turtle_len_*`（0／45／90／135° 都是 122 → 154 px，碰撞體等於畫面長度，佔格表同步）
- [x] 1.2 搬動、旋轉、獅吼換位與歸位後保留長度，換關恢復原長；驗證：`turtle_keep_*`、`turtle_len_reset`
- [x] 1.3 碰撞體延後更換，處理期間被移除或搬走；驗證：`turtle_late_*`，以及真的撞擊加長的 `turtle_flush_*` 沒有錯誤

## 2. 回歸與文件

- [x] 2.1 `verb_test`、`part_fix_test`、`ball_type_test`、`place_rule_test`、`move_test` 通過，`sim5` 三流派各 3 關有修正前後分數
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
