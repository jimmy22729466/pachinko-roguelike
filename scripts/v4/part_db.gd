extends RefCounted

# =====================================================================
# 零件（動物）資料庫（資料驅動，新增動物只要在這裡加一筆）
#
# 區域 region：盤面依列分成 空 sky／陸 land／海 sea（分界見 geom.gd 的 REGION_*），
#   動物的佔格必須完全落在自己的區域裡；any＝場地石頭，哪裡都行。
#
# 本體 layer（跟區域無關，同一格可以疊不同 layer）：
#   L_TOP   ＝光環：不碰撞，磁力／聚光燈強化與它重疊的實體
#   L_MID   ＝實體：唯一會跟彈珠碰撞的本體
#   L_BOTTOM＝穿過：彈珠穿過時給加速／倍率，或是結算洞口
#
# 每一筆動物描述：
#   shape  形狀（＝碰撞剪影） circle｜rect｜poly｜arc｜badge｜field｜zone｜rotor
#   w,h    尺寸（設計格）    r 半徑｜bar_r 桿厚｜poly 輪廓點｜arc 圓弧參數
#   eff    行為             score｜kick｜rotor｜swing｜wheel｜mult｜split｜portal｜leap
#                           magnet｜focus｜accel｜decel｜boost｜pocket｜pocket_copy｜pocket_chain
#                           （v4.45～）catch 接住再丟｜echo 模仿｜flock 群居｜thorn 帶刺｜grow 成長｜
#                           charge 衝撞｜guide 導引｜slide 滑行｜roar 吼叫；各動詞的參數見 ball_mgr.gd
#                           （v4.70 跨區）croc 鱷魚咬甩／浮水斜坡｜hop 青蛙換位｜shell 寄居蟹換殼｜
#                           dive 翠鳥俯衝／上彈｜coin 水獺生代幣｜carry 鴨子載運
#   regions 可放區域清單（v4.70）：填了就是多區域動物，例如 ["land","sea"]；region 仍要填主要區域
#   lore   故事（圖鑑顯示的加入理由，照 STORY.md 第 6 節）
#   look   外觀特徵         眼睛、嘴喙、耳朵、刺、殼…（由 animal_art.gd 繪製）
#   wild   場地物件         不是卡片：不進商店、圖鑑、牌庫
#   dp     派遣點耗費（v4.53）擺上機台要花的派遣點；沒填就依稀有度：common 1／rare 2／epic、legend 3。
#          注意 cost 是補給站價格，兩個欄位不要混用
# 形狀→碰撞體與外框都交給 PartGeom 算，外觀交給 AnimalArt，所以加一筆資料就能多一種動物。
# =====================================================================

const L_BOTTOM := 0
const L_MID := 1
const L_TOP := 2
const G = preload("res://scripts/v4/geom.gd")

# 本體種類的名稱（懸浮說明用）
const LAYER_NAME := ["穿過", "實體", "光環"]

# 空／陸／海三區：名稱、簡稱、顏色（平塗用）
const REGIONS := {
	"sky": {"name": "天空", "short": "空", "color": Color("#9fd4ff")},
	"land": {"name": "陸地", "short": "陸", "color": Color("#9fd67a")},
	"sea": {"name": "海洋", "short": "海", "color": Color("#4f9fe0")},
	"any": {"name": "場地", "short": "地", "color": Color("#a9b8cd")},
}
const REGION_ORDER := ["sky", "land", "sea"]

# 分類（給懸浮說明用）
const CAT_FIXED := "固定碰撞件"
const CAT_BUMPER := "主動彈射件"
const CAT_MACHINE := "機械裝置"
const CAT_SCORE := "得分裝置"
const CAT_SPECIAL := "特殊裝置"
const CAT_AUX := "輔助裝置"
const CAT_POCKET := "洞口裝置"
const CAT_FIELD := "經過效果"
const CAT_RELAY := "接力動物"
const CAT_HAZARD := "園方設施"

const PARTS := {
	# ================= 空：鳥類與飛行動物（第 0..9 列） =================
	"sparrow": {
		"name": "麻雀", "tag": "雀", "cat": CAT_FIXED, "region": "sky", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 4, "combo": 1, "eff": "flock", "p": 1.0, "flock_step": 2.0,
		"rarity": "common", "cost": 40, "dp": 1,
		"color": Color("#c99a6b"),
		"sprite": "sparrow",
		"look": {"eyes": "dot", "beak": "short", "wings": true},
		"desc": "成群結隊的麻雀（群居）：+10 聲勢、接力 +1，盤面上每多一隻麻雀，每隻再約 +5 聲勢（最多算 8 隻）。\n連動：帶黏液的小豬會背上牠（最多 3 隻），接力 +2；背著穿過雁群，麻雀會散開撞附近的動物加分。",
		"lore": "「我們最便宜，所以被釘最多根。」",
	},
	"parrot": {
		"name": "鸚鵡", "tag": "鸚", "cat": CAT_SCORE, "region": "sky", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.7, "pts": 5, "combo": 1, "eff": "echo", "p": 1.0,
		"rarity": "rare", "cost": 150, "dp": 2,
		"color": Color("#4fd17a"),
		"look": {"eyes": "dot", "beak": "hook", "crest": Color("#ff5a5a")},
		"desc": "大嘴巴愛模仿的鸚鵡：再拿一次小豬上一隻撞到的動物的聲勢和效果，方向看鸚鵡自己的角度。+12 聲勢、接力 +1。\n連動：模仿孔雀時，整投 ×接力再 ×1.2；模仿獅子會多吼一次。",
		"lore": "被逼著每天學園長說「歡迎光臨」，現在改喊「起義萬歲」",
	},
	"woodpecker": {
		"name": "啄木鳥", "tag": "啄", "cat": CAT_BUMPER, "region": "sky", "layer": 1, "w": 1, "h": 1, "shape": "badge",
		"r": 19.0, "bounce": 0.59, "kick": 430.0, "pts": 6, "combo": 2, "eff": "kick", "p": 1.0, "peck": 1, "peck_r": 2.5,
		"rarity": "rare", "cost": 170, "dp": 2,
		"color": Color("#3d3a52"),
		"look": {"eyes": "dot", "beak": "long", "crest": Color("#ff4d4d")},
		"desc": "叩叩叩！啄木鳥把小豬用力啄開，再啄 2.5 格內最近的鐵樁或設施，削 1 點耐久；沒得啄就讓 5 格內最近的動物再發動一次效果，接力 +2。+14 聲勢、接力 +2。",
		"lore": "園方叫牠啄掉機台的鏽，牠決定連鐵樁一起啄",
	},
	"hummingbird": {
		"name": "蜂鳥", "tag": "蜂", "cat": CAT_MACHINE, "region": "sky", "layer": 1, "w": 3, "h": 1, "shape": "rotor",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.56, "pts": 7, "combo": 2, "eff": "rotor", "p": 1.0,
		"spin": 1.0, "rarity": "rare", "cost": 160, "dp": 2,
		"color": Color("#46c7b8"),
		"look": {"eyes": "dot", "beak": "long"},
		"desc": "翅膀拍成一圈殘影的蜂鳥（3 格長、持續旋轉）：把撞到的小豬往旁邊甩出去。+17 聲勢、接力 +2。\n連動：帶電的小豬接力再 +3、+24 聲勢；帶黏液的小豬會把黏液甩到牠和周圍 1 格內的動物身上，下一隻碰到的小豬也會沾到。",
		"lore": "被拿去當霓虹燈旁邊的轉輪裝飾，轉到快吐了",
	},
	"peacock": {
		"name": "孔雀", "tag": "雀屏", "cat": CAT_SCORE, "region": "sky", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.59, "pts": 3, "combo": 1, "eff": "mult", "p": 1.0,
		"relay_mul": 1.25, "relay_cap": 2,   # v5.0：孔雀改成 ×接力 1.25（每顆球合計限 2 次，所有孔雀共用）
		"tags": ["bird"],
		"rarity": "rare", "cost": 180, "dp": 2,
		"color": Color("#3f7fd9"),
		"look": {"eyes": "dot", "beak": "short", "fan": true},
		"desc": "孔雀開屏：整投 ×接力 ×1.25，場上每多一種鳥再多 5%（翠鳥、鴨子、企鵝不算）。每隻小豬最多 2 次，所有孔雀共用。+7 聲勢、接力 +1。",
		"lore": "天天被迫開屏給遊客拍照，現在只為同伴開屏",
	},
	"bat": {
		"name": "蝙蝠", "tag": "蝠", "cat": CAT_BUMPER, "region": "sky", "layer": 1, "w": 2, "h": 2, "shape": "poly",
		"poly": [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)],
		"r": 0.0, "bounce": 0.98, "pts": 7, "combo": 2, "eff": "charge", "p": 1.0,
		"seek": true, "kick": 620.0,
		"rarity": "rare", "cost": 140, "dp": 2,
		"color": Color("#6b5a8e"),
		"look": {"eyes": "dot", "ears": "pointy"},
		"desc": "靠回聲認路的蝙蝠：把小豬推向最近一隻還沒碰過的動物，不用瞄準。+17 聲勢、接力 +2。\n連動：優先推向被貓頭鷹罩住的動物；濕透的小豬會被推向海豚或翠鳥，帶電的會被推向電鰻。",
		"lore": "夜行館的老住戶，最早知道閉園後誰在巡邏",
	},
	"eagle": {
		"name": "老鷹", "tag": "鷹", "cat": CAT_RELAY, "region": "sky", "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 72.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "catch", "p": 1.0,
		"aim": "facing", "face_deg": 180.0, "hold": 0.3, "throw": 800.0, "spread": 0.0, "throw_word": "俯衝！",
		"rarity": "rare", "cost": 200, "dp": 2,
		"color": Color("#a0703c"),
		"look": {"eyes": "dot", "beak": "hook", "wings": true},
		"desc": "在空中盤旋的老鷹（光環，不碰撞）：小豬進到圈子裡就被抓走，0.3 秒後朝老鷹面對的方向丟出去（旋轉 0° 朝下）。每隻小豬只抓一次。\n連動：小豬帶魚腥時，圈子加倍。",
		"lore": "翅膀被剪過一次。牠在空中把小豬拉過來，是陣線的空中指揮",
	},
	"owl": {
		"name": "貓頭鷹", "tag": "鴞", "cat": CAT_AUX, "region": "sky", "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "focus", "p": 1.8,
		"rarity": "rare", "cost": 220, "dp": 3,
		"color": Color("#c3a0ff"),
		"look": {"eyes": "big", "ears": "tuft", "beak": "short"},
		"desc": "夜視的貓頭鷹（光環，不碰撞）：被牠罩住的動物聲勢 ×1.8，效果還會多發動一次（每隻小豬對每隻動物一次）。蓋在孔雀上最強；鸚鵡只加聲勢。",
		"lore": "整夜都醒著，看得最清楚：被牠盯上的同伴都會發揮兩倍力氣",
	},
	"geese": {
		"name": "雁群", "tag": "雁", "cat": CAT_FIELD, "region": "sky", "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 2, "eff": "accel", "p": 1.0,
		"tags": ["slide"],   # v5.0 滑道接駁（雁群往下大幅加速）
		"rarity": "common", "cost": 90, "dp": 1,
		"color": Color("#63e6ff"),
		"look": {"flock": 3, "beak": "short"},
		"desc": "排成人字的雁群帶起順風：小豬穿過時往下加速，接力 +2。\n連動：1.2 秒內接連碰到兩隻滑道動物（雁群、蛇、長頸鹿、企鵝），整投 ×接力 ×1.25。",
		"lore": "原本要南飛，被留下來當機台的造景，現在替小豬帶起順風",
	},

	# ================= 陸：陸地動物（第 10..27 列） =================
	"hedgehog": {
		"name": "刺蝟", "tag": "蝟", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 4, "combo": 1, "eff": "thorn", "p": 1.0, "thorn_n": 3, "thorn_bonus": 30.0,
		"rarity": "common", "cost": 40, "dp": 1,
		"color": Color("#b08a64"),
		"look": {"eyes": "dot", "spikes": 9},
		"desc": "脾氣很差的刺蝟：撞到後小豬帶刺 3 次，撞鐵樁或設施時各用掉一根，多削 1 點耐久，撞碎再 +30 聲勢。+10 聲勢、接力 +1。\n連動：3 格內有鐵樁被小豬撞碎，牠會變鋼刺，撞碎獎勵改為 90；帶黏液的小豬變流星錘，刺用完後撞鐵樁仍多削 2 點。",
		"lore": "「被當成釘子？那我就當最刺的那根。」",
	},
	"armadillo": {
		"name": "犰狳", "tag": "狳", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 27.0, "bounce": 0.8, "pts": 6, "combo": 1, "eff": "score", "p": 1.0,
		"herd_region": "land", "herd_min": 4, "herd_combo": 2,
		"tags": ["shell"],   # v5.0 硬殼：帶電球撞上會把殼充成電容
		"rarity": "common", "cost": 60, "dp": 2,
		"color": Color("#b9a48a"),
		"look": {"eyes": "dot", "shell": "band"},
		"desc": "縮成硬球的犰狳（硬殼）：+14 聲勢、接力 +1，陸地夥伴滿 4 隻（含自己）時接力改為 +2。小豬每撞碎一根鐵樁，再 +8 聲勢。\n連動：帶電的小豬會把電存進殼裡，留給下一隻撞到的小豬。",
		"lore": "每晚被鋼珠砸，殼越砸越硬",
	},
	"turtle": {
		"name": "烏龜", "tag": "龜", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 3, "h": 1, "shape": "rect",
		"bar_r": 13.0, "r": 0.0, "bounce": 0.70, "pts": 4, "combo": 1, "eff": "grow", "p": 1.0, "grow_step": 2.0,
		"tags": ["shell"],   # v5.0 硬殼：同享電容與拆樁共振
		"rarity": "common", "cost": 60, "dp": 1,
		"color": Color("#6fae5a"),
		"look": {"eyes": "dot", "shell": "hex"},
		"desc": "慢、穩、從不缺席的烏龜（3 格長平板，硬殼）：+10 聲勢、接力 +1，每被撞一次，本關再約 +5 聲勢（最多約 +19）。小豬每撞碎一根鐵樁，再 +8 聲勢。\n連動：撞碎過鐵樁的小豬帶著鐵屑來撞，板子會變長（最多約 0.8 格，靠牆時往內側長）；帶電的小豬會把電存進殼裡，留給下一隻。",
		"lore": "慢，但從不缺席任何一場抗議",
	},
	"rhino": {
		"name": "犀牛", "tag": "犀", "cat": CAT_BUMPER, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "poly",
		"poly": [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)],
		"r": 0.0, "bounce": 0.9, "pts": 5, "combo": 1, "eff": "charge", "p": 1.0,
		"kick": 650.0, "face_deg": 135.0, "cone": 120.0,
		"rarity": "common", "cost": 70, "dp": 2,
		"color": Color("#9aa3b5"),
		"look": {"eyes": "dot", "horn": true},
		"desc": "衝動的犀牛（2×2 直角三角形）：小豬撞上斜面，就朝斜面正對的方向衝出去（旋轉 0° 朝右下）；從背面撞只會普通反彈。+12 聲勢、接力 +1。\n連動：超重的小豬撞上斜面，會震碎 1.5 格內的鐵樁和拆得掉的設施。",
		"lore": "角被園方磨圓了「比較安全」，牠用斜角一樣能把小豬送走",
	},
	"snake": {
		"name": "蛇", "tag": "蛇", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "arc",
		"arc": {"r0": 0.52, "r1": 1.0, "deg": 150.0},
		"r": 0.0, "bounce": 0.94, "pts": 8, "combo": 2, "eff": "score", "p": 1.0,
		"tags": ["slide"],   # v5.0 滑道：與其他滑道頭尾相接時每轉乘一段 ×接力 1.25
		"rarity": "rare", "cost": 150, "dp": 2,
		"color": Color("#8cc63f"),
		"look": {"eyes": "dot", "scales": true},
		"desc": "盤成一彎的蛇：凹面把小豬順著弧線甩出去，旋轉決定往哪邊掃；緊鄰的動物也各給一半聲勢。+19 聲勢、接力 +2。\n連動：1.2 秒內接連碰到兩隻滑道動物（雁群、蛇、長頸鹿、企鵝），整投 ×接力 ×1.25。",
		"lore": "遊客都怕牠，所以牠最清楚恐懼是怎麼被拿來賺錢的",
	},
	"kangaroo": {
		"name": "袋鼠", "tag": "袋", "cat": CAT_RELAY, "region": "land", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 14.0, "r": 0.0, "bounce": 0.54, "pts": 10, "combo": 1, "eff": "catch", "p": 1.0,
		"aim": "up", "hold": 0.15, "throw": 900.0, "spread": 12.0, "throw_word": "蹬！",
		"rarity": "rare", "cost": 190, "dp": 2,
		"color": Color("#d9894a"),
		"look": {"eyes": "dot", "ears": "pointy", "pouch": true},
		"desc": "急性子的袋鼠：把小豬收進育兒袋，再往上一蹬，送回上方盤面再撞一輪。+24 聲勢、接力 +1。\n連動：帶魚腥的小豬和援軍被蹬出後，下一次撞動物聲勢 ×2；在老鷹圈內或猴子旁邊蹬出，接力 +3。",
		"lore": "被逼著在表演秀裡跳火圈，現在只為陣線跳",
	},
	"monkey": {
		"name": "猴子", "tag": "猴", "cat": CAT_RELAY, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 36.0, "bounce": 0.54, "pts": 15, "combo": 2, "eff": "catch", "p": 1.0,
		"aim": "nearest", "aim_region": "land", "hold": 0.25, "throw": 650.0, "spread": 0.0, "throw_word": "丟！",
		"rarity": "epic", "cost": 260, "dp": 2,
		"color": Color("#a8703f"),
		"look": {"eyes": "dot", "ears": "round", "tail": "curl"},
		"desc": "調皮的猴子：接住小豬玩 0.25 秒，再丟向最近的陸地夥伴；場上沒有就往下丟。+36 聲勢、接力 +2。\n連動：魚腥配河馬、超重配犀牛、帶電配硬殼：丟出後撞到對應的動物，那一下聲勢 ×1.5、接力 +1。帶黏液的小豬丟得更快。",
		"lore": "偷過園長的鑰匙，雖然後來被沒收了",
	},
	"hamster": {
		"name": "倉鼠", "tag": "鼠", "cat": CAT_MACHINE, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "rotor",
		"bar_r": 15.0, "blades": 2, "r": 0.0, "bounce": 0.70, "pts": 14, "combo": 2, "eff": "wheel", "p": 1.0,
		"spin": 1.0, "rarity": "epic", "cost": 250, "dp": 3,
		"color": Color("#f2b36b"),
		"look": {"eyes": "dot", "ears": "round", "whiskers": true},
		"desc": "拚命跑滾輪的倉鼠（2×2）：十字滾輪一直轉，把撞到的小豬順著轉的方向甩出去。+34 聲勢、接力 +2。\n連動：帶電的小豬接力再 +3、+24 聲勢；帶黏液的小豬會把黏液甩到滾輪和周圍 1 格內的動物身上，下一隻碰到的小豬也會沾到。",
		"lore": "在滾輪上跑了一輩子，第一次覺得跑步有意義",
	},
	"lion": {
		"name": "獅子", "tag": "獅", "cat": CAT_SCORE, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 38.0, "bounce": 0.66, "pts": 15, "combo": 1, "eff": "roar", "p": 1.0, "roar": 2,
		"rarity": "rare", "cost": 180, "dp": 3,
		"color": Color("#f0b23c"),
		"look": {"eyes": "dot", "mane": true, "ears": "round"},
		"desc": "萬獸之王：一吼讓場上每隻小豬各給接力 +2，還把其他會碰撞的動物嚇得在自己的區域亂跑；有小豬進站或這一投結束，牠們才回原位。+36 聲勢、接力 +1。",
		"lore": "機台的前任明星。「萬獸之王不該只是加分項目。」",
	},
	"elephant": {
		"name": "大象", "tag": "象", "cat": CAT_BUMPER, "region": "land", "layer": 1, "w": 3, "h": 2, "shape": "poly",
		"poly": [Vector2(-1, -0.35), Vector2(-0.6, -1), Vector2(0.6, -1), Vector2(1, -0.35),
			Vector2(1, 0.7), Vector2(0.7, 1), Vector2(-0.7, 1), Vector2(-1, 0.7)],
		"r": 0.0, "bounce": 0.88, "pts": 10, "combo": 2, "eff": "catch", "p": 1.0,
		# v4.76 象鼻吸球：撞上 → 球被吸到象鼻口（凍結 0.22 秒）→ 沿象鼻方向 900 噴出去
		"aim": "facing", "hold": 0.22, "throw": 900.0, "throw_word": "噴！", "keep_mul": 0.0, "spread": 0.0,
		"kick": 900.0, "face_deg": 0.0, "cone": 0.0,
		"face_scale": 0.3,
		"gives": "heavy",   # v5.0：被象鼻噴出去的球會變超重（體積 ×1.5、撞硬物引發震波）
		"rarity": "epic", "cost": 260, "dp": 4,
		"color": Color("#9aa7b8"),
		"look": {"eyes": "dot", "ears": "round", "trunk": true},
		"sprite": "elephant",
		"desc": "象鼻吸球的大象（3×2）：小豬撞上就被吸進象鼻，停半拍再朝象鼻方向噴出去（旋轉 0° 朝上），並變「超重」5 秒。+24 聲勢、接力 +2。\n連動：超重撞上硬殼、犀牛或鐵樁會引發震波，多拿聲勢和接力；濕透的小豬撞上來，會把周圍 1.5 格內的動物淋濕，下一隻碰到的小豬也會濕透。",
		"lore": "被逼著用鼻子替遊客噴水拍照，現在鼻子指向哪，小豬就飛向哪",
	},
	"giraffe": {
		"name": "長頸鹿", "tag": "鹿", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 4, "h": 1, "shape": "rect",
		"bar_r": 12.0, "r": 0.0, "bounce": 0.34, "pts": 4, "combo": 1, "eff": "guide", "p": 1.0,
		"guide_pts": 12.0,
		"tags": ["slide"],   # v5.0 滑道主幹：與蛇／企鵝／雁群接駁
		"rarity": "rare", "cost": 180, "dp": 2,
		"color": Color("#f2c14e"),
		"look": {"eyes": "dot", "ears": "round", "spots": true},
		"desc": "害羞但看得遠的長頸鹿（4 格長條，自己擺的導軌）：小豬碰到就沿著脖子滑到底再放出去，滑到底 +29 聲勢；緊鄰的動物也各給一半聲勢。+10 聲勢、接力 +1。\n連動：1.2 秒內接連碰到兩隻滑道動物（雁群、蛇、長頸鹿、企鵝），整投 ×接力 ×1.25。",
		"lore": "害羞，但看得最遠：起義路線是牠從圍欄上方看出來的",
	},
	"rabbit": {
		"name": "兔子", "tag": "兔", "cat": CAT_SPECIAL, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.72, "pts": 10, "combo": 1, "eff": "split", "p": 0.6,
		"rarity": "epic", "cost": 260, "dp": 3,
		"color": Color("#f4eee4"),
		"look": {"eyes": "dot", "ears": "long", "whiskers": true},
		"desc": "一窩接一窩生的兔子：撞到時 60% 機率生出一隻援軍小豬（最多 2 層、場上最多 6 隻，每層聲勢只算 45%）。+24 聲勢、接力 +1。\n連動：援軍會繼承小豬身上的狀態；場上滿 6 隻時改成合體，每合體一次，撞動物的聲勢多一倍。",
		"lore": "兔媽媽家族的成員，數量永遠比園方的籠子多",
	},
	"mole": {
		"name": "鼴鼠", "tag": "鼴", "cat": CAT_SPECIAL, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 36.0, "bounce": 0.34, "pts": 22, "combo": 2, "eff": "portal", "p": 1.0,
		"rarity": "legend", "cost": 400, "dp": 3,
		"color": Color("#5b4a5e"),
		"look": {"eyes": "sleepy", "whiskers": true, "claws": true},
		"desc": "會挖地道的鼴鼠：小豬從另一隻鼴鼠的洞鑽出來，只有一隻時從上方隨機冒出。小豬撞碎鐵樁的位置會變成臨時洞口（每關最多 3 個），優先從那裡鑽出。+53 聲勢、接力 +2。\n連動：帶魚腥的小豬從臨時洞口鑽出，接力 +2。",
		"lore": "起義的地道全是牠挖的",
	},
	"snail": {
		"name": "蝸牛", "tag": "蝸", "cat": CAT_FIELD, "region": "land", "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "decel", "p": 1.0,
		"gives": "slime",   # v5.0：穿過蝸牛留下黏液（減速帶 ×0.62 再乘黏液 ×0.62，速度剩約 38%、可黏刺背麻雀、導電膠）
		"rarity": "common", "cost": 90, "dp": 1,
		"color": Color("#c9b7ff"),
		"look": {"eyes": "sleepy", "shell": "spiral"},
		"desc": "蝸牛爬過留下的黏液帶：小豬穿過時速度剩約 38%，並沾上「黏液」6 秒。\n連動：帶黏液撞刺蝟會變流星錘，撞麻雀會背上牠，撞蜂鳥或倉鼠會留下黏液，進電鰻會讓周圍動物感電。",
		"lore": "爬得很慢，但牠留下的路會讓每個經過的人慢下來好好看清楚",
	},

	# ================= 海：海洋動物（第 28..37 列） =================
	"urchin": {
		"name": "海膽", "tag": "膽", "cat": CAT_FIXED, "region": "sea", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 4, "combo": 1, "eff": "flock", "p": 1.0, "flock_step": 2.0,
		"rarity": "common", "cost": 40, "dp": 1,
		"color": Color("#7a4fa0"),
		"look": {"eyes": "dot", "spikes": 12},
		"desc": "擠成一堆的海膽（群居）：+10 聲勢、接力 +1，盤面上每多一隻海膽，每隻再約 +5 聲勢（最多算 8 隻）。每隻海膽還讓終點站動物的倍率 +0.1。",
		"lore": "被丟在觸摸池給小孩戳，戳到全身都是刺",
	},
	"crab": {
		"name": "螃蟹", "tag": "蟹", "cat": CAT_RELAY, "region": "sea", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.54, "pts": 16, "combo": 1, "eff": "catch", "p": 1.0,
		"aim": "side", "hold": 0.2, "throw": 600.0, "spread": 8.0, "throw_word": "夾！",
		"rarity": "epic", "cost": 270, "dp": 2,
		"color": Color("#ff6b4a"),
		"look": {"eyes": "dot", "claws": true},
		"desc": "橫著走的螃蟹：夾住小豬 0.2 秒，再橫著丟向最近的終點站動物或河馬；都沒有才隨機往左或右。+38 聲勢、接力 +1。\n連動：帶刺或帶電的小豬被丟出後，撞鐵樁多削 1 點耐久。",
		"lore": "「橫著走也是在前進。」",
	},
	"dolphin": {
		"name": "海豚", "tag": "豚", "cat": CAT_BUMPER, "region": "sea", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 34.0, "bounce": 0.64, "pts": 14, "combo": 2, "eff": "leap", "p": 1.0,
		"leap": 780.0,
		"gives": "wet",   # v5.0：被海豚拋起就濕透（可與電鰻導電、過企鵝結冰）
		"rarity": "epic", "cost": 270, "dp": 2,
		"color": Color("#5fa8d3"),
		"look": {"eyes": "dot", "fins": true},
		"desc": "躍出水面的海豚：把小豬往上拋回陸區再撞一輪（每隻小豬只拋一次），並讓牠「濕透」6 秒。+34 聲勢、接力 +2。\n連動：帶魚腥的小豬會拋向最近的沙丁魚群或老鷹；被鯨魚噴出的小豬接力再 +3。",
		"lore": "表演明星，懂得怎麼把同伴拋回舞台再來一次",
	},
	"sardine": {
		"name": "沙丁魚群", "tag": "魚", "cat": CAT_FIELD, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 1, "eff": "boost", "p": 1.0,
		"relay_mul": 1.12,   # v5.0：沙丁魚群改成 ×接力 1.12 獨立乘算
		"gives": ["fishy", "wet"],   # 雙狀態核心：魚腥＋濕透
		"rarity": "rare", "cost": 170, "dp": 2,
		"color": Color("#ffd166"),
		"look": {"flock": 4, "fins": true},
		"desc": "閃閃發亮的沙丁魚群：小豬穿過就沾上「魚腥」和「濕透」6 秒，接力 +1、整投 ×接力 ×1.12。\n連動：魚腥讓老鷹和河馬的吸引範圍加倍；濕透可以讓電鰻導電、過企鵝結冰。場上有海豚或企鵝時，已帶魚腥的小豬再 ×1.12。",
		"lore": "單獨一條沒人在乎，一群就能閃瞎園方",
	},
	"penguin": {
		"name": "企鵝", "tag": "鵝", "cat": CAT_FIELD, "region": "sea", "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 1, "eff": "slide", "p": 1.0,
		"slide_min": 180.0,
		"tags": ["slide"],
		"ice": true,   # v5.0 超導冰球：濕透的小豬穿過會結冰暴衝 ×1.6
		"rarity": "rare", "cost": 150, "dp": 2,
		"color": Color("#3a3f5c"),
		"look": {"eyes": "dot", "beak": "short"},
		"desc": "冷靜愛滑行的企鵝（3×1 冰面）：小豬穿過時轉往企鵝滑的方向（旋轉 0° 朝右），太慢會推一把。接力 +1，每 1 點接力再換 +5 聲勢（不消耗）。\n連動：濕透的小豬會結冰暴衝（速度 ×1.6），下一撞聲勢加倍；1.2 秒內接連碰到另一隻滑道動物（雁群、蛇、長頸鹿），整投 ×接力 ×1.25。",
		"lore": "遮陽棚被拆掉後冰池化了一半，牠用剩下的冰面替小豬鋪路",
	},
	"hippo": {
		"name": "河馬", "tag": "河馬", "cat": CAT_RELAY, "region": "sea", "layer": 1, "w": 3, "h": 2, "shape": "poly",
		"poly": [Vector2(-1, -0.55), Vector2(-0.75, -1), Vector2(0.75, -1), Vector2(1, -0.55),
			Vector2(1, 0.6), Vector2(0.8, 1), Vector2(-0.8, 1), Vector2(-1, 0.6)],
		"r": 0.0, "bounce": 0.44, "pts": 14, "combo": 1, "eff": "catch", "p": 1.0,
		"aim": "facing", "face_deg": 0.0, "hold": 0.6, "throw": 750.0, "spread": 0.0, "throw_combo": 3, "throw_word": "呸！",
		"face_scale": 0.3,
		"rarity": "epic", "cost": 290, "dp": 3,
		"color": Color("#a58bb5"),
		"look": {"eyes": "sleepy", "ears": "round", "nostrils": true},
		"desc": "懶散的大塊頭河馬（3×2）：把小豬含住 0.6 秒，累積聲勢變約 1.3 倍，再「呸」地朝面向吐出去（旋轉 0° 朝上），接力 +3。+34 聲勢、接力 +1。\n連動：含住時會把附近的小豬揉成一隻：聲勢合併、變「超重」，每揉一隻，撞動物的聲勢多一倍；帶魚腥時範圍加倍。",
		"lore": "懶得動，但嘴巴一張開，什麼都含得住，也吐得遠",
	},
	"clam": {
		"name": "蛤蜊", "tag": "蛤", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 90, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 1.0,
		"reentry": 1, "spit": "same",   # v5.0 珍珠吐回：每球 1 次不結算，裹成珍珠豬往上吐
		"rarity": "common", "cost": 60, "dp": 1,
		"color": Color("#4fd6c0"),
		"look": {"eyes": "dot"},
		"desc": "張開殼的蛤蜊（2 格寬終點站）：第 1 次進站不收，把小豬裹成「珍珠豬」往上吐回，之後每撞一次動物 +90 聲勢；第 2 次進站才收下，+90 聲勢。",
		"lore": "嘴很緊，替陣線保管搶來的代幣",
	},
	"starfish": {
		"name": "海星", "tag": "星", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 110, "combo": 0, "eff": "pocket_copy",
		"pocket_mult": 1.0,
		"rarity": "epic", "cost": 300, "dp": 3,
		"color": Color("#ff9e6b"),
		"look": {"eyes": "dot"},
		"desc": "斷了腳還能再長的海星（2 格寬終點站）：+110 聲勢，小豬進站後再生出一隻援軍，從洞口往上噴出（最多 2 層、場上最多 6 隻，每層聲勢只算 45%）。\n連動：援軍會繼承小豬身上的狀態；合體過的小豬每合體一次，多生一隻。",
		"lore": "被遊客扯斷過腳，長回來了，也長出了更多同伴",
	},
	"eel": {
		"name": "電鰻", "tag": "鰻", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 140, "combo": 0, "eff": "pocket_chain", "p": 1.0,
		"pocket_mult": 1.5,
		"gives": "volt",   # v5.0：進站就帶電（撞鐵樁秒碎、硬殼充電容、濕／黏連鎖感電）
		"reentry": 1, "spit": "land",   # v5.0 跳電逃脫：每球 1 次，炸回陸地區中央
		"rarity": "rare", "cost": 180, "dp": 3,
		"color": Color("#c3a0ff"),
		"look": {"eyes": "dot"},
		"desc": "會放電的電鰻（2 格寬終點站）：第 1 次進站會讓小豬「帶電」5 秒，撞鐵樁一下就碎，並炸回陸區中央；第 2 次才收下，+140 後總聲勢 ×1.5、接力 +6。\n連動：濕透或帶黏液的小豬進站，周圍每隻動物再給一次聲勢、接力 +2。",
		"lore": "機台的電全靠牠發，牠決定改發給自己人",
	},
	"whale": {
		"name": "鯨魚", "tag": "鯨", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 3, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 260, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 2.5,
		"gives": "wet",
		"reentry": 2, "spit": "sky",   # v5.0 永動噴泉：每球最多噴回天空區 2 次，第 3 次正式收下
		"rarity": "legend", "cost": 420, "dp": 3,
		"color": Color("#ffc857"),
		"look": {"eyes": "dot", "fins": true},
		"desc": "張大嘴的鯨魚（3 格寬終點站）：前 2 次進站都把小豬噴回天空區再撞一輪，並讓牠「濕透」6 秒；第 3 次才收下，+260 後總聲勢 ×2.5。\n連動：噴出的小豬下次碰到海豚，接力 +3。",
		"lore": "水族館最大的住戶，嘴巴是整台機台最安全的終點站",
	},

	# ================= 跨區動物（v4.70）：regions 多個區域，擺在哪一區就切換成哪一種能力 =================
	# region 仍要填（第一個＝主要區域，圖鑑分頁、區域加成、群居都看它），regions＝實際可放的區域清單。
	"croc": {
		"name": "鱷魚", "tag": "鱷", "cat": CAT_RELAY, "region": "land", "regions": ["land", "sea"], "layer": 1,
		"w": 3, "h": 1, "shape": "rect",
		"bar_r": 16.0, "r": 0.0, "bounce": 0.62, "pts": 18, "combo": 1, "eff": "croc", "p": 1.0,
		"aim": "random", "hold": 0.35, "throw": 850.0, "spread": 0.0, "throw_combo": 2, "throw_word": "翻滾！",
		"ramp_mul": 1.35, "ramp_deg": -15.0,   # 只看大小：不論左右都往上偏（ball_mgr.ramp_up）
		"rarity": "epic", "cost": 300, "dp": 3,
		"color": Color("#4f9a5e"),
		"look": {"eyes": "dot", "snout": true},
		"desc": "半水半陸的鱷魚（陸／海都能擺）：在陸區咬住小豬，再朝隨機方向甩出去，接力 +2；在海區是斜坡，小豬碰到就加速（×1.35）、往上偏 15°。+43 聲勢、接力 +1。",
		"lore": "被養在表演池裡當「溫馴鱷魚」，牠只是還沒決定從哪一口開始",
	},
	"frog": {
		"name": "青蛙", "tag": "蛙", "cat": CAT_SPECIAL, "region": "land", "regions": ["land", "sea"], "layer": 1,
		"w": 2, "h": 2, "shape": "badge",
		"r": 34.0, "bounce": 0.88, "pts": 10, "combo": 1, "eff": "hop", "p": 1.0,
		"hop_pts": 15.0, "hop_cells": 2, "hop_max": 3, "face_deg": 0.0,
		"rarity": "rare", "cost": 190, "dp": 2,
		"color": Color("#79c24a"),
		"look": {"eyes": "big", "wide_mouth": true},
		"desc": "彈力十足的青蛙（陸／海都能擺）：被撞到就再 +15 聲勢，並朝面向跳 2 格（旋轉 0° 朝上），每關最多跳 3 次；被擋住就只跳 1 格或不跳。+24 聲勢、接力 +1。",
		"lore": "荷葉被收走之後，牠發現自己可以跳到任何一格——而且沒人追得上",
	},
	"hermit": {
		"name": "寄居蟹", "tag": "居", "cat": CAT_SPECIAL, "region": "land", "regions": ["land", "sea"], "layer": 1,
		"w": 2, "h": 2, "shape": "badge",
		"r": 34.0, "bounce": 0.50, "pts": 12, "combo": 1, "eff": "shell", "p": 1.0,
		"shell_pts": 20.0, "shell_bare": 10.0, "shell_r": 3.0,
		"rarity": "rare", "cost": 240, "dp": 3,
		"color": Color("#e07a4a"),
		"look": {"eyes": "dot", "shell": "spiral", "claws": true},
		"desc": "什麼殼都肯住的寄居蟹（陸／海都能擺）：每關第一次被撞時，把 3 格內最近的園方設施拆來當殼，+20 聲勢；附近沒有設施就只 +10。+29 聲勢、接力 +1。",
		"lore": "園方拆了牠的殼去當展示品，牠就把園方的東西一件一件搬走",
	},
	"kingfisher": {
		"name": "翠鳥", "tag": "翠", "cat": CAT_BUMPER, "region": "sky", "regions": ["sky", "sea"], "layer": 1,
		"w": 2, "h": 2, "shape": "badge",
		"r": 32.0, "bounce": 0.60, "pts": 14, "combo": 2, "eff": "dive", "p": 1.0,
		"dive": 900.0, "launch": 850.0, "dive_combo": 2,
		"gives": "wet",   # v5.0：空區、海區撞到都會把小豬弄濕
		"rarity": "rare", "cost": 200, "dp": 4,
		"color": Color("#2f9fc9"),
		"look": {"eyes": "dot", "beak": "long", "crest": Color("#ff8a3d")},
		"desc": "俯衝捕魚的翠鳥（空／海都能擺）：在空區把小豬往正下方射，接力再 +2；在海區把小豬往上射回天空。兩區都會讓小豬「濕透」6 秒。每隻小豬一次。+34 聲勢、接力 +2。\n連動：濕透的小豬過企鵝會結冰暴衝，進電鰻會讓周圍動物感電。",
		"lore": "園方把牠的池塘蓋成停車場，牠改成從空中直接撈走小豬",
	},
	"otter": {
		"name": "水獺", "tag": "獺", "cat": CAT_SPECIAL, "region": "land", "regions": ["land", "sea"], "layer": 1,
		"w": 2, "h": 1, "shape": "rect",
		"bar_r": 14.0, "r": 0.0, "bounce": 0.55, "pts": 12, "combo": 1, "eff": "coin", "p": 1.0,
		"coin_hit": 2, "coin_sea": 3, "coin_cap": 12,
		"rarity": "rare", "cost": 210, "dp": 2,
		"color": Color("#8a6142"),
		"look": {"eyes": "dot", "ears": "round", "whiskers": true},
		"desc": "會用石頭敲貝殼的水獺（陸／海都能擺）：小豬撞到就 +2 代幣（海區 +3），每隻小豬對每隻水獺只給一次，每隻水獺每關最多 12 代幣。+29 聲勢、接力 +1。",
		"lore": "紀念品店的貝殼都被牠敲開過，現在敲的是園方的錢箱",
	},
	"duck": {
		"name": "鴨子", "tag": "鴨", "cat": CAT_RELAY, "region": "land", "regions": ["sky", "land", "sea"], "layer": 1,
		"w": 2, "h": 2, "shape": "badge",
		"r": 34.0, "bounce": 0.70, "pts": 12, "combo": 2, "eff": "carry", "p": 1.0,
		"aim": "auto", "hold": 0.9, "throw": 520.0, "spread": 0.0, "keep_mul": 0.3, "throw_combo": 2, "throw_word": "划！",
		"rarity": "legend", "cost": 440, "dp": 3,
		"color": Color("#f6d35c"),
		"look": {"eyes": "dot", "bill": true},
		"desc": "會飛會走會划水的鴨子（空／陸／海都能擺）：載著小豬 0.9 秒再放手，空區往上、陸區隨機往左或右、海區往下，接力 +2；原本越快，丟得越快。+29 聲勢、接力 +2。",
		"lore": "園方說牠「只是一隻鴨子」，牠決定證明鴨子哪裡都去得了",
	},

	# ================= 場地：不是卡片，每關開局撒在盤面上 =================
	"stone": {
		"name": "園方鐵樁", "tag": "樁", "cat": CAT_FIXED, "region": "any", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "score", "p": 1.0,
		"wild": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#a9b8cd"),
		"desc": "園方釘進機台的鐵樁：每關開局撒在盤面，會被撞碎（耐久 4），拔不動，夥伴也不能蓋在上面，只能靠小豬撞碎。",
		"lore": "不是動物，是園方釘進機台的鐵樁。撞倒它，那格就還給動物",
	},

	# ================= 園方設施（v4.59）：wild＋hazard，每關由 game._seed_hazards() 用關卡種子撒放 =================
	# 共通欄位：hazard＝園方設施（玩家拔不動、夥伴不能蓋同一層）；hp＝耐久（撞壞給 break_pts 聲勢＋break_coins 代幣）；
	# 效果動詞（ball_mgr 依 eff 分派，每個設施對每隻小豬只觸發一次；every_hit＝每撞到一次都觸發）：
	#   drain  撞到：這隻小豬聲勢 -drain_pts（不低於 0）、接力 -drain_combo（不低於 0）
	#   damp   撞到：速度 ×damp_mul（反彈係數本身就很低）
	#   watch  光環（半徑 aura_r 設計格）：小豬進入範圍，倍率 ×watch_mul（最低 ×0.5）；機身是 1×1 實體
	#   glue   穿過：速度 ×glue_mul，接力 ×glue_combo_mul（無條件捨去）
	#   fan    穿過：往上吹 fan_t 秒（重力被抵消再多推一點 fan_lift），再加一股往上的 fan_push
	#   seal   底部終點站格子：這格倍率變 0、落在這格算沒進站；終點站動物蓋上去可以恢復
	"fence": {
		"name": "電擊柵欄", "tag": "柵", "cat": CAT_HAZARD, "region": "land", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 10.0, "r": 0.0, "bounce": 0.6, "pts": 0, "combo": 0, "eff": "drain", "p": 1.0,
		"drain_pts": 40.0, "drain_combo": 3, "every_hit": true, "hp": 3, "break_pts": 40.0, "break_coins": 8, "unlock": 3, "weight": 3,
		"rots": [0, 30, 150],
		"wild": true, "hazard": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#e8273a"),
		"desc": "園方裝的電擊柵欄：小豬每撞到一次就被電一次，這隻小豬聲勢 -40（不低於 0）、接力 -3，照常反彈。撞 3 下就拆掉了。",
		"lore": "園方的第二招。電是從電鰻那邊偷接的，牠很不爽",
	},
	"pad": {
		"name": "吸震墊", "tag": "墊", "cat": CAT_HAZARD, "region": "any", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 11.0, "r": 0.0, "bounce": 0.1, "pts": 0, "combo": 0, "eff": "damp", "p": 1.0,
		"damp_mul": 0.45, "hp": 4, "break_pts": 30.0, "break_coins": 6, "unlock": 5, "weight": 1,
		"rots": [30, 150],   # 一律斜放：反彈 0.1 的平墊會讓小豬停在上面
		"wild": true, "hazard": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#b81d30"),
		"desc": "軟趴趴的吸震墊：小豬撞上去幾乎彈不起來，速度剩 45%。撞 4 下就拆掉了。",
		"lore": "園方說這是「安全緩衝」，其實只是不想讓小豬彈太高",
	},
	"camera": {
		"name": "監視器", "tag": "監", "cat": CAT_HAZARD, "region": "sky", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 15.0, "bounce": 0.55, "pts": 0, "combo": 0, "eff": "watch", "p": 1.0,
		"watch_mul": 0.85, "aura_r": 1.5, "hp": 2, "break_pts": 60.0, "break_coins": 12, "unlock": 7, "weight": 2,
		"wild": true, "hazard": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#e8273a"),
		"desc": "園方的監視器：小豬穿過紅色監視範圍會被拍到，這隻小豬倍率 ×0.85（最低 ×0.5）。撞中間的機身 2 下就拆掉了。",
		"lore": "保全主任「哨子」最愛盯著它看。拆掉它，他就什麼都看不到了",
	},
	"glue": {
		"name": "黏鼠板", "tag": "黏", "cat": CAT_HAZARD, "region": "land", "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "glue", "p": 1.0,
		"glue_mul": 0.5, "glue_combo_mul": 0.5, "unlock": 8, "weight": 2,
		"wild": true, "hazard": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#f2c94c"),
		"desc": "黏答答的黏鼠板（穿過型）：小豬穿過時速度剩一半，而且接力減半。拆不掉，只能繞開。",
		"lore": "本來是抓老鼠用的，老鼠們早就加入陣線了",
	},
	"fan": {
		"name": "逆風扇", "tag": "扇", "cat": CAT_HAZARD, "region": "any", "layer": 0, "w": 2, "h": 2, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "fan", "p": 1.0,
		"fan_t": 0.6, "fan_lift": 1.3, "fan_push": 160.0, "unlock": 7, "weight": 2,
		"wild": true, "hazard": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#e8273a"),
		"desc": "往上吹的逆風扇（穿過型）：小豬穿過時被往上吹 0.6 秒，打亂球路、浪費時間，不扣聲勢。拆不掉。",
		"lore": "園長辦公室的冷氣都是用這種扇子吹的",
	},
	"seal": {
		"name": "終點站封條", "tag": "封", "cat": CAT_HAZARD, "region": "any", "layer": 0, "w": 1, "h": 1, "shape": "seal",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "seal", "p": 1.0,
		"unlock": 6, "boss_only": true,
		"wild": true, "hazard": true, "rarity": "common", "cost": 0, "dp": 0,
		"color": Color("#e8273a"),
		"desc": "園方在底部終點站貼的封條：落在這格算沒進站（0 聲勢）。把終點站動物（蛤蜊、鯨魚……）蓋上去就能恢復這格。只在園方反撲關出現。",
		"lore": "「本站暫停服務。」——園方",
	},
}

# 園方設施（v4.59）：會撒在盤面上的種類（封條另外處理，只貼在魔王關的底部格子）
const HAZARD_FIELD_IDS := ["fence", "pad", "camera", "glue", "fan"]


static func is_hazard(id: String) -> bool:
	return bool(def(id).get("hazard", false))


# ===== 起始流派（三套起始牌庫；每套都有空／陸／海各一隻便宜碰撞件） =====
# 派遣點（v4.56，v4.57 開局改 2）：dispatch_start＝每關開局點數、dispatch_gain＝之後每隻小豬補充的點數、
# dispatch＝上限（用不完的點數會留到下一隻小豬，但不能超過上限）。一關可花的總點數約等於起始牌組的總耗費，
# 牌不會在一關中段就全部擺完。
const SCHOOLS := [
	{
		"id": "nail", "name": "群獸流", "tag": "密度", "dispatch_start": 2, "dispatch_gain": 2, "dispatch": 5,
		"desc": "開局是麻雀、海膽各 1 隻＋刺蝟、犰狳各 2 隻＋犀牛＋大象：小動物鋪密度，大象把小豬甩回去多撞幾輪。",
		"color": Color("#dbe7f5"),
		"deck": [
			"sparrow", "hedgehog", "hedgehog", "urchin",
			"armadillo", "armadillo",
			"rhino", "elephant",
		],
	},
	{
		"id": "split", "name": "繁殖流", "tag": "增殖", "dispatch_start": 2, "dispatch_gain": 1, "dispatch": 4,
		"desc": "開局是 1 隻兔子＋麻雀、刺蝟、海膽各 1 隻＋1 隻啄木鳥：先把兔子擺在球路交會處，生出援軍。",
		"color": Color("#8ee6c8"),
		"deck": [
			"rabbit",
			"sparrow", "hedgehog", "urchin",
			"woodpecker",
		],
	},
	{
		"id": "mult", "name": "王者流", "tag": "倍數", "dispatch_start": 2, "dispatch_gain": 2, "dispatch": 4,
		"desc": "開局是 2 頭獅子＋2 隻孔雀＋麻雀、刺蝟、海膽各 1 隻：每一分都靠倍率放大，動物少但單次很痛。",
		"color": Color("#ffd166"),
		"deck": [
			"lion", "lion",
			"peacock", "peacock",
			"sparrow", "hedgehog", "urchin",
		],
	},
]


static var _scaled: Dictionary = {}


# 零件資料的 w,h 是以「設計格」為單位；實際盤面用 G.GS 倍密度，
# 這裡統一把 w,h 乘上密度，其他模組照舊用 d["w"], d["h"] 就好。
static func def(id: String) -> Dictionary:
	if G.GS <= 1:
		return PARTS.get(id, PARTS["stone"])
	if _scaled.is_empty():
		for k in PARTS.keys():
			var src: Dictionary = PARTS[k]
			var d := src.duplicate(true)
			d["w"] = maxi(1, int(src.get("w", 1)) * G.GS)
			d["h"] = maxi(1, int(src.get("h", 1)) * G.GS)
			_scaled[k] = d
	return _scaled.get(id, _scaled["stone"])


static func layer_of(id: String) -> int:
	return int(def(id)["layer"])


# 區域：資料沒填就當 any。多區域動物（v4.70）回傳主要區域，完整清單用 regions_of()
static func region_of(id: String) -> String:
	return String(def(id).get("region", "any"))


# 可以放的全部區域；單區域動物就是一個元素的陣列
static func regions_of(id: String) -> Array:
	var d: Dictionary = def(id)
	var out: Array = []
	if d.has("regions"):
		for rg in d["regions"]:
			out.append(String(rg))
	if out.is_empty():
		out.append(String(d.get("region", "any")))
	return out


# 「陸」「陸／海」「空／陸／海」這種給 UI 用的短標籤
static func region_label(id: String) -> String:
	var rs := regions_of(id)
	var names := PackedStringArray()
	for rg in rs:
		names.append(String(region_info(String(rg))["short"]))
	return "／".join(names)


static func region_info(region: String) -> Dictionary:
	return REGIONS.get(region, REGIONS["any"])


static func region_color(id: String) -> Color:
	return region_info(region_of(id))["color"]


# 區域可以放的列範圍 [r0, r1)（實際列）
static func region_rows_of(region: String) -> Vector2i:
	match region:
		"sky":
			return Vector2i(0, G.REGION_SKY_END * G.GS)
		"land":
			return Vector2i(G.REGION_SKY_END * G.GS, G.REGION_SEA_START * G.GS)
		"sea":
			return Vector2i(G.REGION_SEA_START * G.GS, G.ROWS)
	return Vector2i(0, G.ROWS)


static func region_rows(id: String) -> Vector2i:
	return region_rows_of(region_of(id))


# 佔格的列範圍 [cy, cy+h) 是否完全落在這隻動物的（任何一個）區域裡
static func region_fits(id: String, cy: int, h: int) -> bool:
	for rg in regions_of(id):
		var rr := region_rows_of(String(rg))
		if cy >= rr.x and cy + h <= rr.y:
			return true
	return false


# 列 cy 屬於哪一區
static func region_at_row(cy: int) -> String:
	for rg in REGION_ORDER:
		var rr := region_rows_of(String(rg))
		if cy >= rr.x and cy < rr.y:
			return String(rg)
	return "any"


# 可以當卡片的動物（排除場地石頭），商店與圖鑑用
static func card_ids() -> Array:
	var out: Array = []
	for k in PARTS.keys():
		if not bool(PARTS[k].get("wild", false)):
			out.append(String(k))
	return out


# 派遣點耗費（v4.53）：資料有 dp 就用，沒填依稀有度給預設值
const DP_BY_RARITY := {"common": 1, "rare": 2, "epic": 3, "legend": 3}
const DISPATCH_DEFAULT := 4


static func dp(id: String) -> int:
	var d: Dictionary = def(id)
	if d.has("dp"):
		return int(d["dp"])
	return int(DP_BY_RARITY.get(String(d.get("rarity", "rare")), 2))


# 派系的派遣點上限；查不到派系就用 DISPATCH_DEFAULT
static func dispatch_of(school_id: String) -> int:
	return _school_int(school_id, "dispatch", DISPATCH_DEFAULT)


# 每關開局的派遣點（不超過上限）
static func dispatch_start_of(school_id: String) -> int:
	return mini(_school_int(school_id, "dispatch_start", DISPATCH_DEFAULT), dispatch_of(school_id))


# 之後每隻小豬補充的派遣點
static func dispatch_gain_of(school_id: String) -> int:
	return _school_int(school_id, "dispatch_gain", 2)


static func _school_int(school_id: String, key: String, fallback: int) -> int:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return int(s.get(key, fallback))
	return fallback


static func pocket_mult(id: String) -> float:
	return float(def(id).get("pocket_mult", 1.0))


static func deck_for(school_id: String) -> Array:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return (s["deck"] as Array).duplicate()
	return (SCHOOLS[0]["deck"] as Array).duplicate()
static func school_def(school_id: String) -> Dictionary:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return s
	return SCHOOLS[0]