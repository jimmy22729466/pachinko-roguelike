# Tasks

## 1. 目標與起手位置

- [x] 1.1 `crab_aim()` 只認終點站動物與河馬；驗證：`verb_test` 的 `crab_ignore_*`、`crab_aim_*`（含左右對調）
- [x] 1.2 起手位置與丟出方向同側；驗證：`crab_same_side` 四種目標、四種角度、左右兩側 ±8° 逐度掃過共 544 次；`crab_sweep` 確認掃描範圍包住真正的隨機角度
- [x] 1.3 起手放不下時改丟另一側或往上拋；驗證：`crab_setup_*` 先確認要擋的那側在每個丟出角度都放不下，`crab_free_*` 八種角度各五種擺法、每種逐度掃過，沒有卡進牆或別的動物，放手後離得開

## 2. 回歸與文件

- [x] 2.1 `verb_test`、`part_fix_test`、`catch_test`、`ball_type_test` 通過，`sim5` 三流派各 3 關有修正前後分數
- [x] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
