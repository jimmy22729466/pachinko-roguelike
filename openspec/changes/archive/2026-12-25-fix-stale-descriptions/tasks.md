# Tasks

## 1. 介面文字

- [x] 1.1 `_badge_label`、手牌短效果字、`_effect_summary` 有 `relay_mul` 時顯示 ×接力與該值；驗證：`ui_ux_test` 新增檢查：孔雀 1.25、沙丁魚群 1.12，摘要不含「聲勢 ×」
- [x] 1.2 `_hazard_summary` 依 `every_hit` 顯示觸發次數；封面便條改寫洗牌規則；驗證：`ui_ux_test` 新增柵欄摘要檢查，封面截圖沒有溢出

## 2. 動物、球種與道具說明

- [x] 2.1 `part_db.gd` 逐隻對照程式改寫 `desc`：老鷹（不加接力，`combo` 改 0）、蝸牛（速度剩約 38%）、翠鳥（海區撞到直接往上射，不接住）、水獺（每隻小豬對每隻水獺一次）、海星（援軍往上噴出）、烏龜（改寫實際可加長的格數）、孔雀（每隻小豬合計 2 次）；驗證：逐條附上對應的程式行號，`part_fix_test`、`verb_test` 通過
- [x] 2.2 倍率珠說明刪除上限；旋轉椅刪除 `mult_cap` 並改寫說明；`relic_test` 的 `chair_cap`、`mult_cap_holds` 改成檢查新行為；驗證：`relic_test` 0 失敗

## 3. 字型、回歸與文件

- [x] 3.1 有新字時重跑 `python tests/make_font.py`；驗證：`font_check` 與說明視窗、封面截圖沒有缺字
- [x] 3.2 `ball_type_test`（指紋不變）、`ui_ux_test`、`ui_fix_test` 通過；`AGENTS.md` 的已知失敗清單移除 `chair_cap`
- [x] 3.3 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
