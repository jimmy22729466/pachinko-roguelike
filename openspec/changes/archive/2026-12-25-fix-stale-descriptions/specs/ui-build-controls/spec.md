# Spec Delta

## MODIFIED Requirements

### Requirement: 手牌列
擺盤可見時系統 SHALL 在 `HAND_Y = 1150` 畫霧白底手牌列，面板為 `_hand_panel()` = `Rect2(32, 1130, 656, 100)`。
標題列寫「手牌 N　派遣點 a/b　（擺上機台扣點・拖回手牌退點・其餘發射時進棄牌區）」，
其中 `a` 為 `place_left`、`b` 為 `place_cap()`，MUST NOT 寫死數字；`a` 為 0 時整行轉桃紅。
每張卡寬 `clamp((640 - (n-1)×4) / n, 40, 112)`、高 `TILE_H = 74`，間距 4，水平置中於 `x = 40..680`。

#### Scenario: 卡片內容
- **WHEN** 手牌未放上機台
- **THEN** 卡片為霧白底、頂部 6 px 色條為該夥伴主要區域的顏色（`DB.region_color(id)`），中央畫夥伴圖示，左上角是黃色圓形派遣點徽章（`DB.dp(id)`）
- **AND** 下方一行夥伴名（字級從 11 逐級縮到 7 以塞進卡寬）、再下一行桃紅短效果字：一般「+pts」、有 `relay_mul` 的夥伴「接力×N」（穿過型前面加「過」）、其他 `mult`／`boost`「×mult_step」、場「tag」、彈射「彈＋tag」、接住再丟「接+pts」

#### Scenario: 已放上機台的卡
- **WHEN** `hand[i].placed == true`
- **THEN** 卡片底色轉灰 `#d9d4e8`，中央蓋一個斜 -0.18 rad 的桃紅「已放」章，不畫圖示、文字與派遣點徽章

#### Scenario: 派遣點不夠的卡
- **WHEN** 某張未放置的卡耗費大於 `place_left`
- **THEN** 卡片蓋一層半透明灰、斜貼「點數不足」，派遣點徽章由黃轉銀灰
- **AND** 按下這張卡不會拿起，訊息膠囊提示「派遣點不夠：○○ 要 N 點，只剩 M」

### Requirement: 效果摘要資料驅動
說明視窗的效果摘要 SHALL 由 `_effect_summary(d)` 依資料欄位（`dp`、`pts`、`combo`、`herd_min`、`eff` 與各效果參數）組成，以「・」串接，
有派遣點耗費時開頭寫「派遣 N 點」；沒有任何效果時寫「無效果」。使用既有 `eff` 的新夥伴 MUST NOT 需要修改說明視窗的程式碼。
摘要、手牌短效果字與盤面小標顯示的倍率種類與數值 MUST 與實際生效的欄位相同。

#### Scenario: 一般碰撞夥伴
- **WHEN** 夥伴沒有特殊效果但有彈性
- **THEN** 摘要寫實際彈回高度「彈回 N%」（`board.bounce_height`），不是資料裡的 `bounce` 原值

#### Scenario: 園方設施
- **WHEN** 顯示園方設施說明
- **THEN** 摘要改由 `_hazard_summary(d)` 產生，寫減益內容、「耐久 N・拆掉 +A 聲勢 +B 代幣」或「拆不掉」；一般設施寫「每隻小豬一次」，`every_hit` 的設施寫「每次撞到都觸發」

#### Scenario: ×接力夥伴
- **WHEN** 顯示孔雀（`relay_mul 1.25`）或沙丁魚群（`relay_mul 1.12`）的說明
- **THEN** 摘要分別寫出「×接力 1.25」與「×接力 1.12」，不寫成聲勢倍率
