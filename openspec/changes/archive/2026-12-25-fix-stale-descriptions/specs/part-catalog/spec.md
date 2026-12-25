# Spec Delta

## MODIFIED Requirements

### Requirement: 零件數值表
`PARTS` SHALL 包含下列 39 種動物卡與場地石頭（w×h 為設計格；— 表示沒有該欄位）。

#### Scenario: 實體動物
- **WHEN** 讀取 `layer = 1`（實體）的動物
- **THEN** 數值如下（`bounce` 只決定彈性分級，見 `part-geometry`「彈性與固定推力分級」）

| id | 名稱 | 區域 | shape | w×h | r／bar_r | bounce | pts | combo | eff | 其他參數 | rarity | cost | dp |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| sparrow | 麻雀 | 空 | circle | 1×1 | r 19 | 0.72 | 4 | 1 | flock | flock_step 2 | common | 40 | 1 |
| parrot | 鸚鵡 | 空 | badge | 2×2 | r 40 | 0.7 | 5 | 1 | echo | — | rare | 150 | 2 |
| woodpecker | 啄木鳥 | 空 | badge | 1×1 | r 19 | 0.59 | 6 | 2 | kick | kick 430、peck 1、peck_r 2.5 | rare | 170 | 2 |
| hummingbird | 蜂鳥 | 空 | rotor | 3×1 | bar_r 19 | 0.56 | 7 | 2 | rotor | spin 1 | rare | 160 | 2 |
| peacock | 孔雀 | 空 | badge | 2×2 | r 40 | 0.59 | 3 | 1 | mult | relay_mul 1.25、relay_cap 2、tags bird | rare | 180 | 2 |
| bat | 蝙蝠 | 空 | poly | 2×2 | — | 0.98 | 7 | 2 | charge | seek true、kick 620 | rare | 140 | 2 |
| hedgehog | 刺蝟 | 陸 | circle | 1×1 | r 19 | 0.72 | 4 | 1 | thorn | thorn_n 3、thorn_bonus 30 | common | 40 | 1 |
| armadillo | 犰狳 | 陸 | circle | 1×1 | r 27 | 0.8 | 6 | 1 | score | herd_region land、herd_min 4、herd_combo 2、tags shell | common | 60 | 2 |
| turtle | 烏龜 | 陸 | rect | 3×1 | bar_r 13 | 0.7 | 4 | 1 | grow | grow_step 2、tags shell | common | 60 | 1 |
| rhino | 犀牛 | 陸 | poly | 2×2 | — | 0.9 | 5 | 1 | charge | kick 650、face_deg 135、cone 120 | common | 70 | 2 |
| snake | 蛇 | 陸 | arc | 2×2 | — | 0.94 | 8 | 2 | score | arc {r0: 0.52, r1: 1, deg: 150}、tags slide | rare | 150 | 2 |
| kangaroo | 袋鼠 | 陸 | rect | 2×1 | bar_r 14 | 0.54 | 10 | 1 | catch | aim up、hold 0.15、throw 900、spread 12 | rare | 190 | 2 |
| monkey | 猴子 | 陸 | badge | 2×2 | r 36 | 0.54 | 15 | 2 | catch | aim nearest、aim_region land、hold 0.25、throw 650 | epic | 260 | 2 |
| hamster | 倉鼠 | 陸 | rotor | 2×2 | bar_r 15 | 0.7 | 14 | 2 | wheel | blades 2、spin 1 | epic | 250 | 3 |
| lion | 獅子 | 陸 | badge | 2×2 | r 38 | 0.66 | 15 | 1 | roar | roar 2 | rare | 180 | 3 |
| elephant | 大象 | 陸 | poly | 3×2 | — | 0.88 | 10 | 2 | catch | aim facing、hold 0.22、throw 900、kick 900、face_deg 0、gives heavy | epic | 260 | 4 |
| giraffe | 長頸鹿 | 陸 | rect | 4×1 | bar_r 12 | 0.34 | 4 | 1 | guide | guide_pts 12、tags slide | rare | 180 | 2 |
| rabbit | 兔子 | 陸 | badge | 2×2 | r 40 | 0.72 | 10 | 1 | split | p 0.6 | epic | 260 | 3 |
| mole | 鼴鼠 | 陸 | badge | 2×2 | r 36 | 0.34 | 22 | 2 | portal | — | legend | 400 | 3 |
| urchin | 海膽 | 海 | circle | 1×1 | r 19 | 0.72 | 4 | 1 | flock | flock_step 2 | common | 40 | 1 |
| crab | 螃蟹 | 海 | rect | 2×1 | bar_r 19 | 0.54 | 16 | 1 | catch | aim side、hold 0.2、throw 600、spread 8 | epic | 270 | 2 |
| dolphin | 海豚 | 海 | badge | 2×2 | r 34 | 0.64 | 14 | 2 | leap | leap 780、gives wet | epic | 270 | 2 |
| hippo | 河馬 | 海 | poly | 3×2 | — | 0.44 | 14 | 1 | catch | aim facing、face_deg 0、hold 0.6、throw 750、throw_combo 3 | epic | 290 | 3 |
| croc | 鱷魚 | 陸／海 | rect | 3×1 | bar_r 16 | 0.62 | 18 | 1 | croc | aim random、hold 0.35、throw 850、throw_combo 2、ramp_mul 1.35、ramp_deg -15 | epic | 300 | 3 |
| frog | 青蛙 | 陸／海 | badge | 2×2 | r 34 | 0.88 | 10 | 1 | hop | hop_pts 15、hop_cells 2、hop_max 3、face_deg 0 | rare | 190 | 2 |
| hermit | 寄居蟹 | 陸／海 | badge | 2×2 | r 34 | 0.5 | 12 | 1 | shell | shell_pts 20、shell_bare 10、shell_r 3 | rare | 240 | 3 |
| kingfisher | 翠鳥 | 空／海 | badge | 2×2 | r 32 | 0.6 | 14 | 2 | dive | dive 900、launch 850、dive_combo 2、gives wet | rare | 200 | 4 |
| otter | 水獺 | 陸／海 | rect | 2×1 | bar_r 14 | 0.55 | 12 | 1 | coin | coin_hit 2、coin_sea 3、coin_cap 12 | rare | 210 | 2 |
| duck | 鴨子 | 空／陸／海 | badge | 2×2 | r 34 | 0.7 | 12 | 2 | carry | aim auto、hold 0.9、throw 520、keep_mul 0.3、throw_combo 2 | legend | 440 | 3 |

#### Scenario: 光環與穿過型動物
- **WHEN** 讀取 `layer = 0`（穿過，非終點站）或 `layer = 2`（光環）的動物
- **THEN** 數值如下（`pts`、`bounce` 都是 0，不碰撞）

| id | 名稱 | 區域 | 本體 | w×h | combo | eff | 參數 | rarity | cost | dp |
|---|---|---|---|---|---|---|---|---|---|---|
| eagle | 老鷹 | 空 | 光環 | 3×3 | 0 | catch | r 72 px、aim facing、face_deg 180、hold 0.3、throw 800 | rare | 200 | 2 |
| owl | 貓頭鷹 | 空 | 光環 | 3×3 | 0 | focus | p 1.8 | rare | 220 | 3 |
| geese | 雁群 | 空 | 穿過 | 3×1 | 2 | accel | tags slide | common | 90 | 1 |
| snail | 蝸牛 | 陸 | 穿過 | 3×1 | 0 | decel | gives slime | common | 90 | 1 |
| sardine | 沙丁魚群 | 海 | 穿過 | 2×1 | 1 | boost | relay_mul 1.12、gives fishy＋wet | rare | 170 | 2 |
| penguin | 企鵝 | 海 | 穿過 | 3×1 | 1 | slide | slide_min 180、tags slide、ice true | rare | 150 | 2 |

#### Scenario: 終點站動物
- **WHEN** 讀取 `shape = "zone"` 的動物
- **THEN** 數值如下（都在海區、穿過型，`combo` 0）

| id | 名稱 | w×h | pts | pocket_mult | eff | 其他參數 | rarity | cost | dp |
|---|---|---|---|---|---|---|---|---|---|
| clam | 蛤蜊 | 2×1 | 90 | 1 | pocket | reentry 1、spit same | common | 60 | 1 |
| starfish | 海星 | 2×1 | 110 | 1 | pocket_copy | — | epic | 300 | 3 |
| eel | 電鰻 | 2×1 | 140 | 1.5 | pocket_chain | gives volt、reentry 1、spit land | rare | 180 | 3 |
| whale | 鯨魚 | 3×1 | 260 | 2.5 | pocket | gives wet、reentry 2、spit sky | legend | 420 | 3 |

#### Scenario: 分身上限的說明
- **WHEN** 查看兔子或海星的說明
- **THEN** 說明寫的上限是「援軍最多 2 層、場上最多 6 隻」，與 `ball-lifecycle` 的一般分裂限制相同
