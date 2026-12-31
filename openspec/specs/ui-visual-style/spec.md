# ui-visual-style Specification

## Purpose
描述所有畫面共用的美術規則：色票、墨線、陰影、按鈕、hover、游標、字型與截圖驗證。
實作位置：`scripts/v4/comic.gd`（色票與繪圖工具）、`scripts/v4/game.gd`（`_btn`、`_btn_at`、游標、`_fit_fs`、`_wrap_ci`）、`tests/make_font.py`。

## Requirements

### Requirement: 程序化繪製與貼圖例外
所有畫面 SHALL 以 `_draw()` 繪製，不使用圖片素材，例外只有 `art/` 內的大象、麻雀與基本小豬「圓仔」貼圖。

#### Scenario: 圓仔貼圖不存在
- **WHEN** 找不到圓仔圖檔
- **THEN** 改畫程序化的小豬

### Requirement: 平塗與墨線
系統 SHALL 使用平塗色塊、粗墨線 `#17142b` 與單層硬陰影，MUST NOT 使用漸層或柔光。黑字不加外框。

#### Scenario: 半透明圓角陰影
- **WHEN** 畫半透明的圓角陰影或罩色
- **THEN** 以單一多邊形填色，圓角處不出現疊色深點

### Requirement: 動物影子
動物的影子 SHALL 是跟本體同一個外輪廓（含刺、耳朵、翅膀、尾巴；手繪圖用同一張圖染黑）的單色硬邊影子，只往右下位移一段固定距離。
旋轉、翻面、呼吸壓扁時影子跟本體用同一組變換，位移方向 MUST NOT 跟著旋轉；跳起來時影子留在地面。
同一群動物 MUST 先畫完全部影子再畫本體。適用手牌台、盤面實體動物與鐵樁、拖曳預覽、動物園；
半透明的場地牌與洞口台、園方設施、補給站與名冊的小圖示不在此限。

#### Scenario: 兩隻動物重疊
- **WHEN** 手牌台或動物園的兩隻動物走到重疊，或盤面上兩隻動物貼在一起
- **THEN** 影子只落在背景上，不會蓋到任何一隻動物身上

#### Scenario: 點數不足的手牌
- **WHEN** 手牌派遣點不足
- **THEN** 灰罩沿著本體輪廓蓋上，不露出圓形的灰塊

#### Scenario: 手牌台的標籤
- **WHEN** 動物走到別隻的標籤上方
- **THEN** 名稱標籤畫在所有動物本體之上

### Requirement: 共用色票
顏色 SHALL 取自 `comic.gd`：墨 `INK #17142b`、奶油 `CREAM #f6f4fb`、紙 `PAPER #e9e6f4`、黃 `YEL #ffd23f`、機台洋紅 `RED #d81b70`、
丹寧藍 `BLUE #3f5a7d`、冷光青 `SKY #5fe3e8`、紫 `VIOLET #7b4bd8`、橘 `ORANGE #ff8a3d`、草綠 `GRASS #4ecb9a`、銀 `SILVER #c9cede`、
深紫 `DEEP #241d44`、玫瑰 `ROSE #ff5c9b`。園方設施與魔王警示用 `C_BOSS_RED #e8273a`。

#### Scenario: 魔王警示
- **WHEN** 畫園方設施、封鎖線或魔王橫幅的警示色
- **THEN** 使用 `#e8273a`，與機台洋紅區分

### Requirement: 冷光青代表可互動
按鈕可按時 SHALL 以冷光青 `#5fe3e8` 作為主要按鈕底色，停用時用灰紫 `#8f86ad`。

#### Scenario: 發射鈕停用
- **WHEN** 小豬飛行中
- **THEN** 發射鈕為灰紫且沒有 hover 回饋

### Requirement: 共用按鈕與 hover
按鈕 SHALL 由 `_btn()` 繪製，並在 `_btn_at()` 回傳 id；停用的按鈕回傳空字串。hover 時按鈕上浮 3 px、外框由 5 加粗到 6.5。
補給站、戰利品與送走清單的卡片 hover 時也 SHALL 加粗外框。

#### Scenario: 指標停在按鈕
- **WHEN** 指標停在可按的按鈕上
- **THEN** 按鈕上浮並加粗外框，游標變成手指

#### Scenario: 封面派系卡
- **WHEN** 指標停在封面的派系卡或名冊按鈕
- **THEN** 游標變成手指，卡片外觀不變

### Requirement: 滑鼠游標
系統 SHALL 依指標下的物件切換游標：可按的東西為手指；擺盤時可拖曳的夥伴、買得起派遣點的手牌與拉把為拖曳；
鐵樁與園方設施為禁止；其他為箭頭。

#### Scenario: 指向鐵樁
- **WHEN** `build` 狀態指標停在鐵樁上
- **THEN** 游標為禁止符號

### Requirement: 小豬配色
小豬身體 SHALL 一律為粉紅，不同種類以配件與特效區分。

#### Scenario: 特訓小豬
- **WHEN** 畫任一種特訓小豬
- **THEN** 身體仍為粉紅，配件不同

### Requirement: 文字不溢出
會變長的文字 SHALL 以縮字（`_fit_fs`）或換行（`_wrap_ci`、`_tidy_lines`）留在框內；文字裡的 `\n` 一律視為換段。名冊夥伴卡不縮字，改讓卡片變高。介面使用繁體中文，英文只用於遊戲名、ROGUELIKE、BOSS STAGE 與漫畫音效字。

#### Scenario: 手牌名稱太長
- **WHEN** 夥伴名稱超過手牌寬度
- **THEN** 字級由 11 逐級縮到最小 7

### Requirement: 字型子集
介面字型 SHALL 為 `assets/ui_font.otf`，由 `tests/make_font.py` 掃描 `scripts/` 內所有 `.gd` 的用字產生。程式新增漢字後 MUST 重新產生字型。

#### Scenario: 新增文案用字
- **WHEN** `.gd` 出現子集裡沒有的漢字
- **THEN** 執行 `python tests/make_font.py` 後以 `font_check` 確認沒有缺字

### Requirement: 截圖驗證
畫面改動 SHALL 以截圖場景輸出到 `shots/` 並實際看圖，檢查重疊、溢出、缺字與對比。截圖場景需要顯示器，MUST NOT 加 `--headless`。

#### Scenario: 改動補給站畫面
- **WHEN** 補給站版面有改動
- **THEN** 執行 `shop_shot` 與 `relic_shot` 並檢查輸出圖片
