extends Node2D

# =====================================================================
# GameManager：遊戲流程（抽牌 → 布局 → 固定發射 → 物理 → 結算 → 下一顆）
# 一關 5 顆球，同關機台保留，過關才清空。發射器固定在機台右側。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const BoardScript = preload("res://scripts/v4/board.gd")
const BallScript = preload("res://scripts/v4/ball_mgr.gd")
const ScoreScript = preload("res://scripts/v4/score_mgr.gd")
const DeckScript = preload("res://scripts/v4/deck_mgr.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const COMIC = preload("res://scripts/v4/comic.gd")
const STATES = preload("res://scripts/v4/states.gd")
const ART = preload("res://scripts/v4/animal_art.gd")
const PIG = preload("res://scripts/v4/pig_art.gd")
const HAZ = preload("res://scripts/v4/hazard_art.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")
const RART = preload("res://scripts/v4/relic_art.gd")
const TestTools = preload("res://scripts/v4/test_tools.gd")

const UI_FONT_PATH := "res://assets/ui_font.otf"
const BALLS_PER_LEVEL := 5
const DRAW_PER_BALL := 4
# 牌庫洗牌的關卡種子：DECK_SEED_BASE + level × DECK_SEED_STEP（每關開始時 reseed）
const DECK_SEED_BASE := 8300
const DECK_SEED_STEP := 41
# v4.53 派遣點：每隻小豬有一筆派遣點預算（派系決定，見 DB.dispatch_of()），
# 每隻夥伴擺上機台扣自己的耗費（DB.dp()），點數夠就能在同一隻小豬擺多隻（見 place_cap()）
const LEVELS := 9
const BOSS_EVERY := 3            # 每兩關之後的第三關是魔王關（3／6／9）
# v4.55：一般關卡目標提高（550 → 620）；魔王倍率同步下修，魔王關的絕對目標維持 v4.54 的數字
const BOSS_TARGET_MUL := 1.065   # 魔王關目標分數倍率（620×1.065 ≈ 舊版 550×1.20）
const TARGET_BASE := 6000.0   # 分數改成接力×聲勢後重新校準（舊公式為 700）
const TARGET_GROW := 1.15   # 每關成長（舊值 1.10）
const CURFEW_TARGET_MUL := 0.7   # 宵禁（只剩 3 隻小豬）突破線再 ×0.7（舊值 0.9）
# 每打倒一個魔王進入新章節，之後所有關卡（含魔王關）的基礎再 ×ACT_MUL，逐章累乘
const ACT_MUL := 1.2
# 園方設施（v4.59）：第 N 關撒幾個（第 1 關在索引 0），種類依 part_db 的 unlock 關卡解鎖、weight 加權抽
const HAZARD_COUNT := [0, 0, 1, 1, 2, 2, 2, 3, 3]
const HAZARD_SEED_BASE := 7700
const HAZARD_SEED_STEP := 19
const HAZARD_GAP := 2            # 設施彼此至少隔幾個設計格
const HAZARD_BOSS_EXTRA := 2     # 魔王限制「加裝設施」多撒幾個
const SEAL_SEED_BASE := 6600
const SEAL_SEED_STEP := 23
# 獅吼換位的種子：關卡、第幾投、這一投第幾次吼叫（同一關同一投會搬到一樣的位置）
const ROAR_SEED_BASE := 4700
const ROAR_SEED_STEP := 1000003
const ROAR_SEED_BALL := 1009
# 底部終點站的格子倍率（v4.56）：每關用關卡種子打亂排列；終點站動物蓋住的格子改用動物效果
# v4.56 收斂：×0.5～×2（平均 ×1.075），運氣成分降低
const SLOT_MULS := [0.5, 0.5, 0.75, 1.0, 1.0, 1.0, 1.0, 1.5, 1.5, 2.0]
# 金幣：隨機撒在盤面，彈珠經過才吃到；過關後拿金幣去商店買零件
const COIN_MIN := 8
const COIN_MAX := 12
const COIN_SMALL := 8
const COIN_BIG := 25
const COIN_BIG_RATE := 0.22
const SHOP_SLOTS := 6
const SHOP_REROLL_COST := 20
const SHOP_PART_PRICE_MUL := 0.5   # v4.64：夥伴一次 1 張，價錢 cost×0.5（舊：2 張 cost×0.8）
# 送走夥伴（v4.52）：付手續費請阿撿把夥伴送回原本園區，永久移出牌組；同一次進店越送越貴
const SELL_BASE := 20          # 本次進店第 1 張的手續費
const SELL_STEP := 20          # 每多送 1 張加價（線性：20、40、60…）
const SELL_MIN_DECK := 0   # v4.54：沒有下限，可以把牌組送到一張不剩（只剩小豬自己衝）

# 平塗粗框（依設計提案）：墨紫黑外框、桃紅機台、冷光青只給可按的東西、深紫盤面
const C_BG := Color("#1d1834")
const C_CAVE := Color("#241d44")
const C_SLATE := Color("#3f5a7d")
const C_SILVER := Color("#c9cede")
const C_WHITE := Color("#f6f4fb")
const C_FIELD_2 := Color("#342b66")
const C_CAB := Color("#d81b70")
const C_CAB_IN := Color("#17142b")
const C_FIELD := Color("#2b2456")
const C_GRID := Color(0.9, 0.86, 1.0, 0.07)
# 魔王關配色：暗酒紅底、火紅光、血紅斜線
const C_BOSS_BG := Color("#300b18")
const C_BOSS_RAY := Color(1.0, 0.30, 0.28, 0.14)
const C_BOSS_GRID := Color(1.0, 0.44, 0.44, 0.12)
const C_BOSS_RED := Color("#e8273a")
const C_BOSS_DEEP := Color("#46040f")
const C_NEON := Color("#5fe3e8")
const C_WARM := Color("#ffd23f")
const C_MAGENTA := Color("#d81b70")
const C_TEXT := Color("#f6f4fb")
const C_DIM := Color("#c9cede")
const C_DIMMER := Color("#8d84ad")
const C_INK := Color("#17142b")

const HAND_Y := 1150.0
const TILE_H := 74.0
const BTN_MAIN := Rect2(250, 1236, 220, 50)
const INFO_BOX := Rect2(40, 1236, 196, 50)
const SCORE_BOX := Rect2(484, 1236, 196, 50)
const SHOT_BAR := Rect2(40, 1300, 640, 100)   # 算式條（接力 × 聲勢 ＝ 這投分數）：運行與結算時固定在畫面底部
# 商店版面（v4.13）
const SHOP_CARD_W := 300.0
const SHOP_CARD_H := 148.0
const SHOP_DESC := Rect2(90, 72, 196, 66)   # 貨架卡的說明區（相對卡片左上角）
const SHOP_DESC_FS := 9
const SHOP_ROW0 := 302.0
const SHOP_ROW_GAP := 152.0
const SHOP_REROLL := Rect2(46, 1036, 190, 56)
const SHOP_LEAVE := Rect2(424, 1036, 250, 56)
const SHOP_SELL := Rect2(250, 1036, 160, 56)     # 送走夥伴：夾在翻垃圾桶與出發之間
const SELL_PANEL := Rect2(30, 290, 660, 500)     # 送走清單：打開時取代貨架區
# 抗爭道具（v4.65）的補給站與戰利品版面
const RELIC_CARD_Y := 764.0      # 補給站道具貨架（2 格，夥伴貨架下方）
const RELIC_CARD_H := 84.0
const SHOP_HELD_Y := 856.0       # 補給站「道具架」那一列（可賣出、買架子）
const LOOT_HELD_Y := 812.0       # 戰利品畫面的道具架列
const HELD_SZ := 40.0
const HELD_STEP := 46.0
const SHELF_BTN := Rect2(446, 858, 234, 44)
const LOOT_SKIP := Rect2(190, 1010, 340, 60)
const HUD_RELIC_SZ := 32.0       # HUD 道具架徽章
const HUD_RELIC_STEP := 38.0
const HUD_RELIC_AT := Vector2(158, 99)        # 第 1 格左上角（「代幣」膠囊右邊）
# 頂部介面由上往下三列：資訊列 → 代幣＋道具架 → 魔王橫幅，再下面才是訊息膠囊。
# 右緣一律不超過 HUD_RIGHT：發射軌道的出口（含青色警示嘴與軌道上的小豬）最左到 x≈592，要留給它
const HUD_RIGHT := 584.0
const HUD_LEFT := 26.0
const HUD_BAR := Rect2(24, 14, 396, 76)       # v4.73：左側窄卡，右上留給球飛
const HUD_COIN := Rect2(26, 100, 122, 30)
const BOSS_BAR := Rect2(26, 138, 558, 74)     # 魔王橫幅（園方反撲＋突破線＋園方手段）
const BOSS_CHIP_X := 208.0                    # 橫幅內「園方手段」欄的起點
# 失敗／全破畫面的按鈕（v4.40）
const PRO_SKIP := Rect2(90, 1060, 240, 60)
const PRO_NEXT := Rect2(390, 1060, 240, 60)
const RES_RETRY := Rect2(130, 704, 220, 56)
const RES_MENU := Rect2(370, 704, 220, 56)
const LEVELCLEAR_WAIT := 2.2   # 達標畫面停留秒數，之後自動進商店
# 圖鑑版面（4 欄 × 7 列，一頁塞得下 26 種零件）
const CDX_COLS := 4
const CDX_W := 164.0
const CDX_H := 108.0  # v4.39：29 種動物要排 8 列，卡片壓矮一點才放得下
const CDX_X := 26.0
const CDX_Y := 200.0
const CDX_GAP := 4.0
const CDX_OPEN := Rect2(226, 792, 268, 46)
const CDX_BOTTOM := 1312.0  # 卡片區下緣：畫面加高到 1430 後往下用滿，39 張排 10 列也不必壓矮
const CDX_TAB_PARTS := Rect2(28, 1326, 154, 50)
const CDX_TAB_BALLS := Rect2(192, 1326, 154, 50)
const CDX_TAB_RELICS := Rect2(356, 1326, 154, 50)   # v4.67 抗爭道具頁
const CDX_BACK := Rect2(520, 1326, 172, 50)
const CDX_FOOT_Y := 1406.0
# 夥伴頁：卡高依說明行數決定，內容超過可視區就垂直捲動。
# 改欄數只動 CDX_P_COLS：1 欄用橫式卡（圖示在左、文字在右），2 欄以上用直式卡
const CDX_P_COLS := 1
const CDX_P_X := 16.0
const CDX_P_FULL := 652.0    # 整列寬，各欄平分
const CDX_P_GAP := Vector2(8, 12)
const CDX_P_PAD := 12.0      # 說明離卡片右緣（直式卡左右都是）
# 說明區左上角、字級、行距、卡片最矮高度；字級固定不縮，放不下就讓卡片變高
const CDX_P_WIDE := {"desc": Vector2(90, 36), "fs": 16, "line": 22.0, "min_h": 78.0}
const CDX_P_WIDE_NAME := 22   # 橫式卡名稱字級；分類與派遣點用 CDX_P_WIDE_SUB
const CDX_P_WIDE_SUB := 15
const CDX_P_TALL := {"desc": Vector2(12, 96), "fs": 20, "line": 26.0, "min_h": 0.0}
const CDX_VIEW := Rect2(0, 190, 674, 1122)      # 可視區：卡片的繪製與命中都裁在這裡面
const CDX_BAR_HIT := Rect2(674, 190, 46, 1122)  # 卷軸的抓取範圍（比畫出來的寬，手指才好按）
const CDX_BAR := Rect2(684, 194, 20, 1114)
const CDX_WHEEL := 130.0     # 滾輪一格捲多少

# 發射力道只有 10 個刻度（1～10 格），拉把會吸附到格子，比 0～100 好控制
const POWER_STEPS := 10
const SHAKE_FIRE := 1.2
const SHAKE_HIT := 2.0
const SHAKE_BIG := 3.6
const SHAKE_CAP := 6.5
const SHAKE_DECAY := 13.0
const FX_MAX := 420

var ui_font: Font = null
var cam: Camera2D = null
var board = null
var balls = null
var score = null
var deck = null
# v5.0 獅吼亂跑：紀錄動物「原位→新位」的拖影，讓玩家看見牠們是嚇跑的
var scramble_fx: Array = []
# v5.0 換位滑行：零件不是瞬間出現在新格，而是從舊格「快速滑」到新格（純視覺，碰撞已在新格）
const SLIDE_T := 0.26
var slides: Array = []  # {idx, vec, t0, dur}
# v5.0 微子彈時間：跨物種反應的時間戳與狀態
var react_times: Array = []
var slowmo_on := false
var overlay: Node2D = null
var fx_layer: FxLayer = null
var fx: Array = []
var floaters: Array = []
var sfx_words: Array = []
var shake_amp := 0.0
var shake_phase := 0.0

var state := "select"
# v5.1 隱藏測試關（F2 開關）：無限發射次數、無限派遣點、全部動物自由擺
var test_mode := false
var tools: Node2D = null        # 測試工具面板（test_tools.gd）：第一次開測試關才建立，關著時不起作用
var time_base := 1.0            # 平常的時間倍率：頓幀與微子彈時間乘在它上面、結束回到它（只有測試工具會改）
var school := "nail"
var level := 1
var level_score := 0.0
var target := TARGET_BASE
# 魔王關（v4.30）：每 BOSS_EVERY 關一次，目標更高＋隨機限制
var boss := false
var boss_mods: Array = []        # [{id, name, desc}]
var ban_rects: Array = []        # 禁放區（以格子座標存 Rect2）
var balls_max := BALLS_PER_LEVEL # 本關球數（魔王關可能減球）
var score_tax := 1.0             # 本關得分稅（魔王關可能打折）
var peg_extra := 0               # 魔王關「釘子密林」額外釘子
var hazard_extra := 0            # 魔王關「加裝設施」額外設施（v4.59）
var seal_count := 0              # 魔王關「終點站封條」封幾格（v4.59）
var hazard_new: Array = []       # 本關第一次出現的園方設施 id（開場卡顯示「園方新設施」）
var hover_seal := -1             # 游標停在哪一格被封住的終點站上（說明視窗用）

# 抗爭道具（v4.65，見 relic_db.gd）
var relics: Array = []           # 持有的道具 id（取得順序）
var relic_slots := RDB.SLOTS_START
var relic_shop: Array = []       # 補給站道具貨架 [{id, price, sold}]
var relic_rng := RandomNumberGenerator.new()
var loot_items: Array = []       # 魔王戰利品三選一（id）
var relic_fx := {}               # 觸發回饋：id → {t, text}
var relic_shot := {}             # v4.67 每投只觸發一次的道具（接力棒、全家福）：id → true（每隻小豬清空）
var miss_total := 0              # v4.67 本場沒進終點站的小豬數（傷疤徽章）
var relic_used := {}             # 每關限次的事件型道具：id → 已用次數（換關清空）
var eq_relay := 0                # 算式條上次顯示的接力（變了就彈一下）
var eq_relay_ms := 0
var relic_last_combo := 0        # 上一隻小豬結束時的接力（夜班交接簿；換關歸零）
var relic_sell_pick := -1        # 點了一下準備賣的道具架索引（再點一次才賣）
var relic_sell_note := ""        # 選取當下的「再點一次賣出」提示；提示消失或被別的訊息蓋掉，選取就失效
var hover_relic := ""            # 游標下的道具："held:i"／"shop:i"／"loot:i"
var relic_tip_pos := Vector2(-1, -1)   # 截圖測試用：指定道具說明視窗的錨點


# =====================================================================
# 魔王關（v4.30）：每兩關之後的第三關，目標更高＋隨機限制
# =====================================================================
func _roll_boss() -> void:
	boss = level % BOSS_EVERY == 0
	boss_mods = []
	ban_rects = []
	# 園長辦公室鑰匙（抗爭道具 balls）：每關多 N 隻，宵禁也多 N 隻
	var extra_balls := int(relic_mod("balls"))
	balls_max = BALLS_PER_LEVEL + extra_balls
	score_tax = 1.0
	peg_extra = 0
	hazard_extra = 0
	seal_count = 0
	if not boss:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 8200 + level * 17
	# 第 3 關 1 個、第 6 關 2 個、第 9 關 3 個限制（最後一關再加釘子密林）
	var n: int = clampi(level / BOSS_EVERY, 1, 3)
	var pool: Array = ["ban", "fewballs", "tax"]
	# v4.59：第 6 關起多一種可能的手段「加裝設施」（第 3 關照舊，抽到的限制不變）
	if level >= 2 * BOSS_EVERY:
		pool.append("hazards")
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	if level >= LEVELS:
		pool.append("pegs")
		n = pool.size()
	for i in n:
		var id := String(pool[i])
		match id:
			"ban":
				_add_ban_zone(rng)
				boss_mods.append({"id": id, "name": "封鎖線", "desc": "園方拉起封鎖線：紅色斜線區塊內不能擺夥伴"})
			"fewballs":
				balls_max = 3 + extra_balls
				boss_mods.append({"id": id, "name": "宵禁", "desc": "宵禁：本關只有 %d 隻小豬能出擊（突破線 -30%%）" % balls_max})
			"tax":
				score_tax = 0.85
				boss_mods.append({"id": id, "name": "管理費", "desc": "園方抽管理費：本關所有分數 -15%"})
			"pegs":
				peg_extra = 8
				boss_mods.append({"id": id, "name": "加裝鐵樁", "desc": "園方連夜加裝鐵樁：起始鐵樁多 8 根"})
			"hazards":
				hazard_extra = HAZARD_BOSS_EXTRA
				boss_mods.append({"id": id, "name": "加裝設施", "desc": "園方連夜加裝設施：本關多 %d 個園方設施" % HAZARD_BOSS_EXTRA})
	# v4.59：終點站封條只在魔王關，第 6 關起固定出現（第 6 關封 1 格、第 9 關封 2 格）
	if level >= int(DB.def("seal").get("unlock", 6)):
		seal_count = 1 if level < LEVELS else 2
		# v4.67 美工刀（抗爭道具 seal_less）：封條少 N 張，割光就不列這項手段
		seal_count = maxi(0, seal_count - int(relic_mod("seal_less")))
		if seal_count > 0:
			boss_mods.append({"id": "seal", "name": "終點站封條",
				"desc": "園方貼上封條：底部 %d 格終點站暫停服務，落進去 0 聲勢" % seal_count})


func _add_ban_zone(rng: RandomNumberGenerator) -> void:
	# 四種形狀：上橫帶／中橫帶／左直條／右直條（格子座標）
	var kind := rng.randi_range(0, 3)
	var rr: Rect2
	match kind:
		0:
			rr = Rect2(0, 4 * G.GS, G.COLS, 4 * G.GS)
		1:
			rr = Rect2(2 * G.GS, 9 * G.GS, G.COLS - 4 * G.GS, 4 * G.GS)
		2:
			rr = Rect2(0, 6 * G.GS, 4 * G.GS, 9 * G.GS)
		_:
			rr = Rect2(G.COLS - 4 * G.GS, 6 * G.GS, 4 * G.GS, 9 * G.GS)
	ban_rects.append(rr)


# =====================================================================
# 故事包裝（v4.43，見 STORY.md）：只換顯示文字，不碰數值與內部 id
# =====================================================================
# 九關起義路線（STORY.md 第 7 節）：魔王關的 who 是反派，line 是反派台詞
const STORY_LEVELS := [
	{"act": "第一幕：覺醒", "area": "兒童農場", "who": "", "line": "「第一隻小豬上膛。今晚，我們不當釘子。」"},
	{"act": "第一幕：覺醒", "area": "鳥園", "who": "", "line": "「天空的夥伴說，牠們看得到守衛在哪。」"},
	{"act": "第一幕：反撲", "area": "飼育中心", "who": "飼育組長「扣扣」", "line": "「誰准你們吃飽的？」"},
	{"act": "第二幕：蔓延", "area": "草原區", "who": "", "line": "「消息傳開了，整片草原都在等我們。」"},
	{"act": "第二幕：蔓延", "area": "夜行館", "who": "", "line": "「燈關了。剛好，牠們本來就看得見。」"},
	{"act": "第二幕：反撲", "area": "保全室", "who": "保全主任「哨子」", "line": "「全園宵禁！一隻都不准動！」"},
	{"act": "第三幕：解放", "area": "水族館", "who": "", "line": "「大海的夥伴已經準備好接住每一隻小豬。」"},
	{"act": "第三幕：解放", "area": "遊客中心", "who": "", "line": "「代幣都藏在這裡。搶回來，就是我們的。」"},
	{"act": "第三幕：反撲", "area": "園長辦公室", "who": "園長葛瑞德", "line": "「這座動物園是我的，你們也是。」"},
]
# 派系代表與口號（STORY.md 第 5 節），以流派 id 對應；SCHOOLS 的資料不動
const FACTIONS := {
	"nail": {"leader": "麻雀阿啾", "motto": "「一隻麻雀擋不住一顆球，但一百隻可以。」"},
	"split": {"leader": "兔媽媽", "motto": "「你們抓走一隻，我們就生出兩隻。」"},
	"mult": {"leader": "獅王", "motto": "「讓園方嚐嚐明星的分量。」"},
}
# 序章（STORY.md 2.1～2.3 濃縮）：[標題, 內文]
const PROLOGUE := [
	["金幣動物園", "「金幣動物園」表面上全家同樂，其實由園長葛瑞德一手掌控。他削減飼料、拆掉遮陽棚、把表演加倍，門票錢全拿去蓋自己的豪華辦公室。"],
	["動物彈珠台", "他最得意的新表演是三層樓高的「動物彈珠台」。動物被固定在機台裡當釘子和洞口，遊客投代幣、發射鋼珠，一場接一場砸在牠們身上。"],
	["豬老爹的夢", "兒童農場最老的豬老爹留下一個夢：「我們不是釘子，是住在這裡的居民。它要一顆球，我們就給它一顆球，只是這顆球會回頭撞人。」"],
	["起義", "胖得剛好可以滾的小豬圓仔接下了這個夢。閉園後，鋼珠全換成小豬，動物們接住小豬、再推給下一隻。聲勢夠大，就能衝破園方的防線。"],
]
# 結局（STORY.md 8.1／8.3）
const ENDING_WIN := ["園長辦公室的機台燈一盞一盞熄掉。", "圓仔從終點站滾出來，身上沾滿彩帶和代幣。",
	"動物們拆下圍欄，把招牌翻過來，在背面寫上：", "「動物的園區：住在這裡的，都是居民。」",
	"那一天，金幣動物園第一次沒有開門。"]
const ENDING_LOSE := "「這一次被抓回去了。但豬老爹的夢還在。」"
# 地下補給站浣熊阿撿的台詞（STORY.md 4.3）
const RACC_OPEN := "今晚的貨都是從遊客垃圾裡撿來的，新鮮得很。"
const RACC_BROKE := "代幣不夠喔，還差 %d。我也是要吃飯的。"
const RACC_REROLL := "等一下，我再翻一個垃圾桶。"
const RACC_RARE := "這隻我藏很久了，便宜你啦。"
const RACC_BUY := "成交。牠今晚就去機台值班。"
const RACC_SELL_OPEN := "想讓哪隻回老家休息？挑一隻，我幫你送。"
const RACC_SELL := "這隻我幫你送回老家，手續費 %d。"
const RACC_SELL_BROKE := "送牠回家的車錢還差 %d，我總不能用走的吧。"
const RACC_SELL_MIN := "都送光啦，機台上只剩小豬自己囉。"
# 抗爭道具（STORY.md 11.3）
const RACC_RELIC_BUY := "紀念品店的庫存，我改過了，保證好用。"
const RACC_RELIC_FULL := "架子滿了，先賣一件給我再說。"
const RACC_SHELF := "釘好了，多一格給你放。"
const RACC_SHELF_MAX := "再釘下去櫃子會垮啦。"
const RACC_RELIC_SELL := "二手價，別嫌。%d 代幣拿去。"
const RACC_RELIC_SELL_ASK := "真的要賣？再點一次。"
const INTRO_TIME := 2.6        # 關卡開場卡停留秒數（點一下或按鍵會提早淡出）
const INTRO_TIME_BOSS := 3.2
const INTRO_FADE := 0.35


func story_level(lv: int) -> Dictionary:
	return STORY_LEVELS[clampi(lv - 1, 0, STORY_LEVELS.size() - 1)]


func area_name(lv: int) -> String:
	return String(story_level(lv)["area"])


# 球種顯示名：「故事名・功能名」；彈珠 agent 的 pig_name 欄位不存在時只顯示原名
func _ball_name(id: String) -> String:
	var d: Dictionary = BDB.def(id)
	var nm := String(d.get("name", id))
	var pn := String(d.get("pig_name", ""))
	if pn == "" or pn == nm:
		return nm
	return "%s・%s" % [pn, nm]


# 短名：有故事名就只用故事名（清單、托盤用）
func _ball_short(id: String) -> String:
	var d: Dictionary = BDB.def(id)
	var pn := String(d.get("pig_name", ""))
	return pn if pn != "" else String(d.get("name", id))
var ball_index := 0
var ball_scores: Array = []
var level_scores: Array = []

var hand: Array = []
var drag_idx := -1
var drag_rot := 0
var drag_cell := Vector2i(-1, -1)
var drag_valid := false
var drag_region_ok := true      # 拖曳中的動物是否在自己的區域（空／陸／海）裡
# 放不下的說明：拖曳中每次重算；放開／轉向失敗後把標記多留一下（block_hint），手指移開才看得到
var drag_check := {}            # board.place_check() 的結果（ok／reason／idx／blockers／cells）
var drag_quiet := false         # 指標在手牌那一帶（要放回去）→ 不算放不下，不顯示原因
var block_hint := {}            # {check, rect, text}
var block_hint_t := 0.0
const BLOCK_HINT_LEN := 1.8
# v4.74：新增「點一下抓起、再點一下放下」的擺放方式（跟原本按住拖曳並存）
var drag_tap_ok := false        # 手牌按著還沒移動 → 放開就進入抓著模式
var drag_press_pos := Vector2.ZERO
var drag_press_ms := 0
var drag_hold := false          # 抓著中：跟著滑鼠跑，點一下才放下
var place_left := DB.DISPATCH_DEFAULT   # 本隻小豬剩下的派遣點
var place_extra := 0   # 額外派遣點（獎勵用，目前沒有來源；每顆球加在派系預算上）
var move_idx := -1
var move_rot := 0
var rot_rep := 0.0             # Q／E 長按旋轉的間隔計時
var move_origin := Vector2i(-1, -1)
# 觸控旋轉：在盤面動物上「點一下」（沒拖動就放開）＝原地轉 45 度；手機沒有 Q／E 和滾輪
var move_press_pos := Vector2.ZERO
var move_press_ms := 0
# v4.75：盤面上的夥伴也套用「點一下抓起、再點一下放下」
var move_tap_ok := false        # 按著還沒移動 → 放開就進入搬動抓取模式
var move_hold := false          # 抓著中：跟著滑鼠跑，點一下才放下
var move_rot0 := 0              # v4.75：抓起當下的角度（判斷「原地點一下」要不要轉 45°）
const TAP_ROT_STEP := 45
const TAP_MAX_DIST := 10.0
const TAP_MAX_MS := 350
# v4.51：在球種托盤／拉把上按下、底下剛好有夥伴 → 先記著；拖超過 TAP_MAX_DIST 才開始搬牠（輕點仍是看球說明）
var pend_move_idx := -1
var pend_move_pos := Vector2.ZERO

var aim_t := 0.0
var pull := 0.0          # 拉把拉伸量 0..1（力道）
var pull_auto := true    # true = 程式自動拉到底（鍵盤／按鈕／測試）
var pull_drag := false   # true = 玩家正在拖曳拉把
var hover_idx := -1
var hover_card := -1
var tip_pos := Vector2(-1, -1)   # 截圖測試用：指定說明視窗的游標位置
var state_t := 0.0
var message := ""
var message_t := 0.0
# --- 金幣與商店（v4.13）---
var coins: Array = []          # 盤面上的金幣 {p, val, ph, big}
var coin_total := 0            # 手上的金幣（跨關累積）
var coin_taken := 0            # 本關已撿到的金幣（只給結算顯示）
var part_coin := {}            # v4.70 水獺：零件索引 → 本關已生的代幣（每關上限 coin_cap）
var shop_items: Array = []     # 商店貨架 [{kind, id, price, sold}]
var shop_note := ""
var shop_note_t := 0.0
var shop_rng := RandomNumberGenerator.new()   # 商店洗牌用：開店時以關卡重設種子，同一關貨架可重現
var sell_open := false         # 送走清單是否打開（v4.52）
var sell_count := 0            # 本次進店已送走幾張（離店／下次進店歸零）
var sell_board_skip := {}      # 送走的是機台上的圖紙：id → 張數，進新關回收圖紙時跳過
# 圖鑑（v4.15）：把 26 種零件與 12 種球種整理成兩頁卡片
var codex_tab := 0             # 0=零件 1=球種 2=抗爭道具（v4.67）
var codex_back := "select"     # 從哪裡打開的，關掉時回去
var cdx_scroll := 0.0          # 夥伴頁捲動量（0～_codex_scroll_max()）；開名冊時歸零，切分頁保留
var cdx_grab := ""             # 夥伴頁按住的東西："press" 還沒超過位移門檻、"drag" 拖內容、"bar" 拖卷軸
var cdx_grab_pos := Vector2.ZERO
var cdx_grab_from := 0.0       # 按下時的捲動量；拖卷軸時是指標離滑塊上緣多遠
var cdx_cols := CDX_P_COLS     # 夥伴頁欄數（測試會換成別的欄數檢查，換完要清 cdx_layout）
var cdx_layout := {}           # 夥伴頁排版快取（說明是固定資料，只算一次）
var codex_list: CodexLayer = null   # 夥伴卡片（裁切在 CDX_VIEW）
var codex_tip: CodexLayer = null    # 疊在卡片上面的說明視窗與 debug 面板
var debug := false
var total_hits := 0
var total_splits := 0
var shot_paths: Array = []
var show_path := true          # 是否顯示前幾次球路（P 鍵切換）
var combo_lv := 0              # 目前連擊燃燒階級（10／20／30／50）
var flame_tick := 0
# 特殊球種（v4.14）：開局 5 顆全部是基本珠，球種只能去商店解鎖。
# 每關依「已解鎖的球種」抽最多 3 種塞進 5 顆球的球組，其餘是基本珠。
var loadout: Array = []
var ball_pool: Array = []          # 已解鎖的特殊球種 id
const MAX_BALL_TYPES := 3
const BALL_COST := {
	"confetti": 100, "bag": 170, "blade": 160, "spider": 140, "hive": 170,
	"beat": 140, "ember": 160, "mult": 200, "coin": 220, "fuse": 160, "lucky": 200,
}
var confetti_marks: Array = [] # 彩帶 {p, used, life, fx}
var ember_marks: Array = []    # 火痕 {p, used, life, fx}
var web_shots: Array = []      # 蜘蛛絲殘影 {a, b, t}
var zaps: Array = []           # 電擊柵欄的放電（純畫面，HAZ.zap 畫）：{ball, idx, …}，每隻小豬最多一個
const ZAP_MAX := 6             # 同時最多幾個；超過 ZAP_FULL 個時全部改畫簡化版
const ZAP_FULL := 2
var hover_ball := -1           # 游標停在 HUD 球數列上（顯示球種說明）
var hover_btn := ""            # 游標下可按的按鈕（v4.40）："fire"、"shop:2"、"retry"…；停用的按鈕不算
var hover_shop := -1           # 游標下的商店零件卡索引（給說明視窗用）
var _cursor_shape := Input.CURSOR_ARROW
var ball_tip_pos := Vector2(-1, -1)
# 發射鏡頭：放大倍率與平滑速度（結算後自動縮回 1.0）
const CAM_FLIGHT_ZOOM := 1.35
const CAM_SMOOTH := 5.0
var cam_zoom := 1.0
var cam_focus := Vector2(360.0, 640.0)
# 達標爆牌：-1 表示沒觸發，>=0 是經過秒數
var gate_t := -1.0
var intro_t := 0.0   # 關卡開場卡剩餘秒數（v4.43；魔王關是反派台詞＋紅色警報）
var intro_len := INTRO_TIME
var prologue_page := 0          # 序章第幾張卡（state == "prologue"）
var prologue_seen := false
var racc_line := ""             # 浣熊阿撿現在說的話
var racc_t := 0.0               # 阿撿說話後嘴巴動的秒數
var hover_codex := -1           # 游標下的陣線名冊卡片索引
# 擊中頓幀：把時間放慢 50～80 毫秒，打擊感更重
const HIT_STOP_SCALE := 0.30
var hit_stop_until := 0


func _ready() -> void:
	cam = Camera2D.new()
	cam.position = Vector2(G.VIEW_W * 0.5, G.VIEW_H * 0.5)
	add_child(cam)
	board = BoardScript.new()
	add_child(board)
	score = ScoreScript.new()
	balls = BallScript.new()
	balls.setup(self, board, score)
	add_child(balls)
	fx_layer = FxLayer.new()
	add_child(fx_layer)
	overlay = Overlay.new()
	overlay.host = self
	add_child(overlay)
	codex_list = CodexLayer.new()
	codex_list.host = self
	overlay.add_child(codex_list)
	codex_tip = CodexLayer.new()
	codex_tip.host = self
	codex_tip.tips = true
	overlay.add_child(codex_tip)
	seed(Time.get_ticks_usec())
	# 直接執行遊戲（Game.tscn 是主場景）才先播序章；測試場景把遊戲掛在 SubViewport 底下，維持封面
	if get_parent() == get_tree().root and not prologue_seen:
		state = "prologue"
		prologue_page = 0
	queue_redraw()


# 頓幀或微子彈時間途中關閉場景：時間倍率是引擎全域的，要還回去（測試工具在自己的 _exit_tree 還原倍速）
func _exit_tree() -> void:
	Engine.time_scale = 1.0


# =====================================================================
# 流程
# =====================================================================
func _note_reaction() -> void:
	# v5.0 防死鎖④ 微子彈時間：0.2 秒內觸發 ≥3 個跨物種反應 → 0.2x 慢動作 0.3 秒
	var now := Time.get_ticks_msec()
	react_times.append(now)
	while react_times.size() > 0 and now - int(react_times[0]) > 200:
		react_times.pop_front()
	if react_times.size() >= 3 and not slowmo_on and not _time_locked():
		_slowmo()
		react_times.clear()


func _slowmo() -> void:
	slowmo_on = true
	Engine.time_scale = 0.2 * time_base
	if overlay != null:
		_add_float(Vector2(G.VIEW_W * 0.5, G.FY0 + 300.0), "連鎖反應！", Color("#ffe066"), 26)
	await get_tree().create_timer(0.3, true, false, true).timeout
	Engine.time_scale = time_base
	slowmo_on = false


# =====================================================================
# v5.1 隱藏測試關（F2）：無限發射次數、無限派遣點、全部動物自由擺
# =====================================================================
const TEST_DISPATCH := 999
const TEST_HAND := 8      # 一頁 8 張（約 76px 寬，字還讀得清楚）；[ ] 或 Tab 換頁

var test_page := 0
var _test_pool_cache: Array = []


# 固定種子時不放慢時間：頓幀與微子彈時間照真實時間計，會讓同樣的投法跑出不同路線
func _time_locked() -> bool:
	return test_mode and tools.seeded


# 測試關可擺的全部零件：所有夥伴卡（含終點站與效果帶），照 天空→陸地→海洋→其他 排好
func test_pool() -> Array:
	if not _test_pool_cache.is_empty():
		return _test_pool_cache
	var order := {"sky": 0, "land": 1, "sea": 2}
	var rows: Array = []
	for id in DB.card_ids():
		var sid := String(id)
		var d: Dictionary = DB.def(sid)
		rows.append({"id": sid, "reg": int(order.get(String(d.get("region", "")), 3)),
			"w": int(d.get("w", 1)) * int(d.get("h", 1)), "nm": String(d.get("name", sid))})
	rows.sort_custom(func(a, b):
		if int(a["reg"]) != int(b["reg"]):
			return int(a["reg"]) < int(b["reg"])
		if int(a["w"]) != int(b["w"]):
			return int(a["w"]) < int(b["w"])
		return String(a["nm"]) < String(b["nm"]))
	for r in rows:
		_test_pool_cache.append(String(r["id"]))
	return _test_pool_cache


func test_pages() -> int:
	return maxi(1, int(ceil(float(test_pool().size()) / float(TEST_HAND))))


func _refill_hand_test() -> void:
	hand.clear()
	var pool := test_pool()
	test_page = wrapi(test_page, 0, test_pages())
	var start := test_page * TEST_HAND
	for i in TEST_HAND:
		var k := start + i
		if k >= pool.size():
			break
		hand.append({"id": String(pool[k]), "placed": false, "part": -1})


func _test_flip(d: int) -> void:
	if not test_mode:
		return
	test_page = wrapi(test_page + d, 0, test_pages())
	_refill_hand_test()
	message = "測試關：第 %d/%d 頁手牌（[ ] 或 Tab 換頁）" % [test_page + 1, test_pages()]
	message_t = 2.2
	queue_redraw()


func _toggle_test() -> void:
	if tools == null:
		tools = TestTools.new()
		add_child(tools)
		tools.setup(self)
	test_mode = not test_mode
	if test_mode:
		tools.enable()
	else:
		tools.disable()
	if test_mode:
		test_page = 0
		var sc: String = school if school != "" else String(DB.SCHOOLS[0]["id"])
		start_run(sc)
		balls_max = TEST_DISPATCH
		place_left = TEST_DISPATCH
		message = "★隱藏測試關★ 無限發射・派遣點 ∞・全部動物（[ ] 或 Tab 換頁，F2 關閉）"
		message_t = 6.0
	else:
		start_run(school if school != "" else String(DB.SCHOOLS[0]["id"]))
		message = "隱藏測試關關閉（重開一局普通局）"
		message_t = 2.4
	queue_redraw()


func start_run(school_id: String) -> void:
	school = school_id
	# 上一局還在飛的小豬全部移除，不會在新局結算、計分或分裂；獅吼換位的滑行殘影也一起清掉
	if balls != null:
		balls.clear_all()
	scramble_fx.clear()
	slides.clear()
	# v5.0 微子彈時間：開新局一定把時間縮放歸零，免得慢動作卡住整局
	Engine.time_scale = time_base
	slowmo_on = false
	react_times.clear()
	# 上一局殘留的手牌要丟掉，不然 _refill_hand 會把它們塞進新派系的棄牌區（v4.53 修正）
	hand.clear()
	deck = DeckScript.new(DB.deck_for(school_id))
	level = 1
	level_score = 0.0
	level_scores.clear()
	gate_t = -1.0
	ball_scores.clear()
	score.reset_run()
	total_hits = 0
	total_splits = 0
	place_extra = 0
	coin_total = 0
	ball_pool.clear()
	shop_items.clear()
	shop_note = ""
	sell_open = false
	sell_count = 0
	sell_board_skip.clear()
	relics.clear()
	relic_slots = RDB.SLOTS_START
	miss_total = 0
	relic_shop.clear()
	loot_items.clear()
	relic_fx.clear()
	relic_sell_pick = -1
	_sync_relics()
	_start_level()
	if test_mode:
		balls_max = TEST_DISPATCH
		level_score = 0.0
		place_left = TEST_DISPATCH


func _start_level() -> void:
	# 進新關卡＝機台清空，擺在場上的零件圖紙全部回到牌庫（跨關不會少牌）
	if level > 1 and deck != null and board != null:
		var back: Array = []
		for p in board.parts:
			# 收回手牌的夥伴（v4.53）已經不在機台上，圖紙在手牌／棄牌裡，不能再算一次
			if not bool(p.get("seed", false)) and board.alive(p):
				var pid := String(p["id"])
				# 在補給站送走的機台圖紙不回牌庫（v4.52）
				if int(sell_board_skip.get(pid, 0)) > 0:
					sell_board_skip[pid] = int(sell_board_skip[pid]) - 1
					continue
				back.append(pid)
		if back.size() > 0:
			deck.add(back)
		# 進新關卡也把棄牌區洗回牌庫：換關後每個零件都回到抽牌循環
		deck.reshuffle()
	sell_board_skip.clear()
	# 牌庫洗牌改用關卡種子（含第 1 關），同一關、同樣的購買順序會抽到相同的手牌
	if deck != null:
		deck.reseed(DECK_SEED_BASE + level * DECK_SEED_STEP)
	board.reset()
	balls.digs.clear()   # 鼴鼠的臨時洞口只在當關有效（換關、開新局都清空）
	shot_paths.clear()
	combo_lv = 0
	confetti_marks.clear()
	ember_marks.clear()
	web_shots.clear()
	zaps.clear()
	# 魔王關：先決定本關的限制，再撒釘子與金幣
	_roll_boss()
	intro_len = INTRO_TIME_BOSS if boss else INTRO_TIME
	intro_t = intro_len
	# 起始釘子就是「可破壞的釘子」，不再另外撒木箱路障
	if not (test_mode and tools.no_pegs):
		_seed_base_pegs()
	_seed_slots()
	# 測試關：不撒園方設施與金幣，盤面乾淨好擺；從測試工具切關時才照關卡撒
	if test_mode and not tools.wants_field():
		coins.clear()
		hazard_new.clear()
	else:
		_seed_hazards()
		_seed_coins()
	relic_used.clear()
	relic_last_combo = 0
	_sync_relics()
	# 抗爭道具的開局事件（油漆桶）：放在封條之後，封條的抽選不受道具影響
	_relic_event("level_start")
	loadout = _roll_loadout()
	target = level_target(level, boss, _has_boss_mod("fewballs"))
	level_score = 0.0
	ball_index = 0
	coin_taken = 0
	part_coin.clear()
	gate_t = -1.0
	ball_scores.clear()
	_begin_ball()


# 突破線（v4.65）：TARGET_BASE × TARGET_GROW^(關-1)；
#   每過一個章節基礎再 ×ACT_MUL；魔王關另外 ×BOSS_TARGET_MUL（宵禁再 ×CURFEW_TARGET_MUL）
func level_target(lv: int, is_boss: bool, curfew: bool = false) -> float:
	var base_t := TARGET_BASE * pow(TARGET_GROW, float(lv - 1)) * act_mul(lv)
	if is_boss:
		return roundf(base_t * BOSS_TARGET_MUL * (CURFEW_TARGET_MUL if curfew else 1.0))
	return roundf(base_t)


# 章節倍率：前面每打倒一個魔王 ×ACT_MUL
func act_mul(lv: int) -> float:
	return pow(ACT_MUL, float((lv - 1) / BOSS_EVERY))


func _has_boss_mod(id: String) -> bool:
	for m in boss_mods:
		if String(m.get("id", "")) == id:
			return true
	return false


# 每關的球種組：5 顆球，開局全是基本珠；商店解鎖的球種每關最多上場 3 種
func _roll_loadout() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9900 + level * 37 + ball_pool.size() * 5
	var arr: Array = []
	for i in range(maxi(BALLS_PER_LEVEL, balls_max)):
		arr.append(BDB.BASIC)
	var pool: Array = ball_pool.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var used: Array = []
	var n := mini(MAX_BALL_TYPES, mini(balls_max - 1, pool.size()))
	for i in range(n):
		var id := String(pool[i])
		var slot := rng.randi_range(0, balls_max - 1)
		if used.has(slot):
			for k in range(balls_max):
				if not used.has(k):
					slot = k
					break
		used.append(slot)
		arr[slot] = id
	return arr


func cur_ball_type() -> String:
	if test_mode and tools.ball_type != "":
		return tools.ball_type
	if ball_index >= 0 and ball_index < loadout.size():
		return String(loadout[ball_index])
	return BDB.BASIC


func _seed_base_pegs(salt := 0) -> void:
	# 起始只給 3～7 顆「可破壞的釘子」：隨機分布、彼此至少隔一格，其餘全靠玩家自己蓋。
	# 用關卡當亂數種子，同一關重跑時位置不變（方便測試重現）。
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + level * 13 + salt * 1009   # salt 只有測試工具的「重灑」會給
	var want := rng.randi_range(3, 7) + peg_extra
	var placed: Array = []
	var tries := 0
	while placed.size() < want and tries < 600:
		tries += 1
		var cx := rng.randi_range(0, G.COLS - 1)
		var cy := rng.randi_range(5 * G.GS, 14 * G.GS)
		if board.blocked_cell(cx, cy):
			continue
		var ok := true
		for q in placed:
			if absi(int(q.x) - cx) + absi(int(q.y) - cy) < 3 * G.GS:
				ok = false
				break
		if not ok:
			continue
		placed.append(Vector2i(cx, cy))
		board.place_seed("stone", cx, cy)


# =====================================================================
# 園方設施（v4.59，見 HAZARDS_DESIGN.md）：每關用關卡種子撒放，同一關可重現
# =====================================================================
func hazard_count_for(lv: int) -> int:
	return int(HAZARD_COUNT[clampi(lv - 1, 0, HAZARD_COUNT.size() - 1)])


# 第 lv 關已解鎖、可以撒在盤面上的設施種類
func hazard_pool(lv: int) -> Array:
	var out: Array = []
	for id in DB.HAZARD_FIELD_IDS:
		if int(DB.def(String(id)).get("unlock", 99)) <= lv:
			out.append(String(id))
	return out


func _seed_hazards() -> void:
	hazard_new.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = HAZARD_SEED_BASE + level * HAZARD_SEED_STEP
	var want := hazard_count_for(level) + hazard_extra
	var pool := hazard_pool(level)
	if want > 0 and pool.size() > 0:
		# 這關剛解鎖的種類先各放一個，開場卡說的「園方新設施」才一定看得到
		var queue: Array = []
		for id in pool:
			if int(DB.def(String(id))["unlock"]) == level:
				queue.append(id)
		while queue.size() < want:
			queue.append(_pick_hazard(rng, pool))
		queue = queue.slice(0, want)
		var rects: Array = []
		for id in queue:
			if _place_hazard(rng, String(id), rects) and int(DB.def(String(id))["unlock"]) == level \
					and not hazard_new.has(id):
				hazard_new.append(id)
	# 終點站封條：挑倍率 ×1 以上的格子封住（封 ×0.5 的爛格子等於沒封）
	board.slot_seals.clear()
	if seal_count > 0:
		var srng := RandomNumberGenerator.new()
		srng.seed = SEAL_SEED_BASE + level * SEAL_SEED_STEP
		var cand: Array = []
		for i in G.LAND_CELLS:
			if i >= board.slot_muls.size() or float(board.slot_muls[i]) >= 0.99:
				cand.append(i)
		for i in range(cand.size() - 1, 0, -1):
			var j := srng.randi_range(0, i)
			var tmp = cand[i]
			cand[i] = cand[j]
			cand[j] = tmp
		for k in mini(seal_count, cand.size()):
			board.slot_seals[int(cand[k])] = true
		if int(DB.def("seal").get("unlock", 6)) == level:
			hazard_new.append("seal")
	if debug:
		print("HAZARDS L%d %s seals=%s new=%s" % [level, str(hazard_ids()), str(board.slot_seals.keys()), str(hazard_new)])


func _pick_hazard(rng: RandomNumberGenerator, pool: Array) -> String:
	var total := 0
	for id in pool:
		total += int(DB.def(String(id)).get("weight", 1))
	var roll := rng.randi_range(1, maxi(1, total))
	for id in pool:
		roll -= int(DB.def(String(id)).get("weight", 1))
		if roll <= 0:
			return String(id)
	return String(pool[0])


# 撒一個設施：遵守區域、避開鐵樁／發射弧／發射口正下方／禁放區，彼此至少隔 HAZARD_GAP 個設計格
func _place_hazard(rng: RandomNumberGenerator, id: String, rects: Array) -> bool:
	var d: Dictionary = DB.def(id)
	var rr := DB.region_rows(id)
	var r_lo := maxi(rr.x, 2 * G.GS)
	var r_hi := mini(rr.y, G.ROWS - 4 * G.GS)
	var rots: Array = d.get("rots", [0])
	var gap := HAZARD_GAP * G.GS
	# v4.72：球從上方軌道掉進鳥園，落點大約在第 12～23 欄之間；
	# 設施別擋在這條「落球走廊」最上面兩列，免得一開場就被固定接走。
	var launch := Rect2i(10, 0, 16, 2 * G.GS)
	for _try in 400:
		var rot := int(rots[rng.randi_range(0, rots.size() - 1)])
		var fp: Vector2i = board.foot(id, rot)
		if r_hi - fp.y < r_lo:
			return false
		# 平放的長條外框修正後多一格；抽籤範圍與間距照原本的寬度算，既有關卡的設施才會留在原處（只差半格）
		var flat := 1 if String(d["shape"]) == "rect" and rot % 180 == 0 else 0
		var cx := mini(rng.randi_range(0, G.COLS - fp.x + flat), G.COLS - fp.x)
		var cy := rng.randi_range(r_lo, r_hi - fp.y)
		var cell := Rect2i(cx, cy, fp.x - flat, fp.y)
		if cell.intersects(launch):
			continue
		if not board.can_place(id, cx, cy, fp.x, fp.y, -1, rot):
			continue
		if _ban_blocked(cx, cy, fp.x, fp.y):
			continue
		# 鐵樁不佔格：穿過型設施也不要壓在鐵樁上（看起來像同一格兩樣東西）
		if _stone_near(cx - 1, cy - 1, fp.x - flat + 2, fp.y + 2):
			continue
		var ok := true
		for q in rects:
			if (q as Rect2i).grow(gap).intersects(cell):
				ok = false
				break
		if not ok:
			continue
		rects.append(cell)
		board.place_hazard(id, cx, cy, rot)
		return true
	return false


func _stone_near(cx: int, cy: int, w: int, h: int) -> bool:
	var area := G.cell_rect(cx, cy, w, h)
	for p in board.parts:
		if board.alive(p) and bool(p.get("seed", false)) and not bool(p.get("hazard", false)) \
				and board.raw_rect_of(p).intersects(area):
			return true
	return false


# 盤面上活著的設施 id（測試與除錯用）
func hazard_ids() -> Array:
	var out: Array = []
	for p in board.parts:
		if board.alive(p) and bool(p.get("hazard", false)):
			out.append(String(p["id"]))
	return out


func _is_hazard(idx: int) -> bool:
	return idx >= 0 and idx < board.parts.size() and bool(board.parts[idx].get("hazard", false))


# 派遣點上限＝派系上限＋額外派遣點（v4.56：點數會留到下一隻小豬，但不能超過上限）
func place_cap() -> int:
	if test_mode:
		return TEST_DISPATCH
	return DB.dispatch_of(school) + place_extra + int(relic_mod("dispatch_cap"))


# 這隻小豬開始時的派遣點：每關第 1 隻給開局點數，之後每隻補充 gain 點、累積到上限為止
func _dispatch_for_ball() -> int:
	if test_mode:
		return TEST_DISPATCH
	if ball_index == 0:
		return mini(place_cap(), DB.dispatch_start_of(school) + place_extra + int(relic_mod("dispatch_start")))
	return mini(place_cap(), place_left + DB.dispatch_gain_of(school) + int(relic_mod("dispatch_gain")))


# 手牌第 i 張是否還能擺：沒擺過、而且耗費不超過剩下的派遣點
func can_afford(i: int) -> bool:
	if i < 0 or i >= hand.size() or bool(hand[i]["placed"]):
		return false
	return DB.dp(String(hand[i]["id"])) <= place_left


# 把手牌第 i 張標成已擺（扣派遣點，記下實際花的點數以便退點）
func _mark_placed(i: int, part_idx: int) -> void:
	var cost := DB.dp(String(hand[i]["id"]))
	hand[i]["placed"] = true
	hand[i]["part"] = part_idx
	hand[i]["spent"] = cost
	place_left = maxi(0, place_left - cost)


# 盤面上第 part_idx 隻夥伴是不是這隻小豬剛從手牌擺上去的（是就回傳手牌位置，可收回退點）
func _hand_owner(part_idx: int) -> int:
	if part_idx < 0:
		return -1
	for i in hand.size():
		if bool(hand[i]["placed"]) and int(hand[i]["part"]) == part_idx:
			return i
	return -1


# 收回本球剛擺的夥伴：從機台拿掉、回到手牌、退還派遣點
func return_to_hand(part_idx: int) -> bool:
	var hi := _hand_owner(part_idx)
	if hi < 0:
		return false
	board.remove_idx(part_idx)
	hand[hi]["placed"] = false
	hand[hi]["part"] = -1
	place_left = mini(place_cap(), place_left + int(hand[hi].get("spent", DB.dp(String(hand[hi]["id"])))))
	hand[hi]["spent"] = 0
	return true


func _hand_panel() -> Rect2:
	return Rect2(32, HAND_Y - 20.0, 656, TILE_H + 26.0)


# 底部終點站倍率：SLOT_MULS 以關卡種子洗牌，同一關可重現（v4.56）
func _seed_slots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6100 + level * 31
	var arr: Array = SLOT_MULS.duplicate()
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	board.slot_muls = arr


func _slot_text(m: float) -> String:
	if is_equal_approx(m, roundf(m)):
		return "×%d" % int(m)
	if is_equal_approx(m * 10.0, roundf(m * 10.0)):
		return "×%.1f" % m
	return "×%.2f" % m


# 說明視窗的尺寸：照沒轉時的實際佔格換算成設計格，有半格才顯示小數
static func _size_text(d: Dictionary) -> String:
	var s := Vector2(PG.foot(d, 0)) / float(G.GS)
	var fmt := func(v: float) -> String: return "%d" % int(v) if is_equal_approx(v, roundf(v)) else "%.1f" % v
	return "%s×%s格" % [fmt.call(s.x), fmt.call(s.y)]


func _slot_color(m: float) -> Color:
	if m >= 1.99:
		return COMIC.RED
	if m >= 1.49:
		return COMIC.YEL
	if m >= 0.99:
		return C_SILVER
	return Color("#8a87a3")


# =====================================================================
# 金幣：每關隨機撒在盤面，彈珠「經過」才吃得到（不佔格線、不影響碰撞）
# =====================================================================
func _seed_coins() -> void:
	coins.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3100 + level * 29
	var want := rng.randi_range(COIN_MIN, COIN_MAX)
	var placed: Array = []
	var tries := 0
	while placed.size() < want and tries < 900:
		tries += 1
		var cx := rng.randi_range(0, G.COLS - 1)
		var cy := rng.randi_range(3 * G.GS, 15 * G.GS)
		if board.blocked_cell(cx, cy):
			continue
		if _ban_blocked(cx, cy, 1, 1):
			continue
		if _cell_has_part(cx, cy):
			continue
		var ok := true
		for q in placed:
			if absi(int(q.x) - cx) + absi(int(q.y) - cy) < 2 * G.GS:
				ok = false
				break
		if not ok:
			continue
		placed.append(Vector2i(cx, cy))
		var big := rng.randf() < COIN_BIG_RATE
		coins.append({
			"p": G.cell_center(float(cx), float(cy), 1.0, 1.0),
			"cell": Vector2i(cx, cy),
			"val": COIN_BIG if big else COIN_SMALL,
			"big": big, "ph": rng.randf() * TAU, "taken": false,
		})
	if debug:
		print("COINS %d value=%d" % [coins.size(), _coin_on_board()])


# 這個格子有沒有活著的零件（含起始釘）
func _cell_has_part(cx: int, cy: int) -> bool:
	for p in board.parts:
		if not board.alive(p):
			continue
		if cx >= int(p["cx"]) and cx < int(p["cx"]) + int(p["cw"]) \
				and cy >= int(p["cy"]) and cy < int(p["cy"]) + int(p["ch"]):
			return true
	return false


func _coin_at_cell(cx: int, cy: int, skip: int = -1) -> bool:
	for i in coins.size():
		if i == skip:
			continue
		var c: Dictionary = coins[i]
		if bool(c["taken"]):
			continue
		var cel: Vector2i = c["cell"]
		if cel.x == cx and cel.y == cy:
			return true
	return false


# 玩家把零件蓋在硬幣上時，把金幣挪到最近的空格，不要讓它埋在零件裡
func _relocate_coins_under(cx: int, cy: int, w: int, h: int) -> void:
	for i in range(coins.size() - 1, -1, -1):
		var c: Dictionary = coins[i]
		if bool(c["taken"]):
			continue
		var cel: Vector2i = c["cell"]
		if cel.x < cx or cel.x >= cx + w or cel.y < cy or cel.y >= cy + h:
			continue
		var spot := _coin_free_spot(cx + w / 2, cy + h / 2, i)
		if spot.x < 0:
			coins.remove_at(i)
			continue
		c["cell"] = spot
		c["p"] = G.cell_center(float(spot.x), float(spot.y), 1.0, 1.0)


func _coin_free_spot(near_x: int, near_y: int, skip: int = -1) -> Vector2i:
	for r in range(1, 7):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cx := near_x + dx
				var cy := near_y + dy
				if cx < 0 or cy < 0 or cx >= G.COLS or cy >= G.ROWS:
					continue
				if cy < 2 or board.blocked_cell(cx, cy):
					continue
				if _cell_has_part(cx, cy) or _coin_at_cell(cx, cy, skip):
					continue
				return Vector2i(cx, cy)
	return Vector2i(-1, -1)


func _coin_on_board() -> int:
	var v := 0
	for c in coins:
		if not bool(c["taken"]):
			v += int(c["val"])
	return v


# 彈珠經過就吃金幣（金幣珠吃雙倍）
func _collect_coins() -> void:
	var arr: Array = balls.balls
	for i in range(coins.size() - 1, -1, -1):
		var c: Dictionary = coins[i]
		if bool(c["taken"]):
			continue
		var cp: Vector2 = c["p"]
		var got := false
		var cmul := 1
		var by_name := ""
		for b in arr:
			if not is_instance_valid(b) or bool(b.get_meta("settled")):
				continue
			var br := float(b.get_meta("br"))
			if b.position.distance_to(cp) <= br + 13.0:
				# 球種的撿金幣倍率（金幣珠 coin_mul 2）
				var bid := String(b.get_meta("btype"))
				cmul = int(BDB.param(bid, "coin_mul", 1))
				by_name = String(BDB.def(bid).get("name", ""))
				got = true
				break
		if not got:
			continue
		c["taken"] = true
		var val := int(c["val"]) * cmul * (1 + int(relic_mod("coin_mul")))
		if relic_mod("coin_mul") > 0.0:
			_relic_pulse_mod("coin_mul")
		coin_total += val
		coin_taken += val
		score.add_combo(1)
		var label := "+%d 代幣" % val
		if cmul > 1:
			label = "%s！+%d 代幣" % [by_name, val]
		_add_float(cp, label, COMIC.YEL, 15)
		_add_fx(cp, Vector2.ZERO, 0.45, COMIC.YEL, 26.0, "ring")
		_add_fx(cp, Vector2.ZERO, 0.5, Color("#fff3b0"), 12.0, "spark")
		_add_shake(SHAKE_HIT * 0.30)


func _begin_ball() -> void:
	# v4.17：每回合從牌庫抽 4 張（不足 4 張就只抽剩下的；牌庫空了才把棄牌洗回）
	_refill_hand()
	place_left = _dispatch_for_ball()
	if ball_index > 0:
		_relic_pulse_mod("dispatch_gain")
	score.begin_shot()
	# 抗爭道具：每隻小豬的起始接力（哨子）與起始倍率（紙糊皇冠）
	score.add_combo(int(relic_mod("combo_start")))
	score.ball_mult = minf(score.mult_cap, 1.0 + relic_mod("mult_start"))
	relic_shot.clear()
	score.flat_pts = _relic_flat_pts()
	_relic_event("ball_begin")
	combo_lv = 0
	state = "build"
	state_t = 0.0
	message = "%s　小豬 %d/%d｜%s　派遣點 %d/%d" % [
		area_name(level), ball_index + 1, balls_max,
		_ball_name(cur_ball_type()), place_left, place_cap()]
	message_t = 3.4
	# 魔王關：開球時把本關限制全部列出來
	if boss:
		var tags: Array = []
		for m in boss_mods:
			tags.append(String(m["name"]))
		message = "★園方反撲★ 突破線 %d｜%s" % [int(target), String("・").join(tags)]
		message_t = 5.0
	queue_redraw()


# 這一投第 n 次（0 起算）獅吼換位的種子
func roar_seed(n: int) -> int:
	return ROAR_SEED_BASE + level * ROAR_SEED_STEP + ball_index * ROAR_SEED_BALL + n


func _recycle_hand() -> void:
	if test_mode:
		# 測試關：手牌不進棄牌區（下一顆球會重新發整頁，方便反覆擺同一隻）
		for h in hand:
			h["placed"] = false
		return
	# 這回合沒放上機台的牌進棄牌區；放上機台的牌留在機台（這關不會再回來）
	for h in hand:
		if not bool(h["placed"]):
			deck.discard(String(h["id"]))
	hand.clear()


# 從牌庫抽 DRAW_PER_BALL 張；牌庫不足就只抽剩下的，牌庫空了才把棄牌區洗回（v4.55）
func _refill_hand() -> void:
	if test_mode:
		_refill_hand_test()
		return
	if deck == null:
		hand.clear()
		return
	# 上一回合殘留的手牌（例如換關前那一張）也先歸到棄牌區，不會憑空消失
	for h in hand:
		if not bool(h["placed"]):
			deck.discard(String(h["id"]))
	hand.clear()
	# v4.55：牌庫抽完（空了）才把棄牌區洗回牌庫；牌庫還有牌就只抽剩下的，不當場補滿
	if deck.draw_pile.is_empty():
		deck.reshuffle()
	var n := mini(DRAW_PER_BALL, deck.draw_pile.size())
	for i in n:
		hand.append({"id": String(deck.draw_pile.pop_back()), "placed": false, "part": -1})


# =====================================================================
# 發射
# =====================================================================
# 拉把吸附到 10 格：0＝沒拉、1＝最輕、10＝拉到底
func pull_level() -> int:
	return clampi(int(ceil(pull * float(POWER_STEPS) - 0.001)), 0, POWER_STEPS)


func level_to_pull(lv: int) -> float:
	return float(clampi(lv, 0, POWER_STEPS)) / float(POWER_STEPS)


func fire() -> void:
	if state != "build":
		return
	if drag_hold or drag_idx >= 0:
		_hold_cancel()   # v4.74：還抓著零件就直接發射 → 先放回手牌
	if move_hold and move_idx >= 0:
		_move_hold_cancel()   # v4.75：還抓著盤面夥伴就直接發射 → 先放回原位
	_recycle_hand()
	state = "aim"
	aim_t = 0.0
	pull = 0.0
	pull_auto = true
	pull_drag = false
	state_t = 0.0
	message = "彈射器蓄力…"
	message_t = 1.0


# 讓目前這隻小豬在 pos 出發、進入飛行（彈射器與測試工具的投放共用）
func _spawn_shot(pos: Vector2, vel: Vector2, power := 1.0) -> RigidBody2D:
	var btype := cur_ball_type()
	if test_mode:
		tools.before_shot()
	balls.shot_born = 0
	var ball: RigidBody2D = balls.spawn(pos, vel, BDB.tint(btype), 0, {}, btype)
	state = "flying"
	state_t = 0.0
	pull_drag = false
	_add_shake(SHAKE_FIRE * (0.45 + 0.55 * power))
	_relic_pulse_mod("combo_start")
	_relic_pulse_mod("mult_start")
	# 鑰匙給的那幾隻小豬出發時亮一下
	if ball_index >= balls_max - int(relic_mod("balls")):
		_relic_pulse_mod("balls")
	if test_mode and ball != null:
		tools.after_spawn(ball)
	return ball


# 依拉把力道發射：power 0（最輕）～1（拉到底）
# 球在軌道上是被「導引」著跑的（不靠通道裡的物理碰撞），到弧線出口才交給物理，
# 這樣力道只影響進場速度，不會出現球在通道裡亂彈卡住。
func _launch(power: float) -> void:
	power = clampf(power, 0.0, 1.0)
	var btype := cur_ball_type()
	if test_mode:
		tools.note_launch(power)
	var ball = _spawn_shot(Vector2(G.RAIL_CH_X, G.LAUNCH_Y), Vector2.ZERO, power)
	if ball == null:
		return
	if BDB.eff(btype) == "spider":
		message = "%s：飛行中點一下盤面，甩繩拉一次" % _ball_name(btype)
		message_t = 2.6
	ball.freeze = true
	var pth: Array = [Vector2(G.RAIL_CH_X, G.LAUNCH_Y)]
	if power < 0.06:
		# 力道不足（連 1 格都不到）：推到一半就滑回來，球滾回拉把重拉（不算一顆球）
		pth.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y - 470.0 * (power / 0.06)))
		ball.set_meta("gret", true)
		ball.set_meta("gvel", Vector2(0, 160))
	else:
		pth.append(Vector2(G.RAIL_CH_X, G.ARC_CY + 6.0))
		var rr := G.RAIL_CH_X - G.ARC_CX
		var steps := 16
		for i in range(1, steps + 1):
			var a := deg_to_rad(G.ARC_DEG) * float(i) / float(steps)
			pth.append(Vector2(G.ARC_CX + rr * cos(a), G.ARC_CY - rr * sin(a)))
		ball.set_meta("gret", false)
		# v4.73：鳥園加高 3 格後洞口上移到 y=111.5，天花板只在 37，
		# 所以速度上限壓到 540（爬升 62px），仍維持「衝上天」的 42°。
		var ang := deg_to_rad(42.0)
		var spd := lerpf(350.0, 540.0, power) * G.BALL_SPEED
		ball.set_meta("gvel", Vector2(-cos(ang), -sin(ang)) * spd)
	ball.set_meta("gpath", pth)
	ball.set_meta("gi", 0)
	# 軌道滑行不乘 BALL_SPEED：每格位移再大，出口交給物理時會卡到軌道內壁彈回來
	ball.set_meta("gspeed", 3200.0)


# 魔王關的管理費：整投分數最後才打折
func _taxed(v: float) -> float:
	return roundf(v * score_tax) if score_tax < 0.999 else v


func _after_shot() -> void:
	# 全部小豬都結算完才算：有效接力 × 已進站聲勢
	var shot := _taxed(score.shot_score(score.hype_pool))
	if debug:
		print("SHOT level=%d combo=%d relay=%d hype=%d shot=%d" % [level, score.combo, score.relay(), int(score.hype_pool), int(shot)])
	level_score += shot
	ball_scores.append(shot)
	ball_index += 1
	relic_last_combo = int(score.combo)
	score.begin_shot()
	# 測試關：不判過關、不清盤，直接補滿手牌與派遣點再發下一顆
	if test_mode:
		balls_max = TEST_DISPATCH
		_begin_ball()
		place_left = TEST_DISPATCH
		_add_float(Vector2(505, 62), "+%d 分" % int(shot), COMIC.YEL if shot > 0.0 else Color("#b9b6cf"), 18)
		queue_redraw()
		return
	# 只要這顆球結算完就已經達到門檻，直接過關，不用把 5 顆球打完
	if level_score >= target or ball_index >= balls_max:
		_finish_level()
	else:
		_begin_ball()
		# 算式條收起後，乘完的分數從累計牌旁邊飄出來
		_add_float(Vector2(505, 62), "+%d 分" % int(shot), COMIC.YEL if shot > 0.0 else Color("#b9b6cf"), 18)


func _finish_level() -> void:
	level_scores.append(level_score)
	if level_score >= target:
		state = "levelclear"
		state_t = 0.0
		_relic_event("level_clear")
		var early := ball_index < balls_max
		if early:
			message = "%s解放！只派出 %d/%d 隻小豬" % [area_name(level), ball_index, balls_max]
		else:
			message = "%s解放！" % area_name(level)
		if boss:
			message = "擊退園方反撲！" + message
		message_t = 2.4 if early else 2.0
		_add_shake(SHAKE_BIG)
		_add_fx(Vector2(360, 520), Vector2.ZERO, 0.8, C_NEON, 90.0, "ring")
		# 達標爆牌＋彩色星花：牌子在左上角炸開後甩出畫面
		gate_t = 0.0
		var gu := 1.0 / maxf(cam_zoom, 0.01)
		var gc := _flight_topleft() + Vector2(130.0, 90.0) * gu
		_add_fx(gc, Vector2.ZERO, 0.5, Color(1, 1, 1, 0.9), 150.0, "ring")
		for i in 10:
			var ang := TAU * float(i) / 10.0 + 0.3
			_add_fx(gc, Vector2(cos(ang), sin(ang)) * 820.0, 0.65,
				[COMIC.YEL, COMIC.RED, C_NEON, COMIC.CREAM][i % 4], 16.0, "star")
	else:
		state = "over"
		state_t = 0.0


# =====================================================================
# 金幣商店（v4.13）：過關後不再三選一，改成拿場上撿到的金幣買零件
# =====================================================================
func _open_shop() -> void:
	state = "shop"
	state_t = 0.0
	shop_note = ""
	shop_note_t = 0.0
	sell_open = false
	sell_count = 0
	# 殘留手牌（沒放上機台的）先歸棄牌區，送走清單才算得到每一張
	if deck != null:
		for h in hand:
			if not bool(h["placed"]):
				deck.discard(String(h["id"]))
	hand.clear()
	# 以關卡當種子（刷新沿用同一個 RNG 往下抽），同一關、同樣的刷新次數會得到相同貨架
	shop_rng.seed = 5300 + level * 43
	_roll_shop()
	# 抗爭道具貨架：獨立的種子，夥伴貨架的抽法不受影響
	relic_rng.seed = RDB.SHOP_SEED_BASE + level * RDB.SHOP_SEED_STEP
	_roll_relic_shop()
	relic_sell_pick = -1
	message = "地下補給站開張：代幣 %d" % coin_total
	message_t = 2.4
	_racc_say(RACC_OPEN)


func _roll_shop() -> void:
	shop_items.clear()
	var pool: Array = DB.card_ids()  # 場地石頭不上架
	# Fisher-Yates 洗牌，再挑不重複的零件上架（球種未滿 3 種時留 2 格賣球）
	for i in range(pool.size() - 1, 0, -1):
		var j := shop_rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var part_slots := SHOP_SLOTS
	if ball_pool.size() < MAX_BALL_TYPES:
		part_slots = SHOP_SLOTS - 2
	var used := {}
	for id in pool:
		if shop_items.size() >= part_slots:
			break
		var sid := String(id)
		if used.has(sid):
			continue
		used[sid] = true
		shop_items.append({"kind": "part", "id": sid, "price": _part_price(sid), "sold": false})
	# 球種貨架：只賣還沒解鎖的
	if ball_pool.size() < MAX_BALL_TYPES:
		var balls: Array = []
		for b in BDB.SPECIALS:
			if not ball_pool.has(String(b)):
				balls.append(String(b))
		for i in range(balls.size() - 1, 0, -1):
			var j := shop_rng.randi_range(0, i)
			var tmp = balls[i]
			balls[i] = balls[j]
			balls[j] = tmp
		var added := 0
		for b in balls:
			if added >= SHOP_SLOTS - part_slots:
				break
			shop_items.append({"kind": "ball", "id": String(b), "price": _ball_price(String(b)), "sold": false})
			added += 1
	queue_redraw()


func _ball_price(id: String) -> int:
	# v4.16 全店售價下修 20%（取整數）
	return int(round(float(BALL_COST.get(id, 160)) * 0.8))


# 價格直接用零件表裡的 cost（40～320），取 5 的倍數讓數字好讀
func _part_price(id: String) -> int:
	var d: Dictionary = DB.def(id)
	# v4.64：一次只買 1 張，價錢改成零件表 cost 的 SHOP_PART_PRICE_MUL（原本 2 張打 8 折）
	return maxi(8, int(round(float(d.get("cost", 100)) * SHOP_PART_PRICE_MUL)))


func _buy_shop(i: int) -> void:
	if i < 0 or i >= shop_items.size():
		return
	var it: Dictionary = shop_items[i]
	if bool(it["sold"]):
		return
	var price := int(it["price"])
	if coin_total < price:
		shop_note = "代幣不夠，還差 %d" % (price - coin_total)
		shop_note_t = 1.8
		_racc_say(RACC_BROKE % (price - coin_total))
		message = shop_note
		message_t = 1.8
		queue_redraw()
		return
	coin_total -= price
	it["sold"] = true
	var id := String(it["id"])
	if String(it["kind"]) == "ball":
		ball_pool.append(id)
		shop_note = "「%s」加入　每關最多 3 種特訓小豬" % _ball_short(id)
		_racc_say(RACC_RARE)
		message = shop_note
		message_t = 2.0
		shop_note_t = 2.0
		_add_fx(Vector2(360, 300), Vector2.ZERO, 0.6, COMIC.SKY, 44.0, "ring")
		queue_redraw()
		return
	deck.add([id])
	shop_note = "%s加入陣線　牌庫 +1 張" % String(DB.def(id)["name"])
	_racc_say(RACC_RARE if String(DB.def(id).get("rarity", "common")) != "common" else RACC_BUY)
	shop_note_t = 2.0
	message = shop_note
	message_t = 2.0
	_add_fx(Vector2(360, 300), Vector2.ZERO, 0.6, COMIC.YEL, 44.0, "ring")
	queue_redraw()


func _reroll_shop() -> void:
	if coin_total < reroll_cost():
		shop_note = "翻垃圾桶要 %d 代幣" % reroll_cost()
		shop_note_t = 1.8
		message = shop_note
		message_t = 1.8
		queue_redraw()
		return
	coin_total -= reroll_cost()
	if relic_mod("reroll_off") > 0.0:
		_relic_pulse_mod("reroll_off")
	_roll_shop()
	_roll_relic_shop()
	relic_sell_pick = -1
	shop_note = "換一批新貨（-%d 代幣）" % reroll_cost()
	shop_note_t = 1.8
	_racc_say(RACC_REROLL)
	queue_redraw()


# =====================================================================
# 送走夥伴（v4.52）：付手續費請阿撿把夥伴送回原本園區，永久移出牌組（精簡牌組用）
#   牌組＝牌庫＋棄牌區＋機台上的圖紙（進店時手牌已歸棄牌區）
#   手續費＝SELL_BASE + SELL_STEP × 本次進店已送張數；沒有下限，牌組可以送到空
# =====================================================================
func _sell_price() -> int:
	var fee := SELL_BASE + SELL_STEP * sell_count
	# v4.67 阿撿的會員卡（sell_half）：手續費減半
	if relic_mod("sell_half") > 0.0:
		fee /= 2
	return fee


# 翻垃圾桶的價錢（v4.67 阿撿的會員卡 reroll_off 打折，最少 0）
func reroll_cost() -> int:
	return maxi(0, SHOP_REROLL_COST - int(relic_mod("reroll_off")))


# 牌組每種夥伴的張數（已扣掉這次送走的機台圖紙）
func _deck_counts() -> Dictionary:
	var out := {}
	if deck == null:
		return out
	for c in deck.draw_pile:
		out[String(c)] = int(out.get(String(c), 0)) + 1
	for c in deck.discard_pile:
		out[String(c)] = int(out.get(String(c), 0)) + 1
	# 測試關的手牌是憑空發的，不是牌組裡的圖紙，不算張數（擺上機台的那隻由下面算一次）
	for h in ([] if test_mode else hand):
		if not bool(h["placed"]):
			out[String(h["id"])] = int(out.get(String(h["id"]), 0)) + 1
	if board != null:
		for p in board.parts:
			# 收回手牌的夥伴只留下標記，圖紙已經算在手牌／棄牌裡，不能再算一次
			if not bool(p.get("seed", false)) and board.alive(p):
				var pid := String(p["id"])
				out[pid] = int(out.get(pid, 0)) + 1
	for pid in sell_board_skip:
		out[pid] = int(out.get(pid, 0)) - int(sell_board_skip[pid])
		if int(out[pid]) <= 0:
			out.erase(pid)
	return out


func _deck_size() -> int:
	var n := 0
	var cnt := _deck_counts()
	for k in cnt:
		n += int(cnt[k])
	return n


# 送走清單的排列：照夥伴表順序（固定，不受牌序影響）
func _sell_ids() -> Array:
	var cnt := _deck_counts()
	var out: Array = []
	for id in DB.card_ids():
		if cnt.has(String(id)):
			out.append(String(id))
	for k in cnt:
		if not out.has(String(k)):
			out.append(String(k))
	return out


# 清單格子：種類少用 4 欄大格，多了改 5／6 欄
func _sell_rect(i: int, n: int) -> Rect2:
	var cols := 4 if n <= 16 else (5 if n <= 25 else 6)
	var rows := maxi(1, int(ceil(float(n) / float(cols))))
	var x0 := SELL_PANEL.position.x + 16.0
	var y0 := SELL_PANEL.position.y + 70.0
	var pw := (SELL_PANEL.size.x - 32.0) / float(cols)
	var ph := minf(104.0, (SELL_PANEL.end.y - 14.0 - y0) / float(rows))
	return Rect2(x0 + float(i % cols) * pw + 4.0, y0 + float(floori(float(i) / float(cols))) * ph + 3.0, pw - 8.0, ph - 6.0)


# 為什麼現在不能送：空字串＝可以送
func _sell_block() -> String:
	if _deck_size() <= SELL_MIN_DECK:
		return "min"
	if coin_total < _sell_price():
		return "broke"
	return ""


func _toggle_sell() -> void:
	sell_open = not sell_open
	if sell_open:
		var why := _sell_block()
		if why == "min":
			shop_note = "牌組已經空了，沒有夥伴可送"
			_racc_say(RACC_SELL_MIN)
		else:
			shop_note = "點一隻夥伴送回老家　本次手續費 %d 代幣" % _sell_price()
			_racc_say(RACC_SELL_OPEN)
		shop_note_t = 2.2
	queue_redraw()


# 送走一張 id：先從牌庫／棄牌區拿，沒有才記成「機台圖紙不回收」
func _sell_card(id: String) -> bool:
	if state != "shop" or deck == null:
		return false
	var cnt := _deck_counts()
	if int(cnt.get(id, 0)) <= 0:
		return false
	var price := _sell_price()
	var why := _sell_block()
	if why == "min":
		shop_note = "牌組已經空了，沒有夥伴可送"
		shop_note_t = 1.8
		_racc_say(RACC_SELL_MIN)
		message = shop_note
		message_t = 1.8
		queue_redraw()
		return false
	if why == "broke":
		shop_note = "代幣不夠，還差 %d" % (price - coin_total)
		shop_note_t = 1.8
		_racc_say(RACC_SELL_BROKE % (price - coin_total))
		message = shop_note
		message_t = 1.8
		queue_redraw()
		return false
	if not deck.remove_one(id):
		sell_board_skip[id] = int(sell_board_skip.get(id, 0)) + 1
	coin_total -= price
	sell_count += 1
	shop_note = "%s送回老家　牌組 -1 張（-%d 代幣）" % [String(DB.def(id)["name"]), price]
	shop_note_t = 2.0
	message = shop_note
	message_t = 2.0
	_racc_say(RACC_SELL % price)
	_add_fx(Vector2(360, 300), Vector2.ZERO, 0.6, COMIC.ROSE, 44.0, "ring")
	queue_redraw()
	return true


func _next_prologue() -> void:
	prologue_page += 1
	if prologue_page >= PROLOGUE.size():
		_end_prologue()
	queue_redraw()


func _end_prologue() -> void:
	prologue_seen = true
	state = "select"
	hover_btn = ""
	queue_redraw()


func _racc_say(line: String) -> void:
	racc_line = line
	racc_t = 0.9


func _leave_shop() -> void:
	if state != "shop":
		return
	if test_mode:
		tools.back_to_board()   # 測試關：回同一關、同一個盤面
		return
	sell_open = false
	sell_count = 0
	relic_sell_pick = -1
	if level >= LEVELS:
		state = "clear"
		state_t = 0.0
		_add_shake(SHAKE_BIG)
		return
	level += 1
	_start_level()


# =====================================================================
# 抗爭道具（v4.65，規格 PASSIVES_DESIGN.md）：整場永久生效的被動道具
#   數值型：relic_mod(key) 加總，各系統在原公式上讀（_sync_relics 寫進 score／balls）
#   事件型：_relic_event(on) 依資料 eff 分派，不看 id
# =====================================================================
func relic_mod(key: String) -> float:
	var v := 0.0
	for id in relics:
		v += RDB.mod(String(id), key)
	return v


func has_relic(id: String) -> bool:
	return relics.has(id)


func relic_full() -> bool:
	return relics.size() >= relic_slots


# 把數值型道具寫進計分與小豬管理（持有清單一改就呼叫）
func _sync_relics() -> void:
	if score != null:
		var rp := {}
		for rg in DB.REGION_ORDER:
			var v := relic_mod("pts_" + String(rg))
			if v != 0.0:
				rp[String(rg)] = v
		score.region_pts = rp
		score.mult_cap = ScoreScript.BALL_MULT_CAP + relic_mod("mult_cap")
		score.pts_mul = 1.0 + relic_mod("pts_mul")
		score.combo_hit = int(relic_mod("combo_hit"))
		var hd: Array = []
		for id in relics:
			var d: Dictionary = RDB.def(String(id))
			if String(d.get("eff", "")) == "herd_pts":
				var hr := String(d.get("region", "land"))
				hd.append({"id": String(id), "region": hr, "need": d.get("need", [hr]), "min": int(d.get("min", 1)), "val": float(d.get("val", 0.0))})
		score.herd = hd
		if board != null:
			score.region_count = Callable(board, "region_counts")
	if balls != null:
		balls.slow_resist = clampf(relic_mod("slow_resist"), 0.0, 1.0)
		balls.chip_add = int(relic_mod("chip_add"))
		balls.charge_mul = relic_mod("charge_mul")
		balls.charge_combo = int(relic_mod("charge_combo"))
		balls.split_decay_add = relic_mod("split_decay")
		balls.no_drain_pts = relic_mod("no_drain_pts") > 0.0
		balls.haz_break_pts = relic_mod("haz_break_pts")


# 拿到一件道具：不重複、架子滿了拿不到
func add_relic(id: String) -> bool:
	if RDB.def(id).is_empty() or relics.has(id) or relic_full():
		return false
	relics.append(id)
	_sync_relics()
	relic_pulse(id, "到手！")
	return true


# 賣掉道具架第 i 件：拿回買價的 1/3，回傳拿到的代幣（-1＝沒賣）
func sell_relic(i: int) -> int:
	if i < 0 or i >= relics.size():
		return -1
	var id := String(relics[i])
	var got := RDB.sell_price(id)
	relics.remove_at(i)
	coin_total += got
	relic_fx.erase(id)
	relic_sell_pick = -1
	_sync_relics()
	return got


# 加一層架子（只能在補給站買）：第 5 格 120、第 6 格 200
func shelf_price() -> int:
	var k := relic_slots - RDB.SLOTS_START
	if k < 0 or k >= RDB.SHELF_PRICES.size():
		return -1
	return int(RDB.SHELF_PRICES[k])


func buy_shelf() -> bool:
	if state != "shop":
		return false
	var price := shelf_price()
	if relic_slots >= RDB.SLOTS_MAX or price < 0:
		_shop_say("架子已經 %d 格，釘不下了" % RDB.SLOTS_MAX, RACC_SHELF_MAX)
		return false
	if coin_total < price:
		_shop_say("代幣不夠，還差 %d" % (price - coin_total), RACC_BROKE % (price - coin_total))
		return false
	coin_total -= price
	relic_slots += 1
	_shop_say("道具架 +1 格（%d/%d）" % [relic_slots, RDB.SLOTS_MAX], RACC_SHELF)
	_add_fx(Vector2(360, 880), Vector2.ZERO, 0.6, COMIC.YEL, 44.0, "ring")
	return true


func _shop_say(note: String, line: String) -> void:
	shop_note = note
	shop_note_t = 2.0
	message = note
	message_t = 2.0
	if line != "":
		_racc_say(line)
	queue_redraw()


# 補給站道具貨架：2 件，不重複、不賣已持有的（翻垃圾桶時一起換）
func _roll_relic_shop() -> void:
	relic_shop.clear()
	for id in RDB.roll_shop(relic_rng, relics):
		relic_shop.append({"id": String(id), "price": RDB.price(String(id)), "sold": false})


func buy_relic(i: int) -> bool:
	if i < 0 or i >= relic_shop.size():
		return false
	var it: Dictionary = relic_shop[i]
	if bool(it["sold"]):
		return false
	var id := String(it["id"])
	var price := int(it["price"])
	if relics.has(id):
		_shop_say("這件已經在道具架上了", "")
		return false
	if relic_full():
		_shop_say("道具架滿了：先點架上的道具賣掉一件", RACC_RELIC_FULL)
		return false
	if coin_total < price:
		_shop_say("代幣不夠，還差 %d" % (price - coin_total), RACC_BROKE % (price - coin_total))
		return false
	coin_total -= price
	it["sold"] = true
	add_relic(id)
	_shop_say("%s上架　整場有效" % String(RDB.def(id)["name"]), RACC_RELIC_BUY)
	_add_fx(Vector2(360, 800), Vector2.ZERO, 0.6, COMIC.YEL, 44.0, "ring")
	return true


# 第 i 件是不是還在等「再點一次」：選取跟提示綁在一起，提示不在了就要重新問
func _relic_sell_armed(i: int) -> bool:
	return i >= 0 and i == relic_sell_pick and i < relics.size() and state in ["shop", "loot"] \
		and shop_note_t > 0.0 and shop_note == relic_sell_note


# 取消選取，還在顯示的「再點一次賣出」提示一起收掉
func _relic_sell_cancel() -> void:
	if relic_sell_pick >= 0 and shop_note == relic_sell_note:
		shop_note = ""
		shop_note_t = 0.0
	# 阿撿那句「再點一次」也要收回，不然畫面還在叫玩家點
	if racc_line == RACC_RELIC_SELL_ASK:
		racc_line = RACC_OPEN
	relic_sell_pick = -1
	queue_redraw()


# 道具架上點一下：第一次選起來（顯示賣價），提示還在時再點一次才賣（防手滑）；逾時再點只會重新詢問
func _relic_sell_click(i: int) -> void:
	if i < 0 or i >= relics.size():
		return
	if not _relic_sell_armed(i):
		relic_sell_pick = i
		var id := String(relics[i])
		shop_note = "再點一次賣出「%s」+%d 代幣" % [String(RDB.def(id)["name"]), RDB.sell_price(id)]
		if RDB.is_loot(id):
			shop_note += "，賣掉就買不回來"
		relic_sell_note = shop_note
		shop_note_t = 2.4
		_racc_say(RACC_RELIC_SELL_ASK)
		queue_redraw()
		return
	var nm := String(RDB.def(String(relics[i]))["name"])
	var got := sell_relic(i)
	if got >= 0:
		_shop_say("%s賣回給阿撿 +%d 代幣" % [nm, got], RACC_RELIC_SELL % got)


# 事件型道具：on ＝ level_start／ball_begin／level_clear（落地走 relic_land_bonus）
#   照資料的 ord 由小到大處理（同 ord 的效果彼此可交換），結果跟取得順序無關
func _relic_event(on: String) -> void:
	var order: Array = relics.duplicate()
	order.sort_custom(func(a, b) -> bool:
		return int(RDB.def(String(a)).get("ord", 0)) < int(RDB.def(String(b)).get("ord", 0)))
	for id in order:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("on", "")) != on:
			continue
		match String(d.get("eff", "")):
			"paint_low":
				# 倍率最低的 n 格（同倍率取最左邊）漆成 val；已經 ≥ val 就不用漆
				var arr: Array = board.slot_muls
				var painted := false
				for k in int(d.get("n", 1)):
					var lo := -1
					for j in arr.size():
						if lo < 0 or float(arr[j]) < float(arr[lo]) - 0.001:
							lo = j
					if lo < 0 or float(arr[lo]) >= float(d.get("val", 1.0)):
						break
					arr[lo] = float(d.get("val", 1.0))
					painted = true
				if painted:
					board.slot_muls = arr
					relic_pulse(String(id), String(d.get("pop", "")))
			"paint_high":
				var hi := _best_slot()
				if hi >= 0:
					var arr2: Array = board.slot_muls
					arr2[hi] = float(arr2[hi]) + float(d.get("val", 0.5))
					board.slot_muls = arr2
					relic_pulse(String(id), String(d.get("pop", "")))
			"paint_spread":
				var mid := _best_slot()
				if mid >= 0:
					var arr3: Array = board.slot_muls
					for k in [mid - 1, mid + 1]:
						if k >= 0 and k < arr3.size():
							arr3[k] = maxf(float(arr3[k]), float(arr3[mid]))
					board.slot_muls = arr3
					relic_pulse(String(id), String(d.get("pop", "")))
			"combo_keep":
				var kept := mini(int(d.get("cap", 15)), int(float(relic_last_combo) * float(d.get("val", 0.5))))
				if kept > 0:
					score.add_combo(kept)
					relic_pulse(String(id), "接力 +%d" % kept)
			"ball_ramp":
				if ball_index > 0:
					var ramp := float(d.get("val", 0.1)) * float(ball_index)
					score.ball_mult = minf(score.mult_cap, score.ball_mult + ramp)
					relic_pulse(String(id), "倍率 +%.2f" % ramp)
			"last_mult":
				if ball_index == balls_max - 1:
					score.ball_mult = minf(score.mult_cap, score.ball_mult * (1.0 + float(d.get("val", 0.25))))
					relic_pulse(String(id), String(d.get("pop", "")))
			"interest":
				var per := maxi(1, int(d.get("val", 20.0)))
				var got := mini(int(d.get("cap", 5)), coin_total / per)
				if got > 0:
					coin_total += got
					coin_taken += got
					relic_pulse(String(id), "+%d 代幣" % got)


# 倍率最高、沒被封條封住的終點站格子（同倍率取最左邊；-1＝沒有）
func _best_slot() -> int:
	var arr: Array = board.slot_muls
	var hi := -1
	for k in arr.size():
		if board.slot_seals.has(k):
			continue
		if hi < 0 or float(arr[k]) > float(arr[hi]) + 0.001:
			hi = k
	return hi


# 落地加成（ball_mgr._settle 呼叫，回傳加進 extra 的聲勢）：開幕彩帶＝每關第 1 隻小豬第一次進站
func relic_land_bonus(ball: RigidBody2D) -> float:
	var add := 0.0
	for id in relics:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("on", "")) != "land":
			continue
		match String(d.get("eff", "")):
			"first_land_pts":
				if ball_index == 0 and not relic_used.has(String(id)):
					relic_used[String(id)] = 1
					add += float(d.get("val", 0.0))
					relic_pulse(String(id), String(d.get("pop", "")))
			"land_combo_pts":
				var shout := minf(float(d.get("cap", 150)), float(d.get("val", 0.0)) * float(score.combo))
				if shout > 0.0:
					add += shout
					relic_pulse(String(id), "+%d" % int(shout))
	return add


# v4.67 落地倍率（ball_mgr._settle 乘進 pmul）：連署書＝每打倒一個魔王 +val
func relic_land_mul() -> float:
	var m := 1.0
	var beaten := (level - 1) / BOSS_EVERY
	for id in relics:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("eff", "")) == "boss_land_mul" and beaten > 0:
			m *= 1.0 + float(d.get("val", 0.0)) * float(beaten)
			relic_pulse(String(id), "+%d%%" % int(round(float(d.get("val", 0.0)) * 100.0 * float(beaten))))
	return m


# v4.67 救生圈（miss_save）：每關 uses 次，沒進站的小豬改算 ×val 格；回傳 0＝不救
func relic_miss_save(_ball: RigidBody2D) -> float:
	for id in relics:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("eff", "")) != "miss_save":
			continue
		var used := int(relic_used.get(String(id), 0))
		if used >= int(d.get("uses", 1)):
			continue
		relic_used[String(id)] = used + 1
		relic_pulse(String(id), String(d.get("pop", "")))
		return float(d.get("val", 0.5))
	return 0.0


# v4.67 夥伴被撞時一律加的聲勢（每隻小豬開始時算一次）：小籠子（牌組夠薄）、傷疤徽章（本場沒進站數）
func _relic_flat_pts() -> float:
	var v := 0.0
	for id in relics:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("on", "")) != "flat":
			continue
		match String(d.get("eff", "")):
			"thin_deck_pts":
				if _deck_size() <= int(d.get("min", 8)):
					v += float(d.get("val", 0.0))
			"scar_pts":
				v += minf(float(d.get("cap", 8)), float(miss_total) * float(d.get("val", 1.0)))
	return v


# 這次撞擊有吃到 flat／herd 加成的道具都彈一下
func _relic_pulse_flat(d: Dictionary) -> void:
	for h in score.herd:
		if score.herd_active(h, String(d.get("region", ""))):
			relic_pulse(String(h["id"]))
	for id in relics:
		var rd: Dictionary = RDB.def(String(id))
		if String(rd.get("on", "")) != "flat":
			continue
		match String(rd.get("eff", "")):
			"thin_deck_pts", "scar_pts":
				if score.flat_pts > 0.0:
					relic_pulse(String(id))


# v4.67 撞擊事件（on = hit）：接力棒＝一投的接力達 min 時倍率 ×(1+val)，每投一次；
#   影印機＝第一次撞到夥伴（鐵樁不算）時分裂 1 隻援軍，每投一次
func _relic_hit_event(ball: RigidBody2D, p: Dictionary = {}) -> void:
	for id in relics:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("on", "")) != "hit" or relic_shot.has(String(id)):
			continue
		match String(d.get("eff", "")):
			"combo_mult":
				if int(score.combo) >= int(d.get("min", 12)):
					relic_shot[String(id)] = true
					score.ball_mult = minf(score.mult_cap, score.ball_mult * (1.0 + float(d.get("val", 0.2))))
					relic_pulse(String(id), String(d.get("pop", "")))
					on_ball_mult(ball, score.ball_mult)
			"hit_split":
				if not bool(p.get("seed", false)) and balls.balls.size() < balls.MAX_BALLS and int(ball.get_meta("splits")) < 2:
					relic_shot[String(id)] = true
					# 物理回呼裡不能新增節點，延後一幀（跟兔子分裂同一條路）
					balls.call_deferred("_split_late", ball)
					relic_pulse(String(id), String(d.get("pop", "")))


# v4.67 分身事件（on = split）：全家福＝機台上同時 ≥ min 隻小豬時每隻 +val 聲勢，每投一次
func _relic_split_event() -> void:
	for id in relics:
		var d: Dictionary = RDB.def(String(id))
		if String(d.get("on", "")) != "split" or relic_shot.has(String(id)):
			continue
		match String(d.get("eff", "")):
			"crowd_pts":
				# 新分身是 call_deferred 生出來的，這時已經在 balls.balls 裡
				if balls.alive_count() >= int(d.get("min", 4)):
					relic_shot[String(id)] = true
					for b in balls.balls:
						if is_instance_valid(b) and not bool(b.get_meta("settled")):
							b.set_meta("raw", float(b.get_meta("raw")) + float(d.get("val", 30.0)))
					relic_pulse(String(id), String(d.get("pop", "")))


func _has_relic_eff(eff: String) -> bool:
	for id in relics:
		if String(RDB.def(String(id)).get("eff", "")) == eff:
			return true
	return false


func _relic_pulse_eff(eff: String, text: String = "") -> void:
	for id in relics:
		if String(RDB.def(String(id)).get("eff", "")) == eff:
			relic_pulse(String(id), text)


# 觸發回饋：徽章彈一下＋旁邊飄字（同一件 0.25 秒內只彈一次，避免每次撞擊都閃）
func relic_pulse(id: String, text: String = "") -> void:
	if not relics.has(id):
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	var f: Dictionary = relic_fx.get(id, {})
	if not f.is_empty() and now - float(f.get("at", -9.0)) < 0.25:
		return
	if test_mode:
		tools.on_relic(id, text)
	relic_fx[id] = {"at": now, "t": 0.0, "text": text if text != "" else String(RDB.def(id).get("pop", ""))}


# 持有的道具裡，mods 有 key 的全部彈一下
func _relic_pulse_mod(key: String) -> void:
	for id in relics:
		if RDB.mod(String(id), key) != 0.0:
			relic_pulse(String(id))


func _update_relic_fx(delta: float) -> void:
	for id in relic_fx.keys():
		var f: Dictionary = relic_fx[id]
		f["t"] = float(f["t"]) + delta
		if float(f["t"]) > 0.9:
			relic_fx.erase(id)


# 徽章縮放：1.0 → 1.2 → 1.0（0.3 秒）
func _relic_scale(id: String) -> float:
	var f: Dictionary = relic_fx.get(id, {})
	if f.is_empty():
		return 1.0
	var k := clampf(float(f["t"]) / 0.3, 0.0, 1.0)
	return 1.0 + 0.2 * sin(k * PI)


# =====================================================================
# 魔王戰利品（v4.65）：打倒第 3、6 關魔王後三選一，可以放棄；第 9 關打完就破關
# =====================================================================
func _after_clear() -> void:
	if boss and level < LEVELS:
		_open_loot()
	else:
		_open_shop()


func _open_loot() -> void:
	loot_items = RDB.roll_loot(level, relics, BOSS_EVERY, school)
	if loot_items.is_empty():
		_open_shop()
		return
	state = "loot"
	state_t = 0.0
	relic_sell_pick = -1
	shop_note = ""
	shop_note_t = 0.0
	hover_btn = ""
	queue_redraw()


func take_loot(i: int) -> bool:
	if state != "loot" or i < 0 or i >= loot_items.size():
		return false
	var id := String(loot_items[i])
	if relic_full():
		shop_note = "道具架滿了：先點架上的道具賣掉一件"
		shop_note_t = 2.4
		queue_redraw()
		return false
	if not add_relic(id):
		return false
	loot_items.clear()
	_open_shop()
	_shop_say("搶到「%s」！" % String(RDB.def(id)["name"]), RACC_RELIC_BUY)
	return true


func skip_loot() -> void:
	if state != "loot":
		return
	loot_items.clear()
	_open_shop()


func _boss_who(lv: int) -> String:
	var who := String(story_level(lv).get("who", ""))
	# 「飼育組長「扣扣」」→ 扣扣
	var a := who.find("「")
	var b := who.find("」")
	if a >= 0 and b > a:
		return who.substr(a + 1, b - a - 1)
	return who if who != "" else "園方"


# =====================================================================
# 每幀
# =====================================================================
func _process(delta: float) -> void:
	message_t = maxf(0.0, message_t - delta)
	block_hint_t = maxf(0.0, block_hint_t - delta)
	intro_t = maxf(0.0, intro_t - delta)
	racc_t = maxf(0.0, racc_t - delta)
	if shop_note_t > 0.0:
		shop_note_t = maxf(0.0, shop_note_t - delta)
		if shop_note_t <= 0.0:
			queue_redraw()
	if relic_sell_pick >= 0 and not _relic_sell_armed(relic_sell_pick):
		_relic_sell_cancel()
	# 測試工具暫停：小豬停在空中，流程與特效一起停，只重畫
	if test_mode and tools.paused and state == "flying" and balls.alive_count() > 0:
		queue_redraw()
		overlay.queue_redraw()
		return
	state_t += delta
	_update_hit_stop()
	_update_knockback(delta)
	_update_slides(delta)
	_update_cam(delta)
	_update_shake(delta)
	_update_fx(delta)
	_update_floaters(delta)
	_update_relic_fx(delta)
	_update_special(delta)
	if gate_t >= 0.0:
		gate_t += delta
		if gate_t > 1.15:
			gate_t = -1.0
	# Q／E 長按連續旋轉（5 度一格）
	if rot_rep > 0.0:
		rot_rep = maxf(0.0, rot_rep - delta)
	elif (drag_idx >= 0 or move_idx >= 0) and (Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E)):
		_rotate_step(-1 if Input.is_key_pressed(KEY_Q) else 1)
		rot_rep = 0.045
	# 保險：任何時候回到擺盤卻沒手牌，就從抽牌堆／棄牌堆補滿，不會卡住空手
	if state == "build" and hand.is_empty() and deck != null and deck.total_cards() > 0:
		_refill_hand()
	match state:
		"aim":
			if pull_auto:
				aim_t += delta
				pull = clampf(aim_t / 0.22, 0.0, 1.0)
				if aim_t >= 0.22:
					_launch(1.0)
		"flying":
			if not _time_locked():   # 固定種子時由測試工具在物理步裡撿
				_collect_coins()
			if balls.alive_count() == 0:
				state = "settle"
				state_t = 0.0
				balls.end_flight()
		"settle":
			_collect_coins()
			if state_t > 1.2:
				_after_shot()
		"levelclear":
			if state_t > LEVELCLEAR_WAIT:
				_after_clear()
	queue_redraw()
	if overlay != null:
		overlay.queue_redraw()
		for layer in [codex_list, codex_tip]:
			layer.visible = _codex_parts_on()
			layer.queue_redraw()


func _update_special(delta: float) -> void:
	# 彩帶／火痕：用掉或超時就淡出移除
	_decay_marks(confetti_marks, delta)
	_decay_marks(ember_marks, delta)
	# 蜘蛛絲殘影
	var j := web_shots.size() - 1
	while j >= 0:
		var w: Dictionary = web_shots[j]
		w["t"] = float(w["t"]) - delta
		if float(w["t"]) <= 0.0:
			web_shots.remove_at(j)
		j -= 1


func _decay_marks(arr: Array, delta: float) -> void:
	var i := arr.size() - 1
	while i >= 0:
		var m: Dictionary = arr[i]
		m["life"] = float(m["life"]) - delta
		if bool(m.get("used", false)) or float(m["life"]) <= 0.0:
			arr.remove_at(i)
		i -= 1


func _update_floaters(delta: float) -> void:
	var i := floaters.size() - 1
	while i >= 0:
		var q: Dictionary = floaters[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			floaters.remove_at(i)
		else:
			q["p"] = (q["p"] as Vector2) + Vector2(0, float(q.get("vy", -36.0)) * delta)
		i -= 1


func _update_fx(delta: float) -> void:
	var i := fx.size() - 1
	while i >= 0:
		var q: Dictionary = fx[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			fx.remove_at(i)
		else:
			var kind := String(q["k"])
			if kind == "flame":
				# 火焰往上飄一點，不受重力
				q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
				q["v"] = (q["v"] as Vector2) * (1.0 - 3.4 * delta)
			elif kind == "sfx":
				q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
				q["v"] = (q["v"] as Vector2) * (1.0 - 2.6 * delta) + Vector2(0, -70.0 * delta)
			elif kind != "ring":
				q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
				q["v"] = (q["v"] as Vector2) * (1.0 - 2.2 * delta) + Vector2(0, 210.0 * delta)
		i -= 1
	var j := sfx_words.size() - 1
	while j >= 0:
		var w: Dictionary = sfx_words[j]
		w["t"] = float(w["t"]) + delta
		if float(w["t"]) >= float(w["life"]):
			sfx_words.remove_at(j)
		else:
			w["p"] = (w["p"] as Vector2) + Vector2(0, -46.0 * delta)
		j -= 1
	if fx_layer != null:
		_update_zaps(delta)
		fx_layer.items = fx
		fx_layer.zaps = zaps
		fx_layer.queue_redraw()


func _add_shake(amount: float) -> void:
	shake_amp = minf(SHAKE_CAP, maxf(shake_amp, amount))


func _update_shake(delta: float) -> void:
	if shake_amp <= 0.03:
		shake_amp = 0.0
		if cam != null and cam.offset != Vector2.ZERO:
			cam.offset = Vector2.ZERO
		return
	shake_amp *= exp(-SHAKE_DECAY * delta)
	shake_phase += delta * 62.0
	if cam != null:
		cam.offset = Vector2(sin(shake_phase * 1.31) * shake_amp,
			cos(shake_phase * 1.77) * shake_amp * 0.82)


func _hit_stop(sec: float) -> void:
	if state != "flying" or _time_locked():
		return
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	hit_stop_until = maxi(hit_stop_until, until)
	Engine.time_scale = HIT_STOP_SCALE * time_base


func _update_hit_stop() -> void:
	if hit_stop_until <= 0:
		return
	if Time.get_ticks_msec() >= hit_stop_until or state != "flying":
		hit_stop_until = 0
		Engine.time_scale = time_base


# 被擊中的零件往後退一點再彈回（純視覺偏移，碰撞位置不變）
func _update_knockback(delta: float) -> void:
	for p in board.parts:
		if bool(p.get("sliding", false)):
			continue  # 正在滑行（獅吼換位）的零件，偏移由 _update_slides 接管
		var o: Vector2 = p.get("off", Vector2.ZERO)
		if o == Vector2.ZERO:
			continue
		var no := o * exp(-13.0 * delta)
		if no.length() < 0.4:
			no = Vector2.ZERO
		p["off"] = no


# 獅吼換位：零件從舊格滑到新格（0.26 秒、ease-out-back 微過衝＝到位那一下小彈跳），純視覺
func _update_slides(_delta: float) -> void:
	if slides.is_empty():
		return
	var now := Time.get_ticks_msec()
	for i in range(slides.size() - 1, -1, -1):
		var s: Dictionary = slides[i]
		var idx := int(s["idx"])
		var p: Dictionary = board.parts[idx] if idx >= 0 and idx < board.parts.size() else {}
		var k := float(now - int(s["t0"])) / float(s["dur"])
		if k >= 1.0 or p.is_empty() or not board.alive(p):
			if not p.is_empty() and board.alive(p):
				p["off"] = Vector2.ZERO
				p.erase("sliding")
				# 到位：一圈小塵土＋浮字感（滑得越遠越大圈）
				var size := clampf((s["vec"] as Vector2).length() * 0.22, 12.0, 30.0)
				_add_fx(board.center_of(p), Vector2.ZERO, 0.22, Color("#d8c9b4"), size, "ring")
			slides.remove_at(i)
			continue
		p["off"] = (s["vec"] as Vector2) * (1.0 - _ease_back(k))


# ease-out-back：前段衝、最後 8% 微微衝過頭再回彈（彈跳感），過衝量壓在 6% 以内
func _ease_back(k: float) -> float:
	var s := 1.30
	var t := k - 1.0
	return 1.0 + (s + 1.0) * t * t * t + s * t * t


func _start_slide(idx: int, from_pos: Vector2) -> void:
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p):
		return
	var vec: Vector2 = from_pos - board.raw_center_of(p)
	for i in range(slides.size() - 1, -1, -1):
		if int(slides[i]["idx"]) == idx:
			slides.remove_at(i)
	if vec.length() < 1.0 or _time_locked():   # 滑行照系統時鐘，固定種子時直接到位
		p["off"] = Vector2.ZERO
		p.erase("sliding")
		return
	p["off"] = vec
	p["sliding"] = true
	slides.append({"idx": idx, "vec": vec, "t0": Time.get_ticks_msec(), "dur": int(SLIDE_T * 1000.0)})


# 發射後的鏡頭：絲滑放大跟著彈珠，結算／回到擺盤時縮回原尺寸
func _update_cam(delta: float) -> void:
	if cam == null:
		return
	var zt := CAM_FLIGHT_ZOOM if state == "flying" else 1.0
	var want := Vector2(G.VIEW_W * 0.5, G.VIEW_H * 0.5)
	if state == "flying" and balls != null and balls.balls.size() > 0:
		want = (balls.balls[0] as Node2D).position
		var half := Vector2(G.VIEW_W, G.VIEW_H) / (2.0 * CAM_FLIGHT_ZOOM)
		# 鏡頭只在場地內移動，保證左上角的分數牌不會被切掉
		want.x = clampf(want.x, half.x, G.VIEW_W - half.x)
		want.y = clampf(want.y, half.y, G.VIEW_H - half.y)
	var k := 1.0 - exp(-CAM_SMOOTH * delta)
	cam_zoom = lerpf(cam_zoom, zt, k)
	cam_focus = cam_focus.lerp(want, k)
	cam.zoom = Vector2(cam_zoom, cam_zoom)
	cam.position = cam_focus


# =====================================================================
# 彈珠回呼（由 ball_mgr 呼叫）
# =====================================================================
# =====================================================================
# 球路預覽：把前幾顆球實際走過的路徑畫在盤面上（擺盤時用來預測走向）
# =====================================================================
func _draw_prev_paths(font: Font) -> void:
	if not show_path or state == "select" or shot_paths.is_empty():
		return
	var path: Array = shot_paths[shot_paths.size() - 1]
	if path.size() < 3:
		return
	# 漫畫式「上一球路線」：奶油描邊虛線＋紅箭頭
	var col := Color(COMIC.CREAM.r, COMIC.CREAM.g, COMIC.CREAM.b, 0.80)
	var dash_i := 0
	for i in range(1, path.size()):
		if dash_i % 3 != 2:
			draw_line(path[i - 1], path[i], col, 3.0)
		dash_i += 1
	for i in range(6, path.size(), 6):
		var a: Vector2 = path[i - 1]
		var b: Vector2 = path[i]
		var dir := (b - a).normalized()
		if dir == Vector2.ZERO:
			continue
		var nrm := Vector2(-dir.y, dir.x) * 5.0
		draw_line(b, b - dir * 9.0 + nrm, COMIC.RED, 2.5)
		draw_line(b, b - dir * 9.0 - nrm, COMIC.RED, 2.5)
	draw_circle(path[0], 5.0, COMIC.YEL)
	draw_arc(path[0], 6.0, 0.0, TAU, 14, C_INK, 2.0)
	draw_arc(path[path.size() - 1], 9.0, 0.0, TAU, 18, COMIC.RED, 2.5)
	# 小標籤（奶油對話框）
	var lbl := "路線預覽：上一隻小豬的路徑（P 開關）"
	var lw := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 14.0
	var lr := Rect2(G.FX0 + 4.0, G.FY0 + 30.0, lw, 18.0)
	draw_rect(Rect2(lr.position + Vector2(3, 3), lr.size), Color(0.04, 0.03, 0.06, 0.35), true)
	draw_rect(lr, COMIC.CREAM, true)
	draw_rect(lr, C_INK, false, 2.0)
	draw_string(font, Vector2(lr.position.x + 7.0, lr.position.y + 13.0), lbl,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_INK)


# 放大視窗左上角分數牌的世界座標左上角
func _flight_topleft() -> Vector2:
	var u := 1.0 / maxf(cam_zoom, 0.01)
	var half := Vector2(G.VIEW_W, G.VIEW_H) * 0.5 * u
	return cam_focus - half + Vector2(16.0, 16.0) * u


# 放大視窗左上角的分數牌：跟著鏡頭走，分數越高字越大、裝飾越華麗
func _draw_flight_score(font: Font) -> void:
	var gate := gate_t >= 0.0
	if cam_zoom < 1.05 and not gate:
		return
	var u := 1.0 / maxf(cam_zoom, 0.01)
	var val := int(level_score)
	# 門檻跟關卡目標掛勾：0.4×／1×／2×／3.6×，難度越高華麗感自然升級
	var tier := 0
	if val >= int(target * 3.6):
		tier = 4
	elif val >= int(target * 2.0):
		tier = 3
	elif val >= int(target):
		tier = 2
	elif val >= int(target * 0.4):
		tier = 1
	var fs_screen: int = [32, 36, 41, 46, 54][tier]
	var fs := maxi(5, int(round(float(fs_screen) * u)))
	# 達標瞬間：牌子先彈大、再甩出畫面左上角
	var gs := 1.0
	var fly := 0.0
	var stamp := 0.0
	if gate:
		var k := gate_t
		if k < 0.16:
			gs = 1.0 + 0.46 * ease(k / 0.16, 0.35)
		elif k < 0.34:
			gs = 1.46 - 0.28 * ease((k - 0.16) / 0.18, 0.4)
		else:
			gs = 1.18
			fly = clampf((k - 0.34) / 0.55, 0.0, 1.0)
		stamp = clampf(k / 0.20, 0.0, 1.0)
		# 甩出去時的白色爆環
		for i in 2:
			var ph := fposmod(gate_t + float(i) * 0.16, 0.42) / 0.42
			draw_arc(_flight_topleft() + Vector2(120.0, 90.0) * u,
				(70.0 + 230.0 * ph) * u, 0.0, TAU, 40, Color(1, 1, 1, 0.85 * (1.0 - ph)), 5.0 * u)
	fs = maxi(6, int(round(float(fs) * gs)))
	var txt := "%d" % val
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad := 16.0 * u * gs
	var r := Rect2(_flight_topleft() + Vector2(0, 40.0 * u),
		Vector2(tw + pad * 2.0 + 6.0 * u * gs, float(fs) * 1.68))
	if fly > 0.0:
		r.position += Vector2(-330.0, -240.0) * (fly * fly) * u
	var plaque: Color = [COMIC.CREAM, Color("#fff0c2"), Color("#ffe066"), Color("#ffb3c7"), Color("#ffd166")][tier]
	var ink_col: Color = [C_INK, C_INK, COMIC.RED, C_INK, Color("#c1121f")][tier]
	# 星形爆閃背景（分數越高越大、轉越快）
	if tier >= 2:
		var now := Time.get_ticks_msec() / 1000.0
		var spin := now * (0.9 if tier == 2 else 1.6)
		var rad := maxf(r.size.x, r.size.y) * (0.92 if tier < 4 else 1.15)
		var st := COMIC.burst(Vector2.ZERO, rad, 10 + tier * 2, 0.55, 0.08)
		draw_set_transform(r.get_center(), spin, Vector2.ONE)
		draw_colored_polygon(st, Color(COMIC.YEL.r, COMIC.YEL.g, COMIC.YEL.b, 0.30))
		draw_set_transform(Vector2.ZERO)
	# 速度線：左側三條（tier 3 以上）
	if tier >= 3:
		for i in 3:
			var y := r.position.y + r.size.y * (0.25 + 0.25 * float(i))
			draw_line(Vector2(r.position.x - 16.0 * u, y), Vector2(r.position.x - 3.0 * u, y),
				Color(1, 1, 1, 0.8), 3.0 * u)
	# 底牌：硬陰影＋奶油牌＋粗黑框（tier 4 再加一圈金框）
	COMIC.rrect(self, Rect2(r.position + Vector2(0, 6.0) * u, r.size), 12.0 * u, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(self, r, 12.0 * u, plaque)
	COMIC.rrect_outline(self, r, 12.0 * u, COMIC.INK, 3.0 * u)
	if tier >= 3:
		COMIC.rrect_outline(self, r.grow(-4.0 * u), 10.0 * u, COMIC.YEL, 2.0 * u)
	# 小標籤「本關累計／目標」貼在牌子右側，避免和上方提示列打架
	var cfs := maxi(5, int(round(11.0 * u)))
	if not gate:
		var lx := r.end.x + 10.0 * u
		var my := r.position.y + r.size.y * 0.5
		COMIC.text(self, font, Vector2(lx, my - 4.0 * u), "本關累計", cfs, Color(1, 1, 1, 0.9), 2.2 * u)
		COMIC.text(self, font, Vector2(lx, my + 13.0 * u), "突破線 %d" % int(target), cfs, COMIC.YEL, 2.2 * u)
	# 分數本體：黑字不加外框（加了會糊），紅字才上黑外框
	var tpos := Vector2(r.position.x + pad, r.position.y + float(fs) * 1.22)
	var ow := 0.0 if ink_col == C_INK else 2.4 * u
	COMIC.text(self, font, tpos, txt, fs, ink_col, ow)
	# 達標爆字：從上方砸下來
	if gate and stamp > 0.0 and fly < 1.0:
		var sfs := maxi(8, int(round(34.0 * u * (0.65 + 0.5 * stamp))))
		var scol := Color(COMIC.YEL.r, COMIC.YEL.g, COMIC.YEL.b, clampf(1.0 - fly * 0.4, 0.0, 1.0))
		COMIC.text(self, font, Vector2(r.position.x + 6.0 * u, r.position.y - 8.0 * u),
			"突破！", sfs, scol, 3.0 * u)


# =====================================================================
# 連擊燃燒：10 連擊起球會著火，越連越旺
# =====================================================================
func combo_level() -> int:
	var c: int = int(score.combo)
	if c >= 50:
		return 4
	if c >= 30:
		return 3
	if c >= 20:
		return 2
	if c >= 10:
		return 1
	return 0


func combo_fire_color(lv: int) -> Color:
	match lv:
		4:
			return Color("#fff3b0")
		3:
			return Color("#ff3b30")
		2:
			return Color("#ff8a1f")
		1:
			return Color("#ffd166")
	return Color("#7fd4ff")


# 由 ball_mgr 每幾幀呼叫一次，在球身上噴火焰粒子
func on_combo_flame(pos: Vector2, lv: int) -> void:
	if _time_locked():
		return   # 固定種子：火焰每個畫面幀抽亂數，會把飛行中的亂數順序打亂
	var col: Color = combo_fire_color(lv)
	var off: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-0.3, 1.0)) * (G.BALL_R * 0.62)
	_add_fx(pos + off, Vector2(randf_range(-38.0, 38.0), randf_range(-90.0, -34.0)),
		0.26 + 0.06 * float(lv), col, 5.0 + 2.6 * float(lv), "flame")


func _combo_milestone(pos: Vector2, lv: int) -> void:
	var titles: Array = ["", "10 接力・點火", "20 接力・火舌", "30 接力・烈焰", "50 接力・火龍"]
	var col: Color = combo_fire_color(lv)
	_add_float(pos + Vector2(0, -34), titles[mini(lv, 4)], col, 17)
	_add_fx(pos, Vector2.ZERO, 0.85, col, 86.0, "ring")
	_add_fx(pos, Vector2.ZERO, 0.5, Color(1, 0.92, 0.66, 0.9), 46.0, "ring")
	_add_shake(SHAKE_BIG * 1.25)


func on_ball_hit(ball: RigidBody2D, p: Dictionary, d: Dictionary, gain: float) -> void:
	total_hits += 1
	if test_mode:
		tools.on_hit(p, d, gain)
	# 抗爭道具回饋：區域加成（飼料桶等）與放寬後的接力上限（抗議大聲公）
	if not relics.is_empty():
		if score.relic_pts(p, d) > 0.0:
			_relic_pulse_mod("pts_" + String(d.get("region", "")))
			_relic_pulse_flat(d)
		if not bool(p.get("seed", false)):
			_relic_pulse_mod("pts_mul")
		if not bool(p.get("seed", false)):
			_relic_pulse_mod("combo_hit")
		_relic_hit_event(ball, p)
	var col: Color = d["color"]
	# 零件被擊退：往球飛來的方向彈開幾像素，之後彈回原位
	var kick := ball.linear_velocity.normalized()
	var off: Vector2 = p.get("off", Vector2.ZERO) + kick * 7.5
	if not _time_locked():   # 固定種子：後退位移照畫面幀衰減，而部分效果是從這個位置起算
		p["off"] = off.limit_length(11.0)
	p["hit_t"] = Time.get_ticks_msec()
	# 命中星花：從零件中心炸出 3 顆漫畫星星
	for i in 3:
		var sdir := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
		_add_fx(board.center_of(p), sdir * randf_range(46.0, 104.0), 0.26 + randf() * 0.14,
			COMIC.YEL if i % 2 == 0 else COMIC.CREAM, randf_range(9.0, 14.0), "star")
	# 分數直接從零件上跳出（大分數更大顆）
	var pc: Vector2 = board.center_of(p)
	_add_float(pc + Vector2(0, -14.0), "+%d" % int(gain), (d["color"] as Color).lightened(0.35),
		15 if gain < 40.0 else 20)
	_add_fx(ball.position, ball.linear_velocity * 0.18, 0.26, col, 9.0, "pop")
	# 火花：沿著球的反方向噴 3 顆，碰撞才看得出來
	var back := -ball.linear_velocity.normalized()
	for i in 3:
		var jitter := Vector2(randf_range(-46.0, 46.0), randf_range(-58.0, 26.0))
		_add_fx(ball.position, back * randf_range(34.0, 78.0) + jitter, 0.17, col, 3.2, "spark")
	# 漫畫速度線＋音效字（每次碰撞都有漫畫式視覺回饋）
	_add_fx(ball.position, back * 110.0, 0.16, COMIC.CREAM, 42.0, "speed")
	if randf() < 0.55:
		_add_sfx(ball.position + Vector2(randf_range(-16.0, 16.0), -G.BALL_R * 1.9), "",
			COMIC.CREAM if gain < 40.0 else COMIC.YEL, 18 + mini(10, int(gain * 0.10)))
	var lv := combo_level()
	if lv > combo_lv:
		combo_lv = lv
		_combo_milestone(ball.position, lv)
	if gain >= 30.0:
		_hit_stop(0.05 if gain < 60.0 else 0.08)
	if gain >= 40.0:
		_add_fx(ball.position, Vector2.ZERO, 0.42, C_WARM, 24.0, "ring")
		_add_shake(SHAKE_BIG * 0.7)
	else:
		_add_shake(SHAKE_HIT * 0.45)
	if debug and total_hits <= 12:
		print("HIT %s gain=%.0f" % [String(d["name"]), gain])


func on_ball_mult(ball: RigidBody2D, mult: float) -> void:
	_add_float(ball.position + Vector2(0, -16), "聲勢 ×%.2f" % mult, C_WARM, 17)
	_add_fx(ball.position, Vector2.ZERO, 0.45, C_WARM, 30.0, "ring")
	_add_shake(SHAKE_BIG)


# =====================================================================
# v5.0 共用底層的視覺回饋（狀態、×接力、音爆、震波、鐵屑、回場…）
# =====================================================================
func on_ball_state(ball: RigidBody2D, kind: String, at: Vector2) -> void:
	var names := {"slime": "黏液", "wet": "濕透", "fishy": "魚腥", "volt": "帶電", "heavy": "超重"}
	var cols := {
		"slime": Color("#5ce6a2"), "wet": Color("#5fb8ff"), "fishy": Color("#ff8fb1"),
		"volt": Color("#ffe066"), "heavy": Color("#b07cff"),
	}
	var nm := String(names.get(kind, kind))
	var col: Color = cols.get(kind, C_WARM)
	_add_float(ball.position + Vector2(0, -26), nm, col, 16)
	_add_fx(ball.position, Vector2.ZERO, 0.36, col, 24.0, "ring")


func on_relay_mul(ball: RigidBody2D, mul: float, at: Vector2) -> void:
	_add_float(at + Vector2(0, -18), "×接力 %.2f" % mul, Color("#ff8fb1"), 18)
	_add_fx(at, Vector2.ZERO, 0.45, Color("#ff8fb1"), 28.0, "ring")
	_add_shake(SHAKE_BIG * 0.6)


func on_sonic(ball: RigidBody2D, at: Vector2, sp: float) -> void:
	_add_float(at + Vector2(0, -30), "音爆！", Color("#fff3b0"), 22)
	_add_fx(at, Vector2.ZERO, 0.5, Color("#fff3b0"), 46.0, "ring")
	_add_fx(at, ball.linear_velocity * 0.1, 0.3, COMIC.CREAM, 30.0, "speed")
	_add_shake(SHAKE_BIG)
	_hit_stop(0.05)


func on_shockwave(_ball: RigidBody2D, ctr: Vector2, rad: float) -> void:
	_add_float(ctr + Vector2(0, -20), "震波！", Color("#b07cff"), 17)
	_add_fx(ctr, Vector2.ZERO, 0.42, Color("#b07cff"), rad * 0.9, "ring")
	_add_shake(SHAKE_BIG * 0.8)


func on_filings(ball: RigidBody2D, at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -8), "鐵屑 +%d" % n, Color("#c9d6e6"), 13)
	for i in 3:
		var sdir := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 0.4)).normalized()
		_add_fx(at, sdir * randf_range(40.0, 90.0), 0.22, Color("#a9b8cd"), 5.0, "spark")


func on_slide_chain(ball: RigidBody2D, mul: float) -> void:
	_add_float(ball.position + Vector2(0, -18), "接駁 ×%.2f" % mul, Color("#63e6ff"), 15)


func on_hitch(ball: RigidBody2D, at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -14), "搭便車 ×%d" % n, Color("#c99a6b"), 14)


func on_mace(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -20), "流星錘！", Color("#5ce6a2"), 18)


func on_steel_thorn(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -20), "鋼刺！", Color("#dbe6f5"), 18)


func on_cap_charge(_ball: RigidBody2D, at: Vector2, charging: bool) -> void:
	_add_float(at + Vector2(0, -20), "硬殼充電" if charging else "殼放電！", Color("#ffe066"), 16)


func on_pocket_spit(ball: RigidBody2D, at: Vector2, where: String) -> void:
	var word := "珍珠吐回！" if where == "same" else ("跳電逃脫！" if where == "land" else "噴泉！")
	_add_float(at + Vector2(0, -26), word, Color("#8ee6c8"), 20)
	_add_fx(at, Vector2.ZERO, 0.5, Color("#8ee6c8"), 34.0, "ring")
	_add_shake(SHAKE_BIG)


func on_layer_overflow(src: RigidBody2D, lv: int) -> void:
	_add_float(src.position + Vector2(0, -22), "＋%d 層" % lv, Color("#ffd166"), 16)


# =====================================================================
# v5.0 第二批：天空區 9 隻跨物種交互的視覺回饋
# =====================================================================
func on_owl_repeat(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -30), "魔法重播！", Color("#c9a7ff"), 18)
	_add_fx(at, Vector2.ZERO, 0.4, Color("#c9a7ff"), 34.0, "ring")


func on_peacock_ecology(_ball: RigidBody2D, at: Vector2, sp: float) -> void:
	_add_float(at + Vector2(0, -24), "鳥群加成 ×%.2f" % sp, Color("#59d3ff"), 15)


func on_echo_relay(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -34), "模仿 ×接力！", Color("#ff8fb1"), 16)


func on_echo_second_roar(at: Vector2) -> void:
	_add_float(at + Vector2(0, -24), "再吼一次！", Color("#ffb347"), 18)
	_add_fx(at, Vector2.ZERO, 0.45, Color("#ffb347"), 40.0, "ring")
	_add_shake(SHAKE_BIG * 0.7)


func on_eagle_feed(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -12), "+5", Color("#ffd166"), 12)


func on_peacock_feather(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(randf_range(-8.0, 8.0), 6), "尾羽 +6", Color("#59d3ff"), 12)


func on_glue(ball: RigidBody2D, at: Vector2) -> void:
	_add_float(ball.position + Vector2(0, -22), "沾到黏液！", Color("#5ce6a2"), 15)
	_add_fx(at, Vector2.ZERO, 0.3, Color("#5ce6a2"), 18.0, "ring")


func on_glue_splat(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -20), "膠網 ×%d" % n, Color("#5ce6a2"), 16)


func on_volt_orbs(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -26), "球形閃電 ×3", Color("#ffe066"), 17)
	for i in 3:
		var ang := TAU * float(i) / 3.0
		_add_fx(at, Vector2(cos(ang), sin(ang)) * 90.0, 0.3, Color("#ffe066"), 9.0, "spark")


func on_scatter(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -22), "麻雀散羽 ×%d" % n, Color("#c99a6b"), 16)
	_add_shake(SHAKE_BIG * 0.5)


func on_peck_animal(_ball: RigidBody2D, from: Vector2, to: Vector2) -> void:
	_add_float(to + Vector2(0, -20), "空啄補刀！", Color("#e8c07a"), 16)
	_add_fx(from.lerp(to, 0.5), (to - from).normalized() * 60.0, 0.22, Color("#e8c07a"), 6.0, "spark")


# =====================================================================
# v5.0 第三批：陸地區回饋
# =====================================================================
func on_shell_resonance(at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -26), "硬殼共振 ×%d" % n, Color("#b98a5a"), 16)
	_add_fx(at, Vector2.ZERO, 0.3, Color("#b98a5a"), 30.0, "ring")


func on_steel_upgrade(at: Vector2) -> void:
	_add_float(at + Vector2(0, -22), "鋼刺升級！", Color("#cfd6e0"), 16)


func on_mole_dig(at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -26), "挖洞！%d" % n, Color("#8a6b4a"), 16)
	_add_fx(at, Vector2.ZERO, 0.45, Color("#5a4632"), 26.0, "ring")


func on_mole_fishy(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -20), "魚腥味引路", Color("#6fc7c1"), 15)


func on_wet_splash(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -22), "淋濕！", Color("#5cc8ff"), 15)


func on_water_cannon(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -30), "水砲連發 ×%d" % n, Color("#3fb6ff"), 18)
	_add_fx(at, Vector2.ZERO, 0.35, Color("#3fb6ff"), 42.0, "ring")


func on_demolish(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -34), "音爆拆遷！×%d" % n, Color("#ff9a4d"), 20)
	_add_shake(SHAKE_BIG)
	_add_fx(at, Vector2.ZERO, 0.45, Color("#ffb066"), 64.0, "ring")


func on_swat(_ball: RigidBody2D, at: Vector2, n: int, add: float) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -18), "氣流掃蕩 +%d" % int(round(add)), Color("#9fe0c0"), 14)


func on_giraffe_grind(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -18), "磨脖子 +4", Color("#ffcf6b"), 13)



func on_smart_pass(_ball: RigidBody2D, at: Vector2, _target: int) -> void:
	_add_float(at + Vector2(0, -24), "智慧傳球", Color("#c9a7ff"), 15)


func on_smart_pass_hit(_ball: RigidBody2D, at: Vector2, gain: float) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -20), "精準命中 ×1.5 +%d" % int(round(gain)), Color("#c9a7ff"), 15)


func on_monkey_slip(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -18), "黏液手滑 +30%", Color("#9be36b"), 14)


func on_kangaroo_dive(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -22), "蹬出俯衝！", Color("#ffb066"), 15)


func on_kangaroo_dive_hit(_ball: RigidBody2D, at: Vector2, gain: float) -> void:
	_add_float(at + Vector2(0, -20), "俯衝命中 ×2 +%d" % int(round(gain)), Color("#ff9a4d"), 18)


func on_air_relay(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -26), "空中接力 +%d" % n, Color("#7fd4ff"), 16)


# cells 是加長後的細格數；顯示加長到第幾級／最多幾級（board.BAR_GROW_MAX）
func on_turtle_grow(_ball: RigidBody2D, at: Vector2, cells: int) -> void:
	var lv := 0
	for p in board.parts:
		if board.alive(p) and p.has("len_mul") and board.center_of(p).distance_to(at) < 1.0:
			lv = cells - int(DB.def(String(p["id"]))["w"])
	_add_float(at + Vector2(0, -26), "吃鐵變長 %d/%d" % [lv, BoardScript.BAR_GROW_MAX] if lv > 0 else "吃鐵變長！", Color("#8fd6a8"), 16)


# =====================================================================
# v5.0 第四批：海洋區回饋
# =====================================================================
func on_dolphin_aim(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -26), "海豚導向！", Color("#7fd4ff"), 15)


func on_dolphin_relay(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -30), "鯨魚接力 +3", Color("#7fd4ff"), 17)
	_add_fx(at, Vector2.ZERO, 0.3, Color("#7fd4ff"), 36.0, "ring")


func on_sardine_school(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -22), "魚群受驚回游！", Color("#8fd6d0"), 15)


func on_penguin_relay(_ball: RigidBody2D, at: Vector2, add: float) -> void:
	_add_float(at + Vector2(0, -20), "接力轉聲勢 +%d" % int(round(add)), Color("#a8e6ff"), 14)


func on_crab_aim(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, 22), "橫向控球", Color("#ff8a5c"), 14)


func on_crab_weapon(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -22), "武器投擲！", Color("#ff8a5c"), 16)


func on_hippo_absorb(_ball: RigidBody2D, at: Vector2, add: float) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -34), "揉進合體爐 +%d" % int(round(add)), Color("#c58cff"), 16)


func on_hippo_ferment(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -22), "發酵 +15%", Color("#c58cff"), 13)


func on_layer_hit(_ball: RigidBody2D, at: Vector2, lay: int) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -30), "合體 ×%d 連爆！" % (lay + 1), Color("#c58cff"), 18)
	_add_shake(SHAKE_BIG * 0.5)


func on_pearl_spit(ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -30), "珍珠豬吐出！", Color("#ffe6f0"), 18)
	_add_fx(at, Vector2.ZERO, 0.4, Color("#ffe6f0"), 44.0, "ring")


func on_pearl_steal(_ball: RigidBody2D, at: Vector2, pts: float) -> void:
	_add_float(at + Vector2(0, -18), "珍珠 +%d" % int(round(pts)), Color("#ffe6f0"), 13)


func on_eel_chain(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_note_reaction()
	_add_float(at + Vector2(0, -34), "全場感電 ×%d" % n, Color("#ffe066"), 18)
	_add_shake(SHAKE_BIG * 0.6)


func on_star_burst(_ball: RigidBody2D, at: Vector2, n: int) -> void:
	_add_float(at + Vector2(0, -34), "拆分炸彈 ×%d" % n, Color("#ffb3c1"), 18)
	_add_fx(at, Vector2.ZERO, 0.4, Color("#ffb3c1"), 50.0, "ring")


func on_whale_fountain(_ball: RigidBody2D, at: Vector2) -> void:
	_add_float(at + Vector2(0, -30), "永動噴泉！", Color("#8fd6ff"), 20)
	_add_shake(SHAKE_BIG)


func on_ball_split(src: RigidBody2D, _child: RigidBody2D) -> void:
	total_splits += 1
	_relic_pulse_mod("split_decay")
	_relic_split_event()
	_add_float(src.position + Vector2(0, -12), "援軍！", Color("#8ee6c8"), 15)
	_add_fx(src.position, Vector2.ZERO, 0.55, Color("#8ee6c8"), 30.0, "ring")
	_add_shake(SHAKE_BIG)


func on_field_trigger(ball: RigidBody2D, ctr: Vector2, d: Dictionary) -> void:
	var col: Color = d["color"]
	_add_float(ctr + Vector2(0, -6), String(d["tag"]), col, 13)
	_add_fx(ctr, Vector2.ZERO, 0.4, col, 22.0, "ring")
	if String(d["eff"]) == "accel":
		_add_float(ball.position, "+接力", Color("#ff8fb1"), 12)


# 卡球救援（v4.68 提示）：浮字寫第幾次救援；最後一次另外在 HUD 警告「再卡住就 0 分」
func on_ball_nudge(ball: RigidBody2D, n: int = 1, max_n: int = BallScript.MAX_NUDGE) -> void:
	_add_fx(ball.position, Vector2.ZERO, 0.3, C_MAGENTA, 16.0, "ring")
	var at := ball.position + Vector2(0, -float(ball.get_meta("br", 17.0)) - 26.0)
	if n >= max_n:
		_add_float(at, "最後一次救援！", COMIC.RED, 15)
		message = "小豬卡住了——再卡住一次就 0 分沒收"
		message_t = 2.4
	else:
		_add_float(at, "卡住了！推一把 %d/%d" % [n, max_n], C_MAGENTA, 14)


# =====================================================================
# 特殊球種的表現：彩帶珠撒彩帶、刀珠削起始釘、蜘蛛絲
# =====================================================================
# 痕跡（ball_mgr 依球種 eff 呼叫）：kind = "confetti"／"ember"，effect 是踩到時的效果參數
func add_mark(kind: String, pos: Vector2, life: float, effect: Dictionary) -> void:
	var arr: Array = get(kind + "_marks")
	arr.append({"p": pos, "used": false, "life": life, "fx": effect})
	if arr.size() > 160:
		arr.remove_at(0)


func on_confetti_hit(ball: RigidBody2D, at: Vector2) -> void:
	_add_fx(at, Vector2.ZERO, 0.3, Color("#ff7ac8"), 16.0, "pop")
	_add_float(at + Vector2(0, -8), "彩帶 +30", Color("#ff7ac8"), 12)


func on_ember_hit(ball: RigidBody2D, at: Vector2) -> void:
	_add_fx(at, Vector2.ZERO, 0.35, Color("#ff8a3d"), 20.0, "flame")
	_add_float(at + Vector2(0, -10), "+2 接力 火光", Color("#ff9d5a"), 12)


func on_fuse_burst(at: Vector2) -> void:
	_add_sfx(at, "BOOM!", COMIC.YEL, 34)
	_add_fx(at, Vector2.ZERO, 0.7, Color("#ff6b3d"), 74.0, "ring")
	_add_fx(at, Vector2.ZERO, 0.5, Color(1.0, 0.95, 0.7, 0.9), 40.0, "ring")
	for i in 10:
		_add_fx(at, Vector2(randf_range(-260, 260), randf_range(-300, 140)), 0.5,
			Color("#ff9d5a"), 6.0, "spark")
	_add_float(at + Vector2(0, -24), "炸！", Color("#ff6b3d"), 18)
	_add_shake(SHAKE_BIG * 1.4)


func on_lucky(ball: RigidBody2D, label: String, col: Color) -> void:
	_add_float(ball.position + Vector2(0, -16), "好運 " + label, col, 13)
	_add_fx(ball.position, Vector2.ZERO, 0.3, col, 18.0, "pop")



# 海豚把球拋上去：水花＋浮字
func on_leap(ball: RigidBody2D, ctr: Vector2) -> void:
	_add_float(ctr + Vector2(0, -30), "躍起！", COMIC.SKY, 15)
	_add_fx(ctr, Vector2.ZERO, 0.45, COMIC.SKY, 40.0, "ring")
	for i in 6:
		_add_fx(ctr + Vector2(randf_range(-20, 20), -6), Vector2(randf_range(-90, 90), randf_range(-220, -120)),
			0.4, Color("#cfeaff"), 4.0, "spark")
	_add_shake(SHAKE_HIT * 0.6)


# 動物接住小豬（ball_mgr 的 catch）：浮字＋圈
func on_catch(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	var ctr: Vector2 = board.center_of(p)
	# v4.76 大象：吸球 → 換「噴射」那張圖，停半拍再沿象鼻方向噴出去
	if String(p.get("id", "")) == "elephant":
		p["fire_ms"] = Time.get_ticks_msec()
		_relic_pulse_mod("charge_mul")
		var dir: Vector2 = balls.face_vec(p, d)
		_add_sfx(ctr + dir * 34.0, "吸！", COMIC.YEL, 24)
		_add_fx(ball.position, (ctr - ball.position) * 0.55, 0.24, COMIC.CREAM, 30.0, "speed")
		_add_fx(ctr + dir * 12.0, dir * 60.0, 0.3, Color("#bfe6ff"), 26.0, "ring")
		_add_shake(SHAKE_HIT * 0.45)
		queue_redraw()
		return
	if debug and String(d.get("eff", "")) == "carry":
		print("DUCK_CARRY region=%s" % DB.region_at_row(int(p["cy"])))
	_add_float(ctr + Vector2(0, -28), "接住！", (d["color"] as Color).lightened(0.3), 14)
	_add_fx(ball.position, Vector2.ZERO, 0.3, COMIC.CREAM, 22.0, "ring")


# 丟出去：速度線＋動物各自的喊聲（資料的 throw_word）
func on_throw(ball: RigidBody2D, h: Dictionary) -> void:
	var v: Vector2 = h["vel"]
	_add_sfx(ball.position + Vector2(0, -G.BALL_R * 1.6), String(h.get("word", "丟！")), COMIC.YEL, 22)
	_add_fx(ball.position, -v * 0.12, 0.22, COMIC.CREAM, 46.0, "speed")
	if int(h.get("combo", 0)) > 0:
		_add_float(ball.position + Vector2(0, -20), "接力 +%d" % int(h["combo"]), Color("#ff8fb1"), 13)
	_add_shake(SHAKE_HIT * 0.5)


# 鸚鵡模仿：浮字寫出學了誰
func on_echo(ball: RigidBody2D, p: Dictionary, sd: Dictionary, bonus: float = 0.0) -> void:
	var ctr: Vector2 = board.center_of(p)
	if sd.is_empty():
		_add_float(ctr + Vector2(0, -30), "沒得學", COMIC.CREAM, 13)
		return
	_add_float(ctr + Vector2(0, -30), "學%s +%d" % [String(sd["name"]), int(bonus)], Color("#7ef0a0"), 15)
	_add_fx(ctr, Vector2.ZERO, 0.4, Color("#7ef0a0"), 30.0, "ring")


# 刺蝟給小豬帶刺
func on_thorn(ball: RigidBody2D, n: int) -> void:
	_add_float(ball.position + Vector2(0, -22), "帶刺 ×%d" % n, Color("#e0b48a"), 13)


# 帶刺撞碎鐵樁的額外分
func on_thorn_break(ball: RigidBody2D, ctr: Vector2, bonus: float) -> void:
	_add_float(ctr + Vector2(0, -32), "刺穿 +%d" % int(bonus), COMIC.YEL, 15)


# 衝撞：沿推出方向的速度線＋音效字
func on_charge(ball: RigidBody2D, p: Dictionary, d: Dictionary, dir: Vector2) -> void:
	_relic_pulse_mod("charge_mul")
	_add_fx(ball.position, -dir * 140.0, 0.2, COMIC.CREAM, 46.0, "speed")
	_add_sfx(ball.position + Vector2(0, -G.BALL_R * 1.6), "衝！" if not bool(d.get("seek", false)) else "嗶！",
		COMIC.YEL, 20)
	_add_shake(SHAKE_HIT * 0.6)


# 長頸鹿：開始沿脖子滑
func on_guide(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	_add_float(board.center_of(p) + Vector2(0, -24), "滑～", (d["color"] as Color).lightened(0.3), 14)


func on_guide_end(ball: RigidBody2D, gain: float) -> void:
	_add_float(ball.position + Vector2(0, -20), "滑到底 +%d" % int(gain), C_WARM, 14)
	_add_fx(ball.position, Vector2.ZERO, 0.35, C_WARM, 24.0, "ring")


# 獅子吼叫
func on_roar(ball: RigidBody2D, p: Dictionary, n: int) -> void:
	var ctr: Vector2 = board.center_of(p)
	_add_sfx(ctr + Vector2(0, -36), "吼！", COMIC.YEL, 28)
	_add_float(ctr + Vector2(0, -60), "全體接力 +%d" % n, Color("#ff8fb1"), 14)
	_add_fx(ctr, Vector2.ZERO, 0.5, C_WARM, 60.0, "ring")
	_add_shake(SHAKE_BIG * 0.8)


# v5.0 獅吼：動物全盤亂跑（先給回饋字，實際搬遷在下一幀）
func on_roar_scramble(at: Vector2) -> void:
	_add_float(at + Vector2(0, -84), "動物們全嚇跑了！結算時才回原位", Color("#ffb3c7"), 15)
	_add_fx(at, Vector2.ZERO, 0.6, Color("#ffd9e2"), 90.0, "ring")


# 搬遷完成：每隻動物從原位拖一條殘影到新位，並在原地揚一團沙
func on_roar_scramble_moved(moves: Array) -> void:
	var now := Time.get_ticks_msec()
	var ctr := Vector2.ZERO
	for m in moves:
		var from: Vector2 = m.get("from", Vector2.ZERO)
		var to: Vector2 = m.get("to", Vector2.ZERO)
		# 不要瞬間出現在新格：從舊格快速滑過去（碰撞已經在新格，這裡只補視覺）
		_start_slide(int(m.get("idx", -1)), from)
		scramble_fx.append({"from": from, "to": to, "t0": now, "dur": int(SLIDE_T * 1000.0)})
		_add_fx(from, (to - from).normalized() * 40.0, 0.3, Color("#cdbba4"), 16.0, "spark")
		ctr += to
	_add_shake(SHAKE_BIG * 0.6)
	if not moves.is_empty():
		_add_fx(ctr / float(moves.size()), Vector2.ZERO, 0.45, Color("#ffe9b0"), 46.0, "ring")


# 結算回原位（before：{idx: 還原前的畫面座標}，一樣用滑的回原位）
func on_scramble_restore(before := {}) -> void:
	scramble_fx.clear()
	if before is Dictionary:
		for k in before.keys():
			_start_slide(int(k), before[k])
	_add_float(Vector2(G.VIEW_W * 0.5, G.LAND_Y - 110.0), "動物們回到原位了", Color("#ffd166"), 15)


# 啄木鳥順便啄鐵樁
func on_peck(from: Vector2, to: Vector2) -> void:
	_add_float(to + Vector2(0, -20), "叩叩", COMIC.CREAM, 12)


# =====================================================================
# 跨區動物回饋（v4.70）：鱷魚、青蛙、寄居蟹、翠鳥、水獺
# =====================================================================
func on_croc_ramp(ball: RigidBody2D, ctr: Vector2) -> void:
	if debug:
		print("CROC_RAMP v=%s" % str(ball.linear_velocity.round()))
	_add_fx(ctr, ball.linear_velocity * -0.12, 0.22, COMIC.SKY, 34.0, "speed")


func on_frog_hop(ball: RigidBody2D, ctr: Vector2, pts: float) -> void:
	_add_float(ctr + Vector2(0, -30), "+%d" % int(pts), COMIC.YEL, 15)


func on_frog_jump(from: Vector2, to: Vector2) -> void:
	_add_fx(from, (to - from) * 0.6, 0.3, Color("#79c24a"), 40.0, "speed")
	_add_fx(to, Vector2.ZERO, 0.3, COMIC.CREAM, 26.0, "ring")
	_add_sfx(to + Vector2(0, -30), "跳！", Color("#79c24a"))


func on_shell_eat(ctr: Vector2, nm: String, pts: float) -> void:
	var txt := "換殼 +%d" % int(pts)
	if nm != "":
		txt = "吃掉%s +%d" % [nm, int(pts)]
	_add_float(ctr + Vector2(0, -34), txt, COMIC.RED, 15)
	_add_fx(ctr, Vector2.ZERO, 0.34, Color("#e07a4a"), 46.0, "star")


func on_dive(ball: RigidBody2D, ctr: Vector2) -> void:
	if debug:
		print("DIVE v=%s" % str(ball.linear_velocity.round()))
	_add_fx(ctr, Vector2(0, 120), 0.24, COMIC.RED, 40.0, "speed")


# 水獺生代幣：每隻零件每關上限 coin_cap，走跟撿金幣一樣的 coin_total
func on_otter_coin(ball: RigidBody2D, idx: int, n: int, cap: int) -> void:
	var got := int(part_coin.get(idx, 0))
	var add := mini(n, maxi(0, cap - got))
	if add <= 0:
		return
	part_coin[idx] = got + add
	coin_total += add
	coin_taken += add
	if debug:
		print("OTTER_COIN +%d total=%d/ %d" % [add, got + add, cap])
	var ctr: Vector2 = ball.position
	_add_float(ctr + Vector2(0, -26), "+%d 代幣" % add, COMIC.YEL, 14)
	_add_fx(ctr, Vector2(0, -80), 0.3, COMIC.YEL, 22.0, "star")


func on_peg_hit(ball: RigidBody2D, ctr: Vector2, hp: int, destroyed: bool) -> void:
	_add_fx(ctr, Vector2.ZERO, 0.20, Color("#dfe7f5"), 11.0, "pop")
	for i in 2:
		_add_fx(ctr, Vector2(randf_range(-40, 40), randf_range(-40, 20)), 0.18,
			Color("#c9cede"), 3.0, "spark")
	_add_shake(SHAKE_HIT * 0.25)
	if destroyed:
		ball.set_meta("raw", float(ball.get_meta("raw")) + 45.0)
		score.add_combo(2)
		# v4.67 失物招領箱（stone_coins）：撞碎鐵樁給代幣
		var sc_coins := int(relic_mod("stone_coins"))
		if sc_coins > 0:
			coin_total += sc_coins
			coin_taken += sc_coins
			_relic_pulse_mod("stone_coins")
		_add_float(ctr + Vector2(0, -12), "鐵樁倒 +45", C_WARM, 15)
		_add_fx(ctr, Vector2.ZERO, 0.45, C_WARM, 34.0, "ring")
		for i in 7:
			_add_fx(ctr, Vector2(randf_range(-90, 90), randf_range(-110, 30)), 0.45,
				Color("#c9cede"), 5.0, "spark")
		_add_shake(SHAKE_BIG * 0.6)
	elif hp <= 2:
		_add_float(ctr + Vector2(0, -10), "樁 %d" % hp, Color("#b9c4d8"), 11)


# =====================================================================
# 園方設施的回饋（v4.59）
# =====================================================================
# 電擊柵欄放電：每次觸電（on_hazard_effect）播一次；同一隻小豬又觸電就把舊的換掉重播，不會疊出兩份
func _add_zap(ball: RigidBody2D, p: Dictionary, block: bool) -> void:
	for i in range(zaps.size() - 1, -1, -1):
		if zaps[i]["ball"] == ball:
			zaps.remove_at(i)
	if zaps.size() >= ZAP_MAX:
		zaps.remove_at(0)
	zaps.append({"ball": ball, "idx": int(p["idx"]), "t": 0.0, "block": block,
		"life": HAZ.ZAP_BLOCK_LIFE if block else HAZ.ZAP_LIFE,
		"key": fposmod(ball.position.x * 3.7 + ball.position.y * 1.3, 997.0)})
	_sync_zaps()


# 小豬不見就收掉；柵欄被拆掉（或小豬飛遠了）就只剩小豬身上的電，不再從柵欄拉電弧
const ZAP_REACH := 150.0
func _update_zaps(delta: float) -> void:
	for i in range(zaps.size() - 1, -1, -1):
		var z: Dictionary = zaps[i]
		z["t"] = float(z["t"]) + delta
		if float(z["t"]) >= float(z["life"]) or not is_instance_valid(z["ball"]) or bool(z["ball"].get_meta("settled", false)):
			zaps.remove_at(i)
	_sync_zaps()


func _sync_zaps() -> void:
	for z in zaps:
		if not is_instance_valid(z["ball"]):
			continue
		z["c"] = z["ball"].position
		z["r"] = float(z["ball"].get_meta("br", G.BALL_R))
		z["lite"] = zaps.size() > ZAP_FULL
		var p: Dictionary = board.parts[int(z["idx"])] if int(z["idx"]) < board.parts.size() else {}
		var alive: bool = not p.is_empty() and board.alive(p)
		if alive:
			var ax := Vector2(PG.bar_half(DB.def(String(p["id"]))), 0).rotated(PG.rot_rad(int(p["rot"])))
			z["a"] = board.center_of(p) - ax
			z["b"] = board.center_of(p) + ax
		elif not z.has("a"):
			z["a"] = z["c"]
			z["b"] = z["c"]
		z["linked"] = alive and (z["c"] as Vector2).distance_to(((z["a"] as Vector2) + (z["b"] as Vector2)) * 0.5) < ZAP_REACH


# 觸電飄字：固定在柵欄「小豬的另一側」不飄動，不蓋住小豬的臉，也避開柵欄上方往上飄的耐久／拆除字。
# 同一隻又觸電 → 原地換新；不同小豬同時觸電 → 往外一行一行排，最多 SHOCK_ROWS 行，滿了換掉最舊的
const SHOCK_ROWS := 3
const SHOCK_ROW_H := 23.0
func _add_shock_float(ball: RigidBody2D, p: Dictionary, text: String) -> void:
	var idx := int(p["idx"])
	var ctr: Vector2 = board.raw_center_of(p)
	var dir := 1.0 if ball.position.y <= ctr.y else -1.0
	var used_rows := {}
	var oldest := -1
	for i in range(floaters.size() - 1, -1, -1):
		var q: Dictionary = floaters[i]
		if int(q.get("shock", -1)) != idx:
			continue
		if is_same(q["ball"], ball):
			floaters.remove_at(i)
			oldest -= 1 if oldest > i else 0
		elif float(q["dir"]) == dir:
			used_rows[int(q["row"])] = true
			if oldest < 0 or float(q["t"]) > float(floaters[oldest]["t"]):
				oldest = i
	var row := 0
	while used_rows.has(row):
		row += 1
	if row >= SHOCK_ROWS:
		row = int(floaters[oldest]["row"])
		floaters.remove_at(oldest)
	var half: float = board.raw_rect_of(p).size.y * 0.5
	var y := ctr.y + dir * (half + (32.0 if dir > 0.0 else 50.0) + SHOCK_ROW_H * float(row))
	var hw := _get_ui_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x * 0.5 + 8.0
	floaters.append({"p": Vector2(clampf(ctr.x, G.FX0 + hw, G.FX1 - hw), y), "text": text, "c": Color("#ff6b6b"), "s": 15,
		"t": 0.0, "life": 0.9, "vy": 0.0, "shock": idx, "ball": ball, "dir": dir, "row": row})


# 這座設施現在還會不會對場上的小豬起作用（會才跳電弧）。資料有 every_hit：每撞一次都電，所以一直有效到被拆掉；
# 沒有的：每隻只作用一次，飛行中每一隻都碰過了（used）就停，下一隻小豬再恢復
func _hazard_live(p: Dictionary) -> bool:
	if not board.alive(p):
		return false
	if bool(DB.def(String(p["id"])).get("every_hit", false)):
		return true
	var seen := false
	for b in balls.balls:
		if not is_instance_valid(b) or bool(b.get_meta("settled", false)):
			continue
		seen = true
		if not (b.get_meta("used", {}) as Dictionary).has(int(p["idx"])):
			return true
	return not seen


func on_hazard_effect(ball: RigidBody2D, p: Dictionary, d: Dictionary, info: Dictionary) -> void:
	var at: Vector2 = ball.position + Vector2(0, -22)
	var label := String(d["name"])
	match String(d["eff"]):
		"drain":
			label = "電！-%d 聲勢" % int(info.get("pts", 0.0))
			if bool(info.get("immune", false)):
				label = "電！聲勢免疫"
				_relic_pulse_mod("no_drain_pts")
			if int(info.get("combo", 0)) > 0:
				label += "・接力 -%d" % int(info["combo"])
			var block := bool(info.get("immune", false))
			_add_zap(ball, p, block)
			# 這四顆火花用全域亂數，數量固定（改了會動到飛行中的亂數序列）
			for i in 4:
				_add_fx(ball.position, Vector2(randf_range(-70, 70), randf_range(-70, 30)), 0.2, HAZ.YEL, 3.5, "spark")
			_add_shake(SHAKE_HIT * (0.25 if block else 0.6))
			_add_shock_float(ball, p, label)
			return
		"damp":
			label = "吸震！"
			if bool(info.get("resist", false)):
				label = "吸震！止滑"
				_relic_pulse_mod("slow_resist")
		"watch":
			label = "被拍到！聲勢 ×%.2f" % float(info.get("mult", 0.85))
			_add_fx(board.raw_center_of(p), Vector2.ZERO, 0.4, C_BOSS_RED, 40.0, "ring")
		"glue":
			label = "黏住！接力 %d→%d" % [int(info["before"]), int(info["after"])] if int(info.get("combo", 0)) > 0 else "黏住！"
			if bool(info.get("resist", false)):
				_relic_pulse_mod("slow_resist")
		"fan":
			label = "逆風！"
	_add_float(at, label, Color("#ff6b6b"), 15)


func on_hazard_chip(ball: RigidBody2D, ctr: Vector2, d: Dictionary, hp: int) -> void:
	_relic_pulse_mod("chip_add")
	_add_fx(ctr, Vector2.ZERO, 0.20, HAZ.YEL, 11.0, "pop")
	for i in 2:
		_add_fx(ctr, Vector2(randf_range(-40, 40), randf_range(-40, 20)), 0.18, C_BOSS_RED, 3.0, "spark")
	_add_shake(SHAKE_HIT * 0.25)
	_add_float(ctr + Vector2(0, -12), "%s %d" % [String(d.get("tag", "")), hp], Color("#ffb3b3"), 11)


# 拆掉設施：這隻小豬的聲勢獎勵已由 ball_mgr 加進 raw；這裡給代幣（走 coin_total，跟撿代幣一樣）
func on_hazard_broken(ball: RigidBody2D, ctr: Vector2, d: Dictionary, bonus: float) -> void:
	_relic_pulse_mod("haz_break_pts")
	var coins_got := int(d.get("break_coins", 0))
	coin_total += coins_got
	coin_taken += coins_got
	_add_float(ctr + Vector2(0, -16), "拆掉了！+%d" % int(bonus), C_WARM, 17)
	if coins_got > 0:
		_add_float(ctr + Vector2(0, 8), "+%d 代幣" % coins_got, COMIC.YEL, 15)
	_add_fx(ctr, Vector2.ZERO, 0.5, C_BOSS_RED, 38.0, "ring")
	_add_fx(ctr, Vector2.ZERO, 0.45, COMIC.YEL, 26.0, "ring")
	for i in 8:
		_add_fx(ctr, Vector2(randf_range(-100, 100), randf_range(-120, 30)), 0.45,
			C_BOSS_RED if i % 2 == 0 else HAZ.YEL, 5.0, "spark")
	_add_shake(SHAKE_BIG * 0.7)


func on_web_shot(from: Vector2, to: Vector2) -> void:
	web_shots.append({"a": from, "b": to, "t": 0.75})
	if web_shots.size() > 2:
		web_shots.remove_at(0)
	_add_fx(from, Vector2.ZERO, 0.4, Color("#c9a6ff"), 26.0, "ring")
	_add_float(from + Vector2(0, -14), "蜘蛛絲！", Color("#c9a6ff"), 14)


# 整投只有一隻而且滾回拉把（ball_mgr 已把它移除）→ 回到擺盤階段重拉，不算一顆球
func on_ball_returned() -> void:
	balls.end_flight()
	state = "build"
	state_t = 0.0
	pull_drag = false
	# 力道不足退回來時，手牌已在發射前收進棄牌堆，這裡要重新補滿
	# （抽牌堆空了就從棄牌堆洗回來），否則會變成空手無法擺盤
	_refill_hand()
	message = "力道不足，小豬滾回彈射器——拉深一點再放（這隻不算）"
	message_t = 2.6
	_add_float(Vector2(G.RAIL_CH_X, G.LAUNCH_Y - 40.0), "力道不足", C_MAGENTA, 14)
	queue_redraw()


func on_ball_landed(pos: Vector2, total: float, pocket: Dictionary, pmul: float) -> void:
	var col := C_NEON
	var label := "聲勢 +%d（%s）" % [int(total), _slot_text(snappedf(pmul, 0.01))]
	if pmul >= 1.49:
		col = _slot_color(pmul)
	elif pmul < 0.99:
		col = Color("#b9b6cf")
	if not pocket.is_empty():
		var pd: Dictionary = DB.def(String(pocket["id"]))
		col = pd["color"]
		_add_fx(Vector2(pos.x, G.LAND_Y - 12.0), Vector2.ZERO, 0.55, col, 34.0, "ring")
		_add_shake(SHAKE_BIG)
	_add_float(Vector2(pos.x, G.LAND_Y - 40.0), label, col, 17)


# 沒落進底部終點站（出界、逾時、卡住）：這隻小豬 0 聲勢（v4.50）
func on_ball_missed(pos: Vector2, reason: String) -> void:
	miss_total += 1
	if _has_relic_eff("scar_pts"):
		_relic_pulse_eff("scar_pts", "傷疤多 1")
	var at := Vector2(clampf(pos.x, G.FX0 + 60.0, G.FX1 - 60.0), clampf(pos.y, 200.0, G.LAND_Y - 40.0))
	if reason == balls.SETTLE_SEALED:
		_add_float(at, "封條！沒進站  0", C_BOSS_RED, 17)
		_add_fx(Vector2(pos.x, G.LAND_Y + 18.0), Vector2.ZERO, 0.45, C_BOSS_RED, 30.0, "ring")
		return
	if reason == balls.SETTLE_STUCK:
		# v4.68：推滿救援還卡住，在小豬原地爆一圈、寫清楚是「卡住」被沒收
		_add_float(at, "卡住沒收  0", COMIC.RED, 17)
		_add_fx(pos, Vector2.ZERO, 0.5, COMIC.RED, 28.0, "ring")
		return
	_add_float(at, "沒進終點站  0", COMIC.RED, 17)


# =====================================================================
# 輸入
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		# v5.1 隱藏測試關：F2 任何時候都有效（含序章、標題畫面）
		if event.keycode == KEY_F2:
			_toggle_test()
			return
		# 序章：Esc 跳過，其他鍵翻下一張
		if state == "prologue" and event.keycode != KEY_F1:
			if event.keycode == KEY_ESCAPE:
				_end_prologue()
			else:
				_next_prologue()
			return
		# 關卡開場卡：任何按鍵都讓它提早淡出（按鍵本身照常生效）
		if intro_t > INTRO_FADE:
			intro_t = INTRO_FADE
		if test_mode and tools.key(event.keycode):
			return
		match event.keycode:
			KEY_F1:
				debug = not debug
				return
			KEY_BRACKETLEFT:
				if test_mode:
					_test_flip(-1)
					return
			KEY_BRACKETRIGHT, KEY_TAB:
				if test_mode:
					_test_flip(1)
					return
			KEY_P:
				show_path = not show_path
				message = "路線預覽：%s" % ("開" if show_path else "關")
				message_t = 1.6
				queue_redraw()
				return
			KEY_Q:
				if drag_idx >= 0 or move_idx >= 0:
					_rotate_step(-1)
					rot_rep = 0.26
					return
			KEY_E:
				if drag_idx >= 0 or move_idx >= 0:
					_rotate_step(1)
					rot_rep = 0.26
					return
			KEY_R:
				if drag_idx >= 0 or move_idx >= 0:
					_rotate()
					return
				if state == "over" or state == "clear" or state == "select":
					start_run(school)
					return
			KEY_1:
				if state == "select":
					start_run(String(DB.SCHOOLS[0]["id"]))
				return
			KEY_2:
				if state == "select":
					start_run(String(DB.SCHOOLS[1]["id"]))
				return
			KEY_3:
				if state == "select":
					start_run(String(DB.SCHOOLS[2]["id"]))
				return
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if state == "build":
					fire()
				elif state == "shop":
					_leave_shop()
				return
			KEY_ESCAPE:
				# v4.74：抓著零件時 Esc 直接放回手牌
				if drag_hold and drag_idx >= 0:
					_hold_cancel()
					message = "放回手牌"
					message_t = 1.2
					return
				# v4.75：抓著盤面夥伴時 Esc 放回原位
				if move_hold and move_idx >= 0:
					_move_hold_cancel()
					message = "放回原位"
					message_t = 1.2
					return
				# 圖鑑要先判斷：從商店開圖鑑時按 Esc 只關圖鑑，不會連帶離開商店
				if state == "codex":
					state = codex_back
					queue_redraw()
				elif state == "shop" and sell_open:
					sell_open = false
					queue_redraw()
				elif state == "loot":
					skip_loot()
				elif state == "shop":
					_leave_shop()
				return
			KEY_C:
				if state == "codex":
					state = codex_back
					queue_redraw()
				elif state == "select" or state == "shop":
					_codex_open()
				return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_press(_event_pos(event))
			else:
				_on_release(_event_pos(event))
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP
				or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if drag_idx >= 0 or move_idx >= 0:
				# v4.74：滾輪往上＝順時針、往下＝逆時針（跟 Q／E 一致）
				_rotate_step(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			elif _codex_parts_on() and cdx_grab == "":
				var notch: float = event.factor if event.factor > 0.0 else 1.0
				_codex_scroll_to(cdx_scroll + (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0) * CDX_WHEEL * notch)
	elif event is InputEventMouseMotion:
		var mpos := _event_pos(event)
		if pull_drag and state == "aim":
			# 拉把吸附成 10 格，玩家每拖一格就是一級力道
			var raw := clampf((mpos.y - G.KNOB_Y) / G.PULL_MAX, 0.0, 1.0)
			pull = level_to_pull(int(ceil(raw * float(POWER_STEPS) - 0.001)))
			queue_redraw()
		_pointer_move(mpos)


# 事件的位置。名冊用事件自帶的座標（觸控拖曳與測試都準），其他畫面沿用目前的滑鼠位置
func _event_pos(event: InputEventMouse) -> Vector2:
	if state == "codex" or cdx_grab != "":
		return get_canvas_transform().affine_inverse() * event.position
	return get_global_mouse_position()


# 指標移動（滑鼠 motion；headless 測試直接呼叫）：托盤上按住的夥伴拖動夠遠就開始搬
func _pointer_move(mpos: Vector2) -> void:
	if cdx_grab != "" and state == "codex":
		_codex_drag(mpos)
		_update_hover(mpos)
		return
	# v4.74：手牌按著但已經移動超過門檻 → 這是拖曳，不是「點一下抓起」
	if drag_tap_ok and mpos.distance_to(drag_press_pos) > TAP_MAX_DIST:
		drag_tap_ok = false
	# v4.75：盤面夥伴同理 —— 移動超過門檻就是拖曳，不是「點一下抓起」
	if move_tap_ok and mpos.distance_to(move_press_pos) > TAP_MAX_DIST:
		move_tap_ok = false
	if pend_move_idx >= 0 and mpos.distance_to(pend_move_pos) > TAP_MAX_DIST:
		var pi := pend_move_idx
		pend_move_idx = -1
		if state == "build" and drag_idx < 0 and move_idx < 0:
			_begin_move(pi, pend_move_pos)
	_drag_update(mpos)
	_update_hover(mpos)


# 拉把的抓取範圍（比旋鈕大一點，比較好抓）
func _plunger_rect() -> Rect2:
	return Rect2(G.RAIL_CH_X - 42.0, G.KNOB_Y - 40.0, 84.0, 170.0)


# 游標懸浮：找出滑鼠下的零件或手牌，用來跳功能說明
func _update_hover(pos: Vector2) -> void:
	var hp := -1
	var hc := -1
	var hb := -1
	var hsl := -1
	# 指標在測試工具面板上：蓋住的盤面、手牌、球種托盤都沒有反應
	var under := test_mode and bool(tools.covers(pos))
	if state == "build" and not under:
		if drag_idx < 0 and move_idx < 0:
			hp = _part_at(pos)
			if hp < 0:
				hc = _hand_at(pos)
			# 被封條封住的終點站格子也有說明（v4.59）
			if hp < 0 and hc < 0 and pos.y >= G.LAND_Y and pos.y <= G.LAND_Y + G.LAND_H \
					and pos.x >= G.FX0 and pos.x <= G.FX1 and board.slot_sealed(pos.x):
				hsl = board.slot_index(pos.x)
	if not under and state != "select" and state != "prologue" and pos.y >= 986.0 and pos.y <= 1040.0:
		for i in range(ball_index, balls_max):
			if _ball_dot_pos(i).distance_to(pos) <= 24.0:
				hb = i
	var hbtn := _btn_at(pos)
	var hcx := -1
	if state == "codex" and codex_tab != 1:
		# 夥伴頁按住時先不換卡（可能是要捲動），真的捲起來就收掉說明
		match cdx_grab:
			"":
				hcx = _codex_at(pos)
			"press":
				hcx = hover_codex
	if hcx != hover_codex:
		hover_codex = hcx
		if overlay != null:
			overlay.queue_redraw()
	var hs := -1
	if hbtn.begins_with("shop:"):
		var si := int(hbtn.substr(5))
		if String(shop_items[si]["kind"]) == "part":
			hs = si
	# 抗爭道具的說明視窗：補給站／戰利品的道具架與貨架、盤面時的 HUD 道具架
	var hr := ""
	if hbtn.begins_with("relic:"):
		hr = "shop:" + hbtn.substr(6)
	elif hbtn.begins_with("held:"):
		hr = hbtn
	elif _hud_relic_visible() and not _hud_relic_zoomed() and drag_idx < 0 and move_idx < 0:
		for i in relics.size():
			if _hud_relic_rect(i).grow(3.0).has_point(pos):
				hr = "hud:%d" % i
	if hr != hover_relic:
		hover_relic = hr
		if overlay != null:
			overlay.queue_redraw()
	if hp != hover_idx or hc != hover_card or hb != hover_ball or hbtn != hover_btn or hs != hover_shop \
			or hsl != hover_seal:
		hover_seal = hsl
		hover_idx = hp
		hover_card = hc
		hover_ball = hb
		hover_btn = hbtn
		hover_shop = hs
		queue_redraw()
		if overlay != null:
			overlay.queue_redraw()
	# 游標形狀：可按的按鈕 → 手指；擺盤時可拖的零件／手牌／拉把 → 拖曳；其他 → 箭頭
	var cs := Input.CURSOR_ARROW
	if hover_btn != "":
		cs = Input.CURSOR_POINTING_HAND
	elif state == "build" and _is_seed(hover_idx):
		cs = Input.CURSOR_FORBIDDEN   # 園方鐵樁：拔不動
	elif state == "build" and (hover_idx >= 0 or can_afford(hover_card) \
			or _plunger_rect().has_point(pos)):
		cs = Input.CURSOR_DRAG
	if cs != _cursor_shape:
		_cursor_shape = cs
		Input.set_default_cursor_shape(cs)


# 找出游標下「現在按得下去」的按鈕；停用的按鈕回傳空字串
func _btn_at(pos: Vector2) -> String:
	if test_mode and tools.covers(pos):
		return tools.btn_at(pos)
	match state:
		"build":
			if BTN_MAIN.has_point(pos):
				return "fire"
		"shop":
			if SHOP_REROLL.has_point(pos):
				return "reroll" if coin_total >= reroll_cost() else ""
			if SHOP_LEAVE.has_point(pos):
				return "leave"
			if SHOP_SELL.has_point(pos):
				return "sell_toggle"
			# 抗爭道具（v4.65）：道具架（點兩下賣出）、加一層架子、道具貨架
			for i in relics.size():
				if _held_rect(i, SHOP_HELD_Y).has_point(pos):
					return "held:%d" % i
			if SHELF_BTN.has_point(pos):
				return "shelf" if (shelf_price() >= 0 and coin_total >= shelf_price()) else ""
			if not sell_open:
				for i in relic_shop.size():
					if _relic_shop_rect(i).has_point(pos):
						return "" if bool(relic_shop[i]["sold"]) else "relic:%d" % i
			if sell_open:
				var sids := _sell_ids()
				for i in sids.size():
					if _sell_rect(i, sids.size()).has_point(pos):
						return "sell:%d" % i if _sell_block() == "" else ""
				return ""
			for i in shop_items.size():
				if _shop_rect(i).has_point(pos):
					return "" if bool(shop_items[i]["sold"]) else "shop:%d" % i
		"loot":
			if LOOT_SKIP.has_point(pos):
				return "loot_skip"
			for i in loot_items.size():
				if _loot_rect(i).has_point(pos):
					return "loot:%d" % i
			for i in relics.size():
				if _held_rect(i, LOOT_HELD_Y).has_point(pos):
					return "held:%d" % i
		"over", "clear":
			if RES_RETRY.has_point(pos):
				return "retry"
			if RES_MENU.has_point(pos):
				return "menu"
		"prologue":
			if PRO_SKIP.has_point(pos):
				return "pro_skip"
			if PRO_NEXT.has_point(pos):
				return "pro_next"
		"select":
			if CDX_OPEN.has_point(pos):
				return "cdx_open"
			for i in DB.SCHOOLS.size():
				if _school_rect(i).has_point(pos):
					return "school:%d" % i
		"codex":
			if cdx_grab != "":
				return "cdx_bar" if cdx_grab == "bar" else ""
			if codex_tab == 0 and CDX_BAR_HIT.has_point(pos) and _codex_scroll_max() > 0.0:
				return "cdx_bar"
			if CDX_TAB_PARTS.has_point(pos):
				return "cdx_tab0"
			if CDX_TAB_BALLS.has_point(pos):
				return "cdx_tab1"
			if CDX_TAB_RELICS.has_point(pos):
				return "cdx_tab2"
			if CDX_BACK.has_point(pos):
				return "cdx_back"
	return ""


# 共用按鈕（v4.40）：硬陰影固定不動，hover 時本體上移 3 px、外框加粗 1.5 px
func _btn(ci: CanvasItem, r: Rect2, fill: Color, label: String, size: int, hovered: bool,
		rad: float = 14.0, txt: Color = C_INK) -> void:
	var font := _get_ui_font()
	# 半透明陰影用單一多邊形填色，避免 rrect 的圓角圓形疊色變深
	ci.draw_colored_polygon(COMIC.rrect_loop(Rect2(r.position + Vector2(0, 7), r.size), rad),
		Color(0.03, 0.02, 0.06, 0.65))
	var body := Rect2(r.position + Vector2(0, -3.0 if hovered else 0.0), r.size)
	COMIC.rrect(ci, body, rad, fill)
	COMIC.rrect_outline(ci, body, rad, C_INK, 6.5 if hovered else 5.0)
	COMIC.ctext(ci, font, body.get_center().x, body.get_center().y + float(size) * 0.38, label, size, txt, 0.0)


func _on_press(pos: Vector2) -> void:
	if _codex_parts_on():
		_codex_press(pos)
	# 觸控輕點不會先送 motion：按下時先更新 hover，說明視窗與按鈕狀態才會對
	_update_hover(pos)
	if test_mode and tools.press(pos):
		_update_hover(pos)   # 面板開合、換頁後，指標下的按鈕不一樣了
		queue_redraw()
		return
	if state == "prologue":
		if PRO_SKIP.has_point(pos):
			_end_prologue()
		else:
			_next_prologue()
		return
	# 關卡開場卡：點一下就淡出，但這次點擊照常往下處理，不會擋操作
	if intro_t > INTRO_FADE:
		intro_t = INTRO_FADE
	if state == "codex":
		if CDX_TAB_PARTS.has_point(pos):
			codex_tab = 0
		elif CDX_TAB_BALLS.has_point(pos):
			codex_tab = 1
		elif CDX_TAB_RELICS.has_point(pos):
			codex_tab = 2
			hover_codex = -1
		elif CDX_BACK.has_point(pos):
			state = codex_back
		queue_redraw()
		return
	if state == "select":
		if CDX_OPEN.has_point(pos):
			_codex_open()
			return
		for i in DB.SCHOOLS.size():
			if _school_rect(i).has_point(pos):
				start_run(String(DB.SCHOOLS[i]["id"]))
				return
		return
	if state == "over" or state == "clear":
		# 失敗／全破：再來一局（同流派）或回封面換流派；點彈窗外沒反應
		if RES_RETRY.has_point(pos):
			start_run(school)
		elif RES_MENU.has_point(pos):
			state = "select"
			hover_btn = ""
			queue_redraw()
		return
	if state == "levelclear":
		# 達標畫面：點任意位置直接進商店（魔王關先到戰利品三選一；不點的話 2.2 秒後也會自動進）
		_after_clear()
		return
	# 賣出確認中點了道具架以外的地方＝取消
	if relic_sell_pick >= 0 and state in ["shop", "loot"] and not _held_rect(relic_sell_pick, _held_y()).has_point(pos):
		_relic_sell_cancel()
	if state == "loot":
		_loot_press(pos)
		return
	if state == "shop":
		if SHOP_REROLL.has_point(pos):
			_reroll_shop()
			return
		if SHOP_LEAVE.has_point(pos):
			_leave_shop()
			return
		if SHOP_SELL.has_point(pos):
			_toggle_sell()
			return
		for i in relics.size():
			if _held_rect(i, SHOP_HELD_Y).has_point(pos):
				_relic_sell_click(i)
				return
		if SHELF_BTN.has_point(pos):
			buy_shelf()
			return
		if not sell_open:
			for i in relic_shop.size():
				if _relic_shop_rect(i).has_point(pos):
					buy_relic(i)
					return
		if sell_open:
			# 送走清單打開時貨架收起，點不到；點停用的卡也給提示（差額／下限）
			var sids := _sell_ids()
			for i in sids.size():
				if _sell_rect(i, sids.size()).has_point(pos):
					_sell_card(String(sids[i]))
					return
			return
		for i in shop_items.size():
			if _shop_rect(i).has_point(pos):
				_buy_shop(i)
				return
		return
	if state == "flying" and pos.x >= G.FX0 - 12.0 and pos.x <= G.FX1 + 12.0 \
			and pos.y >= G.FY0 - 12.0 and pos.y <= G.LAND_Y:
		if balls.web_pull(pos):
			_add_fx(pos, Vector2.ZERO, 0.5, Color("#c9a6ff"), 34.0, "ring")
			return
	if state != "build":
		return
	# v4.74：抓著中（點一下抓起）→ 這一擊就是「放下」；點發射鈕或手牌區則是取消
	if drag_hold and drag_idx >= 0:
		if BTN_MAIN.has_point(pos):
			_hold_cancel()
			fire()
			return
		if _hand_panel().has_point(pos):
			_hold_cancel()
			message = "放回手牌"
			message_t = 1.4
			queue_redraw()
			return
		if drag_valid and _place_held():
			return
		message = "點盤面放下，點手牌放回" if drag_quiet else "放不下：%s（滾輪旋轉、Esc 放回）" % _drag_block_text()
		message_t = 1.6
		queue_redraw()
		return
	# v4.51：上一次拖曳的放開事件遺失（游標拖出視窗放開等）→ 先把搬到一半的夥伴放回原位，
	# 不然牠會一直卡在 cx = -99（看不到也點不到）
	# v4.75：盤面夥伴抓著中 → 這一擊就是放下（原地點一下＝轉 45°）
	if move_hold and move_idx >= 0:
		_drag_update(pos)   # 點下去的瞬間位置可能還沒觸發 pointer_move，先重算落點
		if BTN_MAIN.has_point(pos):
			_move_hold_cancel()
			fire()
			return
		if _hand_panel().has_point(pos) and _hand_owner(move_idx) >= 0:
			var rid := String(board.parts[move_idx]["id"])
			return_to_hand(move_idx)
			move_hold = false
			move_idx = -1
			message = "收回%s，派遣點剩 %d/%d" % [String(DB.def(rid)["name"]), place_left, place_cap()]
			message_t = 1.6
			queue_redraw()
			return
		var mp: Dictionary = board.parts[move_idx]
		# 形狀中心不一定落在身體上（三角形、弧形），所以點在身體任何地方、手指沒移開也算原地
		if (drag_cell == move_origin or pos.distance_to(move_press_pos) <= TAP_MAX_DIST) \
				and posmod(move_rot - move_rot0, 360) == 0:
			# 原地點一下：轉 45°（手機沒有滾輪也能轉）
			_tap_rotate(move_idx)
			move_hold = false
			move_idx = -1
			queue_redraw()
			return
		if drag_valid and board.move_to(move_idx, drag_cell.x, drag_cell.y, move_rot, ban_rects):
			_relocate_coins_under(int(mp["cx"]), int(mp["cy"]),
				int(mp["cw"]), int(mp["ch"]))
			message = "%s 移到 (%d,%d)" % [String(DB.def(String(mp["id"]))["name"]), drag_cell.x, drag_cell.y]
			message_t = 1.2
			move_hold = false
			move_idx = -1
			drag_valid = false
			queue_redraw()
			return
		message = "點盤面放下，按 Esc 放回原位" if drag_quiet else "放不下：%s（滾輪旋轉、Esc 放回原位）" % _drag_block_text()
		message_t = 1.6
		queue_redraw()
		return
	_cancel_stale_drag()
	pend_move_idx = -1
	var under := _part_at(pos)
	var under_animal := under >= 0 and not _is_seed(under)
	if hover_ball >= 0:
		# 點球種托盤：只顯示說明，不穿透到盤面；底下有夥伴的話記著，拖動夠遠才開始搬
		if under_animal:
			pend_move_idx = under
			pend_move_pos = pos
		queue_redraw()
		return
	if BTN_MAIN.has_point(pos):
		fire()
		return
	if _plunger_rect().has_point(pos):
		# 抓拉把：往下拖決定力道，放開才發射
		state = "aim"
		aim_t = 0.0
		pull = 0.0
		pull_auto = false
		pull_drag = true
		message = "往下拉彈射器決定力道（1～10 格），放手發射"
		message_t = 2.2
		queue_redraw()
		return
	var hi := _hand_at(pos)
	if hi >= 0:
		if not bool(hand[hi]["placed"]) and not can_afford(hi):
			# 派遣點不夠：卡片顯示成不可擺，按下去只提示
			message = "派遣點不夠：%s 要 %d 點，只剩 %d" % [String(DB.def(String(hand[hi]["id"]))["name"]),
				DB.dp(String(hand[hi]["id"])), place_left]
			message_t = 1.6
			queue_redraw()
		elif not bool(hand[hi]["placed"]):
			drag_idx = hi
			drag_rot = int(hand[hi].get("rot", 0))
			drag_hold = false
			drag_tap_ok = true          # v4.74：按著沒移動就放開 → 進入「抓著」模式
			drag_press_pos = pos
			drag_press_ms = Time.get_ticks_msec()
			_drag_update(pos)
		return
	if under_animal:
		_begin_move(under, pos)
	elif _is_hazard(under):
		# 園方設施（v4.59）：跟鐵樁一樣拔不動、轉不動、蓋不掉
		var hz: Dictionary = board.parts[under]
		_add_float(board.center_of(hz) + Vector2(0, -18), "設施拔不動", Color("#ff8a8a"), 15)
		_add_fx(board.center_of(hz), Vector2.ZERO, 0.3, C_BOSS_RED, 18.0, "ring")
		if hz.has("hp"):
			message = "%s是園方裝的，拔不動也蓋不掉——讓小豬撞 %d 下把它拆了" % [String(DB.def(String(hz["id"]))["name"]), int(hz["hp"])]
		else:
			message = "%s是園方裝的，拔不動也拆不掉——只能讓小豬繞開" % String(DB.def(String(hz["id"]))["name"])
		message_t = 1.8
		queue_redraw()
	elif under >= 0:
		# 園方鐵樁：不能拖、不能轉、不能收，也不能被夥伴蓋掉（v4.54）；給明確回饋
		_add_float(board.center_of(board.parts[under]) + Vector2(0, -18), "鐵樁拔不動", Color("#a9b8cd"), 15)
		_add_fx(board.center_of(board.parts[under]), Vector2.ZERO, 0.3, Color("#a9b8cd"), 18.0, "ring")
		message = "園方鐵樁釘死了，拔不動也蓋不掉——讓小豬把它撞碎吧"
		message_t = 1.8
		queue_redraw()


# 開始搬一隻盤面上的夥伴（鐵樁不會進來）
func _begin_move(pi: int, pos: Vector2) -> void:
	if pi < 0 or pi >= board.parts.size() or not board.alive(board.parts[pi]) or _is_seed(pi):
		return
	move_idx = pi
	move_rot = int(board.parts[pi]["rot"])
	move_rot0 = move_rot
	move_origin = Vector2i(int(board.parts[pi]["cx"]), int(board.parts[pi]["cy"]))
	move_press_pos = pos
	move_press_ms = Time.get_ticks_msec()
	move_hold = false
	move_tap_ok = true          # v4.75：按著沒移動就放開 → 進入「抓著」模式
	board.place_unoccupy(pi)
	_drag_update(pos)


func _is_seed(idx: int) -> bool:
	return idx >= 0 and idx < board.parts.size() and bool(board.parts[idx].get("seed", false))


# v4.74：把抓著的（或拖著的）手牌放到現在的格子；成功回 true 並結束抓取
func _place_held() -> bool:
	if drag_idx < 0 or drag_idx >= hand.size() or not drag_valid:
		return false
	var id := String(hand[drag_idx]["id"])
	var idx: int = board.place(id, drag_cell.x, drag_cell.y, drag_rot, -1)
	if idx < 0:
		return false
	_relocate_coins_under(drag_cell.x, drag_cell.y,
		int(board.parts[idx]["cw"]), int(board.parts[idx]["ch"]))
	_mark_placed(drag_idx, idx)
	_add_fx(board.center_of(board.parts[idx]), Vector2.ZERO, 0.4,
		DB.region_color(id), 26.0, "ring")
	_add_shake(1.0)
	message = "派遣點剩 %d/%d" % [place_left, place_cap()]
	message_t = 1.4
	drag_idx = -1
	drag_valid = false
	drag_hold = false
	drag_tap_ok = false
	queue_redraw()
	return true


# v4.74：取消抓取（Esc／點手牌區／點發射鈕），卡片回到手牌
func _hold_cancel() -> void:
	drag_idx = -1
	drag_valid = false
	drag_hold = false
	drag_tap_ok = false
	queue_redraw()


# 放開事件遺失時的保險：搬到一半的夥伴放回原位、拖到一半的手牌取消
func _cancel_stale_drag() -> void:
	if move_idx >= 0:
		# place_unoccupy 不改 rot，所以 parts[...]["rot"] 就是原本的角度
		board.move_to(move_idx, move_origin.x, move_origin.y, int(board.parts[move_idx]["rot"]))
		move_idx = -1
	move_hold = false
	move_tap_ok = false
	drag_idx = -1
	drag_valid = false
	drag_hold = false
	drag_tap_ok = false


# v4.75：取消盤面夥伴的抓取（Esc／點發射鈕），放回原位
func _move_hold_cancel() -> void:
	if move_idx >= 0:
		board.move_to(move_idx, move_origin.x, move_origin.y, int(board.parts[move_idx]["rot"]))
	move_idx = -1
	move_hold = false
	move_tap_ok = false
	drag_valid = false
	queue_redraw()


func _on_release(pos: Vector2) -> void:
	if cdx_grab != "":
		_codex_release(pos)
		return
	pend_move_idx = -1
	if pull_drag and state == "aim":
		var p := pull
		pull_drag = false
		if p > 0.03:
			_launch(p)
		else:
			state = "build"
			message = "彈射器沒拉開——再抓一次"
			message_t = 1.8
		queue_redraw()
		return
	if drag_idx >= 0:
		# v4.74：只是點一下手牌（沒拖動）→ 抓起牠，等下一次點擊才放下
		if drag_tap_ok and pos.distance_to(drag_press_pos) <= TAP_MAX_DIST \
				and Time.get_ticks_msec() - drag_press_ms <= TAP_MAX_MS:
			drag_tap_ok = false
			drag_hold = true
			_drag_update(pos)
			message = "抓著 %s：移動滑鼠挑位置、點一下放下，滾輪↑順時針／↓逆時針，Esc 放回" % \
				String(DB.def(String(hand[drag_idx]["id"]))["name"])
			message_t = 2.6
			queue_redraw()
			return
		drag_tap_ok = false
		if drag_valid:
			_place_held()
		elif not drag_quiet:
			_block_hint_from_drag("放回手牌")
		drag_idx = -1
		drag_valid = false
		drag_hold = false
		queue_redraw()
	elif move_idx >= 0:
		# v4.75：只是點一下盤面夥伴（沒拖動）→ 抓起來，等下一次點擊才放下
		if move_tap_ok and pos.distance_to(move_press_pos) <= TAP_MAX_DIST \
				and Time.get_ticks_msec() - move_press_ms <= TAP_MAX_MS:
			move_tap_ok = false
			move_hold = true
			_drag_update(pos)
			message = "抓著 %s：移動挑位置、點一下放下（原地點一下＝轉 45°），滾輪↑順／↓逆，Esc 放回" % \
				String(DB.def(String(board.parts[move_idx]["id"]))["name"])
			message_t = 2.6
			queue_redraw()
			return
		move_tap_ok = false
		if _hand_panel().has_point(pos) and _hand_owner(move_idx) >= 0:
			# 拖回手牌區：收回本球剛擺的夥伴，退還派遣點
			var rid := String(board.parts[move_idx]["id"])
			return_to_hand(move_idx)
			message = "收回%s，派遣點剩 %d/%d" % [String(DB.def(rid)["name"]), place_left, place_cap()]
			message_t = 1.6
		elif drag_valid and board.move_to(move_idx, drag_cell.x, drag_cell.y, move_rot, ban_rects):
			var mp: Dictionary = board.parts[move_idx]
			_relocate_coins_under(int(mp["cx"]), int(mp["cy"]), int(mp["cw"]), int(mp["ch"]))
		else:
			if not drag_valid and not drag_quiet:
				_block_hint_from_drag("放回原位")
			# v4.51：搬動中按 Q／E 轉了角度又放在不合法的位置 → 新角度塞不回原位時，
			# 舊版 move_to 失敗後夥伴就卡在 cx = -99（消失、沒有碰撞、再也點不到）；改成用原角度放回
			# 新角度會伸進禁放區也算塞不回去
			if not board.move_to(move_idx, move_origin.x, move_origin.y, move_rot, ban_rects):
				board.move_to(move_idx, move_origin.x, move_origin.y, int(board.parts[move_idx]["rot"]))
		move_idx = -1
		move_hold = false
		drag_valid = false
		queue_redraw()


# 點一下盤面動物：以中心為準轉 45 度；轉了會撞到別人或跑出區域就留在原角度
func _tap_rotate(idx: int) -> void:
	var p: Dictionary = board.parts[idx]
	var id := String(p["id"])
	var nr := posmod(move_rot + TAP_ROT_STEP, 360)
	var nf: Vector2i = board.foot(id, nr)
	# 形狀中心留在原地。中心一下對齊格線、一下對齊格子中央時會差半格，
	# 去程往左上、回程往右下，連點幾下才不會越跑越遠
	var pv := PG.pivot(DB.def(id), move_rot)
	var dp := pv - PG.pivot(DB.def(id), nr)
	var cx := move_origin.x + int(floor(dp.x) if is_equal_approx(pv.x, floor(pv.x)) else ceil(dp.x))
	var cy := move_origin.y + int(floor(dp.y) if is_equal_approx(pv.y, floor(pv.y)) else ceil(dp.y))
	cx = clampi(cx, 0, G.COLS - nf.x)
	cy = clampi(cy, 0, G.ROWS - nf.y)
	if board.move_to(idx, cx, cy, nr, ban_rects) or board.move_to(idx, move_origin.x, move_origin.y, nr, ban_rects):
		_add_fx(board.center_of(board.parts[idx]), Vector2.ZERO, 0.3, DB.region_color(id), 20.0, "ring")
		var mp: Dictionary = board.parts[idx]
		_relocate_coins_under(int(mp["cx"]), int(mp["cy"]), int(mp["cw"]), int(mp["ch"]))
		message = "%s 轉到 %d°（點一下轉 45°）" % [String(DB.def(id)["name"]), nr]
	else:
		# 要在放回原位之前查（這時牠自己不佔格）
		var why: Dictionary = board.place_check(id, cx, cy, nf.x, nf.y, idx, nr, ban_rects)
		board.move_to(idx, move_origin.x, move_origin.y, move_rot)
		message = "這裡轉不過去：%s" % _block_text(id, why)
		_set_block_hint(why, Rect2(G.FX0 + float(cx) * G.CELL, G.FY0 + float(cy) * G.CELL,
			float(nf.x) * G.CELL, float(nf.y) * G.CELL), _block_text(id, why))
	message_t = 1.6


func _rotate() -> void:
	if drag_idx >= 0:
		drag_rot = (drag_rot + 90) % 360
		hand[drag_idx]["rot"] = drag_rot
		_drag_update(get_global_mouse_position())
	elif move_idx >= 0:
		move_rot = (move_rot + 90) % 360
		_drag_update(get_global_mouse_position())
	queue_redraw()


# v4.78：5 度為單位的自由旋轉（Q 逆時針、E 順時針），0～355 度全向
const ROT_STEP := 5
func _rotate_step(dir: int) -> void:
	if drag_idx >= 0:
		drag_rot = posmod(drag_rot + dir * ROT_STEP, 360)
		hand[drag_idx]["rot"] = drag_rot
		_drag_update(get_global_mouse_position())
	elif move_idx >= 0:
		move_rot = posmod(move_rot + dir * ROT_STEP, 360)
		_drag_update(get_global_mouse_position())
	queue_redraw()


func _ban_blocked(cx: int, cy: int, w: int, h: int) -> bool:
	# 開局撒園方設施、金幣用：整個矩形都要避開禁放區。
	# 夥伴的放置走 board.place_check（同一個 ban_hit，但只看真正佔用的格子）
	return board.ban_hit(ban_rects, cx, cy, w, h)


func _drag_update(pos: Vector2) -> void:
	if drag_idx < 0 and move_idx < 0:
		return
	var id := ""
	var rot := 0
	if drag_idx >= 0:
		id = String(hand[drag_idx]["id"])
		rot = drag_rot
	else:
		id = String(board.parts[move_idx]["id"])
		rot = move_rot
	var d: Dictionary = DB.def(id)
	var fp: Vector2i = board.foot(id, rot)
	# 指標抓著形狀中心（不是外框中心），轉動時形狀才不會跳
	var pv := PG.pivot(d, rot)
	var cx := int(floor((pos.x - G.FX0) / G.CELL - pv.x + 0.5))
	var cy := int(floor((pos.y - G.FY0) / G.CELL - pv.y + 0.5))
	if String(d["shape"]) == "zone":
		cy = G.ROWS - fp.y  # 洞口一律貼在結算列
	drag_cell = Vector2i(cx, cy)
	var ignore := move_idx if move_idx >= 0 else -1
	drag_region_ok = DB.region_fits(id, cy, fp.y)
	# v4.51／v4.53：派遣點只在「從手牌擺新夥伴」時檢查（剩餘點數 ≥ 該卡耗費）；
	# 搬動已在盤面上的夥伴不檢查、不扣點
	var afford := drag_idx < 0 or can_afford(drag_idx)
	drag_check = board.place_check(id, cx, cy, fp.x, fp.y, ignore, rot, ban_rects)
	drag_quiet = pos.y >= _hand_panel().position.y
	# 指標在手牌那一帶＝要放回去。終點站動物的落點固定貼底列，不擋的話在手牌區放開會直接擺下去
	drag_valid = bool(drag_check["ok"]) and afford and not drag_quiet
	block_hint_t = 0.0
	if not afford and message_t <= 0.0:
		message = "派遣點不夠（剩 %d）——直接發射吧" % place_left
		message_t = 1.6
	elif move_idx >= 0 and _hand_owner(move_idx) >= 0 and _hand_panel().has_point(pos) and message_t <= 0.0:
		message = "放開＝收回手牌，退 %d 派遣點" % int(hand[_hand_owner(move_idx)].get("spent", 0))
		message_t = 0.8
	queue_redraw()


# 放不下的原因（一句話）：判定結果來自 board.place_check，名稱從資料拿
func _block_text(id: String, chk: Dictionary) -> String:
	match String(chk.get("reason", "")):
		"bounds":
			return "超出盤面"
		"region":
			return "%s只能放在%s區" % [String(DB.def(id)["name"]), DB.region_label(id)]
		"ban":
			return "封鎖線內禁放夥伴"
		"hazard", "peg", "animal":
			var bid := String(board.parts[int(chk["idx"])]["id"])
			var who := String(DB.def(bid)["name"])
			var n := (chk["blockers"] as Array).size()
			if n > 1:
				who += "等 %d 個" % n
			if String(chk["reason"]) != "animal":
				return "被%s擋住" % who
			# 上層／底層是光環與地帶，不會真的相撞
			return ("會撞到%s" if DB.layer_of(bid) == DB.L_MID else "跟%s重疊") % who
	return ""


# 正在拖的動物為什麼放不下；放得下或正要放回手牌時是空字串
func _drag_block_text() -> String:
	if drag_valid or drag_quiet or (drag_idx < 0 and move_idx < 0):
		return ""
	if drag_idx >= 0 and not can_afford(drag_idx):
		return "派遣點不夠（剩 %d）" % place_left
	return _block_text(String(hand[drag_idx]["id"]) if drag_idx >= 0 else String(board.parts[move_idx]["id"]), drag_check)


# 拖曳中的動物佔的方框（螢幕座標）
func _drag_rect() -> Rect2:
	var fp: Vector2i = board.foot(String(hand[drag_idx]["id"]), drag_rot) if drag_idx >= 0 \
		else board.foot(String(board.parts[move_idx]["id"]), move_rot)
	return Rect2(G.FX0 + float(drag_cell.x) * G.CELL, G.FY0 + float(drag_cell.y) * G.CELL,
		float(fp.x) * G.CELL, float(fp.y) * G.CELL)


func _set_block_hint(chk: Dictionary, r: Rect2, text: String) -> void:
	block_hint = {"check": chk, "rect": r, "text": text}
	block_hint_t = BLOCK_HINT_LEN


# 拖著放開但放不下：說原因，盤面上的標記多留一下
func _block_hint_from_drag(back: String) -> void:
	var why := _drag_block_text()
	if why == "":
		return
	_set_block_hint(drag_check, _drag_rect(), why)
	message = "放不下：%s，%s" % [why, back]
	message_t = BLOCK_HINT_LEN


func _hand_at(pos: Vector2) -> int:
	for i in hand.size():
		if _hand_rect(i).has_point(pos):
			return i
	return -1


func _part_at(pos: Vector2) -> int:
	# v4.51：游標下所有疊著的零件裡挑「最好點」的一隻：
	#   1. 動物優先於園方鐵樁（鐵樁不佔格、可以壓在下層洞口／穿越帶上，不能擋住底下的夥伴）
	#   2. 佔格面積小的優先：被大隻（老鷹 3×3 光環、大象 3×2）整個蓋住的小動物才點得到；
	#      大隻露在外面的部分照樣點得到
	#   3. 一樣大 → 上層優先（它疊在上面），再來是後放的
	# 用不含擊退位移的 raw_rect_of：點擊範圍＝真正的佔格，不會因為剛被撞到的視覺抖動點空
	var best := -1
	var best_key := 0
	for i in range(board.parts.size() - 1, -1, -1):
		var p: Dictionary = board.parts[i]
		if not board.alive(p) or int(p["cx"]) < 0:
			continue
		# 蛇、斜放的犀牛形狀中心在外框邊上，點中心附近（字牌的位置）也算點到
		if not board.raw_rect_of(p).has_point(pos) and board.raw_center_of(p).distance_to(pos) > G.CELL * 0.5:
			continue
		# 排序鍵：鐵樁 → 面積 → 圖層（上層數值大，取反）；小的贏，同分保留先找到的（後放的）
		# 斜放的零件邊界框有空角，角落可以站別的夥伴；真正蓋到這格的一律優先，空角只當備用
		var key := (0 if board.covers_point(p, pos) else 1) * 10000000 \
			+ (1 if bool(p.get("seed", false)) else 0) * 1000000 \
			+ int(p["cw"]) * int(p["ch"]) * 10 + (DB.L_TOP - int(p["layer"]))
		if best < 0 or key < best_key:
			best = i
			best_key = key
	return best


func _hand_rect(i: int) -> Rect2:
	var n := maxi(1, hand.size())
	var tw: float = clampf((640.0 - float(n - 1) * 4.0) / float(n), 40.0, 112.0)
	var total := tw * float(n) + 4.0 * float(n - 1)
	var x0 := 40.0 + (640.0 - total) * 0.5
	return Rect2(x0 + float(i) * (tw + 4.0), HAND_Y, tw, TILE_H)


func _school_rect(i: int) -> Rect2:
	return Rect2(32 + i * 220, 318, 204, 440)


# 夥伴說明的第一段：補給站小卡放不下「連動：」，完整內容看說明視窗
func _desc_main(d: Dictionary) -> String:
	return String(d["desc"]).split("\n連動：")[0]


func _shop_rect(i: int) -> Rect2:
	var col := i % 2
	var row := i / 2
	return Rect2(40.0 + float(col) * 340.0, SHOP_ROW0 + float(row) * SHOP_ROW_GAP,
		SHOP_CARD_W, SHOP_CARD_H)


# =====================================================================
# 自動擺盤（測試用貪心 AI）
# =====================================================================
# 記錄球路（ball_mgr 在結算時呼叫）
func on_ball_path(path: Array) -> void:
	if path.size() < 4:
		return
	shot_paths.clear()
	shot_paths.append(path.duplicate())


# 測試用 AI：先沿著上一顆球實際走過的路線擺零件，沒有球路資料才用中央偏下的經驗位置
func auto_build(limit := 99) -> void:
	var done := 0
	# 跟玩家一樣受派遣點限制（v4.53）：耗費高的先擺，剩下的點數再塞便宜的夥伴
	var order: Array = []
	for i in hand.size():
		order.append(i)
	order.sort_custom(func(a, b): return DB.dp(String(hand[a]["id"])) > DB.dp(String(hand[b]["id"])))
	for hi in order:
		if done >= limit:
			break
		if not can_afford(hi):
			continue
		var id := String(hand[hi]["id"])
		var d: Dictionary = DB.def(id)
		var layer := int(d["layer"])
		var best := Vector2i(-1, -1)
		var best_rot := 0
		if layer == DB.L_MID and not shot_paths.is_empty():
			best = _cell_on_path(id, d)
		if best.x < 0:
			var best_score := -1e9
			for rot in [0, 90]:
				var fp: Vector2i = board.foot(id, rot)
				for cy in range(0, G.ROWS - fp.y + 1):
					for cx in range(0, G.COLS - fp.x + 1):
						if not board.can_place(id, cx, cy, fp.x, fp.y, -1, rot):
							continue
						if String(d["shape"]) == "zone" and cy != G.ROWS - fp.y:
							continue  # 洞口一律貼在結算列，跟拖曳預覽一致
						var sc := 0.0
						if layer == DB.L_MID:
							sc = -absf(float(cy) - 11.0) * 1.2 - absf(float(cx) - 7.0) * 0.6
						elif layer == DB.L_BOTTOM:
							sc = -absf(float(cx) - 5.0) * 1.4
						else:
							sc = -absf(float(cy) - 9.0) * 0.8 - absf(float(cx) - 7.0) * 0.3
						if sc > best_score:
							best_score = sc
							best = Vector2i(cx, cy)
							best_rot = rot
		if best.x >= 0:
			var idx: int = board.place(id, best.x, best.y, best_rot, -1)
			_relocate_coins_under(best.x, best.y,
				int(board.parts[idx]["cw"]), int(board.parts[idx]["ch"]))
			_mark_placed(hi, idx)
			done += 1


# 找一個「球最後走過、而且擺得下」的格子，優先擺在球速較慢（停留較久）的區段
func _cell_on_path(id: String, d: Dictionary) -> Vector2i:
	var path: Array = shot_paths[shot_paths.size() - 1]
	var step := maxi(1, path.size() / 14)
	var k := path.size() - 1
	while k >= 0:
		var q: Vector2 = path[k]
		var cell := Vector2i(int((q.x - G.FX0) / G.CELL), int((q.y - G.FY0) / G.CELL))
		for rot in [0, 90]:
			var fp: Vector2i = board.foot(id, rot)
			var cx := cell.x - int((fp.x - 1) / 2)
			var cy := cell.y - int((fp.y - 1) / 2)
			if board.can_place(id, cx, cy, fp.x, fp.y, -1, rot):
				return Vector2i(cx, cy)
		k -= step
	return Vector2i(-1, -1)


func _current_part_count() -> int:
	return board.part_count()


# =====================================================================
# 繪圖：底層（機台、盤面、零件、手牌、按鈕）
# =====================================================================
func _draw() -> void:
	var font := _get_ui_font()
	draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), C_BG, true)
	_draw_cabinet(font)
	_draw_field()
	if state != "select":
		_draw_ban_zones(font)
	_draw_prev_paths(font)
	# 還沒開局（從封面開圖鑑）時沒有牌庫與盤面資料，不畫對局 UI
	if state != "select" and deck != null:
		_draw_marks()
		_draw_parts(font)
		_draw_scramble(font)
		_draw_coins(font)
		_draw_landing(font)
		_draw_rail(font)
		_draw_flight_score(font)
		# 發射中：鏡頭放大追球，UI（含球種托盤）先收起來，讓彈跳看得清楚；
		# 鏡頭縮回原本尺寸（<1.05 倍）後 UI 才回來，結算畫面不會被放大裁掉
		if state != "flying" and cam_zoom < 1.05:
			_draw_boss_chips(font)
			_draw_hud(font)
			_draw_hand(font)
			_draw_status(font)
			_draw_ball_row(font)


func _draw_cabinet(font: Font) -> void:
	# 背景：深紫洞穴（三層岩壁）＋漂浮水晶，水晶是唯一光點
	draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), C_BG, true)
	COMIC.rrect(self, Rect2(30, 78, 660, 1296), 150.0, C_CAVE)
	COMIC.rrect(self, Rect2(70, 122, 580, 1210), 130.0, Color("#2b234f"))
	COMIC.rrect(self, Rect2(108, 164, 504, 1126), 110.0, Color("#342a5e"))
	_crystal(Vector2(44, 375), 30.0, 17.0, COMIC.RED)
	_crystal(Vector2(36, 447), 24.0, 13.0, COMIC.SKY)
	_crystal(Vector2(52, 715), 26.0, 15.0, COMIC.SKY)
	_crystal(Vector2(40, 781), 32.0, 18.0, COMIC.RED)
	_crystal(Vector2(676, 575), 30.0, 17.0, COMIC.RED)
	_crystal(Vector2(684, 641), 24.0, 13.0, COMIC.SKY)
	_crystal(Vector2(670, 905), 26.0, 15.0, COMIC.SKY)
	_crystal(Vector2(680, 967), 30.0, 17.0, COMIC.RED)
	# 機台：桃紅厚框＋墨紫黑外框＋單層硬邊陰影
	var cab := Rect2(7, 9, 706, 1412)
	COMIC.rrect(self, Rect2(cab.position + Vector2(11, 13), cab.size), 36.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(self, cab, 36.0, C_CAB)
	COMIC.rrect_outline(self, cab, 36.0, C_INK, 6.0)
	COMIC.rrect(self, Rect2(21, 23, 678, 1384), 26.0, C_CAB_IN)
	COMIC.rrect_outline(self, Rect2(21, 23, 678, 1384), 26.0, C_INK, 4.0)


func _crystal(c: Vector2, w: float, h: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -h), c + Vector2(w, -h * 0.15),
		c + Vector2(w * 0.55, h), c + Vector2(-w * 0.55, h), c + Vector2(-w, -h * 0.15)])
	COMIC.poly(self, pts, col, 4.0)
	draw_line(c + Vector2(-w * 0.2, -h * 0.55), c + Vector2(-w * 0.2, h * 0.2),
		Color(1.0, 1.0, 1.0, 0.55), 3.0)


# 魔王關「禁放區」：血紅底＋整片斜紋＋粗紅框＋大白字禁放標籤
func _draw_ban_zones(font: Font) -> void:
	if ban_rects.is_empty():
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	var pulse := 0.5 + 0.5 * sin(now * 2.2)
	for rr0 in ban_rects:
		var rr: Rect2 = rr0
		var wr := Rect2(G.FX0 + rr.position.x * G.CELL, G.FY0 + rr.position.y * G.CELL,
			rr.size.x * G.CELL, rr.size.y * G.CELL)
		# 底色：越接近整片封鎖越紅，會呼吸
		COMIC.rrect(self, wr, 10.0, Color(0.52, 0.03, 0.10, 0.26 + 0.12 * pulse))
		COMIC.rrect(self, wr.grow(-4.0), 8.0, Color(0.72, 0.05, 0.14, 0.20 + 0.10 * pulse))
		# 整片斜紋（不是一格一條，看起來才像封鎖線）
		var step := 16.0
		var x := wr.position.x - wr.size.y
		while x < wr.end.x:
			var p0 := Vector2(maxf(x, wr.position.x), wr.position.y + (maxf(x, wr.position.x) - x))
			var p1 := Vector2(minf(x + wr.size.y, wr.end.x),
				wr.position.y + (minf(x + wr.size.y, wr.end.x) - x))
			if p0.x < p1.x:
				draw_line(p0, p1, Color(0.98, 0.24, 0.28, 0.42), 3.0)
			x += step
		# 框：黑底＋紅框，脈動
		COMIC.rrect_outline(self, wr, 10.0, C_INK, 6.0)
		COMIC.rrect_outline(self, wr.grow(-3.0), 9.0, C_BOSS_RED, 3.0)
		COMIC.rrect_outline(self, wr.grow(-7.0), 7.0, Color(1, 0.35, 0.38, 0.30 + 0.30 * pulse), 2.0)
		# 大標籤：黑底白字「禁 放 區」＋第二行說明
		var cap := Vector2(136.0, 46.0)
		var lr := Rect2(wr.get_center().x - cap.x * 0.5, wr.get_center().y - cap.y * 0.5, cap.x, cap.y)
		COMIC.rrect(self, Rect2(lr.position + Vector2(0, 4), lr.size), 10.0, Color(0.03, 0.01, 0.03, 0.55))
		COMIC.rrect(self, lr, 10.0, Color(0.10, 0.02, 0.05, 0.94))
		COMIC.rrect_outline(self, lr, 10.0, C_BOSS_RED, 3.5)
		COMIC.ctext(self, font, lr.get_center().x, lr.position.y + 21.0, "封 鎖 線", 19,
			Color(1, 0.90, 0.90), 0.0)
		COMIC.ctext(self, font, lr.get_center().x, lr.position.y + 38.0, "禁止擺放夥伴", 10,
			Color(1, 0.55, 0.58), 0.0)


# 魔王關限制列：畫在盤面上方的空位（代幣列下方），一眼看到有哪些規則
func _draw_boss_chips(font: Font) -> void:
	if not boss:
		return
	# 發射中鏡頭放大時收起，畫面只留盤面
	if state == "flying" or cam_zoom >= 1.05:
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	var pulse := 0.5 + 0.5 * sin(now * 3.2)
	var rr := BOSS_BAR
	COMIC.rrect(self, Rect2(rr.position + Vector2(0, 5), rr.size), 16.0, Color(0.03, 0.01, 0.03, 0.58))
	COMIC.rrect(self, rr, 16.0, Color(0.26, 0.03, 0.09, 0.96))
	COMIC.rrect_outline(self, rr, 16.0, C_INK, 4.5)
	COMIC.rrect_outline(self, rr.grow(-3.0), 13.0, Color(0.95, 0.18, 0.24, 0.45 + 0.35 * pulse), 2.0)
	# 左側：魔王關章
	var badge := Rect2(rr.position.x + 6.0, rr.position.y + 8.0, 104.0, 58.0)
	COMIC.rrect(self, badge, 10.0, C_BOSS_RED)
	COMIC.rrect_outline(self, badge, 10.0, C_INK, 3.5)
	COMIC.ctext(self, font, badge.get_center().x, badge.position.y + 27.0, "園方反撲", 21, COMIC.CREAM, 0.0)
	COMIC.ctext(self, font, badge.get_center().x, badge.position.y + 45.0,
		"第 %d 關・%s" % [level, area_name(level)], 9, Color(1, 0.88, 0.88), 0.0)
	COMIC.ctext(self, font, badge.get_center().x, badge.position.y + 55.0,
		"BOSS STAGE", 7, Color(1, 0.72, 0.72), 0.0)
	# 目標分數
	COMIC.text(self, font, Vector2(rr.position.x + 118.0, rr.position.y + 28.0), "突破線", 10, Color(1, 0.72, 0.74), 0.0)
	COMIC.text(self, font, Vector2(rr.position.x + 118.0, rr.position.y + 54.0), "%d" % int(target), 20, COMIC.YEL, 3.0)
	# 右側：限制清單（一句話寫清楚效果）
	COMIC.text(self, font, Vector2(rr.position.x + BOSS_CHIP_X, rr.position.y + 18.0), "園方手段", 10, Color(1, 0.74, 0.76), 0.0)
	var fs := _boss_chip_fs()
	var rects := _boss_chip_rects(font)
	for i in rects.size():
		var chip: Rect2 = rects[i]
		COMIC.rrect(self, chip, 7.5, Color(0.08, 0.02, 0.05, 0.94))
		COMIC.rrect_outline(self, chip, 7.5, Color(0.95, 0.30, 0.34, 0.9), 1.6)
		draw_circle(Vector2(chip.position.x + 8.0, chip.get_center().y), 3.0, C_BOSS_RED)
		COMIC.text(self, font, Vector2(chip.position.x + 14.0, chip.end.y - 4.5), _boss_chip_text(boss_mods[i]), fs,
			Color(1, 0.92, 0.92), 0.0)


# v4.59：第 9 關手段最多 6 項（加裝設施、終點站封條），超過 4 項時字縮小、列距收緊，三列放得下
func _boss_chip_fs() -> int:
	return 11 if boss_mods.size() > 4 else 12


# 橫幅裡每一項園方手段的膠囊方框：自動換行，最多三列
func _boss_chip_rects(font: Font) -> Array:
	var out: Array = []
	var dense := boss_mods.size() > 4
	var step := 16.0 if dense else 18.0
	var ch := 15.0 if dense else 16.0
	var x0 := BOSS_BAR.position.x + BOSS_CHIP_X
	var cx := x0
	var cy := BOSS_BAR.position.y + 22.0
	for m in boss_mods:
		var cw := font.get_string_size(_boss_chip_text(m), HORIZONTAL_ALIGNMENT_LEFT, -1, _boss_chip_fs()).x + 24.0
		if cx + cw > BOSS_BAR.end.x - 10.0:
			cx = x0
			cy += step
			if cy > BOSS_BAR.position.y + 56.0:
				break
		out.append(Rect2(cx, cy, cw, ch))
		cx += cw + 5.0
	return out


# 限制的短句：直接寫出「這條規則做什麼」，不要只給名稱
func _boss_chip_text(m: Dictionary) -> String:
	match String(m.get("id", "")):
		"ban":
			return "封鎖線・斜線區禁擺夥伴"
		"fewballs":
			return "宵禁・只有 %d 隻小豬" % balls_max
		"tax":
			return "管理費・分數 ×%.2f" % score_tax
		"pegs":
			return "加裝鐵樁・多 %d 根" % peg_extra
		"hazards":
			return "加裝設施・多 %d 個" % hazard_extra
		"seal":
			return "終點站封條・封 %d 格" % seal_count
	return String(m.get("desc", m.get("name", "")))


func _draw_field() -> void:
	# v4.72：盤面版塊往上包住軌道頭部（盤面頂端不再封頂，球從上方掉進來）
	var fr := Rect2(G.FX0, G.HEAD_ROOF + 6.0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.HEAD_ROOF - 6.0)
	var now := float(Time.get_ticks_msec()) * 0.001
	var bz := boss
	var pulse := 0.5 + 0.5 * sin(now * 2.4)
	# 魔王關：盤面外圍先墊一圈會呼吸的紅光，整台機器的氣壓都變了
	if bz:
		for k in 3:
			var grow := 10.0 + float(k) * 7.0 + pulse * 4.0
			COMIC.rrect(self, fr.grow(grow), 24.0 + grow,
				Color(0.92, 0.10, 0.18, (0.30 - float(k) * 0.09) * (0.55 + pulse * 0.45)))
	COMIC.rrect(self, fr.grow(9.0), 24.0, C_INK)
	COMIC.rrect(self, fr, 20.0, C_BOSS_BG if bz else C_FIELD)
	COMIC.rays(self, Rect2(fr.position + Vector2(10, 10), fr.size - Vector2(20, 20)),
		Vector2(fr.get_center().x, fr.position.y + fr.size.y * 0.32), 24,
		C_BOSS_RAY if bz else Color(0.78, 0.72, 1.0, 0.10))
	# 魔王關：盤面中央一枚半透明巨大「魔王關」印章，墊在零件後面
	if bz:
		COMIC.ctext(self, _get_ui_font(), fr.get_center().x, fr.get_center().y + 30.0,
			"園方反撲", 84, Color(1.0, 0.24, 0.30, 0.11 + 0.03 * pulse), 0.0)
	# 細格線（很淡，只當對位用）
	var gc := C_BOSS_GRID if bz else C_GRID
	for cx in range(G.COLS + 1):
		var x := G.FX0 + float(cx) * G.CELL
		draw_line(Vector2(x, G.FY0), Vector2(x, G.FIELD_BOTTOM), gc, 1.0)
	for cy in range(G.ROWS + 1):
		var y := G.FY0 + float(cy) * G.CELL
		draw_line(Vector2(G.FX0, y), Vector2(G.FX1, y), gc, 1.0)
	# 空／陸／海三區：區域色的淡平塗（不做漸層），魔王關壓得更淡
	for rg in DB.REGION_ORDER:
		var rr: Vector2i = DB.region_rows_of(String(rg))
		var band := Rect2(G.FX0, G.FY0 + float(rr.x) * G.CELL, G.FX1 - G.FX0, float(rr.y - rr.x) * G.CELL)
		var bc: Color = DB.region_info(String(rg))["color"]
		draw_rect(band, Color(bc.r, bc.g, bc.b, 0.07 if bz else 0.17), true)
	# 海區的浪線：一排平塗小弧，讓海一眼就認得出來
	var sea_y := G.FY0 + float(DB.region_rows_of("sea").x) * G.CELL
	var wx := G.FX0 + 14.0
	while wx < G.FX1 - 20.0:
		draw_arc(Vector2(wx + 9.0, sea_y + 9.0), 9.0, PI * 1.05, PI * 1.95, 8,
			Color(1, 1, 1, 0.10 if bz else 0.22), 2.0)
		wx += 26.0
	# 三區分界：區域分界線上的細虛線（魔王關換成血紅）
	var y_top := G.FY0 + float(DB.region_rows_of("land").x) * G.CELL
	var y_mid := sea_y
	var sep_col := (Color(COMIC.RED.r, 0.16, 0.22, 0.55) if bz else
		Color(COMIC.SKY.r, COMIC.SKY.g, COMIC.SKY.b, 0.28))
	for yy in [y_top, y_mid]:
		var x2 := G.FX0 + 6.0
		while x2 < G.FX1 - 6.0:
			draw_line(Vector2(x2, yy), Vector2(minf(x2 + 9.0, G.FX1 - 6.0), yy), sep_col, 2.0)
			x2 += 19.0
	# 佈署區虛線框（提案裡的綠色虛線改成冷光青）
	var zone := Rect2(G.FX0 + 12.0, G.FY0 + 10.0, (G.FX1 - G.FX0) - 24.0, (G.FIELD_BOTTOM - G.FY0) - 56.0)
	var zx := zone.position.x
	while zx < zone.end.x:
		draw_line(Vector2(zx, zone.position.y), Vector2(minf(zx + 10.0, zone.end.x), zone.position.y),
			Color(COMIC.SKY.r, COMIC.SKY.g, COMIC.SKY.b, 0.55), 2.0)
		draw_line(Vector2(zx, zone.end.y), Vector2(minf(zx + 10.0, zone.end.x), zone.end.y),
			Color(COMIC.SKY.r, COMIC.SKY.g, COMIC.SKY.b, 0.55), 2.0)
		zx += 20.0
	var zy := zone.position.y
	while zy < zone.end.y:
		draw_line(Vector2(zone.position.x, zy), Vector2(zone.position.x, minf(zy + 10.0, zone.end.y)),
			Color(COMIC.SKY.r, COMIC.SKY.g, COMIC.SKY.b, 0.55), 2.0)
		draw_line(Vector2(zone.end.x, zy), Vector2(zone.end.x, minf(zy + 10.0, zone.end.y)),
			Color(COMIC.SKY.r, COMIC.SKY.g, COMIC.SKY.b, 0.55), 2.0)
		zy += 20.0
	# v4.72：整個盤面（28×38）都能擺零件，不再有禁放網底
	# 軌道頭部的小提示：球是從上方軌道掉進鳥園的
	var mf := _get_ui_font()
	draw_string(mf, Vector2(G.FX0 + 14.0, G.FY0 - 12.0), "發射軌道在上方・小豬從鳥園上空落下",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.42))
	# 盤面外框
	COMIC.rrect_outline(self, fr, 20.0, C_INK, 5.0)
	# 魔王關：內圈紅色警戒框＋四角斜紋警戒塊，像被圍起來的危險場地
	if bz:
		COMIC.rrect_outline(self, fr.grow(-6.0), 16.0, Color(0.95, 0.16, 0.22, 0.35 + 0.35 * pulse), 3.0)
		_hazard_corners(fr, pulse)
	# 左側白色導軌（提案機台左邊那條細白線）
	draw_line(Vector2(G.FX0 + 7.0, G.FY0 + 14.0), Vector2(G.FX0 + 7.0, G.FIELD_BOTTOM - 12.0),
		Color(1, 1, 1, 0.85), 3.0)
	# 落點分隔線（白色短豎線）
	var li := 0
	while li <= G.LAND_CELLS:
		var lx := G.FX0 + float(li) * (G.FX1 - G.FX0) / float(G.LAND_CELLS)
		draw_line(Vector2(lx, G.LAND_Y - 26.0), Vector2(lx, G.LAND_Y + 2.0), Color(1, 1, 1, 0.55), 2.0)
		li += 1
	# 層標籤：淡白小字，不搶畫面
	var font := _get_ui_font()
	if not bz:
		_layer_tag(font, G.FY0 + 12.0, "空・鳥園", DB.REGIONS["sky"]["color"])
	_layer_tag(font, y_top + 10.0, "陸・草原區", DB.REGIONS["land"]["color"])
	_layer_tag(font, y_mid + 10.0, "海・水族館", DB.REGIONS["sea"]["color"])


func _layer_tag(font: Font, y: float, s: String, accent: Color) -> void:
	draw_circle(Vector2(G.FX0 + 11.0, y), 3.0, accent)
	COMIC.text(self, font, Vector2(G.FX0 + 18.0, y + 4.0), s, 9, C_INK, 1.4)
	draw_string(font, Vector2(G.FX0 + 18.0, y + 4.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
		Color(1, 1, 1, 0.72))


# 魔王關四角的紅色 L 形警戒框（會呼吸），讓場地看起來「被鎖住」
func _hazard_corners(fr: Rect2, pulse: float) -> void:
	var col := Color(0.98, 0.20, 0.26, 0.50 + 0.40 * pulse)
	var l := 46.0
	var o := 7.0
	var xs := [fr.position.x + o, fr.end.x - o - l]
	var ys := [fr.position.y + o, fr.end.y - o - l]
	for i in 2:
		var x0 := float(xs[i])
		var y0 := float(ys[i])
		# 每個角兩條：水平與垂直
		draw_line(Vector2(x0, y0), Vector2(x0 + l, y0), col, 5.0)
		draw_line(Vector2(x0, y0), Vector2(x0, y0 + l), col, 5.0)
		draw_line(Vector2(x0 + l, y0), Vector2(x0 + l, y0 + 10.0), Color(1, 1, 1, 0.35), 2.0)
		draw_line(Vector2(x0, y0 + l), Vector2(x0 + 10.0, y0 + l), Color(1, 1, 1, 0.35), 2.0)




const CONFETTI_COLS := [Color("#ff7ac8"), Color("#ffd166"), Color("#8ee66b"), Color("#ffffff")]


func _draw_marks() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# 彩帶：三片平塗彩色紙片＋粗黑邊，硬邊位移黑影，會輕輕晃
	for m in confetti_marks:
		var p: Vector2 = m["p"]
		if bool(m.get("used", false)):
			continue
		var sd := int(absf(p.x * 7.0 + p.y * 3.0))
		for i in range(3):
			var off := Vector2(float(i - 1) * 10.0, float((sd + i * 5) % 9) - 4.0)
			var ang := sin(t * 2.2 + p.x * 0.07 + float(i)) * 0.35 + float(i) * 0.9
			var col: Color = CONFETTI_COLS[(sd + i) % CONFETTI_COLS.size()]
			var hx := Vector2(cos(ang), sin(ang)) * 6.0
			var hy := Vector2(-sin(ang), cos(ang)) * 3.5
			var c0 := p + off
			var quad := PackedVector2Array([c0 - hx - hy, c0 + hx - hy, c0 + hx + hy, c0 - hx + hy])
			var sh := PackedVector2Array()
			for q in quad:
				sh.append(q + Vector2(3, 3))
			draw_colored_polygon(sh, Color(0.04, 0.03, 0.06, 0.30))
			draw_colored_polygon(quad, col)
			quad.append(quad[0])
			draw_polyline(quad, C_INK, 2.0)
	# 火痕：橘紅小火堆，會呼吸（漫畫火焰三尖）
	for m in ember_marks:
		var p2: Vector2 = m["p"]
		if bool(m.get("used", false)):
			continue
		var ph := 0.5 + 0.5 * sin(t * 6.0 + p2.x * 0.11)
		var fl := 1.0 + 0.18 * ph
		var fp := PackedVector2Array([
			p2 + Vector2(-11, 8), p2 + Vector2(-6, -10 * fl), p2 + Vector2(0, -26 * fl),
			p2 + Vector2(6, -8 * fl), p2 + Vector2(11, 8)])
		draw_colored_polygon(fp, C_INK)
		var fp2 := PackedVector2Array([
			p2 + Vector2(-7, 6), p2 + Vector2(-3, -6 * fl), p2 + Vector2(0, -17 * fl),
			p2 + Vector2(3, -5 * fl), p2 + Vector2(7, 6)])
		draw_colored_polygon(fp2, Color("#ff8a3d"))
		draw_circle(p2 + Vector2(0, -4), 4.0, Color(1.0, 0.92, 0.55, 0.95))
	# 蜘蛛絲殘影
	for w in web_shots:
		var f := clampf(float(w["t"]) / 0.75, 0.0, 1.0)
		var col := Color(0.85, 0.72, 1.0, 0.9 * f)
		var a2: Vector2 = w["a"]
		var b2: Vector2 = w["b"]
		draw_line(a2, b2, Color(0.72, 0.58, 1.0, 0.30 * f), 7.0)
		draw_line(a2, b2, col, 2.2)
		draw_line(b2 + Vector2(-8, -8) * f, b2 + Vector2(8, 8) * f, col, 1.8)
		draw_line(b2 + Vector2(8, -8) * f, b2 + Vector2(-8, 8) * f, col, 1.8)


# v5.0 獅吼亂跑：畫動物從原位衝到新位的殘影（0.26 秒內由濃轉淡）＋滑行速度線
func _draw_scramble(font: Font) -> void:
	var busy := not scramble_fx.is_empty() or not slides.is_empty()
	if not busy:
		return
	var now := Time.get_ticks_msec()
	for i in range(scramble_fx.size() - 1, -1, -1):
		var e: Dictionary = scramble_fx[i]
		var k := float(now - int(e["t0"])) / float(e["dur"])
		if k >= 1.0:
			scramble_fx.remove_at(i)
			continue
		var a: Vector2 = e["from"]
		var b: Vector2 = e["to"]
		var al := 1.0 - k
		# 起點殘影（虛線）＋終點一圈塵土
		var steps := 6
		for s in steps:
			var t0 := float(s) / float(steps)
			var t1 := float(s + 1) / float(steps) - 0.08
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, maxf(t0, t1))
			draw_line(p0, p1, Color(0.16, 0.11, 0.09, 0.34 * al), 3.0)
		draw_arc(b, 10.0 + 16.0 * k, 0.0, TAU, 18, Color(0.80, 0.72, 0.60, 0.55 * al), 2.0)
		if k < 0.45:
			COMIC.ctext(self, font, b.x, b.y - 26.0, "咻", 12, Color(0.55, 0.30, 0.30, al), 2.0)
	# 滑行中的零件：沿移動反方向補 3 條漸淡速度線，讓「快速移動」看得出來
	for p in board.parts:
		if not board.alive(p) or not bool(p.get("sliding", false)):
			continue
		var off: Vector2 = p.get("off", Vector2.ZERO)
		var len := off.length()
		if len < 6.0:
			continue
		var dir := off / len
		var ctr: Vector2 = board.center_of(p)
		for j in 3:
			var d0 := 14.0 + 6.0 * float(j) + len * 0.10
			var d1 := d0 + 10.0 + len * 0.16
			draw_line(ctr + dir * d0, ctr + dir * d1, Color(1.0, 0.97, 0.90, 0.42 - 0.11 * float(j)), 4.0 - 0.8 * float(j))


func _draw_parts(font: Font) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# 圖層語意：先鋪下層（經過效果帶）→ 上層（輔助場）→ 最後才是中層實體零件，
	# 碰撞件永遠壓在效果帶上面，球看起來就是「穿過效果帶、撞在中層零件」
	for layer in [DB.L_BOTTOM, DB.L_TOP, DB.L_MID]:
		for i in board.parts.size():
			var p: Dictionary = board.parts[i]
			if not board.alive(p) or int(p["layer"]) != layer:
				continue
			var d: Dictionary = DB.def(String(p["id"]))
			var shape := String(d["shape"])
			if bool(d.get("hazard", false)):
				# 園方設施（v4.59）：自己的畫法（紅色機身＋警示斜紋），不套動物的外框與特徵
				HAZ.draw(self, board, p, d, t, font, _hazard_live(p))
				_part_flash(p)
				continue
			if ART.sprite_kind(d) != "":
				# 貼圖型動物（v4.76 大象／v4.86 麻雀）：待機／噴射／被打到幾張手繪圖，碰撞形狀仍是原本的多邊形
				_draw_sprite_part(p, d)
				# 閃白減半：麻雀被打到的那張表情就是重點，壓到 55% 白會看不清楚
				_part_flash(p, 0.45)
				_part_stack_chip(p, font)
				continue
			if shape != "field" and ART.sprite_kind(d) == "":
				_part_frame(p, d, shape)
			match shape:
				"field":
					_draw_field_part(p, d, t)
				"rotor":
					_draw_rotor_part(p, d, i)
				"poly":
					_draw_poly_part(p, d, font)
				"arc":
					_draw_arc_part(p, d, font)
				"zone":
					continue  # 洞口畫在下面的結算帶（_draw_landing）
				_:
					_draw_peg(p, d, font)
			if shape == "poly" or shape == "arc" or shape == "rotor":
				_part_edge(p, d, shape)
			if shape != "zone" and shape != "field":
				_part_facing(p, d)
				_part_flash(p)
				_part_stack_chip(p, font)


# 貼圖型動物：影子＋手繪圖，圖跟著零件旋轉
#   大象：噴射後 0.42 秒內換成「鼻子噴出去」那張
#   麻雀（v4.86）：平常收翅，定時張翅（open）；被球打到 0.24 秒內換成「被打到」那張，並做擠壓變形
func _draw_sprite_part(p: Dictionary, d: Dictionary) -> void:
	var kind := ART.sprite_kind(d)
	var ctr: Vector2 = board.center_of(p)
	# 圖的大小跟著「沒旋轉時的佔格」走，斜擺時邊界框會變大，不能拿它當寬度
	var w := ART.sprite_width(kind, float(board.foot(String(p["id"]), 0).x) * G.CELL)
	var now := Time.get_ticks_msec()
	var fired := float(now - int(p.get("fire_ms", -999999)))
	var hit := clampf(1.0 - float(now - int(p.get("hit_t", -999999))) / 240.0, 0.0, 1.0)
	var state := "idle"
	var squash := Vector2.ONE
	if kind == "sparrow":
		if hit > 0.01:
			state = "hit"
			# 被打到：橫向撐開、縱向壓扁，240 毫秒內回彈
			squash = Vector2(1.0 + 0.24 * hit, 1.0 - 0.16 * hit)
		elif _sparrow_open(p, now):
			state = "open"
	elif fired < 420.0:
		state = "fire"
	draw_circle(ctr + Vector2(w * 0.05, w * 0.06), w * 0.26, Color(0.05, 0.04, 0.08, 0.20))
	draw_set_transform(ctr, deg_to_rad(float(int(p.get("rot", 0)))), Vector2.ONE)
	ART.sprite(self, kind, state, w, 1.0, squash)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 麻雀張翅節奏：每隻錯開相位，拍翅 0.28 秒、收翅 0.87 秒
func _sparrow_open(p: Dictionary, now: int) -> bool:
	var t := float(now) / 1000.0 + float(int(p.get("idx", 0))) * 0.29
	return fmod(t, 1.15) < 0.28


# 有面向的動物（衝撞、朝面向丟）：畫象鼻或面向箭頭，旋轉時一起轉
func _part_facing(p: Dictionary, d: Dictionary) -> void:
	if ART.sprite_kind(d) != "":
		return  # 貼圖型動物的象鼻已經畫在圖裡
	var eff := String(d["eff"])
	var has_face := (eff == "charge" and not bool(d.get("seek", false))) or (eff == "catch" and String(d.get("aim", "")) == "facing")
	if not has_face:
		return
	var dir: Vector2 = balls.face_vec(p, d)
	var ctr: Vector2 = board.center_of(p)
	ART.facing(self, d.get("look", {}), ctr, dir, balls.part_extent(p, dir), d["color"])


# v4.63 地盤達成（combo_add > 0）：動物左上角一個洋紅小牌寫「接+N」（N＝達成後的接力）
func _part_herd_chip(p: Dictionary, font: Font) -> void:
	var cadd := int(p.get("combo_add", 0))
	if cadd <= 0:
		return
	var d: Dictionary = DB.def(String(p["id"]))
	var r: Rect2 = board.rect_of(p)
	var s := "接+%d" % (int(d["combo"]) + cadd)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0
	var box := Rect2(r.position.x - 2.0, r.position.y - 6.0, w, 15.0)
	draw_rect(Rect2(box.position + Vector2(2, 2), box.size), COMIC.INK, true)
	draw_rect(box, COMIC.RED, true)
	draw_rect(box, COMIC.INK, false, 2.0)
	COMIC.ctext(self, font, box.get_center().x, box.position.y + 11.5, s, 10, Color.WHITE, 0.0)


# 群居／成長加成：動物右上角一個小黃牌寫「+N」（N＝目前一撞實際多拿的聲勢）
func _part_stack_chip(p: Dictionary, font: Font) -> void:
	_part_herd_chip(p, font)
	var add := float(p.get("flock_add", 0.0)) + float(p.get("grow_add", 0.0))
	if add < 0.5:
		return
	var r: Rect2 = board.rect_of(p)
	var base := float(DB.def(String(p["id"]))["pts"])
	var s := "+%d" % (_hit_pts(base + add) - _hit_pts(base))
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0
	var box := Rect2(r.end.x - w + 2.0, r.position.y - 6.0, w, 15.0)
	draw_rect(box, COMIC.YEL, true)
	draw_rect(box, COMIC.INK, false, 2.0)
	COMIC.ctext(self, font, box.get_center().x, box.position.y + 11.5, s, 10, COMIC.INK, 0.0)


# 擊中閃白：零件被撞後 0.17 秒內蓋一層白色爆閃（越剛撞越亮）
func _part_flash(p: Dictionary, k: float = 1.0) -> void:
	var f := 1.0 - clampf(float(Time.get_ticks_msec() - int(p.get("hit_t", 0))) / 170.0, 0.0, 1.0)
	if f <= 0.02:
		return
	var ctr: Vector2 = board.center_of(p)
	var r: Rect2 = board.rect_of(p)
	var size := maxf(r.size.x, r.size.y) * 0.56 + 2.0 * f
	var st := COMIC.burst(ctr, size, 9, 0.58)
	draw_colored_polygon(st, Color(1, 1, 1, 0.55 * f * k))
	draw_polyline(st, Color(1, 0.98, 0.86, 0.92 * f * k), 2.0)


# 通用零件外框：先鋪位移黑影再上黑色剪影，之後零件本体畫上去就自然留下粗黑邊
func _part_frame(p: Dictionary, d: Dictionary, shape: String) -> void:
	var ctr: Vector2 = board.center_of(p)
	var ink := Color(0.06, 0.05, 0.08, 0.42)
	var off := Vector2(7, 7)
	match shape:
		"poly":
			var pts := PG.poly_points(d, ctr, int(p["rot"]))
			draw_set_transform(off)
			draw_colored_polygon(COMIC.inflated(pts, 4.0), ink)
			draw_set_transform(Vector2.ZERO)
			draw_colored_polygon(COMIC.inflated(pts, 4.0), COMIC.INK)
		"arc":
			var g := PG.arc_points(d, ctr, int(p["rot"]), 12)
			var loop: PackedVector2Array = g["loop"]
			draw_set_transform(off)
			draw_colored_polygon(COMIC.inflated(loop, 4.0), ink)
			draw_set_transform(Vector2.ZERO)
			draw_colored_polygon(COMIC.inflated(loop, 4.0), COMIC.INK)
		"rotor":
			var r: Rect2 = board.rect_of(p)
			draw_rect(Rect2(r.position + off, r.size).grow(4.0), ink, true)
			draw_rect(r.grow(4.0), COMIC.INK, true)
		_:
			pass


# 多邊形／弧形／轉盤補上黑色描邊（本体畫完後壓在最上層）
func _part_edge(p: Dictionary, d: Dictionary, shape: String) -> void:
	var ctr: Vector2 = board.center_of(p)
	if shape == "poly":
		var pts := PG.poly_points(d, ctr, int(p["rot"]))
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, COMIC.INK, 4.0)
	elif shape == "arc":
		var g := PG.arc_points(d, ctr, int(p["rot"]), 12)
		var loop2: PackedVector2Array = g["loop"]
		var ol := loop2.duplicate()
		ol.append(loop2[0])
		draw_polyline(ol, COMIC.INK, 4.0)
	elif shape == "rotor":
		draw_rect(board.rect_of(p), COMIC.INK, false, 4.0)


func _draw_peg(p: Dictionary, d: Dictionary, font: Font) -> void:
	var shape := String(d["shape"])
	if shape == "rect":
		_draw_bar(p, d, font)
		return
	if shape == "badge":
		_draw_badge(p, d, font)
		return
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var rad := float(d["r"])
	var boost := float(p["boost"])
	var seed := bool(p.get("seed", false))
	if seed:
		# 起始釘子：鋼灰釘＋粗黑邊＋硬邊陰影；它是可破壞的，耐久見 hp/hp_max
		var hp := int(p.get("hp", 4))
		var hmax := maxi(1, int(p.get("hp_max", 4)))
		var flash := 1.0 - clampf(float(Time.get_ticks_msec() - int(p.get("hit_t", 0))) / 220.0, 0.0, 1.0)
		draw_circle(ctr + Vector2(5, 5), rad + 3.0, Color(0.06, 0.05, 0.08, 0.38))
		COMIC.disc(self, ctr, rad, Color("#a9b8cd"), 3.0)
		draw_circle(ctr, rad * 0.62, Color("#8c9cb4"))
		draw_circle(ctr + Vector2(-rad * 0.30, -rad * 0.32), rad * 0.22, COMIC.CREAM)
		if hp < hmax:
			# 裂痕：剩下越少、裂得越開
			var cr := clampf(1.0 - float(hp) / float(hmax), 0.0, 1.0)
			draw_line(ctr + Vector2(-rad * 0.75, -rad * 0.35),
				ctr + Vector2(rad * (0.15 + 0.45 * cr), rad * 0.30), COMIC.INK, 2.0)
			draw_line(ctr + Vector2(rad * 0.10, -rad * 0.80),
				ctr + Vector2(-rad * 0.35, rad * 0.55), COMIC.INK, 1.8)
			if cr > 0.5:
				draw_line(ctr + Vector2(rad * 0.55, -rad * 0.55),
					ctr + Vector2(-rad * 0.20, -rad * 0.05), COMIC.INK, 1.6)
		# 耐久小格：釘子下方 n 顆小點，越快破越少
		for k in hmax:
			var dot := ctr + Vector2((float(k) - float(hmax - 1) * 0.5) * 6.0, rad + 7.0)
			draw_circle(dot, 2.0, COMIC.INK)
			if k < hp:
				draw_circle(dot, 1.3, Color("#e6ecf8"))
		if flash > 0.02:
			draw_arc(ctr, rad + 4.0, 0.0, TAU, 20, Color(1, 1, 1, 0.55 * flash), 3.0)
		return
	# 玩家動物：鮮明色塊＋粗黑邊＋奶油高光，再疊上 look 的動物特徵（刺、殼、眼睛…）
	var look: Dictionary = d.get("look", {})
	var t := Time.get_ticks_msec() / 1000.0
	draw_circle(ctr + Vector2(6, 6), rad + 4.0, Color(0.06, 0.05, 0.08, 0.42))
	ART.back(self, look, ctr, rad, c, t)
	COMIC.disc(self, ctr, rad, c, 4.0)
	draw_circle(ctr + Vector2(-rad * 0.42, -rad * 0.46), rad * 0.18, COMIC.CREAM)
	ART.front(self, look, ctr, rad, c)
	if boost > 1.001:
		var pts := COMIC.burst(ctr, rad + 9.0, 9, 0.72)
		draw_polyline(pts, C_WARM, 3.0)


# 桿狀零件：像彈珠台裡的長條 bumper（兩端有鉚釘的厚金屬桿）
func _draw_bar(p: Dictionary, d: Dictionary, font: Font) -> void:
	var c: Color = d["color"]
	# 桿長與桿厚跟碰撞膠囊同一個來源（PartGeom.bar_half／bar_radius）
	var radius: float = PG.bar_radius(d)
	# v5.0 烏龜吃鐵長大：桿長按 len_mul 拉長（跟碰撞體同一個倍率）
	var half := PG.bar_half(d) * float(p.get("len_mul", 1.0))
	var ctr: Vector2 = board.center_of(p)
	# 360 度自由旋轉：整根桿子繞中心轉（角度 5 度為單位）
	draw_set_transform(ctr, deg_to_rad(float(int(p["rot"]))), Vector2.ONE)
	var a := Vector2(-half, 0)
	var b := Vector2(half, 0)
	var lens := Vector2(0, radius * 0.36)
	# 位移陰影＋粗黑膠囊
	draw_line(a + Vector2(7, 7), b + Vector2(7, 7), Color(0.06, 0.05, 0.08, 0.42), radius * 2.0 + 8.0)
	draw_line(a, b, COMIC.INK, radius * 2.0 + 8.0)
	draw_line(a, b, c, radius * 2.0)
	# 硬邊高光：一條奶油色塊，不做漸層
	draw_line(a - lens, b - lens, COMIC.CREAM, radius * 0.62)
	var look: Dictionary = d.get("look", {})
	if float(d.get("kick", 0.0)) > 0.0:
		# 彈射桿（袋鼠）：身上一排彈簧圈
		for k in 4:
			var q := a.lerp(b, (float(k) + 0.5) / 4.0)
			draw_arc(q, radius * 0.72, -PI * 0.62, PI * 0.62, 12, COMIC.INK, 3.0)
	if bool(look.get("pouch", false)):
		# 育兒袋（袋鼠）：桿身中段一個深色袋口
		draw_arc(Vector2.ZERO, radius * 0.95, PI * 0.12, PI * 0.88, 12, COMIC.INK, 3.5)
		draw_arc(Vector2.ZERO, radius * 0.95, PI * 0.12, PI * 0.88, 12, c.darkened(0.35), 1.5)
	if String(look.get("shell", "")) == "hex":
		# 龜殼：桿身一排六角甲片
		for k in 3:
			var q2 := a.lerp(b, (float(k) + 0.5) / 3.0)
			var hx := PackedVector2Array()
			for j in 6:
				var ha := TAU * float(j) / 6.0
				hx.append(q2 + Vector2(cos(ha), sin(ha)) * radius * 0.62)
			hx.append(hx[0])
			draw_polyline(hx, COMIC.INK, 2.0)
	# 尾端：圓頭鉚釘；頭端：動物的臉（耳朵、鉗子、眼睛跟著桿子轉）
	if bool(look.get("spots", false)):
		# 長頸鹿：桿身一排深色斑塊
		for k in 4:
			var q3 := a.lerp(b, (float(k) + 0.6) / 4.6)
			draw_circle(q3 + Vector2(0, (radius * 0.25) * (1.0 if k % 2 == 0 else -1.0)), radius * 0.42, c.darkened(0.45))
	COMIC.disc(self, a, radius * 0.92, c.darkened(0.28), 3.0)
	draw_circle(a, radius * 0.28, COMIC.CREAM)
	var face := look.duplicate()
	face.erase("shell")
	ART.back(self, face, b, radius * 0.95, c)
	COMIC.disc(self, b, radius * 0.95, c.darkened(0.12), 3.0)
	ART.front(self, face, b, radius * 0.95, c)
	if float(d.get("kick", 0.0)) > 0.0:
		var pl := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 3.4)
		var pts := COMIC.burst(ctr, radius + 8.0 + 3.0 * pl, 8, 0.7)
		draw_polyline(pts, COMIC.YEL, 2.5)
	draw_set_transform(Vector2.ZERO)


# 徽章狀零件：像機台上的大型得分靶（爆炸形底板＋圓盤）
func _draw_badge(p: Dictionary, d: Dictionary, font: Font) -> void:
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var rad := float(d["r"])
	var t := Time.get_ticks_msec() / 1000.0
	var boost := float(p["boost"])
	var label := _badge_label(d)
	var look: Dictionary = d.get("look", {})
	# 平塗徽章：動物後方特徵（翅膀、鬃毛、耳朵…）→ 實色圓盤＋墨紫黑粗邊 → 臉
	draw_circle(ctr + Vector2(6, 6), rad + 4.0, Color(0.06, 0.05, 0.08, 0.45))
	ART.back(self, look, ctr, rad, c, t)
	COMIC.disc(self, ctr, rad, c, 5.0)
	draw_arc(ctr, rad * 0.78, 0.0, TAU, 28, Color(1, 1, 1, 0.30), 3.0)
	draw_circle(ctr + Vector2(-rad * 0.50, -rad * 0.52), rad * 0.14, COMIC.CREAM)
	if String(d["eff"]) == "portal":
		# 鼴鼠：臉下方是洞，漣漪一圈圈往外
		for rk2 in 3:
			var ph := fmod(t * 0.7 + float(rk2) / 3.0, 1.0)
			draw_arc(ctr, rad * (0.30 + 0.62 * ph), 0.0, TAU, 20,
				Color(COMIC.INK.r, COMIC.INK.g, COMIC.INK.b, 0.55 * (1.0 - ph)), 2.5)
	ART.front(self, look, ctr, rad * 0.9, c)
	# 標籤：奶油小標
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	var lb := Rect2(ctr.x - w * 0.5, ctr.y + rad + 10.0, w, 17.0)
	draw_rect(Rect2(lb.position + Vector2(3, 3), lb.size), Color(0.06, 0.05, 0.08, 0.35), true)
	draw_rect(lb, COMIC.CREAM, true)
	draw_rect(lb, COMIC.INK, false, 2.0)
	COMIC.ctext(self, font, ctr.x, lb.position.y + 12.0, label, 10, COMIC.INK, 0.0)
	if boost > 1.001:
		var ring := COMIC.burst(ctr, rad + 20.0, 9, 0.72)
		draw_polyline(ring, C_WARM, 2.5)

# 徽章下方的小標：依效果種類產生（不看零件 id）
func _badge_label(d: Dictionary) -> String:
	if d.has("relay_mul"):
		return "×接力 %.2f" % float(d["relay_mul"])
	match String(d["eff"]):
		"mult":
			return "聲勢 ×%.2f" % float(d.get("mult_step", 1.18))
		"split":
			return "援軍"
		"kick":
			return "彈射"
		"portal":
			return "傳送"
		"leap":
			return "躍起"
		"catch", "croc", "carry":
			return "接住再丟"
		"echo":
			return "模仿"
		"roar":
			return "+%d 吼" % _show_pts(d)
	if int(d.get("combo", 1)) >= 3:
		return "+%d 接力" % int(d["combo"])
	return "+%d 聲勢" % _show_pts(d)


# 多邊形零件（三角板／三角尖…）：輪廓由 PartGeom 依 shape 產生，
# 之後新增任何多邊形零件都不必再寫繪圖程式
func _draw_poly_part(p: Dictionary, d: Dictionary, font: Font) -> void:
	var r: Rect2 = board.rect_of(p)
	var c: Color = d["color"]
	var ctr: Vector2 = board.center_of(p)
	var pts := PG.poly_points(d, ctr, int(p["rot"]))
	var inner := PackedVector2Array()
	for q in pts:
		inner.append(ctr + (q - ctr) * 0.80)
	# 臉與光圈用資料尺寸，外框隨角度變動時大小才不會跟著變
	var short := float(mini(int(d["w"]), int(d["h"]))) * G.CELL
	var socket := short * 0.5 + 1.0
	# 奶油底板：沿零件形狀外擴的漫畫底座（不是圓形，才看得出三角／弧形）
	var base := COMIC.inflated(pts, 5.0)
	draw_colored_polygon(base, COMIC.CREAM)
	var loop := base.duplicate()
	loop.append(base[0])
	draw_polyline(loop, COMIC.INK, 4.0, true)
	draw_colored_polygon(pts, c.darkened(0.28))
	draw_colored_polygon(inner, c)
	for i in pts.size():
		draw_line(pts[i], pts[(i + 1) % pts.size()], COMIC.CREAM, 2.5)
	var pc := Vector2.ZERO
	for q in pts:
		pc += q
	pc /= float(pts.size())
	var look: Dictionary = d.get("look", {})
	var fr := short * float(d.get("face_scale", 0.16))
	ART.back(self, look, pc, fr, c)
	ART.front(self, look, pc, fr, c)
	var tag := String(d["tag"])
	var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	var tr := Rect2(ctr.x - tw * 0.5, r.end.y + 5.0, tw, 16.0)
	draw_rect(Rect2(tr.position + Vector2(3, 3), tr.size), Color(0.04, 0.03, 0.06, 0.35), true)
	draw_rect(tr, COMIC.CREAM, true)
	draw_rect(tr, COMIC.INK, false, 2.0)
	COMIC.ctext(self, font, ctr.x, tr.position.y + 11.5, tag, 10, COMIC.INK, 0.0)
	if float(p["boost"]) > 1.001:
		draw_arc(ctr, socket + 5.0, 0.0, TAU, 30, C_WARM, 3.0)


# 弧形板：圓弧導板（凹面朝外，球的走向由 rot 決定）
func _draw_arc_part(p: Dictionary, d: Dictionary, font: Font) -> void:
	var c: Color = d["color"]
	var ctr: Vector2 = board.center_of(p)
	var g := PG.arc_points(d, ctr, int(p["rot"]), 12)
	var loop: PackedVector2Array = g["loop"]
	var outer: PackedVector2Array = g["outer"]
	var inner: PackedVector2Array = g["inner"]
	var base2 := COMIC.inflated(loop, 5.0)
	draw_colored_polygon(base2, COMIC.CREAM)
	var bloop := base2.duplicate()
	bloop.append(base2[0])
	draw_polyline(bloop, COMIC.INK, 4.0, true)
	draw_colored_polygon(loop, c.darkened(0.30))
	# 內側高光：把弧面畫成有厚度的金屬導板
	var inner_loop := PackedVector2Array()
	for q in outer:
		inner_loop.append(ctr + (q - ctr) * 0.94)
	for i in range(inner.size() - 1, -1, -1):
		inner_loop.append(ctr + (inner[i] - ctr) * 0.72)
	draw_colored_polygon(inner_loop, c)
	for i in outer.size() - 1:
		draw_line(outer[i], outer[i + 1], COMIC.CREAM, 3.0)
	for i in inner.size() - 1:
		draw_line(inner[i], inner[i + 1], C_INK, 2.0)
	draw_line(outer[0], inner[0], C_INK, 2.5)
	draw_line(outer[outer.size() - 1], inner[inner.size() - 1], C_INK, 2.5)
	var look: Dictionary = d.get("look", {})
	if not look.is_empty():
		var last := outer.size() - 1
		var hd: Vector2 = (outer[last] + inner[mini(last, inner.size() - 1)]) * 0.5
		var hr := maxf(9.0, outer[last].distance_to(inner[mini(last, inner.size() - 1)]) * 0.62)
		COMIC.disc(self, hd, hr, c, 3.0)
		var face := look.duplicate()
		face.erase("scales")
		ART.front(self, face, hd, hr, c)
		if bool(look.get("scales", false)):
			for i in range(1, outer.size() - 1, 2):
				var m: Vector2 = (outer[i] + inner[mini(i, inner.size() - 1)]) * 0.5
				draw_arc(m, 4.0, 0.0, TAU, 8, COMIC.INK, 1.5)
		# 蛇信：紅色分叉舌
		var tdir: Vector2 = (outer[last] - outer[last - 1]).normalized()
		var tt := hd + tdir * (hr + 7.0)
		draw_line(hd + tdir * hr, tt, COMIC.RED, 2.5)
		draw_line(tt, tt + tdir.rotated(0.5) * 5.0, COMIC.RED, 2.0)
		draw_line(tt, tt + tdir.rotated(-0.5) * 5.0, COMIC.RED, 2.0)
	var tag2 := String(d["tag"])
	var tw2 := font.get_string_size(tag2, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	draw_rect(Rect2(ctr.x - tw2 * 0.5, ctr.y - 8.0, tw2, 16.0), COMIC.CREAM, true)
	draw_rect(Rect2(ctr.x - tw2 * 0.5, ctr.y - 8.0, tw2, 16.0), COMIC.INK, false, 2.0)
	COMIC.ctext(self, font, ctr.x, ctr.y + 3.5, tag2, 11, COMIC.INK, 0.0)
	if float(p["boost"]) > 1.001:
		draw_arc(ctr, float(mini(int(d["w"]), int(d["h"]))) * G.CELL * 0.5 + 3.0, 0.0, TAU, 30, C_WARM, 3.0)


func _draw_rotor_part(p: Dictionary, d: Dictionary, idx: int) -> void:
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var ang: float = board.rotor_angle(idx)
	# 葉片長度與底座都用資料尺寸（跟 board 的碰撞膠囊同一個長度），斜擺時才不會變長
	var long := float(maxi(int(d["w"]), int(d["h"]))) * G.CELL - 6.0
	var base_r := float(mini(int(d["w"]), int(d["h"]))) * G.CELL * 0.5 - 2.0
	var rad := float(d.get("bar_r", 9.0))
	var blades := int(d.get("blades", 1))
	var half: float = (long * 0.5 - rad) if blades == 1 else (long * 0.5 - rad * 0.8)
	# 底座：奶油圓盤＋黑邊，讓旋轉件像鎖在機台上的機械
	draw_circle(ctr, base_r, COMIC.CREAM, true)
	draw_arc(ctr, base_r, 0.0, TAU, 24, C_INK, 3.0)
	draw_set_transform(ctr, ang, Vector2.ONE)
	for b in blades:
		var spin_ang: float = PI * float(b) / float(blades) if blades > 1 else 0.0
		var a2: Vector2 = Vector2(-half, 0).rotated(spin_ang)
		var b2: Vector2 = Vector2(half, 0).rotated(spin_ang)
		draw_line(a2, b2, C_INK, rad * 2.0 + 8.0)
		draw_line(a2, b2, c, rad * 2.0)
		draw_line(a2 + Vector2(0, -rad * 0.34), b2 + Vector2(0, -rad * 0.34), COMIC.CREAM, rad * 0.55)
		draw_circle(a2, rad * 0.92, c.darkened(0.25))
		draw_circle(b2, rad * 0.92, c.darkened(0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var look: Dictionary = d.get("look", {})
	if look.is_empty():
		COMIC.disc(self, ctr, 9.0, COMIC.YEL, 3.0)
		draw_circle(ctr, 3.5, C_INK)
	else:
		var hr := maxf(12.0, rad * 0.95)
		ART.back(self, look, ctr, hr, c, Time.get_ticks_msec() / 1000.0)
		COMIC.disc(self, ctr, hr, c.lightened(0.15), 3.0)
		ART.front(self, look, ctr, hr, c)
	if d.has("swing_amp"):
		# 擺動槓桿：樞軸兩側的彈簧記號
		var ax := Vector2(cos(ang + PI * 0.5), sin(ang + PI * 0.5)) * (rad + 9.0)
		draw_arc(ctr + ax, rad * 0.8, 0.0, TAU, 14, Color(c.r, c.g, c.b, 0.5), 2.0)
		draw_arc(ctr - ax, rad * 0.8, 0.0, TAU, 14, Color(c.r, c.g, c.b, 0.5), 2.0)
	if float(p["boost"]) > 1.001:
		draw_arc(ctr, long * 0.5 + 6.0, 0.0, TAU, 28, C_WARM, 2.0)


func _draw_field_part(p: Dictionary, d: Dictionary, t: float) -> void:
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var eff := String(d["eff"])
	var rad := float(d["r"])
	var rect: Rect2 = board.rect_of(p)
	var rr := rect.grow(-3.0)
	if eff == "focus":
		# 聚光燈：奶油半透明面板＋黑色虛線邊＋黃色光錐
		draw_circle(ctr, rect.size.x * 0.5 + 6.0, Color(COMIC.YEL.r, COMIC.YEL.g, COMIC.YEL.b, 0.10))
		draw_rect(rr, Color(1.0, 0.98, 0.86, 0.40), true)
		var dx := rr.position.x
		while dx < rr.end.x:
			draw_line(Vector2(dx, rr.position.y), Vector2(minf(dx + 8.0, rr.end.x), rr.position.y), C_INK, 2.0)
			dx += 13.0
		var top2 := Vector2(rr.position.x + 10.0, rr.position.y + 6.0)
		var wide := Rect2(rr.position.x + 4.0, rr.end.y - 18.0, rr.size.x - 8.0, 16.0)
		draw_colored_polygon(PackedVector2Array([
			top2, Vector2(rr.end.x - 10.0, rr.position.y + 6.0),
			Vector2(wide.end.x, wide.end.y), Vector2(wide.position.x, wide.position.y),
		]), Color(COMIC.YEL.r, COMIC.YEL.g, COMIC.YEL.b, 0.20))
		var olook: Dictionary = d.get("look", {})
		ART.back(self, olook, ctr, 19.0, c, t)
		COMIC.disc(self, ctr, 19.0, c, 3.0)
		ART.front(self, olook, ctr, 19.0, c)
		return
	if eff == "catch":
		# 俯衝圈（老鷹）：圈子＝抓的範圍，虛線一圈一圈往內收，面向記號指出丟下去的方向
		draw_circle(ctr, rad, Color(COMIC.RED.r, COMIC.RED.g, COMIC.RED.b, 0.10))
		draw_arc(ctr, rad, 0.0, TAU, 36, Color(COMIC.RED.r, COMIC.RED.g, COMIC.RED.b, 0.7), 2.5)
		for k in 2:
			var ph2 := fmod(t * 0.8 + float(k) / 2.0, 1.0)
			draw_arc(ctr, rad * (1.0 - 0.7 * ph2), 0.0, TAU, 30,
				Color(COMIC.RED.r, COMIC.RED.g, COMIC.RED.b, 0.5 * ph2), 2.5)
		var clook: Dictionary = d.get("look", {})
		var cr := rad * 0.3
		ART.back(self, clook, ctr, cr, c, t)
		COMIC.disc(self, ctr, cr, c, 3.0)
		ART.front(self, clook, ctr, cr, c)
		ART.facing(self, {}, ctr, balls.face_vec(p, d), rad, c)
		return
	if eff == "magnet":
		draw_circle(ctr, rad, Color(COMIC.RED.r, COMIC.RED.g, COMIC.RED.b, 0.12))
		for k in 3:
			var ph := fmod(t * 1.1 + float(k) / 3.0, 1.0)
			draw_arc(ctr, rad * (0.25 + 0.72 * ph), 0.0, TAU, 30,
				Color(COMIC.RED.r, COMIC.RED.g, COMIC.RED.b, 0.55 * (1.0 - ph)), 3.0)
		# 盤旋的老鷹：展翅＋鉤嘴，吸力圈從牠身上擴散
		var elook: Dictionary = d.get("look", {})
		var er := rad * 0.24
		ART.back(self, elook, ctr, er, c, t)
		COMIC.disc(self, ctr, er, c, 3.0)
		ART.front(self, elook, ctr, er, c)
		return
	if eff == "slide":
		_draw_slide_part(p, d, t)
		return
	# 加速道／減速帶：奶油軌道＋黑邊＋流動箭頭
	var horizontal := rr.size.x >= rr.size.y
	var radius := minf(rr.size.x, rr.size.y) * 0.5 - 1.0
	var ctr2 := rr.get_center()
	var h := (rr.size.x if horizontal else rr.size.y) * 0.5 - radius
	var a := ctr2 - (Vector2(h, 0) if horizontal else Vector2(0, h))
	var b := ctr2 + (Vector2(h, 0) if horizontal else Vector2(0, h))
	var band_c: Color = COMIC.SKY if eff != "decel" else Color("#c9b7ff")
	draw_line(a + Vector2(5, 5), b + Vector2(5, 5), Color(0.04, 0.03, 0.06, 0.38), radius * 2.0 + 6.0)
	draw_line(a, b, C_INK, radius * 2.0 + 6.0)
	draw_line(a, b, band_c, radius * 2.0 - 1.0)
	draw_line(a + Vector2(0, -radius * 0.5), b + Vector2(0, -radius * 0.5), COMIC.CREAM, radius * 0.45)
	var flook: Dictionary = d.get("look", {})
	if int(flook.get("flock", 0)) > 0:
		# 雁群／魚群：成群的小剪影沿著帶子前進
		ART.flock(self, flook, a, b, String(d.get("region", "sky")), t, radius * 0.75)
		return
	if String(flook.get("shell", "")) == "spiral":
		# 蝸牛：帶子一端是蝸牛殼＋頭，身後拖著黏液點
		var sc := a + (b - a).normalized() * radius * 0.2
		COMIC.disc(self, b, radius * 0.7, Color("#c9b98f"), 2.5)
		ART.front(self, {"eyes": "sleepy"}, b, radius * 0.7, c)
		COMIC.disc(self, sc + (b - a).normalized() * radius * 1.2, radius * 1.05, c, 3.0)
		ART.front(self, {"shell": "spiral"}, sc + (b - a).normalized() * radius * 1.2, radius * 1.05, c)
	for k in 4:
		var ph := fmod(t * 0.9 + float(k) / 4.0, 1.0)
		var q := a.lerp(b, ph)
		if eff == "decel":
			draw_circle(q, radius * 0.5, C_INK)
		else:
			var av := (b - a).normalized()
			var nv := Vector2(-av.y, av.x)
			draw_line(q + av * 7.0, q + av * 7.0 - av * 9.0 + nv * 7.0, C_INK, 3.0)
			draw_line(q + av * 7.0, q + av * 7.0 - av * 9.0 - nv * 7.0, C_INK, 3.0)


# 企鵝冰面：沿企鵝面向（旋轉 0° 朝右）畫一條淡冰藍帶，箭頭往滑行方向流，企鵝站在起點
func _draw_slide_part(p: Dictionary, d: Dictionary, t: float) -> void:
	var ctr: Vector2 = board.center_of(p)
	var dir := Vector2.RIGHT.rotated(deg_to_rad(float(int(p["rot"]))))
	var nv := Vector2(-dir.y, dir.x)
	var long := float(maxi(int(d["w"]), int(d["h"]))) * G.CELL * 0.5
	var radius := float(mini(int(d["w"]), int(d["h"]))) * G.CELL * 0.5 - 4.0
	var h := long - radius
	var a := ctr - dir * h
	var b := ctr + dir * h
	var ice := Color("#d8f0ff")
	draw_line(a + Vector2(5, 5), b + Vector2(5, 5), Color(0.04, 0.03, 0.06, 0.38), radius * 2.0 + 6.0)
	draw_line(a, b, C_INK, radius * 2.0 + 6.0)
	draw_line(a, b, ice, radius * 2.0 - 1.0)
	draw_line(a - nv * radius * 0.5, b - nv * radius * 0.5, COMIC.CREAM, radius * 0.4)
	for k in 4:
		var ph := fmod(t * 0.9 + float(k) / 4.0, 1.0)
		var q := a.lerp(b, ph)
		draw_line(q + dir * 7.0, q - dir * 2.0 + nv * 7.0, C_INK, 3.0)
		draw_line(q + dir * 7.0, q - dir * 2.0 - nv * 7.0, C_INK, 3.0)
	# 企鵝：黑背白肚的圓身體＋臉，站在起點
	var pc := a
	var pr := radius * 0.95
	COMIC.disc(self, pc, pr, d["color"], 3.0)
	draw_circle(pc + Vector2(0, pr * 0.2), pr * 0.62, COMIC.CREAM)
	ART.front(self, d.get("look", {}), pc, pr, d["color"])


func _draw_landing(font: Font) -> void:
	# 結算帶：深藍底＋粗黑上緣；洞口做成奶油杯子
	draw_rect(Rect2(G.FX0 - 11, G.LAND_Y, (G.FX1 - G.FX0) + 22, G.LAND_H), C_CAB_IN, true)
	draw_line(Vector2(G.FX0 - 11, G.LAND_Y), Vector2(G.FX1 + 11, G.LAND_Y), C_INK, 5.0)
	var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	for i in G.LAND_CELLS:
		var r := Rect2(G.FX0 + float(i) * w + 3.0, G.LAND_Y + 4.0, w - 6.0, G.LAND_H - 8.0)
		var empty: bool = board.pocket_at(r.get_center().x).is_empty()
		var sm: float = board.slot_mul_at(r.get_center().x)
		draw_rect(Rect2(r.position + Vector2(3, 3), r.size), Color(0.04, 0.03, 0.06, 0.40), true)
		draw_rect(r, Color("#e2dff0") if not empty else _slot_color(sm), true)
		draw_rect(r, C_INK, false, 3.0)
		if board.slot_seals.has(i):
			# 園方封條（v4.59）：整格警示斜紋＋紅牌「封」；終點站動物蓋上去時被下面的洞口畫蓋掉
			HAZ.seal_slot(self, r, font)
		elif empty:
			COMIC.ctext(self, font, r.get_center().x, r.get_center().y + 5.0, _slot_text(sm), 13 if sm >= 0.99 else 12,
				C_WHITE if sm >= 1.99 else C_INK, 0.0)
	# 洞口零件覆蓋在上面（只有 zone 是洞口，下層的效果帶不算）
	for p in board.parts:
		if not board.alive(p) or int(p["layer"]) != DB.L_BOTTOM:
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		if String(d["shape"]) != "zone":
			continue
		var c: Color = d["color"]
		var rr: Rect2 = board.rect_of(p)
		var r := Rect2(rr.position.x + 2.0, G.LAND_Y - 18.0, rr.size.x - 4.0, G.LAND_H + 18.0)
		draw_rect(Rect2(r.position + Vector2(5, 5), r.size), Color(0.04, 0.03, 0.06, 0.42), true)
		draw_rect(r, c, true)
		draw_rect(r, C_INK, false, 4.0)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 10.0), COMIC.CREAM, true)
		draw_line(Vector2(r.position.x, r.position.y + 10.0), Vector2(r.end.x, r.position.y + 10.0), C_INK, 2.5)
		var tag_text := "×%.1f" % float(d.get("pocket_mult", 1.0))
		if String(d["eff"]) == "pocket_copy":
			tag_text = "複製"
		elif String(d["eff"]) == "pocket_chain":
			tag_text = "連鎖"
		ART.pocket(self, d, r, Time.get_ticks_msec() / 1000.0)
		COMIC.ctext(self, font, r.get_center().x, r.get_center().y - 2.0, tag_text, 16, COMIC.INK, 0.0)
		COMIC.ctext(self, font, r.get_center().x, r.get_center().y + 17.0, "+%d" % int(d["pts"]), 11, COMIC.CREAM, 2.0)

func _arc_band(ctr: Vector2, r0: float, r1: float, a0: float, seg: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in seg + 1:
		var a1 := a0 + (0.0 - a0) * float(i) / float(seg)
		pts.append(ctr + Vector2(cos(a1), sin(a1)) * r0)
	for i in range(seg, -1, -1):
		var a2 := a0 + (0.0 - a0) * float(i) / float(seg)
		pts.append(ctr + Vector2(cos(a2), sin(a2)) * r1)
	return pts


func _draw_rail(font: Font) -> void:
	# 側邊發射通道：墨紫黑深槽＋細白導軌（提案機台右側那條）
	var mid := (G.RAIL_R_IN + G.RAIL_R_OUT) * 0.5
	var band := G.RAIL_R_OUT - G.RAIL_R_IN
	var ctr := Vector2(G.ARC_CX, G.ARC_CY)
	# v4.72：整條圓弧搬到盤面上方（球不再佔盤面格子），
	# 外殼用比深槽亮的金屬色，深槽只留球實際滾的溝，才不會和盤面糊成一片
	var a0 := -deg_to_rad(G.ARC_DEG)
	var seg := 26
	var shell := _arc_band(ctr, G.RAIL_R_IN + 2.0, G.RAIL_R_OUT - 2.0, a0, seg)
	var groove := _arc_band(ctr, 22.0, 68.0, a0, seg)
	draw_set_transform(Vector2(7, 7))
	draw_colored_polygon(shell, Color(0.03, 0.02, 0.05, 0.55))
	draw_rect(Rect2(ctr.x + G.RAIL_R_IN + 2.0, G.ARC_CY - 2.0, band - 4.0, G.RAIL_BOT - G.ARC_CY),
		Color(0.03, 0.02, 0.05, 0.55), true)
	draw_set_transform(Vector2.ZERO)
	# 金屬外殼
	draw_colored_polygon(shell, Color("#463b73"))
	draw_rect(Rect2(ctr.x + G.RAIL_R_IN + 2.0, G.ARC_CY - 2.0, band - 4.0, G.RAIL_BOT - G.ARC_CY),
		Color("#463b73"), true)
	# 內槽：球實際滾的溝
	draw_colored_polygon(groove, C_CAB_IN)
	draw_rect(Rect2(ctr.x + 22.0, G.ARC_CY - 2.0, 46.0, G.RAIL_BOT - G.ARC_CY), C_CAB_IN, true)
	# 白色導軌線：沿著弧線轉下來
	var lane := PackedVector2Array()
	for i in seg + 1:
		var a3 := a0 + (0.0 - a0) * float(i) / float(seg)
		lane.append(ctr + Vector2(cos(a3), sin(a3)) * mid)
	lane.append(Vector2(ctr.x + mid, G.RAIL_BOT - 6.0))
	draw_polyline(lane, Color(1, 1, 1, 0.92), 4.0, true)
	# 槽緣：墨紫黑粗線
	draw_arc(ctr, G.RAIL_R_IN + 2.0, a0, 0.0, 32, C_INK, 5.0)
	draw_line(Vector2(ctr.x + G.RAIL_R_IN + 2.0, G.RAIL_BOT), Vector2(ctr.x + G.RAIL_R_IN + 2.0, G.ARC_CY), C_INK, 5.0)
	draw_line(Vector2(ctr.x + G.RAIL_R_OUT - 2.0, G.RAIL_BOT), Vector2(ctr.x + G.RAIL_R_OUT - 2.0, G.ARC_CY), C_INK, 5.0)
	# 出口的冷光青警示嘴
	var ang := -deg_to_rad(G.ARC_DEG)
	draw_arc(Vector2(G.ARC_CX, G.ARC_CY), G.RAIL_R_OUT - 3.0, ang - 0.18, ang + 0.05, 10, COMIC.SKY, 5.0)
	# 彈簧：白色折角（跟著拉把壓縮）
	var ky := G.KNOB_Y + (pull * G.PULL_MAX if state == "aim" else 0.0)
	var y := ky + 18.0
	while y < G.RAIL_BOT - 8.0:
		draw_line(Vector2(G.RAIL_CH_X - 9.0, y), Vector2(G.RAIL_CH_X + 9.0, y + 5.0), Color(1, 1, 1, 0.9), 3.0)
		draw_line(Vector2(G.RAIL_CH_X + 9.0, y + 5.0), Vector2(G.RAIL_CH_X - 9.0, y + 10.0), Color(1, 1, 1, 0.9), 3.0)
		y += 11.0
	# 拉把旋鈕：桃紅圓盤＋墨紫黑邊（拉越多越亮）
	var knob := COMIC.RED
	if state == "aim":
		knob = COMIC.RED.lerp(COMIC.YEL, clampf(pull, 0.0, 1.0))
	COMIC.disc(self, Vector2(G.RAIL_CH_X, ky), 21.0, knob, 5.0)
	draw_circle(Vector2(G.RAIL_CH_X - 7.0, ky - 7.0), 6.0, Color(1, 1, 1, 0.85))
	if state == "aim":
		# 力道錶：加大的直式格數條（10 格，每格 15 px），亮幾格＝幾格力
		var gx := 630.0
		var fr := Rect2(gx, 850.0, 22.0, 156.0)
		draw_rect(fr, C_CAB_IN, true)
		draw_rect(fr, C_INK, false, 3.0)
		var lv := pull_level()
		var cell := 150.0 / float(POWER_STEPS)
		for i in POWER_STEPS:
			var seg_r := Rect2(gx + 4.0, 1003.0 - cell * float(i + 1) - 0.8, 14.0, cell - 1.6)
			draw_rect(seg_r, COMIC.RED.lerp(COMIC.YEL, float(i + 1) / float(POWER_STEPS)) if i < lv
				else Color(1, 1, 1, 0.16), true)
		COMIC.ctext(self, font, gx + 11.0, 838.0, "%d格" % lv, 16, COMIC.SKY, 2.6)
	elif state != "flying":
		# 待發射的球：只在拉把待命時畫，飛行中不畫（避免和空中的球重複）
		PIG.draw_pig(self, Vector2(G.RAIL_CH_X, G.LAUNCH_Y), G.BALL_R * 0.82, cur_ball_type())
	COMIC.ctext(self, font, G.RAIL_CH_X, 1100.0, "彈射器", 10, Color(1, 1, 1, 0.75), 1.4)


func _draw_hud(font: Font) -> void:
	# 頂部資訊列：霧白圓角板（提案的白色 HUD）＋單層硬陰影
	var bar := HUD_BAR
	COMIC.rrect(self, Rect2(bar.position + Vector2(0, 8), bar.size), 20.0, Color(0.03, 0.02, 0.06, 0.60))
	COMIC.rrect(self, bar, 20.0, C_WHITE)
	COMIC.rrect_outline(self, bar, 20.0, C_BOSS_RED if boss else C_INK, 5.0)
	# 左側：關卡
	COMIC.text(self, font, Vector2(46, 44), "關卡", 12, C_SLATE, 0.0)
	COMIC.text(self, font, Vector2(46, 74), str(level), 26, C_BOSS_RED if boss else C_INK, 0.0)
	# 累計進度
	var frac := clampf(level_score / maxf(1.0, target), 0.0, 1.0)
	COMIC.text(self, font, Vector2(120, 44), "本關分數", 11, C_SLATE, 0.0)
	# 標籤右側：還差幾分／已達標（v4.40）
	var need := ceili(target - level_score)
	var need_s := "已突破" if need <= 0 else "離突破線 %d" % need
	var nw := font.get_string_size(need_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	COMIC.text(self, font, Vector2(292 - nw, 44), need_s, 11, COMIC.RED if need <= 0 else C_INK, 0.0)
	var track := Rect2(120, 54, 176, 10)
	COMIC.rrect(self, track, 5.0, Color("#dcd8ea"))
	COMIC.rrect(self, Rect2(track.position, Vector2(maxf(6.0, track.size.x * frac), track.size.y)), 5.0, COMIC.RED)
	# 分數：大字在右、目標小字在上
	var s := "%d" % int(level_score)
	# 位數很多時縮字，不壓到左邊的進度條
	var sfs := 30
	while sfs > 14 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x > 100.0:
		sfs -= 1
	var sw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
	COMIC.text(self, font, Vector2(404 - sw, 72), s, sfs, C_INK, 0.0)
	var tw := font.get_string_size("/ %d" % int(target), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	COMIC.text(self, font, Vector2(404 - tw, 42), "/ %d" % int(target), 12, C_BOSS_RED if boss else C_SLATE, 0.0)
	# 得分稅提示（魔王關）
	if score_tax < 0.999:
		COMIC.text(self, font, Vector2(120, 84), "管理費・分數 ×%.2f" % score_tax, 12, COMIC.RED, 0.0)
	# 彈珠進度文字（球種圖示改畫在發射處左側，見 _draw_ball_row）
	# v4.73：右上留給球飛，小豬進度改看下方待命托盤的圓點
	# 金幣存量：HUD 下方的小金幣膠囊
	COMIC.rrect(self, HUD_COIN, 15.0, Color("#ffe066"))
	COMIC.rrect_outline(self, HUD_COIN, 15.0, C_INK, 3.0)
	COMIC.disc(self, HUD_COIN.position + Vector2(18, 15), 8.5, COMIC.YEL, 2.0)
	COMIC.text(self, font, HUD_COIN.position + Vector2(32, 21), "代幣 %d" % coin_total, 13, C_INK, 0.0)
	if test_mode and relics.is_empty():   # 有道具時這一列是道具架
		COMIC.text(self, font, Vector2(246, 118), "★隱藏測試關（F2 關閉）・發射 ∞・派遣點 ∞", 12, COMIC.RED, 0.0)
	if hover_ball >= 0:
		_draw_ball_tip(font)


# 球種圖示列：發射處（拉把通道）左側，由右至左排，第 1 顆（目前）最靠拉把
# 打完的球直接消失，所以位置以「剩餘第幾顆」計算
func _ball_dot_pos(i: int) -> Vector2:
	return Vector2(608.0 - float(i - ball_index) * 52.0, 1012.0)


func _draw_ball_row(font: Font) -> void:
	if state == "select":
		return
	# 測試關球數是 ∞：托盤只畫接下來 8 顆，避免 999 顆全部排到畫面外
	var show_max := balls_max
	if test_mode:
		show_max = mini(balls_max, ball_index + 8)
	var n := show_max - mini(ball_index, show_max)
	if n <= 0:
		return
	# 球種托盤：深色圓角板，從拉把往左延伸，長度跟著剩餘球數收短
	var right := 634.0
	var tray := Rect2(right - (float(n) * 52.0 + 8.0), 986, float(n) * 52.0 + 8.0, 52.0)
	COMIC.rrect(self, Rect2(tray.position + Vector2(0, 6), tray.size), 16.0, Color(0.03, 0.02, 0.06, 0.45))
	COMIC.rrect(self, tray, 16.0, Color(0.06, 0.04, 0.10, 0.88))
	COMIC.rrect_outline(self, tray, 16.0, C_INK, 4.0)
	COMIC.text(self, font, Vector2(tray.position.x + 2.0, 978), "待命小豬（點選或滑過看說明）", 10,
		Color(1, 1, 1, 0.72), 0.0)
	for i in range(ball_index, show_max):
		var p := _ball_dot_pos(i)
		var bid := cur_ball_type() if i == ball_index else (String(loadout[i]) if i < loadout.size() else BDB.BASIC)
		var cur := i == ball_index
		var r := 15.5 if cur else 13.0
		# 選取圈畫在小豬後面（耳朵與道具會超出圓身）
		if cur:
			draw_arc(p, 23.0, 0.0, TAU, 26, COMIC.RED, 3.5)
			draw_arc(p, 19.5, 0.0, TAU, 26, Color(1, 1, 1, 0.9), 2.0)
		elif hover_ball == i:
			draw_arc(p, 22.0, 0.0, TAU, 26, COMIC.SKY, 2.5)
		PIG.draw_pig(self, p, r, bid, 0.0, true, Vector2(2, 4))
	if hover_ball >= ball_index and hover_ball < balls_max:
		_draw_ball_tip(font)


# 球種說明：滑過發射處左側的球種圖示就跳出（對話框畫在發射區上方）
func _draw_ball_tip(font: Font) -> void:
	var i := hover_ball
	var bid := String(loadout[i]) if (i >= 0 and i < loadout.size()) else BDB.BASIC
	var d: Dictionary = BDB.def(bid)
	var c: Color = d["color"]
	var head := "%s（第 %d 隻%s）" % [_ball_name(bid), i + 1,
		"・上膛中" if i == ball_index else ""]
	var body := String(d["desc"])
	var box := Rect2(0.0, 892.0, 540.0, 84.0)
	box.position.x = clampf(_ball_dot_pos(i).x - box.size.x * 0.5, 16.0, G.VIEW_W - box.size.x - 16.0)
	draw_rect(Rect2(box.position + Vector2(8, 8), box.size), Color(0.04, 0.03, 0.06, 0.45), true)
	draw_rect(box, COMIC.CREAM, true)
	draw_rect(box, COMIC.INK, false, 4.5)
	draw_rect(Rect2(box.position + Vector2(3, 3), Vector2(box.size.x - 6, 28)), c, true)
	draw_line(Vector2(box.position.x + 3, box.position.y + 31), Vector2(box.end.x - 3, box.position.y + 31), C_INK, 2.0)
	COMIC.text(self, font, box.position + Vector2(13.0, 23.0), head, 18, COMIC.CREAM, 2.8)
	_wrap_ci(self, font, body, Rect2(box.position.x + 13.0, box.position.y + 38.0, box.size.x - 26.0, 44.0), 14, COMIC.INK)


func _draw_coins(font: Font) -> void:
	if state == "select":
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	for c in coins:
		if bool(c["taken"]):
			continue
		var cp: Vector2 = c["p"]
		var bob := sin(now * 2.6 + float(c["ph"])) * 2.5
		var pp := cp + Vector2(0.0, bob)
		var big := bool(c["big"])
		var r := 13.0 if big else 10.0
		draw_circle(cp + Vector2(2.0, 5.0), r * 0.92, Color(0.03, 0.02, 0.06, 0.32))
		draw_circle(pp, r + 2.5, COMIC.INK)
		draw_circle(pp, r, COMIC.YEL)
		draw_circle(pp + Vector2(r * 0.18, r * 0.22), r * 0.74, Color("#e0a11c"))
		draw_circle(pp, r * 0.60, COMIC.YEL)
		draw_circle(pp + Vector2(-r * 0.28, -r * 0.32), r * 0.26, COMIC.CREAM)
		COMIC.ctext(self, font, pp.x, pp.y + r * 0.44, "金", int(r * 0.62), COMIC.INK, 0.0)
		if big:
			draw_arc(pp, r + 5.0, 0.0, TAU, 24, Color(1.0, 0.94, 0.55, 0.55), 2.0)


func _draw_icon(ci: CanvasItem, id: String, at: Vector2, sz: float, rot: float = 0.0) -> void:
	var d: Dictionary = DB.def(id)
	var c: Color = d["color"]
	ci.draw_set_transform(at, rot, Vector2(sz, sz))
	if ART.sprite_kind(d) != "":
		ART.sprite(ci, ART.sprite_kind(d), "idle", 34.0)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	match String(d["shape"]):
		"zone":
			ci.draw_rect(Rect2(Vector2(-16, 1), Vector2(32, 14)), c, true)
			ci.draw_rect(Rect2(Vector2(-16, 1), Vector2(32, 14)), C_INK, false, 3.0)
			ci.draw_rect(Rect2(Vector2(-16, -5), Vector2(32, 6)), COMIC.CREAM, true)
			ci.draw_rect(Rect2(Vector2(-16, -5), Vector2(32, 6)), C_INK, false, 2.0)
		"rect":
			ci.draw_line(Vector2(-13, 0), Vector2(13, 0), C_INK, 11.0)
			ci.draw_line(Vector2(-13, 0), Vector2(13, 0), c, 7.0)
			ci.draw_line(Vector2(-6, -2.5), Vector2(6, -2.5), COMIC.CREAM, 2.5)
			COMIC.disc(ci, Vector2(-13, 0), 4.0, c.darkened(0.25), 2.0)
			COMIC.disc(ci, Vector2(13, 0), 4.0, c.darkened(0.25), 2.0)
		"badge":
			var st := COMIC.burst(Vector2.ZERO, 15.0, 8, 0.6)
			COMIC.poly(ci, st, COMIC.YEL, 2.5)
			COMIC.disc(ci, Vector2.ZERO, 8.0, c, 2.5)
			ci.draw_circle(Vector2(-3, -3), 3.0, COMIC.CREAM)
		"field":
			if int(d["w"]) > int(d["h"]):
				var ar := PackedVector2Array([Vector2(-18, -5), Vector2(2, -5), Vector2(16, 0),
					Vector2(2, 5), Vector2(-18, 5)])
				COMIC.poly(ci, COMIC.inflated(ar, 2.5), C_INK, 0.0)
				COMIC.poly(ci, ar, c, 2.5)
			else:
				ci.draw_circle(Vector2.ZERO, 14.0, COMIC.INK)
				ci.draw_circle(Vector2.ZERO, 11.5, c)
				ci.draw_circle(Vector2(-4, -4), 4.0, COMIC.CREAM)
		"rotor":
			for k in 3:
				var a := float(k) * PI / 3.0
				ci.draw_line(-Vector2(cos(a), sin(a)) * 14.0, Vector2(cos(a), sin(a)) * 14.0, C_INK, 6.0)
			for k2 in 3:
				var a3 := float(k2) * PI / 3.0
				ci.draw_line(-Vector2(cos(a3), sin(a3)) * 12.0, Vector2(cos(a3), sin(a3)) * 12.0, c, 3.5)
			COMIC.disc(ci, Vector2.ZERO, 4.0, COMIC.YEL, 2.0)
		"poly", "arc":
			var mini := PackedVector2Array()
			if String(d["shape"]) == "arc":
				var g := PG.arc_band(d, Vector2.ZERO, 0, 14.0, 10)
				mini = g["loop"]
			else:
				var src: Array = d.get("poly", PG.POLY_ISO)
				var sc := Vector2(15.0, 14.0)
				for q in src:
					mini.append((q as Vector2) * sc)
			if mini.size() >= 3:
				COMIC.poly(ci, COMIC.inflated(mini, 3.0), C_INK, 0.0)
				COMIC.poly(ci, mini, c, 0.0)
		_:
			ci.draw_circle(Vector2(3, 3), 13.0, Color(0.04, 0.03, 0.06, 0.35))
			COMIC.disc(ci, Vector2.ZERO, 10.0, c, 3.0)
	# 動物頭像：所有圖示中央疊一顆小頭（場地型的群體畫成小剪影）
	var look: Dictionary = d.get("look", {})
	if not look.is_empty():
		if int(look.get("flock", 0)) > 0:
			ART.flock(ci, look, Vector2(-14, 4), Vector2(14, -4), String(d.get("region", "sky")), 0.4, 6.0)
		else:
			var face := look.duplicate()
			face.erase("flock")
			ART.back(ci, face, Vector2.ZERO, 8.0, c)
			COMIC.disc(ci, Vector2.ZERO, 8.0, c, 2.0)
			ART.front(ci, face, Vector2.ZERO, 8.0, c)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_hand(font: Font) -> void:
	COMIC.panel(self, _hand_panel(), COMIC.CREAM, 4.0, 7.0)
	if test_mode:
		COMIC.text(self, font, Vector2(42, HAND_Y - 4.0),
			"測試關　手牌 %d（第 %d/%d 頁・[ ] 或 Tab 換頁）　派遣點 ∞　F2 關閉" %
			[hand.size(), test_page + 1, test_pages()],
			10, COMIC.RED, 0.0)
	else:
		COMIC.text(self, font, Vector2(42, HAND_Y - 4.0),
			"手牌 %d　派遣點 %d/%d　（擺上機台扣點・拖回手牌退點・其餘發射時進棄牌區）" % [hand.size(), place_left, place_cap()],
			10, COMIC.RED if place_left <= 0 else COMIC.INK, 0.0)
	for i in hand.size():
		var r := _hand_rect(i)
		var id := String(hand[i]["id"])
		var d: Dictionary = DB.def(id)
		var c: Color = d["color"]
		var used := bool(hand[i]["placed"])
		var lc: Color = DB.region_color(id)
		draw_rect(Rect2(r.position + Vector2(4, 4), r.size), Color(0.04, 0.03, 0.06, 0.35), true)
		draw_rect(r, Color("#d9d4e8") if used else C_WHITE, true)
		draw_rect(r, C_INK, false, 3.0)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 6.0)), lc, true)
		draw_line(Vector2(r.position.x, r.position.y + 6.0), Vector2(r.end.x, r.position.y + 6.0), C_INK, 2.0)
		if used:
			draw_set_transform(r.get_center(), -0.18, Vector2.ONE)
			COMIC.box(self, Rect2(-24, -10, 48, 20), COMIC.RED, 2.5)
			COMIC.ctext(self, font, 0.0, 5.0, "已放", 12, COMIC.CREAM, 0.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			continue
		var afford := can_afford(i)
		var ctr := Vector2(r.get_center().x, r.position.y + 27.0)
		var irot := 0.0
		if drag_idx == i:
			irot = deg_to_rad(float(int(hand[i].get("rot", 0))))
		_draw_icon(self, id, ctr, clampf(r.size.x / 100.0, 0.45, 1.15), irot)

		if drag_idx == i and int(hand[i].get("rot", 0)) != 0:
			COMIC.text(self, font, Vector2(r.end.x - 30.0, r.position.y + 19.0),
				"%d°" % int(hand[i].get("rot", 0)), 10, COMIC.INK, 1.5)
		var sub := _hand_label(d)
		# 一行式卡片標籤：零件名＋效果，避免兩行擠在一起
		var nm := String(d["name"])
		var fs := 11
		while fs > 7 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 10.0:
			fs -= 1
		COMIC.ctext(self, font, r.get_center().x, r.position.y + 55.0, nm, fs, COMIC.INK, 0.0)
		COMIC.ctext(self, font, r.get_center().x, r.position.y + 67.0, sub, 8, COMIC.RED, 0.0)
		if not afford:
			# 派遣點不夠：蓋一層灰，斜貼「點數不足」
			draw_rect(r, Color(0.55, 0.52, 0.64, 0.62), true)
			draw_set_transform(r.get_center() + Vector2(0, -4), -0.18, Vector2.ONE)
			COMIC.box(self, Rect2(-28, -9, 56, 18), C_SLATE, 2.0)
			COMIC.ctext(self, font, 0.0, 5.0, "點數不足", 10, COMIC.CREAM, 0.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_dp_badge(self, font, r.position + Vector2(13.0, 18.0), DB.dp(id), afford)
		if drag_idx == i:
			draw_rect(r.grow(3), COMIC.YEL, false, 3.5)


# 手牌卡片最下面那行短效果字：依效果種類產生（不看零件 id）
func _hand_label(d: Dictionary) -> String:
	var eff := String(d["eff"])
	if d.has("relay_mul"):
		return ("過" if eff == "boost" else "") + "接力×%.2f" % float(d["relay_mul"])
	if eff == "mult":
		return "×%.2f" % float(d.get("mult_step", 1.18))
	if eff == "boost":
		return "過×%.2f" % float(d.get("mult_step", 1.10))
	if String(d["shape"]) == "field":
		return String(d["tag"])
	if eff == "kick":
		return "彈" + String(d["tag"])
	if eff in ["catch", "croc", "carry"]:
		return "接+%d" % _show_pts(d)
	return "+%d" % _show_pts(d)


# 派遣點耗費徽章：黃色小圓＋墨框＋數字（不夠點時改成灰色）
func _draw_dp_badge(ci: CanvasItem, font: Font, c: Vector2, cost: int, ok: bool = true) -> void:
	COMIC.disc(ci, c, 8.5, COMIC.YEL if ok else C_SILVER, 2.0)
	COMIC.ctext(ci, font, c.x, c.y + 4.5, "%d" % cost, 12, COMIC.INK, 0.0)


func _draw_status(font: Font) -> void:
	var enabled := state == "build"
	var label := "發射小豬"
	match state:
		"aim":
			label = "發射中…"
		"flying":
			label = "小豬飛行中"
		"settle":
			label = "結算中"
		"levelclear", "shop", "over", "clear":
			label = "本關結束"
	# 主按鈕：冷光青膠囊（提案裡「只有可按的東西才用青」）
	var btn_fill: Color = COMIC.SKY if enabled else Color("#8f86ad")
	_btn(self, BTN_MAIN, btn_fill, label, 18, hover_btn == "fire", 25.0)
	# 牌堆資訊：霧白小面板
	COMIC.rrect(self, INFO_BOX, 14.0, C_WHITE)
	COMIC.rrect_outline(self, INFO_BOX, 14.0, C_INK, 4.0)
	COMIC.ctext(self, font, INFO_BOX.get_center().x, INFO_BOX.position.y + 19.0,
		"牌庫 %d　棄牌 %d" % [deck.draw_pile.size(), deck.discard_pile.size()], 11, C_SLATE, 0.0)
	COMIC.ctext(self, font, INFO_BOX.get_center().x, INFO_BOX.position.y + 38.0,
		"機台 %d 隻・派遣點 %d/%d" % [board.part_count(), place_left, place_cap()],
		11, COMIC.RED if place_left <= 0 else C_INK, 0.0)

	COMIC.rrect(self, SCORE_BOX, 14.0, C_WHITE)
	COMIC.rrect_outline(self, SCORE_BOX, 14.0, C_INK, 4.0)
	COMIC.ctext(self, font, SCORE_BOX.get_center().x, SCORE_BOX.position.y + 18.0,
		"這投分數" if state == "settle" else "上一投分數", 10, C_SLATE, 0.0)
	var shown: float = _live_shot()
	if state != "settle":
		shown = ball_scores[ball_scores.size() - 1] if ball_scores.size() > 0 else 0.0
	COMIC.ctext(self, font, SCORE_BOX.get_center().x, SCORE_BOX.position.y + 41.0, "%d" % int(shown), 20, C_INK, 0.0)
	# 結算時這個位置是算式條
	if state != "settle":
		COMIC.ctext(self, font, 360, 1312, "每關 %s 隻小豬　分數過突破線就解放園區　同關機台保留" %
		("∞" if test_mode else str(balls_max)), 10, Color(1, 1, 1, 0.55), 1.2)


# 即時分數：這一投現在結算會拿到的分數（接力 × 目前聲勢，扣完管理費；跟 _after_shot 同一套函式）
func _live_shot() -> float:
	return _taxed(float(balls.shot_state()["total"]))


# =====================================================================
# 繪圖：上層（拖曳預覽、連擊、訊息、各種面板）
# =====================================================================
func paint_overlay(ci: CanvasItem) -> void:
	var font := _get_ui_font()
	_draw_ghost(ci, font)
	_draw_shot_bar(ci, font)
	_draw_floaters(ci, font)
	_draw_sfx(ci, font)
	_draw_relic_hud(ci, font)
	_draw_message(ci, font)
	_draw_intro_card(ci, font)
	if state == "prologue":
		_draw_prologue(ci, font)
	elif state == "select":
		_draw_select(ci, font)
	elif state == "codex":
		_draw_codex(ci, font)
	elif state == "shop":
		_draw_shop(ci, font)
	elif state == "loot":
		_draw_loot(ci, font)
	elif state == "levelclear":
		_draw_levelclear(ci, font)
	elif state == "over":
		_draw_over(ci, font)
	elif state == "clear":
		_draw_allclear(ci, font)
	if not _codex_parts_on():   # 名冊夥伴頁的卡片在另一層，說明視窗改由 codex_tip 畫在卡片上面
		_draw_tips(ci, font)


func _draw_tips(ci: CanvasItem, font: Font) -> void:
	_draw_tooltip(ci, font)
	_draw_relic_tip(ci, font)
	if debug:
		_draw_debug(ci, font)


# 游標懸浮說明：滑到盤面上的零件（或手牌）就跳出功能視窗
func _draw_tooltip(ci: CanvasItem, font: Font) -> void:
	var id := ""
	if state == "shop":
		# 商店零件卡（v4.40）：未售出的零件才跳說明，球種卡上已寫完整描述
		if hover_shop >= 0 and hover_shop < shop_items.size() and not bool(shop_items[hover_shop]["sold"]):
			id = String(shop_items[hover_shop]["id"])
	elif state == "codex":
		# 陣線名冊：滑過夥伴卡片看完整說明與加入理由
		if codex_tab == 0 and hover_codex >= 0:
			var cids := _codex_part_ids()
			if hover_codex < cids.size():
				id = String(cids[hover_codex])
	elif deck == null:
		return
	elif hover_idx >= 0 and hover_idx < board.parts.size() and board.alive(board.parts[hover_idx]):
		id = String(board.parts[hover_idx]["id"])
	elif hover_card >= 0 and hover_card < hand.size():
		id = String(hand[hover_card]["id"])
	elif hover_seal >= 0:
		id = "seal"
	if id == "":
		return
	var d: Dictionary = DB.def(id)
	var desc := String(d["desc"])
	var box_w := 372.0
	var eff := _effect_summary(d)
	# 加入理由（零件 agent 的 lore 欄位；沒有就不顯示）
	var lore := String(d.get("lore", ""))
	var tl := _tip_layout(font, d, box_w)
	var lines := int(tl["desc"])
	var elines := int(tl["eff"])
	var llines := int(tl["lore"])
	var box_h := float(tl["h"])
	var mpos := get_global_mouse_position()
	if tip_pos.x >= 0.0:
		mpos = tip_pos
	if state == "shop" and hover_shop >= 0:
		# 商店：說明視窗固定在卡片上緣，不蓋住正在看的那張卡
		var sr := _shop_rect(hover_shop)
		mpos = Vector2(sr.get_center().x - 120.0, sr.position.y - 6.0)
	elif state == "codex" and hover_codex >= 0 and tip_pos.x < 0.0:
		var cr := _codex_rect(hover_codex, _codex_part_ids().size()).intersection(CDX_VIEW)
		mpos = Vector2(cr.get_center().x - 120.0, cr.position.y + 4.0)
	var x := clampf(mpos.x + 18.0, 8.0, G.VIEW_W - box_w - 8.0)
	var y := clampf(mpos.y - box_h - 16.0, 8.0, G.VIEW_H - box_h - 8.0)
	if y < 8.0:
		y = 8.0
	if state == "codex" and hover_codex >= 0 and tip_pos.x < 0.0 and y + box_h > mpos.y - 4.0:
		# 上面放不下（前幾列）：改放在卡片下方，尾巴朝上指回卡片
		var cr2 := _codex_rect(hover_codex, _codex_part_ids().size()).intersection(CDX_VIEW)
		mpos.y = cr2.end.y - 2.0
		y = minf(cr2.end.y + 18.0, G.VIEW_H - box_h - 8.0)
	var r := Rect2(x, y, box_w, box_h)
	var c: Color = d["color"]
	var cat := String(d.get("cat", "夥伴"))
	var cat_w := font.get_string_size(cat, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 24.0
	# 對話框：位移黑影＋奶油底＋粗黑邊＋小尾巴
	COMIC.rrect(ci, Rect2(r.position + Vector2(0, 8), r.size), 16.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, r, 16.0, C_WHITE)
	COMIC.rrect_outline(ci, r, 16.0, COMIC.INK, 5.0)
	var tail_at := Vector2(clampf(mpos.x, r.position.x + 18.0, r.end.x - 18.0), r.end.y)
	var dir := Vector2(0, 1)
	if mpos.y < r.position.y:
		tail_at = Vector2(clampf(mpos.x, r.position.x + 18.0, r.end.x - 18.0), r.position.y)
		dir = Vector2(0, -1)
	COMIC.tail(ci, tail_at + Vector2(0, 2.0 * dir.y), 15.0, dir, COMIC.CREAM)
	# 標題條（顏色＝零件色）
	var hd := Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, 34)
	COMIC.rrect(ci, hd, 13.0, c)
	COMIC.rrect_outline(ci, hd, 13.0, COMIC.INK, 3.0)
	var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var title_col: Color = COMIC.INK if lum > 0.62 else COMIC.CREAM
	COMIC.text(ci, font, r.position + Vector2(18, 31), String(d["name"]), 20, title_col, 0.0 if lum > 0.62 else 3.2)
	# 右上角分類小標（白底黑字）
	var chip := Rect2(r.end.x - cat_w - 12.0, r.position.y + 9.0, cat_w, 25.0)
	COMIC.rrect(ci, chip, 11.0, C_WHITE)
	COMIC.rrect_outline(ci, chip, 11.0, COMIC.INK, 2.5)
	COMIC.ctext(ci, font, chip.get_center().x, chip.position.y + 18.5, cat, 15, COMIC.INK, 0.0)
	# 區域：單區域顯示全名（場地／天空／陸地／海洋），多區域動物顯示「陸／海」
	var rlbl := DB.region_label(id)
	if DB.regions_of(id).size() <= 1:
		rlbl = String(DB.region_info(DB.region_of(id))["name"])
	var sub := "%s・%s・%s・%s" % [rlbl,
		DB.LAYER_NAME[int(d["layer"])], _shape_name(String(d["shape"]), d),
		_size_text(d)]
	if String(d["shape"]) == "seal":
		sub = "底部終點站・封住 1 格・魔王關限定"
	elif bool(d.get("hazard", false)) and float(d.get("aura_r", 0.0)) > 0.0:
		sub = "%s・監視範圍 %d×%d格・機身 1×1 實體" % [String(DB.region_info(String(d.get("region", "any")))["name"]),
			int(float(d["aura_r"]) * 2.0), int(float(d["aura_r"]) * 2.0)]
	COMIC.text(ci, font, r.position + Vector2(15, 61), sub, 16, COMIC.INK, 0.0)
	var eff_y := r.position.y + 72.0
	_wrap_tidy(ci, font, eff, Rect2(r.position.x + 15.0, eff_y, r.size.x - 30.0,
		float(elines) * 21.0 + 4.0), 16, COMIC.RED)
	_wrap_tidy(ci, font, desc, Rect2(r.position.x + 15.0, eff_y + float(elines) * 21.0 + 12.0,
		r.size.x - 30.0, float(lines) * 22.0 + 4.0), 17, COMIC.INK)
	if llines > 0:
		var ly := eff_y + float(elines) * 21.0 + float(lines) * 22.0 + 22.0
		ci.draw_line(Vector2(r.position.x + 15.0, ly), Vector2(r.end.x - 15.0, ly), Color(0.09, 0.08, 0.17, 0.3), 2.0)
		_wrap_tidy(ci, font, lore, Rect2(r.position.x + 15.0, ly + 2.0, r.size.x - 30.0, float(llines) * 20.0 + 4.0), 15, C_SLATE)


# 說明視窗的行數與高度（用 _tidy_lines 斷行，數字與標點不拆開；行距＝字級＋5，跟 _wrap_tidy 一致；說明裡的 "\n" 換段也算行）
func _tip_layout(font: Font, d: Dictionary, box_w: float) -> Dictionary:
	var lore := String(d.get("lore", ""))
	var n := _tidy_lines(font, String(d["desc"]), box_w - 30.0, 17).size()
	var e := _tidy_lines(font, _effect_summary(d), box_w - 30.0, 16).size()
	var l := _tidy_lines(font, lore, box_w - 30.0, 15).size() if lore != "" else 0
	return {"desc": n, "eff": e, "lore": l,
		"h": 98.0 + float(n) * 22.0 + float(e) * 21.0 + (float(l) * 20.0 + 14.0 if l > 0 else 0.0)}


# 撞擊聲勢的實際值：資料裡的點數要乘 HIT_SCALE（score_mgr.hit、鸚鵡模仿、長頸鹿滑到底都走這個）。
# 直接加進小豬聲勢的獎勵（青蛙、寄居蟹、碎樁、企鵝、設施）與終點站點數不乘，不要用這個
func _hit_pts(v: float) -> int:
	return roundi(v * ScoreScript.HIT_SCALE)


# 會累加的加成：換算後不是整數就寫「約」
func _hit_step(v: float) -> String:
	var real := v * ScoreScript.HIT_SCALE
	return (" +%d" if is_equal_approx(real, roundf(real)) else "約 +%d") % roundi(real)


# 卡片上的「+N」：終點站動物是進站點數（不乘），其他是撞一下實際拿到的聲勢
func _show_pts(d: Dictionary) -> int:
	return int(d["pts"]) if String(d.get("shape", "")) == "zone" else _hit_pts(float(d["pts"]))


# 效果摘要：把所有資料驅動的效果欄位翻成一句話，new part 不用寫程式
func _effect_summary(d: Dictionary) -> String:
	if bool(d.get("hazard", false)):
		return _hazard_summary(d)
	var parts: Array = []
	if float(d.get("pts", 0)) > 0.0:
		parts.append("+%d 聲勢" % _show_pts(d))
	if int(d.get("combo", 0)) > 0:
		parts.append("接力 +%d" % int(d["combo"]))
	if d.has("herd_min"):
		var hr := String(d.get("herd_region", d.get("region", "any")))
		parts.append("%s夥伴滿 %d 隻：接力 +%d" % [DB.REGIONS.get(hr, DB.REGIONS["any"])["name"], int(d["herd_min"]), int(d.get("herd_combo", 1))])
	var eff := String(d.get("eff", "score"))
	match eff:
		"mult":
			if d.has("relay_mul"):
				parts.append("×接力 %.2f" % float(d["relay_mul"]))
			else:
				parts.append("聲勢 ×%.2f" % float(d.get("mult_step", 1.18)))
		"boost":
			if d.has("relay_mul"):
				parts.append("經過：×接力 %.2f" % float(d["relay_mul"]))
			else:
				parts.append("經過：聲勢 ×%.2f" % float(d.get("mult_step", 1.10)))
		"split":
			parts.append("援軍 %d%%" % int(float(d.get("p", 0.6)) * 100.0))
		"kick":
			parts.append("彈射 %d" % int(d.get("kick", 0.0)))
		"portal":
			parts.append("傳送到另一隻（臨時洞口優先）")
		"leap":
			parts.append("把小豬往上拋")
		"catch":
			parts.append(_catch_summary(d))
		"echo":
			parts.append("模仿上一隻動物 ×%.1f" % float(d.get("p", 1.0)))
		"charge":
			if bool(d.get("seek", false)):
				parts.append("推向最近的動物 %d" % int(d.get("kick", 620.0)))
			elif float(d.get("cone", 0.0)) > 0.0:
				parts.append("正面撞上→朝面向衝 %d" % int(d.get("kick", 650.0)))
			else:
				parts.append("朝面向甩出 %d" % int(d.get("kick", 900.0)))
		"guide":
			parts.append("沿身體滑到底 +%d" % _hit_pts(float(d.get("guide_pts", 0.0))))
		"slide":
			parts.append("轉成滑行方向（太慢會加速）")
			if bool(d.get("ice", false)):
				parts.append("每點接力 +5 聲勢")   # ball_mgr._penguin_relay_pts
		"roar":
			parts.append("吼叫：場上每隻小豬接力 +%d" % int(d.get("roar", 2)))
			parts.append("其他實體動物嚇到亂跑，有小豬進站或這一投結束時回原位")
		"flock":
			parts.append("每多一隻同種%s 聲勢（最多 8 隻）" % _hit_step(float(d.get("flock_step", 2.0))))
		"thorn":
			parts.append("帶刺 %d 次・撞碎鐵樁或設施 +%d" % [int(d.get("thorn_n", 3)), int(d.get("thorn_bonus", 30.0))])
		"grow":
			# 上限用整體實際值算：滿級那一撞 - 沒成長的那一撞
			var base := float(d["pts"])
			parts.append("本關每被撞%s 聲勢（最多約 +%d）" % [_hit_step(float(d.get("grow_step", 2.0))), _hit_pts(base * BallScript.GROW_MAX_MUL) - _hit_pts(base)])
		"swing":
			parts.append("擺動掃球")
		"wheel":
			parts.append("旋轉切線")
		"rotor":
			parts.append("旋轉甩出")
		"accel":
			parts.append("加速 +往下推")
		"decel":
			# 減速帶 ×0.62（ball_mgr 的 decel）；會掛黏液的再乘一次 ×0.62（states.add）
			var keep := STATES.SLIME_SLOW * (STATES.SLIME_SLOW if String(d.get("gives", "")) == "slime" else 1.0)
			parts.append("速度約 ×%.2f" % keep)
		"magnet":
			parts.append("引力場")
		"focus":
			parts.append("重疊動物聲勢 ×%.1f・效果再發動一次" % float(d.get("p", 1.8)))
		"pocket":
			parts.append("%s聲勢 ×%.1f" % [_pocket_when(d), float(d.get("pocket_mult", 1.0))])
		"pocket_copy":
			parts.append("%s生出一隻援軍" % _pocket_when(d))
		"pocket_chain":
			parts.append("%s聲勢 ×%.1f・接力 +6" % [_pocket_when(d), float(d.get("pocket_mult", 1.5))])
		"croc":
			parts.append("陸：咬住翻滾甩 %d" % int(d.get("throw", 850.0)))
			parts.append("海：斜坡加速 ×%.2f、往上偏 %d°" % [float(d.get("ramp_mul", 1.35)), int(absf(float(d.get("ramp_deg", 15.0))))])
		"hop":
			parts.append("被撞再 +%d 聲勢・朝面向跳 %d 格（每關 %d 次）" % [int(d.get("hop_pts", 15.0)), int(d.get("hop_cells", 2)), int(d.get("hop_max", 3))])
		"shell":
			parts.append("每關一次：吃掉 %d 格內最近的園方設施 +%d 聲勢（沒設施 +%d）" % [int(d.get("shell_r", 3.0)), int(d.get("shell_pts", 20.0)), int(d.get("shell_bare", 10.0))])
		"dive":
			parts.append("空：俯衝 %d、接力再 +%d" % [int(d.get("dive", 900.0)), int(d.get("dive_combo", 2))])
			parts.append("海：撞到直接往上射 %d" % int(d.get("launch", 850.0)))
		"coin":
			parts.append("+%d 代幣（海區 +%d，每隻小豬對每隻水獺一次，每關上限 %d）" % [int(d.get("coin_hit", 2)), int(d.get("coin_sea", 3)), int(d.get("coin_cap", 12))])
		"carry":
			parts.append(_catch_summary(d))
		_:
			if float(d.get("bounce", 0.0)) > 0.0:
				# 顯示實際彈回高度（board.bounce_height），不是資料裡的 bounce
				parts.append("彈回 %d%%" % roundi(BoardScript.bounce_height(float(d["bounce"])) * 100.0))
	# 啄（peck）：不分效果種類，有這個欄位就會啄（ball_mgr._peck）
	if int(d.get("peck", 0)) > 0:
		parts.append("啄鐵樁或設施 %d 點，沒得啄就讓附近動物再發動一次" % int(d["peck"]))
	# 掛在小豬身上的狀態（gives 可以是一個或一串）
	if d.has("gives"):
		var gv: Variant = d["gives"]
		var kinds := PackedStringArray()
		for k in (gv if gv is Array else [gv]):
			kinds.append(String(STATES.NAME.get(String(k), k)))
		parts.append("狀態：%s" % "、".join(kinds))
	# 派遣點耗費（v4.53）：卡片的 dp 欄位；場地物件不是卡片，不顯示
	if not bool(d.get("wild", false)) and d.has("dp"):
		parts.insert(0, "派遣 %d 點" % int(d["dp"]))
	return "・".join(parts) if parts.size() > 0 else "無效果"


# 終點站動物的效果什麼時候生效：有 reentry 的前幾次進站會吐回去，之後才收下
func _pocket_when(d: Dictionary) -> String:
	var n := int(d.get("reentry", 0))
	return "進站：" if n <= 0 else "第 %d 次進站才收下（之前會吐回）：" % (n + 1)


# 園方設施的摘要（v4.59）：減益＋耐久＋拆除獎勵
func _hazard_summary(d: Dictionary) -> String:
	var parts: Array = []
	match String(d.get("eff", "")):
		"drain":
			parts.append("撞到：聲勢 -%d・接力 -%d" % [int(d.get("drain_pts", 30.0)), int(d.get("drain_combo", 2))])
		"damp":
			parts.append("撞到：速度 ×%.2f・幾乎不彈" % float(d.get("damp_mul", 0.45)))
		"watch":
			parts.append("進入範圍：聲勢 ×%.2f（最低 ×0.5）" % float(d.get("watch_mul", 0.85)))
		"glue":
			parts.append("穿過：速度 ×%.1f・接力 ×%.1f" % [float(d.get("glue_mul", 0.5)), float(d.get("glue_combo_mul", 0.5))])
		"fan":
			parts.append("穿過：往上吹 %.1f 秒" % float(d.get("fan_t", 0.6)))
		"seal":
			parts.append("落在這格＝0 聲勢・終點站動物蓋上去可恢復")
	if d.has("hp"):
		parts.append("耐久 %d・拆掉 +%d 聲勢 +%d 代幣" % [int(d["hp"]), int(d.get("break_pts", 0.0)), int(d.get("break_coins", 0))])
	elif String(d.get("eff", "")) != "seal":
		parts.append("拆不掉")
	if String(d.get("eff", "")) != "seal":
		parts.append("每次撞到都觸發" if bool(d.get("every_hit", false)) else "每隻小豬一次")
	return "・".join(parts)


# 接住再丟的摘要：停留秒數＋丟的方向＋速度
func _catch_summary(d: Dictionary) -> String:
	var aim := ""
	match String(d.get("aim", "up")):
		"up":
			aim = "往上丟"
		"side":
			aim = "橫丟向最近的終點站動物或河馬"   # ball_mgr.crab_aim；都沒有才隨機左右
		"nearest":
			var rg := String(d.get("aim_region", d.get("region", "land")))
			aim = "丟向最近的%s夥伴" % DB.REGIONS.get(rg, DB.REGIONS["any"])["name"]
		"auto":
			aim = "空往上／陸左右／海往下丟"
		"random":
			aim = "亂丟"
		_:
			aim = "朝面向丟"
	var s := "%s %.2f 秒→%s %d" % ["載著" if String(d.get("eff", "")) == "carry" else "接住", float(d.get("hold", 0.25)), aim, int(d.get("throw", 650.0))]
	if int(d.get("throw_combo", 0)) > 0:
		s += "・丟出接力 +%d" % int(d["throw_combo"])
	return s


func _count_lines(font: Font, text: String, width: float, size: int) -> int:
	var n := 1
	var line := ""
	for ch in text:
		if ch == "\n":   # 明確換段
			n += 1
			line = ""
			continue
		var probe := line + ch
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			n += 1
			line = ch
		else:
			line = probe
	return n


func _shape_name(shape: String, d: Dictionary) -> String:
	match shape:
		"circle":
			return "圓形"
		"rect":
			return "長條"
		"badge":
			return "圓盤"
		"rotor":
			if d.has("swing_amp"):
				return "擺動桿"
			if int(d.get("blades", 1)) > 1:
				return "轉盤"
			return "旋轉桿"
		"field":
			return "場"
		"zone":
			return "終點站"
		"poly":
			var src: Array = d.get("poly", PG.POLY_ISO)
			if src.size() == 3:
				var e0: Vector2 = ((src[1] as Vector2) - (src[0] as Vector2)).normalized()
				var e1: Vector2 = ((src[2] as Vector2) - (src[1] as Vector2)).normalized()
				var e2: Vector2 = ((src[0] as Vector2) - (src[2] as Vector2)).normalized()
				if absf(e0.dot(e1)) < 0.25 or absf(e1.dot(e2)) < 0.25 or absf(e2.dot(e0)) < 0.25:
					return "直角三角形"
				return "等腰三角形"
			return "多邊形"
		"arc":
			return "圓弧板"
		"seal":
			return "封條"
	return "夥伴"


func _draw_ghost(ci: CanvasItem, font: Font) -> void:
	if drag_idx < 0 and move_idx < 0:
		# 剛放失敗：動物已經回去了，標記與原因再留一下
		if block_hint_t > 0.0 and state == "build":
			_draw_block_marks(ci, block_hint["check"], block_hint["rect"])
			_draw_block_tag(ci, font, block_hint["rect"], String(block_hint["text"]))
		return
	var id := ""
	var rot := 0
	if drag_idx >= 0:
		id = String(hand[drag_idx]["id"])
		rot = drag_rot
	else:
		id = String(board.parts[move_idx]["id"])
		rot = move_rot
	var d: Dictionary = DB.def(id)
	var fp: Vector2i = board.foot(id, rot)
	var why := _drag_block_text()
	var r := Rect2(G.FX0 + float(drag_cell.x) * G.CELL, G.FY0 + float(drag_cell.y) * G.CELL,
		float(fp.x) * G.CELL, float(fp.y) * G.CELL)
	# 這隻動物能放的區域：區域色粗虛線框（放錯區時更醒目）；多區域動物每區都畫一條
	for rg in DB.regions_of(id):
		var rs := String(rg)
		if rs == "any":
			continue
		var rr: Vector2i = DB.region_rows_of(rs)
		var band := Rect2(G.FX0 + 3.0, G.FY0 + float(rr.x) * G.CELL + 3.0,
			G.FX1 - G.FX0 - 6.0, float(rr.y - rr.x) * G.CELL - 6.0)
		var rc: Color = DB.region_info(rs)["color"]
		ci.draw_rect(band, Color(rc.r, rc.g, rc.b, 0.10), true)
		_dash_rect(ci, band, Color(rc.r, rc.g, rc.b, 0.95 if drag_region_ok else 1.0),
			3.0 if drag_region_ok else 5.0)
		var tag := "%s區・%s" % [String(DB.region_info(rs)["short"]), String(DB.region_info(rs)["name"])]
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
		var tr := Rect2(band.end.x - tw - 6.0, band.position.y + 6.0, tw, 19.0)
		ci.draw_rect(tr, rc, true)
		ci.draw_rect(tr, COMIC.INK, false, 2.0)
		ci.draw_string(font, Vector2(tr.position.x + 7.0, tr.position.y + 14.0), tag,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COMIC.INK)
	var c := Color(0.20, 0.85, 0.62, 0.26) if drag_valid else Color(1.0, 0.32, 0.30, 0.26)
	if drag_quiet:
		c = Color(1, 1, 1, 0.16)
	# v4.77：斜擺時只把「實際輪廓蓋到的格子」塗色，跟佔格規則一致
	var mask := PG.cell_mask(d, rot)
	if mask.is_empty():
		ci.draw_rect(r, c, true)
		ci.draw_rect(r, COMIC.INK, false, 4.0)
		ci.draw_rect(r.grow(-4.0), Color(1.0, 0.98, 0.90, 0.55) if drag_valid else Color(1.0, 0.85, 0.80, 0.5), false, 2.0)
	else:
		for o in mask:
			var cr := Rect2(G.FX0 + float(drag_cell.x + int((o as Vector2i).x)) * G.CELL,
				G.FY0 + float(drag_cell.y + int((o as Vector2i).y)) * G.CELL, G.CELL, G.CELL)
			ci.draw_rect(cr, c, true)
			ci.draw_rect(cr, Color(0.09, 0.08, 0.17, 0.35), false, 1.0)
		ci.draw_rect(r, COMIC.INK, false, 2.0)
	# 貼圖型動物（大象、麻雀）：抓在手上時直接畫半透明的自己，看得出象鼻／身體朝哪
	# v4.86：這段原本縮在「有格子遮罩」的分支裡，1×1 的零件（遮罩為空）就畫不出來，改到分支外
	if ART.sprite_kind(d) != "":
		ci.draw_set_transform(board.center_at(id, drag_cell.x, drag_cell.y, rot), deg_to_rad(float(rot)), Vector2.ONE)
		ART.sprite(ci, ART.sprite_kind(d), "idle",
			ART.sprite_width(ART.sprite_kind(d), float(board.foot(id, 0).x) * G.CELL), 0.55)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var dc: Color = d["color"]
	var ctr: Vector2 = board.center_at(id, drag_cell.x, drag_cell.y, rot)
	var short := float(mini(int(d["w"]), int(d["h"]))) * G.CELL   # 不隨外框變動的短邊
	var fp0: Vector2i = board.foot(id, 0)
	var h0 := Vector2(float(fp0.x), float(fp0.y)) * G.CELL * 0.5 - Vector2(3.0, 3.0)
	var ang := deg_to_rad(float(rot))
	if ART.sprite_kind(d) != "":
		pass  # 貼圖型動物上面已經畫過半透明的自己，不再畫幾何外框
	else:
		match String(d["shape"]):
				"rect":
					var bar_r: float = clampf(float(d.get("bar_r", 11.0)), 4.0, 19.5)
					var bar_h: float = maxf(float(int(d.get("w", 1))), float(int(d.get("h", 1))) * 1.0) * G.CELL * 0.5 - bar_r
					var bdir := Vector2(cos(ang), sin(ang))
					ci.draw_line(ctr - bdir * bar_h, ctr + bdir * bar_h,
						Color(dc.r * 0.4, dc.g * 0.4, dc.b * 0.45, 0.95), 18.0)
					ci.draw_line(ctr - bdir * bar_h, ctr + bdir * bar_h, dc, 14.0)
					ci.draw_circle(ctr - bdir * bar_h, 9.0, dc.darkened(0.3))
					ci.draw_circle(ctr + bdir * bar_h, 9.0, dc.darkened(0.3))
				"badge":
					var brad := minf(r.size.x, r.size.y) * 0.42
					ci.draw_circle(ctr, brad, Color(dc.r, dc.g, dc.b, 0.55))
					ci.draw_arc(ctr, brad, 0.0, TAU, 28, Color(dc.lightened(0.35), 0.95), 2.0)
					ci.draw_circle(ctr, brad * 0.35, Color(1, 1, 1, 0.35))
				"rotor":
					for k in 4:
						var a := ang + float(k) * PI * 0.5
						ci.draw_line(ctr, ctr + Vector2(cos(a), sin(a)) * short * 0.6, dc, 4.0)
				"poly", "arc":
					var tp := PackedVector2Array()
					if String(d["shape"]) == "arc":
						tp = PG.arc_points(d, ctr, rot, 12)["loop"]
					else:
						tp = PG.poly_points(d, ctr, rot)
					ci.draw_colored_polygon(tp, Color(dc.r * 0.6, dc.g * 0.6, dc.b * 0.7, 0.40))
					for i in tp.size():
						ci.draw_line(tp[i], tp[(i + 1) % tp.size()], Color(dc.lightened(0.45), 0.95), 2.0)
				"field", "zone":
					var inner := r.grow(-4.0)
					ci.draw_rect(inner, Color(dc.r, dc.g, dc.b, 0.16), true)
					ci.draw_rect(inner, Color(dc.lightened(0.3), 0.8), false, 2.0)
				_:
					var peg_r := minf(float(d.get("r", 11.5)), minf(r.size.x, r.size.y) * 0.5 - 2.0)
					ci.draw_circle(ctr, peg_r, Color(dc.r, dc.g, dc.b, 0.72))
					ci.draw_arc(ctr, peg_r, 0.0, TAU, 18, Color(1, 1, 1, 0.4), 1.2)
	# 方向箭頭：旋轉零件時一眼看出朝哪個方向（對稱零件也看得出來）
	var dirv := Vector2(cos(ang - PI * 0.5), sin(ang - PI * 0.5))
	var ar := short * 0.5 - 6.0
	var perp := Vector2(-dirv.y, dirv.x)
	var atip := ctr + dirv * ar
	# 黃底墨框：紅色留給「放不下」，方向箭頭不會被看成警告
	COMIC.poly(ci, PackedVector2Array([atip, atip - dirv * 12.0 + perp * 7.0,
		atip - dirv * 12.0 - perp * 7.0]), COMIC.YEL, 2.0)
	# 名稱小標：奶油底黑字
	var gl := "%s %d°" % [String(d["name"]), rot]
	var gw := font.get_string_size(gl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	var gr := Rect2(clampf(r.position.x, HUD_LEFT, BLOCK_AREA.end.x - gw), r.position.y - 19.0, gw, 17.0)
	if gr.position.y < BLOCK_AREA.position.y:
		gr.position.y = r.end.y + 2.0   # 貼著盤面頂端：改放下面，不碰魔王橫幅
	ci.draw_rect(gr, COMIC.CREAM, true)
	ci.draw_rect(gr, COMIC.INK, false, 2.0)
	ci.draw_string(font, Vector2(gr.position.x + 6.0, gr.position.y + 12.0), gl,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COMIC.INK)
	if String(d["shape"]) == "zone":
		ci.draw_rect(Rect2(r.position.x, G.LAND_Y, r.size.x, G.LAND_H), Color(c.r, c.g, c.b, 0.40), true)
		ci.draw_rect(Rect2(r.position.x, G.LAND_Y, r.size.x, G.LAND_H), COMIC.INK, false, 2.5)
	# 放不下：畫在動物本體之上，才不會被蓋住
	if why != "":
		_draw_block_marks(ci, drag_check, r)
		_draw_block_tag(ci, font, r, why)


# 放不下的標記可以畫的範圍：上不碰頂部介面、右不碰發射軌道、下不碰終點站
const BLOCK_AREA := Rect2(26, 216, 606, 868)


# 放不下的標記：擋路物件描黃框、真正卡住的格子蓋紅底＋白叉、超出盤面時把那一側的盤面邊描紅
func _draw_block_marks(ci: CanvasItem, chk: Dictionary, r: Rect2) -> void:
	var bad: Array = []
	for q in chk.get("cells", []):
		var cr := Rect2(Vector2(G.FX0, G.FY0) + Vector2(q) * G.CELL, Vector2(G.CELL, G.CELL)).intersection(BLOCK_AREA)
		if cr.size.x < 2.0 or cr.size.y < 2.0:
			continue
		# 半透明：底下的動物與擋路物件還看得出來
		ci.draw_rect(cr, Color(0.91, 0.16, 0.23, 0.55), true)
		ci.draw_rect(cr, C_INK, false, 2.0)
		if minf(cr.size.x, cr.size.y) >= 14.0:
			bad.append(cr)
	for i in chk.get("blockers", []):
		if int(i) >= board.parts.size() or not board.alive(board.parts[int(i)]):
			continue
		var set_of := {}
		for q in board.cells_of(board.parts[int(i)]):
			set_of[q] = true
		for pass_i in 2:
			for q in set_of:
				var o := Vector2(G.FX0, G.FY0) + Vector2(q) * G.CELL
				for e in [[Vector2i(0, -1), Vector2(0, 0), Vector2(1, 0)], [Vector2i(0, 1), Vector2(0, 1), Vector2(1, 1)],
						[Vector2i(-1, 0), Vector2(0, 0), Vector2(0, 1)], [Vector2i(1, 0), Vector2(1, 0), Vector2(1, 1)]]:
					if set_of.has((q as Vector2i) + (e[0] as Vector2i)):
						continue
					var a: Vector2 = o + (e[1] as Vector2) * G.CELL
					var b: Vector2 = o + (e[2] as Vector2) * G.CELL
					var ext := (b - a).normalized() * (3.5 if pass_i == 0 else 2.0)
					ci.draw_line(a - ext, b + ext, C_INK if pass_i == 0 else COMIC.YEL, 7.5 if pass_i == 0 else 4.0)
	for cr in bad:
		var x: Rect2 = (cr as Rect2).grow(-5.0)
		for w in [5.5, 2.8]:
			var col := C_INK if w > 5.0 else COMIC.CREAM
			ci.draw_line(x.position, x.end, col, w)
			ci.draw_line(Vector2(x.end.x, x.position.y), Vector2(x.position.x, x.end.y), col, w)
	if String(chk.get("reason", "")) == "bounds":
		var f := Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.FY0)
		var y0 := clampf(r.position.y - 20.0, f.position.y, f.end.y - 60.0)
		var y1 := clampf(r.end.y + 20.0, f.position.y + 60.0, f.end.y)
		var x0 := clampf(r.position.x - 20.0, f.position.x, f.end.x - 60.0)
		var x1 := clampf(r.end.x + 20.0, f.position.x + 60.0, f.end.x)
		if r.position.x < f.position.x - 1.0:
			_block_edge(ci, Vector2(f.position.x, y0), Vector2(f.position.x, y1))
		if r.end.x > f.end.x + 1.0:
			_block_edge(ci, Vector2(f.end.x, y0), Vector2(f.end.x, y1))
		if r.position.y < f.position.y - 1.0:
			_block_edge(ci, Vector2(x0, f.position.y), Vector2(x1, f.position.y))
		if r.end.y > f.end.y + 1.0:
			_block_edge(ci, Vector2(x0, f.end.y), Vector2(x1, f.end.y))


func _block_edge(ci: CanvasItem, a: Vector2, b: Vector2) -> void:
	ci.draw_line(a, b, C_INK, 11.0)
	ci.draw_line(a, b, COMIC.CREAM, 7.0)
	ci.draw_dashed_line(a, b, C_BOSS_RED, 7.0, 9.0)


# 原因小牌的位置：優先放在動物上方（手指與手掌擋不到）；上面沒空間就改到左右，
# 永遠留在盤面範圍裡，不碰頂部介面、訊息膠囊、發射軌道、待命小豬與手牌
func _block_tag_rect(font: Font, r: Rect2, text: String) -> Rect2:
	var size := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 48.0, 34.0)
	var top := 252.0 if boss else 194.0   # 訊息膠囊下緣
	var lo_x := BLOCK_AREA.position.x + 3.0
	var hi_x := BLOCK_AREA.end.x - size.x - 3.0
	var x := clampf(r.get_center().x - size.x * 0.5, lo_x, hi_x)
	# 動物上方再留 26 px（名稱小標＋間隔），而且離指尖至少 50 px
	var y := minf(r.position.y - 26.0, r.get_center().y - 50.0) - size.y
	if y < top:
		y = maxf(top, r.position.y)
		var half := maxf(r.size.x * 0.5, 40.0) + 16.0
		if r.get_center().x + half + size.x <= BLOCK_AREA.end.x - 3.0:
			x = maxf(lo_x, r.get_center().x + half)
		else:
			x = minf(hi_x, r.get_center().x - half - size.x)
			if x < lo_x:
				# 兩邊都塞不下（字很長）：放到下方，離指尖遠一點
				x = clampf(r.get_center().x - size.x * 0.5, lo_x, hi_x)
				y = maxf(r.end.y, r.get_center().y + 60.0) + 20.0
	return Rect2(Vector2(x, clampf(y, top, 958.0 - size.y)), size)


# 原因小牌：紅底白字＋禁止圖示，不用只靠顏色分辨
func _draw_block_tag(ci: CanvasItem, font: Font, r: Rect2, text: String) -> void:
	var t := _block_tag_rect(font, r, text)
	COMIC.rrect(ci, Rect2(t.position + Vector2(0, 5), t.size), 12.0, Color(0.03, 0.02, 0.06, 0.6))
	COMIC.rrect(ci, t, 12.0, C_BOSS_RED)
	COMIC.rrect_outline(ci, t, 12.0, C_INK, 4.0)
	var ic := Vector2(t.position.x + 20.0, t.get_center().y)
	ci.draw_circle(ic, 11.0, COMIC.CREAM)
	ci.draw_arc(ic, 8.0, 0.0, TAU, 24, C_INK, 3.0)
	ci.draw_line(ic + Vector2(-5.5, -5.5), ic + Vector2(5.5, 5.5), C_INK, 3.0)
	ci.draw_string(font, Vector2(t.position.x + 37.0, t.position.y + 23.5), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)


# 虛線矩形（拖曳時的可放區域框）
func _dash_rect(ci: CanvasItem, r: Rect2, col: Color, wd: float) -> void:
	var seg := 12.0
	var gap := 8.0
	var x := r.position.x
	while x < r.end.x:
		var x2 := minf(x + seg, r.end.x)
		ci.draw_line(Vector2(x, r.position.y), Vector2(x2, r.position.y), col, wd)
		ci.draw_line(Vector2(x, r.end.y), Vector2(x2, r.end.y), col, wd)
		x += seg + gap
	var y := r.position.y
	while y < r.end.y:
		var y2 := minf(y + seg, r.end.y)
		ci.draw_line(Vector2(r.position.x, y), Vector2(r.position.x, y2), col, wd)
		ci.draw_line(Vector2(r.end.x, y), Vector2(r.end.x, y2), col, wd)
		y += seg + gap


# 整投算式條要顯示的數字（接力 × 聲勢（× 管理費）＝ 這投分數）。資料來自 ball_mgr.shot_state()，分數走 _live_shot()。
# 聲勢平常有小數，直接取整會讓「32 × 1234」跟分數對不上，所以只在需要時多寫幾位小數，保證照著乘就等於分數
func _shot_eq() -> Dictionary:
	var st: Dictionary = balls.shot_state()
	st["score"] = _live_shot()
	st["relay_mul"] = score.relay_mul
	st["hype_s"] = _eq_hype(float(st["hype"]), int(st["relay"]), score_tax, float(st["score"]))
	return st


static func _eq_hype(hype: float, relay: int, tax: float, total: float) -> String:
	for fmt in ["%.0f", "%.1f", "%.2f", "%.3f", "%.4f"]:
		var s: String = fmt % hype
		if roundf(s.to_float() * float(relay) * tax) == total:   # 不用 is_equal_approx：數字大時會放過差十幾分
			return s
	# 管理費會取整兩次，極少數差 1：改由分數回推
	return "%.4f" % (total / (float(relay) * tax))


# 字太寬就縮小，最小到 lo
func _fit_fs(font: Font, s: String, w: float, fs: int, lo: int = 8) -> int:
	while fs > lo and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs -= 1
	return fs


# 小豬運行中與結算時的算式條：固定在畫面最底下（鏡頭放大時也是），
# 鏡頭跟著第一隻小豬，牠永遠在這條上面；魔王橫幅、發射軌道出口也都在別處
func _draw_shot_bar(ci: CanvasItem, font: Font) -> void:
	if state != "flying" and state != "settle":
		return
	var eq := _shot_eq()
	var settling := state == "settle"
	var u := 1.0 / maxf(cam_zoom, 0.01)
	ci.draw_set_transform(cam_focus - Vector2(G.VIEW_W, G.VIEW_H) * 0.5 * u, 0.0, Vector2(u, u))
	COMIC.rrect(ci, Rect2(SHOT_BAR.position + Vector2(0, 6), SHOT_BAR.size), 18.0, Color(0.03, 0.02, 0.06, 0.60))
	COMIC.rrect(ci, SHOT_BAR, 18.0, C_WHITE)
	COMIC.rrect_outline(ci, SHOT_BAR, 18.0, C_INK, 5.0)
	var taxed := score_tax < 0.999
	var ws: Array = [118.0, 158.0, 88.0, 178.0] if taxed else [130.0, 200.0, 230.0]
	var gap := 26.0 if taxed else 30.0
	var cells: Array = []
	var x := SHOT_BAR.position.x + 10.0
	for w in ws:
		cells.append(Rect2(x, SHOT_BAR.position.y + 9.0, w, SHOT_BAR.size.y - 18.0))
		x += float(w) + gap
	for i in cells.size() - 1:
		COMIC.ctext(ci, font, (cells[i] as Rect2).end.x + gap * 0.5, SHOT_BAR.position.y + 59.0,
			"＝" if i == cells.size() - 2 else "×", 22, C_INK, 0.0)
	# 接力：數字變了就彈一下
	var relay := int(eq["relay"])
	var combo := int(eq["combo"])
	var now := Time.get_ticks_msec()
	if relay != eq_relay:
		eq_relay = relay
		eq_relay_ms = now
	var pop := 1.0 + 0.22 * clampf(1.0 - float(now - eq_relay_ms) / 160.0, 0.0, 1.0)
	var rcol: Color = COMIC.RED if relay >= 30 else (COMIC.ORANGE if relay >= 20 else Color("#ffe066"))
	var rmul := float(eq.get("relay_mul", 1.0))
	var rsub := "整投共用" if combo >= 1 else "還沒接到，算 1"
	if rmul > 1.001:
		rsub = "＋%d × ×%.2f" % [combo, rmul]
	_shot_cell(ci, font, cells[0], rcol, COMIC.CREAM if relay >= 30 else C_INK, "接力", str(relay), rsub, 32, pop)
	# 聲勢：已進站＋場上小豬
	var hsub := ""
	var live: int = balls.alive_count()
	if settling:
		hsub = "進站合計" if float(eq["hype"]) > 0.0 else "沒進站，沒聲勢"
	elif float(eq["banked"]) > 0.0:
		hsub = "已進站 %d・場上 %d 隻" % [roundi(float(eq["banked"])), live]
	else:
		hsub = "場上 %d 隻・進站才算" % live
	_shot_cell(ci, font, cells[1], COMIC.PAPER, C_INK, "聲勢", String(eq["hype_s"]), hsub, 30)
	if taxed:
		_shot_cell(ci, font, cells[2], C_BOSS_RED, COMIC.CREAM, "管理費", "×%.2f" % score_tax, "園方抽成", 22)
	# 分數：結算時從聲勢往上跑到乘完的數字，再蓋章彈一下
	var got := float(eq["score"])
	var shown := got
	var tpop := 1.0
	if settling:
		var k := clampf((state_t - 0.10) / 0.35, 0.0, 1.0)
		shown = lerpf(minf(float(eq["hype"]), got), got, k * k)
		tpop = 1.0 + 0.25 * clampf(1.0 - (state_t - 0.45) / 0.18, 0.0, 1.0) if k >= 1.0 else 1.0
	var enough := level_score + got >= target
	var tsub := "暫計・還沒乘終點站"
	if settling:
		tsub = "乘上接力…" if state_t < 0.45 else ("突破！" if enough else "加進本關累計")
		if got <= 0.0:
			tsub = "沒有分數"
	elif enough:
		tsub = "照這樣就能突破！"
	_shot_cell(ci, font, cells.back(), COMIC.YEL if enough else Color("#fff0c2"), C_INK, "這投分數", "%d" % int(shown), tsub, 36, tpop)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 算式條的一格：標籤／大數字（小數縮小）／補充小字
func _shot_cell(ci: CanvasItem, font: Font, r: Rect2, fill: Color, ink: Color, label: String, num: String,
		sub: String, fs: int, pop: float = 1.0) -> void:
	COMIC.rrect(ci, r, 11.0, fill)
	COMIC.rrect_outline(ci, r, 11.0, C_INK, 3.0)
	var cx := r.get_center().x
	COMIC.ctext(ci, font, cx, r.position.y + 17.0, label, 13, ink, 0.0)
	var dot := num.find(".") if not num.begins_with("×") else -1
	var a := num if dot < 0 else num.substr(0, dot)
	var b := "" if dot < 0 else num.substr(dot)
	fs = _fit_fs(font, a, r.size.x - 14.0 - (float(b.length()) * 9.0), fs, 14)
	fs = int(round(float(fs) * pop))
	var fb := maxi(11, int(float(fs) * 0.5))
	var wa := font.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var wb := font.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, fb).x if b != "" else 0.0
	var x := cx - (wa + wb) * 0.5
	COMIC.text(ci, font, Vector2(x, r.position.y + 51.0), a, fs, ink, 0.0)
	if b != "":
		COMIC.text(ci, font, Vector2(x + wa, r.position.y + 51.0), b, fb, ink, 0.0)
	COMIC.ctext(ci, font, cx, r.position.y + 72.0, sub, _fit_fs(font, sub, r.size.x - 10.0, 12), ink, 0.0)


func _draw_floaters(ci: CanvasItem, font: Font) -> void:
	for q in floaters:
		var k := 1.0 - float(q["t"]) / float(q["life"])
		var c: Color = q["c"]
		var size := int(q["s"])
		var pp: Vector2 = q["p"]
		var pop := 1.0 + 0.5 * clampf((k - 0.82) / 0.18, 0.0, 1.0)
		COMIC.ctext(ci, font, pp.x, pp.y, String(q["text"]), int(float(size) * pop),
			Color(c.r, c.g, c.b, clampf(k * 1.6, 0.0, 1.0)), 2.5)


func _draw_sfx(ci: CanvasItem, font: Font) -> void:
	for q in sfx_words:
		var k := 1.0 - float(q["t"]) / float(q["life"])
		if k <= 0.0:
			continue
		var c: Color = q["c"]
		var pp: Vector2 = q["p"]
		var size := int(q["s"])
		var pop := 1.0 + 0.55 * clampf((k - 0.72) / 0.28, 0.0, 1.0)
		COMIC.sfx(ci, font, pp, String(q["w"]), int(float(size) * pop), c,
			float(q["r"]) * (0.9 + 0.1 * k))


# 魔王關進場警報：紅色橫幅＋大字，1.6 秒後淡出
# 關卡開場卡（v4.43，取代 v4.35 的魔王關進場警報）：第 N 幕・園區名稱＋開場一句
# 魔王關改成紅色警報＋反派台詞。卡片進場時從中線展開、離場時壓扁收起；點一下或按鍵就提早收起
func _draw_intro_card(ci: CanvasItem, font: Font) -> void:
	if intro_t <= 0.0 or deck == null or not (state == "build" or state == "aim"):
		return
	var info := story_level(level)
	var shown := intro_len - intro_t
	var sy := clampf(shown / 0.16, 0.0, 1.0) * clampf(intro_t / INTRO_FADE, 0.0, 1.0)
	if sy <= 0.01:
		return
	var a := clampf(intro_t / INTRO_FADE, 0.0, 1.0)
	var cy := 470.0
	var head := "%s・第 %d／%d 關" % [String(info["act"]), level, LEVELS]
	if boss:
		# 紅霧壓暗盤面（沿用魔王關的紅色場地）
		ci.draw_rect(Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.FY0),
			Color(0.55, 0.02, 0.06, 0.30 * a), true)
		ci.draw_set_transform(Vector2(0, cy), 0.0, Vector2(1.0, sy))
		var band := Rect2(0, -128.0, G.VIEW_W, 256.0)
		ci.draw_rect(Rect2(band.position + Vector2(0, 8), band.size), Color(0.02, 0.0, 0.02, 0.55), true)
		ci.draw_rect(band, Color(0.20, 0.02, 0.06, 0.96), true)
		ci.draw_line(Vector2(0, band.position.y), Vector2(G.VIEW_W, band.position.y), C_BOSS_RED, 6.0)
		ci.draw_line(Vector2(0, band.end.y), Vector2(G.VIEW_W, band.end.y), C_BOSS_RED, 6.0)
		var pop := 1.0 + 0.10 * sin(clampf(shown * 5.0, 0.0, PI))
		COMIC.ctext(ci, font, G.VIEW_W * 0.5, -72.0, "！ 園 方 反 撲 ！", int(40 * pop), COMIC.CREAM, 5.0)
		COMIC.ctext(ci, font, G.VIEW_W * 0.5, -40.0, "%s　%s" % [head, String(info["area"])], 15,
			Color(1, 0.80, 0.62), 2.0)
		# 反派對話框：奶油底＋粗框＋尾巴（園方不畫人，只有台詞）
		var bub := Rect2(70, -22.0, 580, 92.0)
		COMIC.rrect(ci, Rect2(bub.position + Vector2(0, 6), bub.size), 18.0, Color(0.02, 0.0, 0.02, 0.6))
		COMIC.rrect(ci, bub, 18.0, COMIC.CREAM)
		COMIC.rrect_outline(ci, bub, 18.0, C_INK, 4.5)
		COMIC.tail(ci, Vector2(bub.position.x + 60.0, bub.end.y - 2.0), 14.0, Vector2(0, 1), COMIC.CREAM)
		var who := Rect2(bub.position.x + 16.0, bub.position.y - 14.0, 0, 28)
		who.size.x = font.get_string_size(String(info["who"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 28.0
		COMIC.rrect(ci, who, 12.0, C_BOSS_RED)
		COMIC.rrect_outline(ci, who, 12.0, C_INK, 3.0)
		COMIC.ctext(ci, font, who.get_center().x, who.position.y + 20.0, String(info["who"]), 15, COMIC.CREAM, 0.0)
		COMIC.ctext(ci, font, bub.get_center().x, bub.position.y + 58.0, String(info["line"]), 24, C_INK, 0.0)
		COMIC.ctext(ci, font, G.VIEW_W * 0.5, 106.0, "突破線 %d　園方手段 %d 項" % [int(target), boss_mods.size()],
			15, COMIC.YEL, 2.0)
		_intro_hazard_line(ci, font, 160.0)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	ci.draw_set_transform(Vector2(0, cy), 0.0, Vector2(1.0, sy))
	var card := Rect2(60, -92.0, 600, 184.0)
	COMIC.rrect(ci, Rect2(card.position + Vector2(0, 9), card.size), 24.0, Color(0.03, 0.02, 0.06, 0.6))
	COMIC.rrect(ci, card, 24.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, card, 24.0, C_INK, 5.5)
	# 幕次膠囊（洋紅底）
	var tw := font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 36.0
	var tag := Rect2(G.VIEW_W * 0.5 - tw * 0.5, card.position.y - 16.0, tw, 32.0)
	COMIC.rrect(ci, tag, 16.0, C_MAGENTA)
	COMIC.rrect_outline(ci, tag, 16.0, C_INK, 3.5)
	COMIC.ctext(ci, font, tag.get_center().x, tag.position.y + 22.0, head, 14, COMIC.CREAM, 0.0)
	COMIC.ctext(ci, font, G.VIEW_W * 0.5, card.position.y + 82.0, String(info["area"]), 44, COMIC.YEL, 4.5)
	COMIC.ctext(ci, font, G.VIEW_W * 0.5, card.position.y + 128.0, String(info["line"]), 19, C_INK, 0.0)
	COMIC.ctext(ci, font, G.VIEW_W * 0.5, card.position.y + 162.0,
		"突破線 %d%s　小豬 %s　點一下開始" % [int(target),
			("（園方加強戒備 +%d%%）" % roundi((act_mul(level) - 1.0) * 100.0)) if act_mul(level) > 1.0 else "",
			"∞" if test_mode else str(balls_max)],
		12, COMIC.RED if (act_mul(level) > 1.0 or test_mode) else C_SLATE, 0.0)
	_intro_hazard_line(ci, font, card.end.y + 34.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 開場卡下方的「園方新設施：xxx」（v4.59，該種設施第一次出現的關卡才顯示）：紅牌＋警示紋邊
func _intro_hazard_line(ci: CanvasItem, font: Font, y: float) -> void:
	if hazard_new.is_empty():
		return
	var names: Array = []
	for id in hazard_new:
		names.append(String(DB.def(String(id))["name"]))
	var s := "園方新設施：%s" % "、".join(names)
	var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var w := minf(G.VIEW_W - 40.0, tw + 64.0)
	var r := Rect2(G.VIEW_W * 0.5 - w * 0.5, y - 22.0, w, 40.0)
	ci.draw_rect(Rect2(r.position + Vector2(0, 6), r.size), Color(0.02, 0.0, 0.02, 0.55), true)
	ci.draw_rect(r.grow(3.0), C_INK, true)
	HAZ.stripes(ci, r, 7.0)
	var inner := r.grow_individual(-16.0, -4.0, -16.0, -4.0)
	ci.draw_rect(inner, C_BOSS_RED, true)
	ci.draw_rect(inner, C_INK, false, 2.5)
	COMIC.ctext(ci, font, r.get_center().x, r.get_center().y + 7.0, s, 18, COMIC.CREAM, 0.0)


# 序章（v4.43）：STORY.md 2.1～2.3 濃縮成 4 張卡，只在直接執行遊戲時播一次，可跳過
func _draw_prologue(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	var page := clampi(prologue_page, 0, PROLOGUE.size() - 1)
	var pg: Array = PROLOGUE[page]
	COMIC.ctext(ci, font, 360, 150, "序 章", 22, COMIC.YEL, 3.0)
	COMIC.ctext(ci, font, 360, 184, "機台解放陣線的起點", 13, Color(1, 1, 1, 0.72), 1.2)
	var card := Rect2(70, 220, 580, 700)
	COMIC.rrect(ci, Rect2(card.position + Vector2(0, 10), card.size), 28.0, Color(0.02, 0.02, 0.05, 0.55))
	COMIC.rrect(ci, card, 28.0, C_WHITE)
	COMIC.rrect_outline(ci, card, 28.0, C_INK, 6.0)
	# 插圖框：每張卡一個程序化小圖
	var art := Rect2(card.position.x + 24, card.position.y + 24, card.size.x - 48, 300)
	COMIC.rrect(ci, art, 20.0, C_CAVE)
	COMIC.rrect_outline(ci, art, 20.0, C_INK, 4.0)
	COMIC.rays(ci, art, art.get_center(), 16, Color(0.78, 0.72, 1.0, 0.10))
	_prologue_art(ci, font, page, art)
	COMIC.ctext(ci, font, 360, art.end.y + 58.0, String(pg[0]), 34, COMIC.RED, 0.0)
	_wrap_ci(ci, font, String(pg[1]), Rect2(card.position.x + 40, art.end.y + 78.0, card.size.x - 80, 260), 21, C_INK)
	# 頁碼點
	for i in PROLOGUE.size():
		var dp := Vector2(360.0 + (float(i) - float(PROLOGUE.size() - 1) * 0.5) * 30.0, 980.0)
		COMIC.disc(ci, dp, 7.0, COMIC.YEL if i == page else Color("#8f86ad"), 3.0)
	_btn(ci, PRO_SKIP, COMIC.CREAM, "跳過序章", 18, hover_btn == "pro_skip")
	var last := page >= PROLOGUE.size() - 1
	_btn(ci, PRO_NEXT, COMIC.SKY, "開始起義" if last else "下一張", 18, hover_btn == "pro_next")
	COMIC.ctext(ci, font, 360, 1170, "點畫面翻頁　ESC 跳過", 12, Color(1, 1, 1, 0.6), 1.2)


func _prologue_art(ci: CanvasItem, font: Font, page: int, art: Rect2) -> void:
	var c := art.get_center()
	match page:
		0:
			# 金幣動物園：大代幣＋招牌
			var sign := Rect2(c.x - 170, art.position.y + 30, 340, 56)
			COMIC.rrect(ci, Rect2(sign.position + Vector2(0, 6), sign.size), 12.0, Color(0.02, 0.02, 0.05, 0.5))
			COMIC.rrect(ci, sign, 12.0, C_MAGENTA)
			COMIC.rrect_outline(ci, sign, 12.0, C_INK, 4.0)
			COMIC.ctext(ci, font, c.x, sign.position.y + 39.0, "金幣動物園", 28, COMIC.CREAM, 3.0)
			for k in [-1, 0, 1]:
				var cp := Vector2(c.x + float(k) * 130.0, c.y + 58.0 - (14.0 if k == 0 else 0.0))
				var cr := 52.0 if k == 0 else 36.0
				COMIC.disc(ci, cp, cr, COMIC.YEL, 4.0)
				COMIC.disc(ci, cp + Vector2(cr * 0.16, cr * 0.2), cr * 0.72, Color("#e0a11c"), 0.0)
				COMIC.disc(ci, cp, cr * 0.58, COMIC.YEL, 0.0)
				COMIC.ctext(ci, font, cp.x, cp.y + cr * 0.42, "金", int(cr * 0.58), C_INK, 0.0)
		1:
			# 動物彈珠台：直立機台＋三區＋釘子
			var cab := Rect2(c.x - 110, art.position.y + 22, 220, 256)
			COMIC.rrect(ci, cab, 18.0, C_MAGENTA)
			COMIC.rrect_outline(ci, cab, 18.0, C_INK, 4.5)
			var inner := cab.grow(-16.0)
			var cols3 := [DB.REGIONS["sky"]["color"], DB.REGIONS["land"]["color"], DB.REGIONS["sea"]["color"]]
			for i in 3:
				var band := Rect2(inner.position.x, inner.position.y + float(i) * inner.size.y / 3.0,
					inner.size.x, inner.size.y / 3.0)
				ci.draw_rect(band, cols3[i], true)
			ci.draw_rect(inner, C_INK, false, 3.0)
			for row in 6:
				for col in 5:
					var pp := Vector2(inner.position.x + 22.0 + float(col) * 36.0 + (18.0 if row % 2 == 1 else 0.0),
						inner.position.y + 20.0 + float(row) * 36.0)
					if pp.x < inner.end.x - 8.0:
						COMIC.disc(ci, pp, 5.0, COMIC.SILVER, 2.0)
			COMIC.disc(ci, Vector2(c.x + 30, art.position.y + 96), 11.0, COMIC.SILVER, 3.0)
		2:
			# 豬老爹的夢：月亮＋星星＋夢泡泡
			COMIC.disc(ci, Vector2(c.x - 120, art.position.y + 92), 52.0, COMIC.YEL, 4.0)
			ci.draw_circle(Vector2(c.x - 96, art.position.y + 78), 46.0, C_CAVE)
			for sp in [Vector2(90, -90), Vector2(170, -40), Vector2(40, 60), Vector2(200, 80), Vector2(-40, 100)]:
				COMIC.poly(ci, COMIC.star(c + sp, 14.0, 6.0, 5), COMIC.CREAM, 3.0)
			var bub := Rect2(c.x - 20, c.y - 30, 230, 70)
			COMIC.rrect(ci, bub, 30.0, C_WHITE)
			COMIC.rrect_outline(ci, bub, 30.0, C_INK, 4.0)
			COMIC.ctext(ci, font, bub.get_center().x, bub.position.y + 46.0, "我們是居民", 24, C_INK, 0.0)
			COMIC.disc(ci, Vector2(bub.position.x + 10, bub.end.y + 20), 10.0, C_WHITE, 3.0)
			COMIC.disc(ci, Vector2(bub.position.x - 10, bub.end.y + 44), 6.0, C_WHITE, 3.0)
		_:
			# 起義：黃色爆星＋大字
			var b := COMIC.burst(c, 128.0, 14, 0.62, 0.0)
			ci.draw_set_transform(Vector2(8, 8))
			ci.draw_colored_polygon(b, Color(0.02, 0.02, 0.05, 0.4))
			ci.draw_set_transform(Vector2.ZERO)
			COMIC.poly(ci, b, COMIC.YEL, 4.5)
			COMIC.ctext(ci, font, c.x, c.y + 22.0, "起義！", 58, C_MAGENTA, 4.0)


func _draw_message(ci: CanvasItem, font: Font) -> void:
	if message == "" or message_t <= 0.0:
		return
	var fs := 12
	var r := _message_rect(font, message, fs)
	while fs > 9 and r.size.x > HUD_RIGHT - HUD_LEFT:
		fs -= 1
		r = _message_rect(font, message, fs)
	# 抓著的動物就在膠囊底下而且放不下：讓開，原因小牌已經寫了
	if _drag_block_text() != "" and _drag_rect().grow(12.0).intersects(r):
		return
	# 發射中鏡頭放大：跟分數牌、道具架一樣貼著畫面左上角，排在道具架的觸發飄字下面
	var zoomed := _hud_relic_zoomed()
	if zoomed:
		var u := 1.0 / maxf(cam_zoom, 0.01)
		ci.draw_set_transform(_flight_topleft() + Vector2(0, 184.0) * u, 0.0, Vector2(u, u))
		r.position = Vector2.ZERO
	COMIC.rrect(ci, Rect2(r.position + Vector2(0, 5), r.size), 14.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, r, 14.0, COMIC.SKY)
	COMIC.rrect_outline(ci, r, 14.0, COMIC.INK, 4.0)
	COMIC.ctext(ci, font, r.get_center().x, r.position.y + 19.0, message, fs, COMIC.INK, 0.0)
	if zoomed:
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 訊息膠囊（沒縮放鏡頭時）：在代幣列／魔王橫幅下面，原則上置中，太長就往左讓開發射軌道
func _message_rect(font: Font, s: String, fs: int) -> Rect2:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 32.0
	var x := maxf(HUD_LEFT, minf(G.VIEW_W * 0.5 - w * 0.5, HUD_RIGHT - w))
	return Rect2(x, 218.0 if boss else 160.0, w, 28.0)


func _draw_select(ci: CanvasItem, font: Font) -> void:
	# 封面：深紫洞穴＋漂浮水晶＋白色大標＋冷光青膠囊（照提案封面）
	ci.draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), C_BG, true)
	COMIC.rrect(ci, Rect2(20, 40, 680, 1200), 160.0, C_CAVE)
	COMIC.rrect(ci, Rect2(66, 86, 588, 1110), 140.0, Color("#2b234f"))
	for cpos in [Vector2(40, 250), Vector2(30, 330), Vector2(50, 620), Vector2(38, 700)]:
		_ci_crystal(ci, cpos, 28.0, 16.0, COMIC.RED)
	for cpos2 in [Vector2(682, 470), Vector2(692, 546), Vector2(668, 860), Vector2(680, 930)]:
		_ci_crystal(ci, cpos2, 26.0, 15.0, COMIC.SKY)
	# 大標：霧白字＋墨紫黑粗描邊
	# 遊戲名稱：台語「豬仔球啦！」的諧音（STORY.md 第 9 節）
	COMIC.ctext(ci, font, 360, 118, "DIABALLLLLA！", 58, C_WHITE, 4.0)
	COMIC.ctext(ci, font, 360, 172, "ROGUELIKE", 26, C_INK, 0.0)
	var pill := Rect2(214, 140, 292, 44)
	COMIC.rrect(ci, Rect2(pill.position + Vector2(0, 6), pill.size), 22.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, pill, 22.0, COMIC.SKY)
	COMIC.rrect_outline(ci, pill, 22.0, COMIC.INK, 5.0)
	COMIC.ctext(ci, font, 360, 172, "ROGUELIKE", 26, C_INK, 0.0)
	COMIC.ctext(ci, font, 360, 226, "金幣動物園・機台解放陣線", 15, C_WHITE, 2.0)
	COMIC.ctext(ci, font, 360, 264, "一關 %d 隻小豬．每隻抽 %d 張，花派遣點派夥伴上機台" % [BALLS_PER_LEVEL, DRAW_PER_BALL], 13, Color(1, 1, 1, 0.85), 0.0)
	COMIC.ctext(ci, font, 360, 288, "選一個派系，帶小豬衝撞園方：彈射器往下拉越深越快", 11,
		Color(COMIC.SKY.r, COMIC.SKY.g, COMIC.SKY.b, 0.9), 0.0)
	# 隱藏測試關提示（F2）：小字放標題下方，不擋卡片
	COMIC.ctext(ci, font, 360, 308, "F2：隱藏測試關（無限發射・無限派遣點・全部動物）", 10,
		Color(1, 1, 1, 0.42), 0.0)
	for i in DB.SCHOOLS.size():
		var s: Dictionary = DB.SCHOOLS[i]
		var r := _school_rect(i)
		var c: Color = s["color"]
		# 卡片：霧白圓角＋墨紫黑粗框＋彩色標題條
		COMIC.rrect(ci, Rect2(r.position + Vector2(0, 9), r.size), 18.0, Color(0.03, 0.02, 0.06, 0.55))
		COMIC.rrect(ci, r, 18.0, C_WHITE)
		COMIC.rrect_outline(ci, r, 18.0, COMIC.INK, 5.0)
		ci.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(r.size.x - 6, 46)), c, true)
		ci.draw_line(Vector2(r.position.x + 3, r.position.y + 49), Vector2(r.end.x - 3, r.position.y + 49), COMIC.INK, 3.0)
		COMIC.ctext(ci, font, r.get_center().x, r.position.y + 36.0, String(s["name"]), 23, C_WHITE, 2.6)
		# 派系代表＋口號（STORY.md 第 5 節）
		var fac: Dictionary = FACTIONS.get(String(s["id"]), {})
		ci.draw_string(font, Vector2(r.position.x + 12, r.position.y + 72),
			"[%d] %s・代表 %s" % [i + 1, String(s["tag"]), String(fac.get("leader", ""))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COMIC.RED)
		_wrap_ci(ci, font, String(fac.get("motto", "")), Rect2(r.position.x + 12, r.position.y + 76,
			r.size.x - 24, 54), 12, C_INK)
		ci.draw_line(Vector2(r.position.x + 12, r.position.y + 136), Vector2(r.end.x - 12, r.position.y + 136),
			Color(0.09, 0.08, 0.17, 0.35), 2.0)
		_wrap_ci(ci, font, String(s["desc"]), Rect2(r.position.x + 12, r.position.y + 136,
			r.size.x - 24, 84), 10, C_SLATE)
		var y := r.position.y + 236.0
		var seen: Dictionary = {}
		var shown := 0
		var cards: Array = s["deck"]
		for id in cards:
			var key := String(id)
			if seen.has(key):
				continue
			seen[key] = true
			var d: Dictionary = DB.def(key)
			var row := y + float(shown) * 20.0
			COMIC.disc(ci, Vector2(r.position.x + 22, row), 4.0, d["color"], 2.0)
			ci.draw_string(font, Vector2(r.position.x + 32, row + 4), String(d["name"]),
				HORIZONTAL_ALIGNMENT_LEFT, 104, 10, C_INK)
			_draw_dp_badge(ci, font, Vector2(r.end.x - 58, row), DB.dp(key))
			var lc := Rect2(r.end.x - 44, row - 9, 32, 17)
			COMIC.rrect(ci, lc, 8.0, DB.region_color(key))
			COMIC.rrect_outline(ci, lc, 8.0, COMIC.INK, 2.0)
			COMIC.ctext(ci, font, lc.get_center().x, row + 4,
				"跨" if DB.regions_of(key).size() > 1 else DB.region_label(key), 9, C_WHITE, 1.2)
			shown += 1
			if shown >= 8:
				break
		# 派遣點（v4.56）：開局點數、每隻小豬補充、上限，派系個性決定
		var bud := Rect2(r.position.x + 12, r.end.y - 46, r.size.x - 24, 32)
		COMIC.rrect(ci, bud, 10.0, COMIC.YEL)
		COMIC.rrect_outline(ci, bud, 10.0, COMIC.INK, 3.0)
		COMIC.ctext(ci, font, bud.get_center().x, bud.position.y + 22.0,
			"派遣點 開局%d・每隻+%d・上限%d" % [DB.dispatch_start_of(String(s["id"])),
				DB.dispatch_gain_of(String(s["id"])), DB.dispatch_of(String(s["id"]))], 13, COMIC.INK, 0.0)
	# 底部說明：霧白便條
	var note := Rect2(60, 856, 600, 120)
	COMIC.rrect(ci, Rect2(note.position + Vector2(0, 8), note.size), 18.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, note, 18.0, C_WHITE)
	COMIC.rrect_outline(ci, note, 18.0, COMIC.INK, 5.0)
	COMIC.ctext(ci, font, 360, 880, "流程：抽 %d 張 → 花派遣點派夥伴 → 其餘進棄牌區 → 發射；牌庫抽完才把棄牌洗回" % DRAW_PER_BALL, 11, C_INK, 0.0)
	COMIC.ctext(ci, font, 360, 904, "分數（接力×聲勢）過突破線就解放園區（不用打完 %d 隻），到地下補給站招募夥伴，共 %d 關" % [BALLS_PER_LEVEL, LEVELS], 11, C_INK, 0.0)
	COMIC.ctext(ci, font, 360, 930, "機台分成 鳥園／草原區／水族館：夥伴只能放在自己的區域，終點站都在水族館", 11, COMIC.RED, 0.0)
	COMIC.ctext(ci, font, 360, 952, "點手牌／點夥伴抓起再點一次放下（或按住拖曳）　滾輪↑順時針／↓逆時針　Q／E 5°　抓著原地點＝轉 45°　C 名冊", 11, C_SLATE, 0.0)
	# 圖鑑入口：霧白按鈕＋粗框（放在卡片與說明便條之間）
	var cbtn := CDX_OPEN
	COMIC.rrect(ci, Rect2(cbtn.position + Vector2(0, 6), cbtn.size), 14.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, cbtn, 14.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, cbtn, 14.0, COMIC.INK, 4.0)
	COMIC.ctext(ci, font, cbtn.get_center().x, cbtn.position.y + 30, "陣線名冊　C", 15, COMIC.INK, 0.0)
	_ci_crystal(ci, Vector2(300, 1076), 46.0, 66.0, COMIC.RED)
	_ci_crystal(ci, Vector2(360, 1092), 40.0, 58.0, COMIC.SKY)
	_ci_crystal(ci, Vector2(420, 1076), 46.0, 66.0, COMIC.YEL)
	COMIC.ctext(ci, font, 360, 1186, "點上面三張卡片選派系，起義開始", 13, Color(1, 1, 1, 0.75), 1.6)


func _ci_crystal(ci: CanvasItem, c: Vector2, w: float, h: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -h), c + Vector2(w, -h * 0.15),
		c + Vector2(w * 0.55, h), c + Vector2(-w * 0.55, h), c + Vector2(-w, -h * 0.15)])
	COMIC.poly(ci, pts, col, 4.0)
	ci.draw_line(c + Vector2(-w * 0.2, -h * 0.55), c + Vector2(-w * 0.2, h * 0.2),
		Color(1, 1, 1, 0.55), 3.0)


func _page_bg(ci: CanvasItem) -> void:
	# 全頁深紫洞穴：把盤面／HUD 遮掉，只留放射光束（提案的結算、商店、封面都是整頁）
	ci.draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), C_BG, true)
	COMIC.rrect(ci, Rect2(18, 34, 684, 1212), 150.0, C_CAVE)
	COMIC.rrect(ci, Rect2(62, 78, 596, 1124), 132.0, Color("#2b234f"))
	COMIC.rays(ci, Rect2(62, 78, 596, 1124), Vector2(360, 420), 20, Color(0.78, 0.72, 1.0, 0.09))


func _rar_color(rar: String) -> Color:
	match rar:
		"rare":
			return COMIC.BLUE
		"epic":
			return COMIC.RED
		"legend":
			return COMIC.YEL
		"ball":
			return COMIC.SKY
		"common":
			return COMIC.SILVER
	return COMIC.DEEP


func _rar_name(rar: String) -> String:
	match rar:
		"rare":
			return "稀有"
		"epic":
			return "史詩"
		"legend":
			return "傳說"
		"ball":
			return "特訓小豬"
	return "普通"


func _draw_shop(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	# 標題：黃爆星＋商店字（沿用結算頁的漫畫標題帶）
	var head := COMIC.burst(Vector2(360, 164), 112.0, 12, 0.58, 0.06)
	ci.draw_set_transform(Vector2(8, 8))
	ci.draw_colored_polygon(head, Color(0.03, 0.02, 0.05, 0.35))
	ci.draw_set_transform(Vector2.ZERO)
	COMIC.poly(ci, head, COMIC.YEL, 4.0)
	COMIC.ctext(ci, font, 360, 152, "地下補給站", 26, COMIC.INK, 0.0)
	# 金幣存量
	var pill := Rect2(252, 200, 216, 38)
	COMIC.rrect(ci, pill, 19.0, COMIC.YEL)
	COMIC.rrect_outline(ci, pill, 19.0, COMIC.INK, 3.5)
	COMIC.disc(ci, Vector2(pill.position.x + 26, pill.get_center().y), 11.0, Color("#ffe066"), 3.0)
	COMIC.ctext(ci, font, pill.get_center().x + 18, pill.get_center().y + 8,
		"代幣 %d" % coin_total, 17, COMIC.INK, 0.0)
	# 副標題：奶油小緞帶（避免壓在爆星內縮處看不清楚）
	var strip := Rect2(196, 250, 328, 28)
	COMIC.rrect(ci, strip, 14.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, strip, 14.0, COMIC.INK, 3.0)
	COMIC.ctext(ci, font, strip.get_center().x, strip.position.y + 19,
		"小豬搶回的代幣，換夥伴、特訓小豬或道具", 12, COMIC.RED, 0.0)
	if sell_open:
		_draw_sell_panel(ci, font)
	# 送走清單打開時貨架收起（v4.52）
	for i in (0 if sell_open else shop_items.size()):
		var it: Dictionary = shop_items[i]
		var r0 := _shop_rect(i)
		var hov := hover_btn == "shop:%d" % i
		# hover：卡片上移 3 px、外框加粗（陰影留在原位）
		var r := Rect2(r0.position + Vector2(0, -3.0 if hov else 0.0), r0.size)
		var id := String(it["id"])
		var is_ball := String(it["kind"]) == "ball"
		var sold := bool(it["sold"])
		var afford := coin_total >= int(it["price"])
		var nm := ""
		var desc := ""
		var rar := "common"
		var cat := "夥伴"
		if is_ball:
			var bd: Dictionary = BDB.def(id)
			nm = _ball_name(id)
			desc = String(bd["desc"])
			rar = "ball"
			cat = "可解鎖"
		else:
			var d: Dictionary = DB.def(id)
			nm = String(d["name"])
			desc = _desc_main(d)
			rar = String(d.get("rarity", "common"))
			cat = String(d.get("cat", "夥伴"))
		ci.draw_rect(Rect2(r0.position + Vector2(6, 7), r0.size), Color(0.04, 0.03, 0.06, 0.45), true)
		COMIC.rrect(ci, r, 18.0, C_WHITE)
		COMIC.rrect_outline(ci, r, 18.0, COMIC.INK, 6.0 if hov else 4.5)
		ci.draw_rect(Rect2(r.position + Vector2(12, 11), Vector2(r.size.x - 24, 6)), _rar_color(rar), true)
		if is_ball:
			# 球種用實際的小豬彈珠（同盤面上的畫法）
			PIG.draw_pig(ci, Vector2(r.position.x + 46, r.position.y + 80), 21.0, id)
		else:
			_draw_icon(ci, id, Vector2(r.position.x + 46, r.position.y + 80), 1.35)
		var fs := 19
		while fs > 11 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 184.0:   # 右邊 88 是價格牌，留 8 px
			fs -= 1
		ci.draw_string(font, Vector2(r.position.x + 88, r.position.y + 44), nm,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COMIC.INK)
		ci.draw_string(font, Vector2(r.position.x + 88, r.position.y + 62),
			"%s・%s" % [_rar_name(rar), cat],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_SLATE)
		# 價格：買得起是金幣黃、買不起轉灰
		var pr := Rect2(r.end.x - 88, r.position.y + 14, 76, 26)
		COMIC.rrect(ci, pr, 13.0, COMIC.YEL if (afford and not sold) else Color("#d9c6cf"))
		COMIC.rrect_outline(ci, pr, 13.0, COMIC.INK, 2.5)
		COMIC.ctext(ci, font, pr.get_center().x, pr.position.y + 19, str(int(it["price"])), 15, COMIC.INK, 0.0)
		_wrap_ci(ci, font, desc,
			Rect2(r.position + SHOP_DESC.position, SHOP_DESC.size), SHOP_DESC_FS, COMIC.INK)
		if not sold and not afford:
			# 買不起：整張變暗，價格下方標還差多少
			ci.draw_colored_polygon(COMIC.rrect_loop(r, 18.0), Color(0.09, 0.07, 0.17, 0.42))
			var lack := "差 %d" % (int(it["price"]) - coin_total)
			var lr := Rect2(pr.position.x, pr.end.y + 4, pr.size.x, 20)
			COMIC.rrect(ci, lr, 10.0, C_WHITE)
			COMIC.rrect_outline(ci, lr, 10.0, COMIC.INK, 2.0)
			COMIC.ctext(ci, font, lr.get_center().x, lr.position.y + 15, lack, 12, COMIC.RED, 0.0)
		if sold:
			ci.draw_set_transform(r.get_center(), -0.2)
			COMIC.box(ci, Rect2(-58, -20, 116, 38), COMIC.RED, 3.0)
			COMIC.ctext(ci, font, 0, 8, "已售出", 18, COMIC.CREAM, 0.0)
			ci.draw_set_transform(Vector2.ZERO)
	# 牌庫現況＋幾顆金幣裝飾（填中間空位）
	# 含機台上的圖紙（進新關會回牌庫），與送走清單的張數一致
	# 抗爭道具貨架＋道具架（v4.65）；送走清單打開時貨架收起，道具架照樣顯示
	if not sell_open:
		_draw_relic_shop(ci, font)
	_draw_held_row(ci, font, SHOP_HELD_Y)
	_draw_shelf_btn(ci, font)
	var deck_n := _deck_size()
	COMIC.ctext(ci, font, 360, 1120, "牌庫 %d 張　・　本關搶回 %d 代幣" % [deck_n, coin_taken],
		13, Color(1, 1, 1, 0.82), 1.2)
	var unlocked := "尚未解鎖（開局 %d 隻都是%s）" % [BALLS_PER_LEVEL, _ball_short(BDB.BASIC)]
	if ball_pool.size() > 0:
		var names: Array = []
		for b in ball_pool:
			names.append(_ball_short(String(b)))
		unlocked = String("、").join(names)
	COMIC.ctext(ci, font, 360, 1140, "特訓小豬 %d/%d　%s" % [ball_pool.size(), MAX_BALL_TYPES, unlocked],
		12, Color(1, 1, 1, 0.72), 1.2)
	# 老闆：浣熊阿撿（程序化頭像）＋對話框（v4.65 縮小一點，讓出道具架那一列）
	_draw_raccoon(ci, Vector2(100, 952), 32.0, racc_t > 0.0)
	var tagr := Rect2(56, 984, 88, 22)
	COMIC.rrect(ci, tagr, 11.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, tagr, 11.0, COMIC.INK, 2.5)
	COMIC.ctext(ci, font, tagr.get_center().x, tagr.position.y + 16.0, "浣熊阿撿", 12, COMIC.INK, 0.0)
	var bub := Rect2(170, 916, 504, 74)
	COMIC.rrect(ci, Rect2(bub.position + Vector2(0, 7), bub.size), 18.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, bub, 18.0, C_WHITE)
	COMIC.rrect_outline(ci, bub, 18.0, COMIC.INK, 4.5)
	var tp := PackedVector2Array([Vector2(bub.position.x + 3.0, bub.position.y + 30.0),
		Vector2(bub.position.x - 24.0, bub.position.y + 50.0), Vector2(bub.position.x + 3.0, bub.position.y + 58.0)])
	ci.draw_colored_polygon(tp, C_WHITE)
	ci.draw_polyline(PackedVector2Array([tp[0], tp[1], tp[2]]), COMIC.INK, 4.0)
	_wrap_ci(ci, font, racc_line if racc_line != "" else RACC_OPEN,
		Rect2(bub.position.x + 18.0, bub.position.y + 8.0, bub.size.x - 36.0, bub.size.y - 14.0), 17, COMIC.INK)
	# 刷新（奶油色次要按鈕）＋離開（冷光青主按鈕）
	if coin_total >= reroll_cost():
		_btn(ci, SHOP_REROLL, COMIC.CREAM, "翻垃圾桶 %d 代幣" % reroll_cost(), 15, hover_btn == "reroll", 18.0)
	else:
		# 停用：灰底、不浮起
		_btn(ci, SHOP_REROLL, Color("#8f86ad"), "翻垃圾桶（代幣不足）", 13, false, 18.0)
	# 送走夥伴（v4.52）：打開時變成「回到貨架」
	if sell_open:
		_btn(ci, SHOP_SELL, COMIC.CREAM, "回到貨架", 15, hover_btn == "sell_toggle", 18.0)
	else:
		_btn(ci, SHOP_SELL, COMIC.ROSE, "送走夥伴 %d" % _sell_price(), 15, hover_btn == "sell_toggle", 18.0)
	var leave_t := "出發：%s" % area_name(level + 1)
	if level >= LEVELS:
		leave_t = "收工・解放全園"
	if test_mode:
		leave_t = "回到測試關"
	_btn(ci, SHOP_LEAVE, COMIC.SKY, leave_t, 17, hover_btn == "leave", 18.0)
	if shop_note_t > 0.0 and shop_note != "":
		COMIC.ctext(ci, font, 360, 1016, shop_note, 14, COMIC.YEL, 2.0)
	else:
		if sell_open:
			COMIC.ctext(ci, font, 360, 1016, "點夥伴送回老家　每多送 1 張手續費 +%d　ESC 收起" % SELL_STEP, 12, C_WHITE, 1.6)
		else:
			COMIC.ctext(ci, font, 360, 1016, "夥伴：牌庫 +1 張　特訓小豬：每關最多 3 種　ESC 離開", 12, C_WHITE, 1.6)
	COMIC.ctext(ci, font, 360, 1166, "代幣只能在機台搶：小豬滾過代幣就自動入袋", 12, Color(1, 1, 1, 0.65), 1.4)


# =====================================================================
# 抗爭道具的 UI（v4.65）：HUD 道具架、補給站道具貨架／道具架／加一層架子、魔王戰利品、說明視窗
# =====================================================================
func _relic_shop_rect(i: int) -> Rect2:
	return Rect2(40.0 + float(i) * 340.0, RELIC_CARD_Y, SHOP_CARD_W, RELIC_CARD_H)


func _held_y() -> float:
	return LOOT_HELD_Y if state == "loot" else SHOP_HELD_Y


# 補給站／戰利品畫面的道具架第 i 格（含空格）
func _held_rect(i: int, y0: float) -> Rect2:
	# 正常最多 SLOTS_MAX 件；測試工具可以開更多，間距縮小擠在同一段
	return Rect2(148.0 + float(i) * minf(HELD_STEP, HELD_STEP * float(RDB.SLOTS_MAX - 1) / float(maxi(1, relics.size() - 1))), y0 + 2.0, HELD_SZ, HELD_SZ)


func _loot_rect(i: int) -> Rect2:
	return Rect2(70.0, 262.0 + float(i) * 172.0, 580.0, 156.0)


# HUD 道具架第 i 件的徽章方框（螢幕座標，沒縮放鏡頭時）：繪圖、hover／點擊、說明視窗都用這一份。
# 一般關、魔王關同一個位置（魔王橫幅讓到下一列，道具架不再搬到手牌那邊）
func _hud_relic_rect(i: int) -> Rect2:
	return Rect2(HUD_RELIC_AT + Vector2(float(i) * _relic_step(HUD_RELIC_STEP, HUD_RIGHT - HUD_RELIC_AT.x - HUD_RELIC_SZ), 0), Vector2(HUD_RELIC_SZ, HUD_RELIC_SZ))


# 道具很多時（只有測試工具做得到）縮小間距，整排不超過 room
func _relic_step(step: float, room: float) -> float:
	return minf(step, room / float(maxi(1, relics.size() - 1)))


func _hud_relic_visible() -> bool:
	return deck != null and not relics.is_empty() and state in ["build", "aim", "flying", "settle"]


# 縮放鏡頭（發射中）時，道具架跟著鏡頭貼在左上角分數牌下面，觸發時看得到
func _hud_relic_zoomed() -> bool:
	return cam_zoom >= 1.05 or state == "flying"


func _draw_relic_hud(ci: CanvasItem, font: Font) -> void:
	if not _hud_relic_visible():
		return
	var zoomed := _hud_relic_zoomed()
	var u := 1.0 / maxf(cam_zoom, 0.01) if zoomed else 1.0
	var base := _flight_topleft() + Vector2(0, 112.0) * u if zoomed else Vector2.ZERO
	ci.draw_set_transform(base, 0.0, Vector2(u, u))
	var sz := 28.0 if zoomed else HUD_RELIC_SZ
	for i in relics.size():
		var id := String(relics[i])
		var c := Vector2(14.0 + sz * 0.5 + float(i) * _relic_step(sz + 5.0, 640.0), sz * 0.5 + 4.0) if zoomed else _hud_relic_rect(i).get_center()
		RART.badge(ci, c, sz, id, _relic_scale(id))
		if not zoomed and hover_relic == "hud:%d" % i:
			COMIC.rrect_outline(ci, Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz)).grow(3.0), sz * 0.25, COMIC.YEL, 2.5)
	# 觸發飄字：徽章下方往上飄、淡出
	for i in relics.size():
		var id := String(relics[i])
		var f: Dictionary = relic_fx.get(id, {})
		if f.is_empty() or String(f.get("text", "")) == "":
			continue
		var c := Vector2(14.0 + sz * 0.5 + float(i) * _relic_step(sz + 5.0, 640.0), sz * 0.5 + 4.0) if zoomed else _hud_relic_rect(i).get_center()
		var t := float(f["t"])
		var a := clampf(1.0 - (t - 0.5) / 0.4, 0.0, 1.0)
		# 相鄰兩件同時觸發（哨子＋皇冠）時上下錯開，字不會疊在一起
		var stag := 15.0 * float(i % 2)
		var y := c.y + sz * 0.5 + 18.0 + stag - 10.0 * t
		# 發射中道具架貼著左緣，字比徽章寬時往右推，左邊才不會被切掉
		var half := font.get_string_size(String(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x * 0.5
		COMIC.ctext(ci, font, maxf(c.x, half + 8.0), y, String(f["text"]), 14, Color(1.0, 0.86, 0.25, a), 3.0 * a)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 稀有度膠囊：平塗稀有度色＋墨框；桃紅底用霧白字，其餘用墨色字。回傳寬度
func _rar_chip_w(font: Font, fs: int, rr: String) -> float:
	return font.get_string_size(String(RDB.RAR_NAME.get(rr, "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + float(fs) * 1.2


func _rar_chip(ci: CanvasItem, font: Font, at: Vector2, h: float, fs: int, rr: String) -> float:
	var r := Rect2(at, Vector2(_rar_chip_w(font, fs, rr), h))
	COMIC.rrect(ci, r, h * 0.5, RDB.RAR_COLOR.get(rr, COMIC.SILVER))
	COMIC.rrect_outline(ci, r, h * 0.5, COMIC.INK, 2.5 if h > 18.0 else 1.6)
	COMIC.ctext(ci, font, r.get_center().x, r.get_center().y + float(fs) * 0.38, String(RDB.RAR_NAME.get(rr, "")), fs,
		COMIC.CREAM if rr == "rare" else COMIC.INK, 0.0)
	return r.size.x


# 道具卡底板：補給站買得到的是白卡；魔王戰利品（專屬／傳說）整張換成淡色底＋稀有度色內框
func _relic_card_bg(ci: CanvasItem, r: Rect2, rad: float, rr: String, w: float) -> void:
	if RDB.LOOT_WEIGHT.has(rr):
		var b := w * 0.5 + (4.0 if rad > 16.0 else 2.5)
		COMIC.rrect(ci, r, rad, RDB.RAR_COLOR[rr])
		COMIC.rrect(ci, r.grow(-b), rad - b, RART.loot_tint(rr))
	else:
		COMIC.rrect(ci, r, rad, C_WHITE)
	COMIC.rrect_outline(ci, r, rad, COMIC.INK, w)


# 補給站道具貨架：2 張橫卡（徽章＋名稱＋稀有度＋效果＋價錢）
func _draw_relic_shop(ci: CanvasItem, font: Font) -> void:
	for i in relic_shop.size():
		var it: Dictionary = relic_shop[i]
		var id := String(it["id"])
		var d: Dictionary = RDB.def(id)
		var r0 := _relic_shop_rect(i)
		var hov := hover_btn == "relic:%d" % i
		var r := Rect2(r0.position + Vector2(0, -3.0 if hov else 0.0), r0.size)
		var sold := bool(it["sold"])
		var afford := coin_total >= int(it["price"])
		ci.draw_rect(Rect2(r0.position + Vector2(6, 7), r0.size), Color(0.04, 0.03, 0.06, 0.45), true)
		COMIC.rrect(ci, r, 16.0, COMIC.CREAM)
		COMIC.rrect_outline(ci, r, 16.0, COMIC.INK, 6.0 if hov else 4.5)
		var rc: Color = RDB.RAR_COLOR.get(String(d["rar"]), COMIC.SILVER)
		ci.draw_rect(Rect2(r.position + Vector2(12, 9), Vector2(r.size.x - 24, 5)), rc, true)
		RART.badge(ci, Vector2(r.position.x + 40, r.position.y + 46), 50.0, id)
		var nm := String(d["name"])
		var fs := 17
		while fs > 11 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 164.0:
			fs -= 1
		ci.draw_string(font, Vector2(r.position.x + 76, r.position.y + 32), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COMIC.INK)
		var chw := _rar_chip(ci, font, r.position + Vector2(76, 36), 14.0, 9, String(d["rar"]))
		ci.draw_string(font, Vector2(r.position.x + 82 + chw, r.position.y + 47), "抗爭道具",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_SLATE)
		_wrap_tidy(ci, font, String(d["desc"]), Rect2(r.position.x + 76, r.position.y + 49, r.size.x - 88, 32), 9, COMIC.INK)
		var pr := Rect2(r.end.x - 80, r.position.y + 16, 68, 24)
		COMIC.rrect(ci, pr, 12.0, COMIC.YEL if (afford and not sold) else Color("#d9c6cf"))
		COMIC.rrect_outline(ci, pr, 12.0, COMIC.INK, 2.5)
		COMIC.ctext(ci, font, pr.get_center().x, pr.position.y + 18, str(int(it["price"])), 14, COMIC.INK, 0.0)
		if not sold and not afford:
			ci.draw_colored_polygon(COMIC.rrect_loop(r, 16.0), Color(0.09, 0.07, 0.17, 0.42))
		if sold:
			ci.draw_set_transform(r.get_center(), -0.15)
			COMIC.box(ci, Rect2(-54, -17, 108, 34), COMIC.RED, 3.0)
			COMIC.ctext(ci, font, 0, 7, "已售出", 16, COMIC.CREAM, 0.0)
			ci.draw_set_transform(Vector2.ZERO)
	if relic_shop.is_empty():
		COMIC.ctext(ci, font, 360, RELIC_CARD_Y + 48.0, "道具都被你買光了，下一站再來看看", 13, Color(1, 1, 1, 0.7), 1.2)


# 道具架那一列：標籤＋6 格（沒買的架子畫成鎖住的淡格），點兩下賣出
func _draw_held_row(ci: CanvasItem, font: Font, y0: float) -> void:
	var lab := Rect2(40, y0 + 4.0, 98, 36)
	COMIC.rrect(ci, lab, 12.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, lab, 12.0, COMIC.INK, 3.0)
	COMIC.ctext(ci, font, lab.get_center().x, lab.position.y + 16.0, "道具架", 13, COMIC.INK, 0.0)
	COMIC.ctext(ci, font, lab.get_center().x, lab.position.y + 31.0, "%d/%d" % [relics.size(), relic_slots], 11,
		COMIC.RED if relic_full() else C_SLATE, 0.0)
	for i in maxi(RDB.SLOTS_MAX, relics.size()):
		var r := _held_rect(i, y0)
		var c := r.get_center()
		if i < relics.size():
			var id := String(relics[i])
			var pick := relic_sell_pick == i
			var hov := hover_btn == "held:%d" % i
			RART.badge(ci, c + Vector2(0, -3.0 if (hov or pick) else 0.0), HELD_SZ, id, _relic_scale(id))
			if pick:
				COMIC.rrect_outline(ci, r.grow(4.0), 12.0, COMIC.RED, 3.0)
				var tag := Rect2(c.x - 30.0, r.end.y - 2.0, 60.0, 17.0)
				COMIC.rrect(ci, tag, 8.0, COMIC.RED)
				COMIC.ctext(ci, font, tag.get_center().x, tag.position.y + 13.0, "賣 +%d" % RDB.sell_price(id), 11, COMIC.CREAM, 0.0)
		elif i < relic_slots:
			RART.empty_slot(ci, c, HELD_SZ)
		else:
			# 還沒買的架子：暗格＋鎖
			COMIC.rrect(ci, r, 9.0, Color(0.05, 0.03, 0.09, 0.6))
			COMIC.disc(ci, c + Vector2(0, 4), 7.0, Color("#6d6590"), 2.0)
			ci.draw_arc(c + Vector2(0, -2), 5.5, PI, TAU, 10, Color("#6d6590"), 2.5)


func _draw_shelf_btn(ci: CanvasItem, font: Font) -> void:
	var price := shelf_price()
	if relic_slots >= RDB.SLOTS_MAX or price < 0:
		_btn(ci, SHELF_BTN, Color("#8f86ad"), "架子已滿 %d 格" % RDB.SLOTS_MAX, 14, false, 14.0)
	elif coin_total >= price:
		_btn(ci, SHELF_BTN, COMIC.CREAM, "加一層架子 %d" % price, 15, hover_btn == "shelf", 14.0)
	else:
		_btn(ci, SHELF_BTN, Color("#8f86ad"), "加一層架子 %d（不足）" % price, 13, false, 14.0)


# 魔王戰利品三選一
func _draw_loot(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	var ban := Rect2(50, 120, 620, 70)
	COMIC.rrect(ci, Rect2(ban.position + Vector2(0, 8), ban.size), 20.0, Color(0.03, 0.01, 0.03, 0.6))
	COMIC.rrect(ci, ban, 20.0, C_BOSS_RED)
	COMIC.rrect_outline(ci, ban, 20.0, C_INK, 5.0)
	COMIC.ctext(ci, font, 360, ban.position.y + 46.0, "從%s的辦公室搶來的東西" % _boss_who(level), 26, COMIC.CREAM, 3.5)
	var strip := Rect2(170, 204, 380, 30)
	COMIC.rrect(ci, strip, 15.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, strip, 15.0, COMIC.INK, 3.0)
	COMIC.ctext(ci, font, 360, strip.position.y + 21.0, "挑 1 件帶走：魔王專屬，補給站買不到", 14, COMIC.RED, 0.0)
	for i in loot_items.size():
		var id := String(loot_items[i])
		var d: Dictionary = RDB.def(id)
		var r0 := _loot_rect(i)
		var hov := hover_btn == "loot:%d" % i
		var r := Rect2(r0.position + Vector2(0, -4.0 if hov else 0.0), r0.size)
		ci.draw_rect(Rect2(r0.position + Vector2(7, 8), r0.size), Color(0.04, 0.03, 0.06, 0.5), true)
		var rr := String(d["rar"])
		_relic_card_bg(ci, r, 20.0, rr, 6.5 if hov else 5.0)
		var rc: Color = RDB.RAR_COLOR.get(rr, COMIC.SILVER)
		ci.draw_rect(Rect2(r.position + Vector2(16, 12), Vector2(r.size.x - 32, 7)), rc, true)
		RART.badge(ci, Vector2(r.position.x + 74, r.position.y + 82), 92.0, id)
		ci.draw_string(font, Vector2(r.position.x + 140, r.position.y + 54), String(d["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, COMIC.INK)
		_rar_chip(ci, font, Vector2(r.end.x - _rar_chip_w(font, 14, rr) - 18.0, r.position.y + 30.0), 24.0, 14, rr)
		_wrap_tidy(ci, font, String(d["desc"]), Rect2(r.position.x + 140, r.position.y + 64, r.size.x - 160, 46), 16, COMIC.INK)
		_wrap_ci(ci, font, String(d["line"]), Rect2(r.position.x + 140, r.position.y + 113, r.size.x - 160, 40), 13, C_SLATE)
		if relic_full():
			ci.draw_colored_polygon(COMIC.rrect_loop(r, 20.0), Color(0.09, 0.07, 0.17, 0.30))
	_draw_held_row(ci, font, LOOT_HELD_Y)
	var note := shop_note if (shop_note_t > 0.0 and shop_note != "") else ""
	if note == "":
		note = "道具架滿了：先點架上的道具賣掉一件（點兩下賣出）" if relic_full() else "道具整場有效，不用操作　ESC 放棄"
	COMIC.ctext(ci, font, 360, 892, note, 14, COMIC.YEL if relic_full() else C_WHITE, 2.0)
	_btn(ci, LOOT_SKIP, COMIC.CREAM, "放棄，直接去補給站", 18, hover_btn == "loot_skip", 18.0)


func _loot_press(pos: Vector2) -> void:
	if LOOT_SKIP.has_point(pos):
		skip_loot()
		return
	for i in loot_items.size():
		if _loot_rect(i).has_point(pos):
			take_loot(i)
			return
	for i in relics.size():
		if _held_rect(i, LOOT_HELD_Y).has_point(pos):
			_relic_sell_click(i)
			return


# 道具說明視窗：名稱、稀有度、效果、阿撿的一句話（＋推薦派系、賣價）
func _draw_relic_tip(ci: CanvasItem, font: Font) -> void:
	if hover_relic == "":
		return
	var parts := hover_relic.split(":")
	var kind := String(parts[0])
	var i := int(parts[1])
	var id := ""
	var anchor := Vector2.ZERO
	var below := false
	match kind:
		"hud":
			if i >= relics.size() or not _hud_relic_visible() or _hud_relic_zoomed():
				return
			id = String(relics[i])
			var br := _hud_relic_rect(i)
			below = true
			anchor = Vector2(br.get_center().x, br.end.y + 4.0)
		"held":
			if i >= relics.size():
				return
			id = String(relics[i])
			var hr := _held_rect(i, _held_y())
			anchor = Vector2(hr.get_center().x, hr.position.y - 4.0)
		"shop":
			if i >= relic_shop.size():
				return
			id = String(relic_shop[i]["id"])
			var sr := _relic_shop_rect(i)
			anchor = Vector2(sr.get_center().x, sr.position.y - 4.0)
		"loot":
			return   # 戰利品卡片上已經寫完整說明
	if id == "":
		return
	if relic_tip_pos.x >= 0.0:
		anchor = relic_tip_pos
	var d: Dictionary = RDB.def(id)
	var box_w := 380.0
	var desc := String(d["desc"])
	var line := String(d["line"])
	var sub := "抗爭道具・整場有效"
	var sch: Array = d.get("schools", [])
	if not sch.is_empty():
		var names: Array = []
		for sc in sch:
			names.append(String(RDB.SCHOOL_NAME.get(String(sc), "")))
		sub += "・%s推薦" % String("、").join(names)
	var extra := ""
	if kind == "held" or (kind == "hud" and state == "shop"):
		extra = "賣回給阿撿 +%d 代幣（點兩下）" % RDB.sell_price(id)
		if RDB.is_loot(id):
			extra += "，賣掉就買不回來"
	elif kind == "shop":
		extra = "買價 %d 代幣・賣回 %d" % [RDB.price(id), RDB.sell_price(id)]
	var dl := _tidy_lines(font, desc, box_w - 30.0, 17).size()
	var ll := _tidy_lines(font, line, box_w - 30.0, 15).size()
	var box_h := 76.0 + float(dl) * 22.0 + 12.0 + float(ll) * 20.0 + (26.0 if extra != "" else 6.0)
	var x := clampf(anchor.x - box_w * 0.5, 8.0, G.VIEW_W - box_w - 8.0)
	var y := anchor.y + 14.0 if below else anchor.y - box_h - 14.0
	y = clampf(y, 8.0, G.VIEW_H - box_h - 8.0)
	var r := Rect2(x, y, box_w, box_h)
	var c: Color = d.get("color", COMIC.SILVER)
	COMIC.rrect(ci, Rect2(r.position + Vector2(0, 8), r.size), 16.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, r, 16.0, C_WHITE)
	COMIC.rrect_outline(ci, r, 16.0, COMIC.INK, 5.0)
	var tail_at := Vector2(clampf(anchor.x, r.position.x + 18.0, r.end.x - 18.0), r.position.y if below else r.end.y)
	COMIC.tail(ci, tail_at + Vector2(0, -2.0 if below else 2.0), 15.0, Vector2(0, -1) if below else Vector2(0, 1), COMIC.CREAM)
	var hd := Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, 34)
	COMIC.rrect(ci, hd, 13.0, c)
	COMIC.rrect_outline(ci, hd, 13.0, COMIC.INK, 3.0)
	var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var title_col: Color = COMIC.INK if lum > 0.62 else COMIC.CREAM
	RART.badge(ci, Vector2(hd.position.x + 19, hd.get_center().y), 26.0, id)
	COMIC.text(ci, font, Vector2(hd.position.x + 40, r.position.y + 31), String(d["name"]), 19, title_col, 0.0 if lum > 0.62 else 3.0)
	var rr := String(d["rar"])
	_rar_chip(ci, font, Vector2(r.end.x - _rar_chip_w(font, 14, rr) - 12.0, r.position.y + 10.0), 24.0, 14, rr)
	COMIC.text(ci, font, r.position + Vector2(15, 60), sub, 14, C_SLATE, 0.0)
	var ey := r.position.y + 66.0
	_wrap_tidy(ci, font, desc, Rect2(r.position.x + 15.0, ey, r.size.x - 30.0, float(dl) * 22.0 + 4.0), 17, COMIC.RED)
	var ly := ey + float(dl) * 22.0 + 10.0
	ci.draw_line(Vector2(r.position.x + 15.0, ly), Vector2(r.end.x - 15.0, ly), Color(0.09, 0.08, 0.17, 0.3), 2.0)
	_wrap_tidy(ci, font, line, Rect2(r.position.x + 15.0, ly, r.size.x - 30.0, float(ll) * 20.0 + 4.0), 15, COMIC.INK)
	if extra != "":
		COMIC.text(ci, font, Vector2(r.position.x + 15.0, r.end.y - 10.0), extra, 13, C_SLATE, 0.0)


# 送走清單（v4.52）：取代貨架區，列出牌組裡每種夥伴與張數，點一下送走一張
func _draw_sell_panel(ci: CanvasItem, font: Font) -> void:
	var pr := SELL_PANEL
	ci.draw_rect(Rect2(pr.position + Vector2(8, 9), pr.size), Color(0.03, 0.02, 0.06, 0.5), true)
	COMIC.rrect(ci, pr, 20.0, COMIC.PAPER)
	COMIC.rrect_outline(ci, pr, 20.0, COMIC.INK, 5.0)
	COMIC.ctext(ci, font, pr.get_center().x, pr.position.y + 32.0,
		"送走夥伴：付手續費，請阿撿送牠回老家", 18, COMIC.INK, 0.0)
	var why := _sell_block()
	var n_deck := _deck_size()
	var price := _sell_price()
	var info := "本次手續費 %d 代幣　牌組 %d 張" % [price, n_deck]
	var info_c := C_SLATE
	if why == "min":
		info = "牌組已經空了，沒有夥伴可送"
		info_c = COMIC.RED
	elif why == "broke":
		info = "手續費 %d 代幣，還差 %d" % [price, price - coin_total]
		info_c = COMIC.RED
	COMIC.ctext(ci, font, pr.get_center().x, pr.position.y + 58.0, info, 14, info_c, 0.0)
	var ids := _sell_ids()
	var cnt := _deck_counts()
	for i in ids.size():
		var id := String(ids[i])
		var r0 := _sell_rect(i, ids.size())
		var hov := hover_btn == "sell:%d" % i
		var r := Rect2(r0.position + Vector2(0, -3.0 if hov else 0.0), r0.size)
		var d: Dictionary = DB.def(id)
		ci.draw_rect(Rect2(r0.position + Vector2(4, 5), r0.size), Color(0.04, 0.03, 0.06, 0.35), true)
		COMIC.rrect(ci, r, 12.0, C_WHITE)
		COMIC.rrect_outline(ci, r, 12.0, COMIC.INK, 4.5 if hov else 3.0)
		# 圖示＋名字（格子小時字跟著縮）
		var isz := clampf(r.size.y / 72.0, 0.55, 1.35)
		_draw_icon(ci, id, Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.40), isz)
		var nm := String(d["name"])
		var fs := 15
		while fs > 9 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 12.0:
			fs -= 1
		COMIC.ctext(ci, font, r.get_center().x, r.end.y - 9.0, nm, fs, COMIC.INK, 0.0)
		# 張數徽章
		var br := Rect2(r.end.x - 40.0, r.position.y + 5.0, 34.0, 20.0)
		COMIC.rrect(ci, br, 10.0, COMIC.YEL)
		COMIC.rrect_outline(ci, br, 10.0, COMIC.INK, 2.0)
		COMIC.ctext(ci, font, br.get_center().x, br.position.y + 15.0, "×%d" % int(cnt.get(id, 0)), 12, COMIC.INK, 0.0)
		if why != "":
			ci.draw_colored_polygon(COMIC.rrect_loop(r, 12.0), Color(0.09, 0.07, 0.17, 0.42))


# 浣熊阿撿（v4.43）：灰色圓臉＋黑色眼罩＋奶油口鼻＋條紋尾巴，平塗粗框、硬陰影；talk 時嘴巴張開
func _draw_raccoon(ci: CanvasItem, c: Vector2, r: float, talk: bool) -> void:
	var fur := Color("#9b95ad")
	var dark := Color("#3b3552")
	var shadow := Color(0.03, 0.02, 0.06, 0.5)
	# 尾巴：從右下方翹起，灰黑相間
	var tail_c := c + Vector2(r * 0.95, r * 0.55)
	for k in 4:
		var tc := tail_c + Vector2(float(k) * r * 0.16, -float(k) * r * 0.30)
		COMIC.disc(ci, tc, r * 0.30, dark if k % 2 == 0 else fur, 3.0)
	# 耳朵
	for sx in [-1.0, 1.0]:
		var ear := PackedVector2Array([c + Vector2(sx * r * 0.88, -r * 0.30), c + Vector2(sx * r * 0.72, -r * 1.08),
			c + Vector2(sx * r * 0.22, -r * 0.78)])
		COMIC.poly(ci, ear, fur, 3.5)
		var inner := PackedVector2Array([c + Vector2(sx * r * 0.74, -r * 0.42), c + Vector2(sx * r * 0.68, -r * 0.88),
			c + Vector2(sx * r * 0.38, -r * 0.70)])
		ci.draw_colored_polygon(inner, dark)
	# 頭（硬陰影＋粗框）
	ci.draw_circle(c + Vector2(5, 6), r + 4.0, shadow)
	COMIC.disc(ci, c, r, fur, 4.0)
	# 白色額紋與口鼻
	COMIC.poly(ci, PackedVector2Array([c + Vector2(-r * 0.16, -r * 0.92), c + Vector2(r * 0.16, -r * 0.92),
		c + Vector2(r * 0.08, -r * 0.30), c + Vector2(-r * 0.08, -r * 0.30)]), COMIC.CREAM, 0.0)
	# 眼罩：左右兩片黑色斜橢圓連成強盜面具
	var mask := PackedVector2Array()
	for i in 21:
		var t := float(i) / 20.0
		mask.append(c + Vector2(lerpf(-r * 0.92, r * 0.92, t), -r * 0.20 - sin(t * PI) * r * 0.06))
	for i in 21:
		var t := 1.0 - float(i) / 20.0
		var dip := r * 0.26 if absf(t - 0.5) > 0.12 else r * 0.06
		mask.append(c + Vector2(lerpf(-r * 0.92, r * 0.92, t), r * 0.06 + dip * 0.5))
	ci.draw_colored_polygon(mask, dark)
	for sx in [-1.0, 1.0]:
		var ep := c + Vector2(sx * r * 0.40, -r * 0.06)
		COMIC.disc(ci, ep, r * 0.17, COMIC.CREAM, 2.5)
		ci.draw_circle(ep + Vector2(sx * r * 0.04, r * 0.02), r * 0.08, COMIC.INK)
	# 口鼻
	var muz := c + Vector2(0, r * 0.46)
	COMIC.disc(ci, muz, r * 0.34, COMIC.CREAM, 3.0)
	COMIC.poly(ci, PackedVector2Array([muz + Vector2(-r * 0.13, -r * 0.16), muz + Vector2(r * 0.13, -r * 0.16),
		muz + Vector2(0, -r * 0.02)]), COMIC.INK, 0.0)
	if talk and int(float(Time.get_ticks_msec()) / 110.0) % 2 == 0:
		ci.draw_circle(muz + Vector2(0, r * 0.14), r * 0.11, Color("#7a1f3d"))
		ci.draw_arc(muz + Vector2(0, r * 0.14), r * 0.11, 0.0, TAU, 14, COMIC.INK, 2.0)
	else:
		ci.draw_line(muz + Vector2(-r * 0.14, r * 0.10), muz + Vector2(0, r * 0.16), COMIC.INK, 2.5)
		ci.draw_line(muz + Vector2(r * 0.14, r * 0.10), muz + Vector2(0, r * 0.16), COMIC.INK, 2.5)


func _result_popup(ci: CanvasItem, font: Font, box: Rect2, title: String, accent: Color,
		tsize: int) -> Rect2:
	COMIC.rrect(ci, Rect2(box.position + Vector2(0, 10), box.size), 28.0, Color(0.02, 0.02, 0.05, 0.55))
	COMIC.rrect(ci, box, 28.0, C_WHITE)
	COMIC.rrect_outline(ci, box, 28.0, COMIC.INK, 6.0)
	var hdr := Rect2(box.position.x + 6, box.position.y + 6, box.size.x - 12, 64)
	COMIC.rrect(ci, hdr, 22.0, accent)
	COMIC.rrect_outline(ci, hdr, 22.0, COMIC.INK, 3.0)
	COMIC.ctext(ci, font, box.get_center().x, hdr.position.y + 44, title, tsize, C_WHITE, 3.0)
	var ip := Rect2(box.position.x + 14, box.position.y + 84, box.size.x - 28, box.size.y - 100)
	COMIC.rrect(ci, ip, 16.0, Color("#e9e6f4"))
	COMIC.rrect_outline(ci, ip, 16.0, C_INK, 3.0)
	return ip


func _draw_levelclear(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	var ip := _result_popup(ci, font, Rect2(110, 390, 500, 280), "%s解放！" % area_name(level), COMIC.RED, 26)
	COMIC.ctext(ci, font, 360, ip.position.y + 38, "本關分數 %d ／ %d" % [int(level_score), int(target)],
		22, C_INK, 0.0)
	var bs_s := "%d 隻小豬：%s" % [ball_scores.size(), _scores_text()]
	COMIC.ctext(ci, font, 360, ip.position.y + 66, bs_s, _fit_fs(font, bs_s, ip.size.x - 20.0, 12), COMIC.INK, 0.0)
	COMIC.ctext(ci, font, 360, ip.position.y + 94, "最高接力 %d" % score.combo_best, 15, COMIC.RED, 0.0)
	COMIC.ctext(ci, font, 360, ip.position.y + 120, "本關搶回 %d 代幣・持有 %d" % [coin_taken, coin_total],
		13, C_INK, 0.0)
	COMIC.ctext(ci, font, 360, ip.position.y + 146, "點畫面繼續", 12, C_SLATE, 0.0)
	# 倒數條：剩多久自動進商店
	var k := clampf(1.0 - state_t / LEVELCLEAR_WAIT, 0.0, 1.0)
	var bar := Rect2(210, ip.position.y + 158, 300, 8)
	ci.draw_rect(bar, Color("#cfc9e2"), true)
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), C_NEON, true)
	ci.draw_rect(bar, C_INK, false, 2.0)


func _draw_over(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	var ip := _result_popup(ci, font, Rect2(90, 390, 540, 290), "起 義 失 敗", COMIC.RED, 28)
	COMIC.ctext(ci, font, 360, ip.position.y + 38, ENDING_LOSE, 17, COMIC.RED, 0.0)
	COMIC.ctext(ci, font, 360, ip.position.y + 76, "第 %d 關 %s　分數 %d ／ %d" % [level, area_name(level), int(level_score), int(target)],
		16, C_INK, 0.0)
	var bs_s := "%d 隻小豬：%s" % [ball_scores.size(), _scores_text()]
	COMIC.ctext(ci, font, 360, ip.position.y + 108, bs_s, _fit_fs(font, bs_s, ip.size.x - 20.0, 12), COMIC.INK, 0.0)
	var lv_s := "歷關分數 %s" % _levels_text()
	COMIC.ctext(ci, font, 360, ip.position.y + 140, lv_s, _fit_fs(font, lv_s, ip.size.x - 20.0, 11, 7), C_SLATE, 0.0)
	COMIC.ctext(ci, font, 360, ip.position.y + 166, "小豬被抓回農場了……", 12, C_SLATE, 0.0)
	_draw_result_buttons(ci, "再起義一次")


func _draw_allclear(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	# 勝利結局（STORY.md 8.1）
	var ip := _result_popup(ci, font, Rect2(50, 296, 620, 394), "全 園 解 放", COMIC.YEL, 30)
	var ly := ip.position.y + 34.0
	for i in ENDING_WIN.size():
		var line := String(ENDING_WIN[i])
		var hl := line.begins_with("「")
		COMIC.ctext(ci, font, 360, ly, line, 20 if hl else 16, COMIC.RED if hl else C_INK, 0.0)
		ly += 40.0 if hl else 32.0
		if i == 2 or i == 3:
			ly += 4.0
	ci.draw_line(Vector2(ip.position.x + 30, ly - 6.0), Vector2(ip.end.x - 30, ly - 6.0), Color(0.09, 0.08, 0.17, 0.3), 2.0)
	COMIC.ctext(ci, font, 360, ly + 22.0, "%d 關全破　最高接力 %d　牌庫 %d 張" % [LEVELS, score.combo_best,
		deck.draw_pile.size() + deck.discard_pile.size()], 13, C_SLATE, 0.0)
	var lv_s := "歷關分數 %s" % _levels_text()
	COMIC.ctext(ci, font, 360, ly + 46.0, lv_s, _fit_fs(font, lv_s, ip.size.x - 20.0, 11, 7), C_INK, 0.0)
	_draw_result_buttons(ci, "再玩一輪")


# 失敗／全破共用的兩顆按鈕：主按鈕（冷光青）重開、次要（奶油）回封面換流派
func _draw_result_buttons(ci: CanvasItem, retry_label: String) -> void:
	_btn(ci, RES_RETRY, COMIC.SKY, retry_label, 18, hover_btn == "retry")
	_btn(ci, RES_MENU, COMIC.CREAM, "換派系", 18, hover_btn == "menu")


func _levels_text() -> String:
	var parts: Array = []
	for s in level_scores:
		parts.append(str(int(s)))
	return "[" + ", ".join(parts) + "]"


func _scores_text() -> String:
	var parts: Array = []
	for s in ball_scores:
		parts.append(str(int(s)))
	return " / ".join(parts)


func _draw_debug(ci: CanvasItem, font: Font) -> void:
	var lines := [
		"F1 DEBUG  fps=%d" % Engine.get_frames_per_second(),
		"state=%s  balls=%d  parts=%d" % [state, balls.alive_count(), board.part_count()],
		"hits=%d  splits=%d  combo=%d  ballx=%.2f" % [total_hits, total_splits, score.combo, score.ball_mult],
		("deal=%d discard=%d placed_cards=%d" % [deck.draw_pile.size(), deck.discard_pile.size(), _placed_cards()])
			if deck != null else "deal=- discard=- placed_cards=-",
	]
	ci.draw_rect(Rect2(28, 146, 300, 76), Color(0, 0, 0, 0.65), true)
	for i in lines.size():
		ci.draw_string(font, Vector2(36, 162 + i * 16), String(lines[i]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7fe6c8"))
	# 佔格框（旋轉後的邊界框）方便檢查斜擺零件的吃格範圍
	for p in board.parts:
		if not board.alive(p):
			continue
		var rr: Rect2 = board.raw_rect_of(p)
		ci.draw_rect(rr, Color(0.18, 0.84, 1.0, 0.10), true)
		ci.draw_rect(rr, Color(0.18, 0.84, 1.0, 0.55), false, 2.0)


func _placed_cards() -> int:
	var n := 0
	for p in board.parts:
		if board.alive(p) and not bool(p.get("seed", false)):
			n += 1
	return n


# =====================================================================
# 繪圖工具
# =====================================================================
func _get_ui_font() -> Font:
	if ui_font == null and ResourceLoader.exists(UI_FONT_PATH):
		var f = load(UI_FONT_PATH)
		if f is Font:
			ui_font = f
	if ui_font == null:
		return ThemeDB.fallback_font
	return ui_font


func _text(ci: CanvasItem, font: Font, x: float, y: float, s: String, size: int, col: Color) -> void:
	ci.draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _ctext(font: Font, cx: float, y: float, s: String, size: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _ctext_ci(ci: CanvasItem, font: Font, cx: float, y: float, s: String, size: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(font, Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _wrap_ci(ci: CanvasItem, font: Font, text: String, box: Rect2, size: int, col: Color) -> void:
	var line := ""
	var y := box.position.y + float(size) + 4.0
	for ch in text:
		if ch == "\n":   # 明確換段（_count_lines 用同樣的規則算行數）
			ci.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			y += float(size) + 5.0
			line = ""
			continue
		var probe := line + ch
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > box.size.x:
			ci.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			y += float(size) + 5.0
			line = ch
		else:
			line = probe
	if line != "":
		ci.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# 道具說明與名冊夥伴卡用的斷行：數字（×1.15、+60）不拆開，標點不落在行首、（「× 不留在行尾；"\n" 明確換段
func _tidy_lines(font: Font, text: String, width: float, size: int) -> PackedStringArray:
	if text.contains("\n"):
		var all := PackedStringArray()
		for seg in text.split("\n"):
			all.append_array(_tidy_lines(font, seg, width, size) if seg != "" else PackedStringArray([""]))
		return all
	var words := PackedStringArray()
	var glue := false   # 下一個字要黏在前一塊後面
	var prev_num := false
	for ch in text:
		var num := "0123456789.+-%×".contains(ch)
		if not words.is_empty() and (glue or (num and prev_num) or "，。、；：！？）」…%°".contains(ch)):
			words[words.size() - 1] += ch
		else:
			words.append(ch)
		glue = "（「×".contains(ch)
		prev_num = num
	var out := PackedStringArray()
	var line := ""
	for wd in words:
		if line != "" and font.get_string_size(line + wd, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			out.append(line)
			line = wd.strip_edges(true, false)
		else:
			line += wd
	if line != "":
		out.append(line)
	return out


func _wrap_tidy(ci: CanvasItem, font: Font, text: String, box: Rect2, size: int, col: Color) -> void:
	var y := box.position.y + float(size) + 4.0
	for line in _tidy_lines(font, text, box.size.x, size):
		ci.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		y += float(size) + 5.0


func _add_fx(pos: Vector2, vel: Vector2, life: float, color: Color, size: float, kind: String) -> void:
	if fx.size() >= FX_MAX:
		fx.remove_at(0)
	fx.append({"p": pos, "v": vel, "t": 0.0, "life": life, "c": color, "s": size, "k": kind})


func _add_float(pos: Vector2, text: String, color: Color, size: int) -> void:
	if test_mode:
		tools.on_float(text)
	if floaters.size() >= 70:
		floaters.remove_at(0)
	# 同一點的浮字往上疊，避免「+13／+22／+4」疊成一團
	var stack := 0
	for q in floaters:
		if q["p"].distance_to(pos) < 42.0 and float(q["t"]) < 0.55:
			stack += 1
	floaters.append({"p": pos + Vector2(0, -14.0 * float(mini(stack, 3))), "text": text,
		"c": color, "s": size, "t": 0.0, "life": 0.9})


# 漫畫音效字：撞到零件時噴出的 POW!／BAM! 之類
const SFX_WORDS := ["POW!", "BAM!", "ZAP!", "BONK!", "SMACK!", "BIFF!", "WHAM!"]

func _add_sfx(pos: Vector2, word: String = "", color: Color = Color("#ffd23f"), size: int = 22) -> void:
	if _time_locked():
		return   # 固定種子：抽不抽亂數要看上一個字飄多久了，跟畫面幀有關
	if sfx_words.size() >= 24:
		sfx_words.remove_at(0)
	# 太靠近剛噴出的音效字就略過，避免兩個字疊在一起看不清
	for q in sfx_words:
		if q["p"].distance_to(pos) < 72.0 and float(q["t"]) < 0.30:
			return
	var w := word
	if w == "":
		w = String(SFX_WORDS[randi() % SFX_WORDS.size()])
	sfx_words.append({"p": pos, "w": w, "c": color, "s": size,
		"t": 0.0, "life": 0.55, "r": randf_range(-0.22, 0.22)})


# =====================================================================
# 內嵌節點
# =====================================================================
class FxLayer extends Node2D:
	const C = preload("res://scripts/v4/comic.gd")
	const HZ = preload("res://scripts/v4/hazard_art.gd")
	var items: Array = []
	var zaps: Array = []

	func _draw() -> void:
		for z in zaps:
			HZ.zap(self, z)
		for q in items:
			var life: float = q["life"]
			var k := clampf(1.0 - float(q["t"]) / life, 0.0, 1.0)
			var c: Color = q["c"]
			var col := Color(c.r, c.g, c.b, c.a * k)
			var p: Vector2 = q["p"]
			match String(q["k"]):
				"ring":
					var grow := 1.0 - k
					draw_arc(p, float(q["s"]) * (0.22 + grow), 0.0, TAU, 30, col, 1.5 + 2.5 * k)
				"spark":
					var tail: Vector2 = p - (q["v"] as Vector2) * 0.045
					draw_line(p, tail, Color(c.r, c.g, c.b, 0.75 * k), 1.6 + 1.4 * k)
					draw_circle(p, 2.0, Color(1, 1, 1, 0.8 * k))
				"flame":
					var rr := float(q["s"]) * (0.34 + 0.55 * k)
					draw_circle(p, rr * 1.7, Color(c.r, c.g, c.b, 0.18 * k))
					draw_circle(p, rr, Color(c.r, c.g, c.b, 0.55 * k))
					draw_circle(p, rr * 0.42, Color(1.0, 0.96, 0.78, 0.62 * k))
				"burst":
					# 漫畫爆炸：星形輪廓往外擴散
					var pts := C.burst(p, float(q["s"]) * (0.35 + 0.65 * (1.0 - k)), 10, 0.58)
					draw_polyline(pts, col, 3.0)
				"star":
					var st := C.star(p, float(q["s"]) * (0.3 + 0.7 * (1.0 - k)), float(q["s"]) * 0.45, 5)
					draw_colored_polygon(st, col)
					draw_polyline(st, Color(0.08, 0.05, 0.06, k), 2.0)
				"speed":
					# 速度線：沿撞擊反方向的三條長線
					var d: Vector2 = (q["v"] as Vector2).normalized()
					if d == Vector2.ZERO:
						d = Vector2.UP
					var nrm := Vector2(-d.y, d.x)
					var l := float(q["s"])
					for i in 3:
						var off := nrm * (float(i) - 1.0) * 9.0
						draw_line(p + off, p + d * l * k + off, Color(c.r, c.g, c.b, 0.85 * k), 2.4)
				_:
					draw_circle(p, float(q["s"]) * (0.35 + 0.65 * k), Color(c.r, c.g, c.b, 0.5 * k))
					draw_circle(p, float(q["s"]) * 0.3, Color(1, 1, 1, 0.8 * k))


# 圖鑑頁：把 26 種零件與 12 種球種整理成卡片牆（滑鼠可換頁）
# 圖鑑的動物順序：依 空 → 陸 → 海 排，同區照資料表順序
func _codex_part_ids() -> Array:
	var out: Array = []
	for rg in DB.REGION_ORDER:
		for id in DB.card_ids():
			if DB.region_of(String(id)) == String(rg):
				out.append(id)
	return out


func _codex_items() -> Array:
	if codex_tab == 2:
		return _codex_relic_ids()
	return _codex_part_ids() if codex_tab == 0 else BDB.TYPES.keys()


# 圖鑑的抗爭道具順序：普通 → 少見 → 稀有 → 專屬 → 傳說，同稀有度照資料表順序
func _codex_relic_ids() -> Array:
	var out: Array = []
	for rr in RDB.RARITIES:
		for id in RDB.ids():
			if RDB.rar(String(id)) == String(rr):
				out.append(String(id))
	return out


# 開名冊：一律從夥伴頁頂端開始
func _codex_open() -> void:
	codex_back = state
	codex_tab = 0
	cdx_scroll = 0.0
	cdx_grab = ""
	hover_codex = -1
	state = "codex"
	queue_redraw()


func _codex_parts_on() -> bool:
	return state == "codex" and codex_tab == 0


func _codex_style() -> Dictionary:
	return CDX_P_WIDE if cdx_cols == 1 else CDX_P_TALL


func _codex_card_w() -> float:
	return floorf((CDX_P_FULL - CDX_P_GAP.x * float(cdx_cols - 1)) / float(cdx_cols))


# 夥伴頁排版：每張卡的說明斷行、所在列的位置與高度（同列對齊最高的那張）
func _codex_part_layout() -> Dictionary:
	if not cdx_layout.is_empty():
		return cdx_layout
	var font := _get_ui_font()
	var st := _codex_style()
	var at: Vector2 = st["desc"]
	var lines: Array = []
	for id in _codex_part_ids():
		lines.append(_tidy_lines(font, String(DB.def(String(id))["desc"]), _codex_card_w() - at.x - CDX_P_PAD, int(st["fs"])))
	var rows: Array = []   # 每列 Vector2(內容座標 y, 高)
	var y := CDX_Y - CDX_VIEW.position.y
	for i in range(0, lines.size(), cdx_cols):
		var n := 1
		for ln in lines.slice(i, i + cdx_cols):
			n = maxi(n, (ln as PackedStringArray).size())
		var h := maxf(float(st["min_h"]), at.y + float(n) * float(st["line"]) + 12.0)
		rows.append(Vector2(y, h))
		y += h + CDX_P_GAP.y
	cdx_layout = {"lines": lines, "rows": rows, "height": y}
	return cdx_layout


func _codex_scroll_max() -> float:
	return maxf(0.0, float(_codex_part_layout()["height"]) - CDX_VIEW.size.y)


# 捲到指定位置（夾在頭尾之間）；卡片換了位置，原本的說明視窗先收掉
func _codex_scroll_to(v: float) -> void:
	cdx_scroll = roundf(clampf(v, 0.0, _codex_scroll_max()))
	hover_codex = -1
	queue_redraw()


# 卷軸滑塊：長度＝可視比例，最短 70 px 才好抓
func _codex_thumb() -> Rect2:
	var mx := _codex_scroll_max()
	var h := maxf(70.0, CDX_BAR.size.y * CDX_VIEW.size.y / (CDX_VIEW.size.y + mx))
	var k := cdx_scroll / mx if mx > 0.0 else 0.0
	return Rect2(CDX_BAR.position + Vector2(0, (CDX_BAR.size.y - h) * k), Vector2(CDX_BAR.size.x, h))


func _codex_press(pos: Vector2) -> void:
	cdx_grab = ""
	cdx_grab_pos = pos
	if CDX_VIEW.has_point(pos):
		cdx_grab = "press"
		cdx_grab_from = cdx_scroll
	elif CDX_BAR_HIT.has_point(pos) and _codex_scroll_max() > 0.0:
		# 按在滑塊上＝從抓的地方拖；按在軌道上＝滑塊中心跳到指標再拖
		var th := _codex_thumb()
		cdx_grab = "bar"
		cdx_grab_from = pos.y - th.position.y if pos.y >= th.position.y and pos.y <= th.end.y else th.size.y * 0.5
		_codex_drag(pos)


func _codex_drag(pos: Vector2) -> void:
	if cdx_grab == "bar":
		var run := CDX_BAR.size.y - _codex_thumb().size.y
		_codex_scroll_to((pos.y - cdx_grab_from - CDX_BAR.position.y) / run * _codex_scroll_max())
		return
	if cdx_grab == "press" and pos.distance_to(cdx_grab_pos) > TAP_MAX_DIST:
		cdx_grab = "drag"
	if cdx_grab == "drag":
		_codex_scroll_to(cdx_grab_from + cdx_grab_pos.y - pos.y)


# 放開：沒超過位移門檻才算輕點（顯示那張卡的說明）；捲動過的放開不觸發任何東西
func _codex_release(pos: Vector2) -> void:
	if state == "codex":
		_codex_drag(pos)
	var tap := cdx_grab == "press"
	cdx_grab = ""
	if tap:
		_update_hover(pos)
	else:
		hover_btn = _btn_at(pos)


# 名冊卡片位置：夥伴頁 cdx_cols 欄、依捲動量位移；球種頁 3 欄大卡、道具頁 4 欄小卡，列數變多時自動壓矮
func _codex_rect(i: int, n: int) -> Rect2:
	if codex_tab == 0:
		var row: Vector2 = _codex_part_layout()["rows"][i / cdx_cols]
		return Rect2(CDX_P_X + float(i % cdx_cols) * (_codex_card_w() + CDX_P_GAP.x),
			CDX_VIEW.position.y + row.x - cdx_scroll, _codex_card_w(), row.y)
	var cols := CDX_COLS
	var cw := CDX_W
	var chh := CDX_H
	var gap := CDX_GAP
	var x0 := CDX_X
	if codex_tab == 1:
		cols = 3
		cw = 220.0
		chh = 190.0
		gap = 8.0
		x0 = 24.0
	var rows := maxi(1, int(ceil(float(n) / float(cols))))
	chh = minf(chh, (CDX_BOTTOM - CDX_Y) / float(rows) - gap)
	return Rect2(x0 + float(i % cols) * (cw + gap), CDX_Y + float(i / cols) * (chh + gap), cw, chh)


func _codex_at(pos: Vector2) -> int:
	if codex_tab == 0 and not CDX_VIEW.has_point(pos):
		return -1   # 捲到標題或按鈕底下的部分不算
	var items := _codex_items()
	for i in items.size():
		if _codex_rect(i, items.size()).has_point(pos):
			return i
	return -1


func _draw_codex(ci: CanvasItem, font: Font) -> void:
	_page_bg(ci)
	# 標題：小爆星當底，霧白緞帶壓在上面（字才不會被星角切到）
	var head := COMIC.burst(Vector2(360, 98), 64.0, 12, 0.58, 0.06)
	ci.draw_set_transform(Vector2(7, 7))
	ci.draw_colored_polygon(head, Color(0.03, 0.02, 0.05, 0.35))
	ci.draw_set_transform(Vector2.ZERO)
	COMIC.poly(ci, head, COMIC.YEL, 4.0)
	var band := Rect2(150, 96, 420, 44)
	COMIC.rrect(ci, Rect2(band.position + Vector2(0, 6), band.size), 22.0, Color(0.03, 0.02, 0.06, 0.5))
	COMIC.rrect(ci, band, 22.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, band, 22.0, COMIC.INK, 4.0)
	var n_parts := DB.card_ids().size()  # 場地石頭不列入
	var n_balls := BDB.TYPES.size()
	var n_relics := RDB.ids().size()
	var title := "陣線名冊　%d 位夥伴" % n_parts
	var sub := "鳥園在天上、草原區在陸地、水族館在海裡　滑過卡片看加入理由"
	if codex_tab == 2:
		title = "抗爭道具　%d 件" % n_relics
		sub = "阿撿把紀念品店的園方周邊改造成道具：整場有效、不用操作　滑過卡片看阿撿怎麼說"
	elif codex_tab == 1:
		title = "小豬名冊　%d 隻" % n_balls
		sub = "開局 %d 隻都是%s，其餘 %d 種到地下補給站特訓" % [BALLS_PER_LEVEL, _ball_short(BDB.BASIC), n_balls - 1]
	COMIC.ctext(ci, font, 360, 126, title, 22, COMIC.RED, 0.0)
	COMIC.ctext(ci, font, 360, 172, sub, 16 if codex_tab == 0 else 11, Color(1, 1, 1, 0.82), 1.2)
	if codex_tab == 0:
		_draw_codex_bar(ci)   # 夥伴卡片在會裁切的 codex_list 層畫（_draw_codex_parts）
	var items: Array = _codex_items() if codex_tab != 0 else []
	for i in items.size():
		var r := _codex_rect(i, items.size())
		var cw := r.size.x
		var chh := r.size.y
		if r.end.y > CDX_BOTTOM + 2.0:
			continue
		var id := String(items[i])
		var nm := ""
		var desc := ""
		var sub2 := ""
		ci.draw_rect(Rect2(r.position + Vector2(5, 6), r.size), Color(0.03, 0.02, 0.05, 0.32), true)
		if codex_tab == 2:
			_draw_codex_relic(ci, font, r, id, hover_codex == i)
			continue
		COMIC.rrect(ci, r, 14.0, C_WHITE)
		COMIC.rrect_outline(ci, r, 14.0, COMIC.INK, 3.5)
		var bd: Dictionary = BDB.def(id)
		nm = _ball_name(id)
		desc = String(bd["desc"])
		sub2 = "小豬・%s" % ("帶頭" if id == BDB.BASIC else "特訓")
		ci.draw_rect(Rect2(r.position + Vector2(9, 8), Vector2(r.size.x - 18, 4)),
			COMIC.SKY if id == BDB.BASIC else COMIC.RED, true)
		# 小豬的耳朵與道具會超出圓身約 1.4 倍半徑，縮小一點避免壓到名稱
		PIG.draw_pig(ci, r.position + Vector2(36, 60), 20.0, String(id))
		var tx := r.position.x + 68.0
		var nfs := 17
		while nfs > 9 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > cw - 78.0:   # 名稱從 68 開始，右邊留 10 px
			nfs -= 1
		ci.draw_string(font, Vector2(tx, r.position.y + 34), nm,
			HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, COMIC.INK)
		ci.draw_string(font, Vector2(tx, r.position.y + 49), sub2,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, C_SLATE)
		_wrap_ci(ci, font, desc, Rect2(r.position.x + 12, r.position.y + 96, cw - 24, chh - 104.0), 11, COMIC.INK)
	# 分頁與返回
	var tabs := [[CDX_TAB_PARTS, "夥伴 %d" % n_parts, 0], [CDX_TAB_BALLS, "小豬 %d" % n_balls, 1],
		[CDX_TAB_RELICS, "道具 %d" % n_relics, 2]]
	for t in tabs:
		var rr: Rect2 = t[0]
		var on := codex_tab == int(t[2])
		COMIC.rrect(ci, Rect2(rr.position + Vector2(0, 6), rr.size), 15.0, Color(0.03, 0.02, 0.06, 0.5))
		COMIC.rrect(ci, rr, 15.0, COMIC.SKY if on else COMIC.CREAM)
		COMIC.rrect_outline(ci, rr, 15.0, COMIC.INK, 4.0)
		COMIC.ctext(ci, font, rr.get_center().x, rr.position.y + 32, String(t[1]), 17, COMIC.INK, 0.0)
	COMIC.rrect(ci, Rect2(CDX_BACK.position + Vector2(0, 6), CDX_BACK.size), 15.0, Color(0.03, 0.02, 0.06, 0.5))
	COMIC.rrect(ci, CDX_BACK, 15.0, COMIC.RED)
	COMIC.rrect_outline(ci, CDX_BACK, 15.0, COMIC.INK, 4.0)
	COMIC.ctext(ci, font, CDX_BACK.get_center().x, CDX_BACK.position.y + 32, "返回", 17, COMIC.CREAM, 0.0)
	var foot := "點分頁切換　ESC／C 返回　選派系／補給站頁按 C 開名冊"
	if codex_tab == 2 and hover_codex >= 0 and hover_codex < items.size():
		var hd: Dictionary = RDB.def(String(items[hover_codex]))
		foot = "%s：%s" % [String(hd.get("name", "")), String(hd.get("line", ""))]
		COMIC.ctext(ci, font, 360, CDX_FOOT_Y, foot, 13, COMIC.YEL, 1.6)
	else:
		COMIC.ctext(ci, font, 360, CDX_FOOT_Y, foot, 16 if codex_tab == 0 else 11, Color(1, 1, 1, 0.6), 1.2)


# 夥伴頁的卡片（畫在 codex_list 上，超出 CDX_VIEW 的部分由畫布裁掉）
func _draw_codex_parts(ci: CanvasItem) -> void:
	var font := _get_ui_font()
	var lay := _codex_part_layout()
	var ids := _codex_part_ids()
	var st := _codex_style()
	var fs := int(st["fs"])
	for i in ids.size():
		var r := _codex_rect(i, ids.size())
		if not r.grow(8.0).intersects(CDX_VIEW):
			continue
		var id := String(ids[i])
		var d: Dictionary = DB.def(id)
		ci.draw_colored_polygon(COMIC.rrect_loop(Rect2(r.position + Vector2(5, 6), r.size), 14.0), Color(0.03, 0.02, 0.05, 0.5))
		COMIC.rrect(ci, r, 14.0, C_WHITE)
		COMIC.rrect_outline(ci, r, 14.0, COMIC.INK, 4.0)
		var rar := _rar_color(String(d.get("rarity", "common")))
		var sub := "%s・%s" % [DB.region_label(id), String(d.get("cat", "夥伴"))]
		var nm := String(d["name"])
		if cdx_cols == 1:
			# 橫式卡：左緣稀有度條、區域色圖示格；右側第一行是名稱・分類・派遣點，下面是說明
			ci.draw_rect(Rect2(r.position + Vector2(9, 12), Vector2(6, r.size.y - 24)), rar, true)
			var tile := Rect2(r.position + Vector2(22, 11), Vector2(56, 56))
			COMIC.rrect(ci, tile, 10.0, DB.region_color(id))
			COMIC.rrect_outline(ci, tile, 10.0, COMIC.INK, 3.0)
			_draw_icon(ci, id, tile.get_center(), 1.3)
			ci.draw_string(font, r.position + Vector2(90, 30), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, CDX_P_WIDE_NAME, COMIC.INK)
			var nw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, CDX_P_WIDE_NAME).x
			ci.draw_string(font, r.position + Vector2(100 + nw, 29), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, CDX_P_WIDE_SUB, C_SLATE)
			var dp := "派遣 %d 點" % DB.dp(id)
			var dw := font.get_string_size(dp, HORIZONTAL_ALIGNMENT_LEFT, -1, CDX_P_WIDE_SUB).x
			ci.draw_string(font, Vector2(r.end.x - 16.0 - dw, r.position.y + 29), dp, HORIZONTAL_ALIGNMENT_LEFT, -1, CDX_P_WIDE_SUB, COMIC.RED)
		else:
			ci.draw_rect(Rect2(r.position + Vector2(12, 8), Vector2(r.size.x - 24, 6)), rar, true)
			_draw_icon(ci, id, r.position + Vector2(38, 44), 1.4)
			ci.draw_string(font, r.position + Vector2(74, 53), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, COMIC.INK)
			ci.draw_string(font, r.position + Vector2(CDX_P_PAD, 88), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_SLATE)
		var p: Vector2 = r.position + st["desc"] + Vector2(0, fs + 1)
		for ln in lay["lines"][i]:
			ci.draw_string(font, p, ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COMIC.INK)
			p.y += float(st["line"])
		if hover_codex == i:
			COMIC.rrect_outline(ci, r, 14.0, COMIC.SKY, 4.0)


# 夥伴頁卷軸：深色軌道＋冷光青滑塊，停在上面或拖著時外框加粗
func _draw_codex_bar(ci: CanvasItem) -> void:
	if _codex_scroll_max() <= 0.0:
		return
	COMIC.rrect(ci, CDX_BAR, 10.0, COMIC.DEEP)
	COMIC.rrect_outline(ci, CDX_BAR, 10.0, COMIC.INK, 4.0)
	var th := _codex_thumb()
	COMIC.rrect(ci, th, 10.0, COMIC.SKY)
	COMIC.rrect_outline(ci, th, 10.0, COMIC.INK, 5.5 if hover_btn == "cdx_bar" else 4.0)
	for k in 3:
		var gy := th.get_center().y + (float(k) - 1.0) * 8.0
		ci.draw_line(Vector2(th.position.x + 6.0, gy), Vector2(th.end.x - 6.0, gy), COMIC.INK, 2.5)


# v4.67 圖鑑道具卡：徽章＋名稱＋稀有度・價格＋效果；持有中的標一個小牌
func _draw_codex_relic(ci: CanvasItem, font: Font, r: Rect2, id: String, hov: bool) -> void:
	var d: Dictionary = RDB.def(id)
	var rr := String(d.get("rar", "common"))
	_relic_card_bg(ci, r, 14.0, rr, 3.5)
	ci.draw_rect(Rect2(r.position + Vector2(10, 8), Vector2(r.size.x - 20, 5)), RDB.RAR_COLOR.get(rr, COMIC.SILVER), true)
	RART.badge(ci, Vector2(r.position.x + 29, r.position.y + 36), 34.0, id)
	var nm := String(d.get("name", ""))
	var nfs := 14
	while nfs > 9 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > r.size.x - 58.0:
		nfs -= 1
	ci.draw_string(font, Vector2(r.position.x + 53, r.position.y + 32), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, COMIC.INK)
	var chw := _rar_chip(ci, font, r.position + Vector2(53, 38), 15.0, 10, rr)
	var sub := "魔王戰利品" if RDB.is_loot(id) else "%d 代幣" % RDB.price(id)
	ci.draw_string(font, Vector2(r.position.x + 58 + chw, r.position.y + 49), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_SLATE)
	_wrap_tidy(ci, font, String(d.get("desc", "")), Rect2(r.position.x + 11, r.position.y + 56, r.size.x - 22, r.size.y - 58.0), 10, COMIC.INK)
	if relics.has(id) and codex_back == "shop":
		var tag := Rect2(r.end.x - 40, r.position.y - 6, 36, 15)
		ci.draw_rect(tag, COMIC.YEL, true)
		ci.draw_rect(tag, COMIC.INK, false, 2.0)
		COMIC.ctext(ci, font, tag.get_center().x, tag.position.y + 11.5, "持有", 9, COMIC.INK, 0.0)
	if hov:
		COMIC.rrect_outline(ci, r, 14.0, COMIC.SKY, 3.0)


# 名冊夥伴頁的兩層：卡片（裁切）與疊在上面的說明視窗
class CodexLayer extends Node2D:
	var host: Node2D = null
	var tips := false

	func _draw() -> void:
		if host == null or not host._codex_parts_on():
			return
		if tips:
			host._draw_tips(self, host._get_ui_font())
		else:
			# 每次重畫都會清掉裁切設定，所以放在 _draw 裡（Control 的 clip_contents 也是這樣做）
			RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, host.CDX_VIEW)
			RenderingServer.canvas_item_set_clip(get_canvas_item(), true)
			host._draw_codex_parts(self)


class Overlay extends Node2D:
	var host: Node2D = null

	func _draw() -> void:
		if host != null:
			host.paint_overlay(self)
