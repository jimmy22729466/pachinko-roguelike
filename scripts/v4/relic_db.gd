extends RefCounted

# =====================================================================
# 抗爭道具資料庫（v4.65，規格見 PASSIVES_DESIGN.md、故事見 STORY.md 第 11 節）
#
# 整場起義永久生效的被動道具。新增一件＝在 RELICS 加一筆，不寫 id 分支：
#   name／rar（common 普通・uncommon 少見・rare 稀有・legend 傳說）／price（買價，賣出拿 1/SELL_DIV）
#   mods  數值修正，game.relic_mod(key) 把持有道具的同名數值加總，各系統在原公式上讀：
#         pts_land／pts_sky／pts_sea  該區域夥伴被撞時，夥伴本身聲勢 +N（score_mgr.hit）
#         combo_start   每隻小豬出發時的接力（game._begin_ball）
#         mult_start    每隻小豬的起始倍率 +N（1 → 1+N）
#         split_decay   援軍小豬每層的保留比例 +N（ball_mgr.ball_value，0.45 → 0.45+N）
#         no_drain_pts  >0：電擊柵欄不扣聲勢（接力照扣；ball_mgr._hazard_effect）
#         balls         每關小豬 +N（game._roll_boss）
#       （v4.67 追加）
#         pts_mul       夥伴被撞時的聲勢 ×(1+N)（score_mgr.hit）
#         mult_cap      倍率上限 BALL_MULT_CAP +N（score.mult_cap）
#         dispatch_start 每關第 1 隻小豬的派遣點 +N；dispatch_cap 派遣點上限 +N
#         slow_resist   吸震墊、黏鼠板的減速只吃 (1-N)（ball_mgr._hazard_effect）
#         chip_add      撞鐵樁、園方設施的耐久傷害 +N（ball_mgr）
#         charge_mul／charge_combo 衝撞類甩出速度 ×(1+N)／接力 +N（ball_mgr）
#         seal_less     魔王關終點站封條少 N 張（game._roll_boss）
#         stone_coins   撞碎鐵樁 +N 代幣；coin_mul 撿到的代幣 ×(1+N)
#         （魔王專屬）
#         dispatch_gain 第 2 隻起，每隻小豬補充的派遣點 +N（game._dispatch_for_ball）
#         combo_hit     撞到夥伴時接力再 +N（score_mgr.hit，鐵樁不算）
#         haz_break_pts 拆掉園方設施（耐久歸零）時，這隻小豬再 +N 聲勢（ball_mgr._hazard_damaged；鐵樁不算）
#         reroll_off    翻垃圾桶便宜 N 代幣；sell_half >0：送走夥伴手續費減半
#   on／eff／val／cap  事件型：on 指定掛勾（level_start／land／level_clear…），eff 指定效果，依 eff 分派
#   ord   同一個掛勾裡的處理順序（小的先做，預設 0）：結果跟取得順序無關
#         paint_low       開局把倍率最低的 n 格終點站漆成 val
#         paint_high      開局把倍率最高的一格終點站 +val
#         paint_spread    開局把倍率最高那格的左右兩格變成同樣倍率（ord 1：先擴散，許願池硬幣才加最高那格）
#         land_combo_pts  每隻小豬落進終點站時，每 1 接力 +val 聲勢，最多 cap（算進 extra，再乘倍率）
#         boss_land_mul   落地倍率 ×(1 + val × 已打倒的魔王數)
#         miss_save       每關 uses 次：沒進終點站的小豬改算 ×val 格（ball_mgr._settle 問 host）
#         last_mult       （ball_begin）每關最後 1 隻小豬起始倍率 ×(1+val)
#         combo_keep      （ball_begin）接手上一隻小豬結束時接力的 val 倍，最多 cap（換關歸零）
#         ball_ramp       （ball_begin）起始倍率 +val × 本關已派出的小豬數
#         hit_split       （hit）第一次撞到夥伴時分裂 1 隻援軍，每投一次（走既有分裂，層數與球數上限照舊）
#         combo_mult      （hit）一投的接力達 min 時倍率 ×(1+val)，每投一次
#         crowd_pts       （split）機台上同時有 ≥ min 隻小豬時，每隻 +val 聲勢，每投一次
#         thin_deck_pts   （flat）牌組 ≤ min 張時，夥伴被撞 +val
#         scar_pts        （flat）本場每有 1 隻小豬沒進站，夥伴被撞 +val（最多 cap）
#         herd_pts        （flat）need 列出的每一區夥伴都 ≥ min 隻時，region 區的夥伴被撞 +val
#                         need 沒填＝只看 region 那一區；region 填 any＝所有夥伴都加（鐵樁、設施不算）。
#                         隻數看 board.region_counts()：終點站動物算海洋，跨區動物只算主要區域
#         first_land_pts  每關第 1 隻小豬落進終點站 +val 聲勢（算進 ball_value 的 extra）
#         interest        過關時手上每 val 代幣多給 1 代幣，最多 cap
#   pop   觸發時徽章旁的飄字
#   schools 推薦派系（sim bot 與說明視窗用；空＝通用）
#   icon  徽章圖案（relic_art.gd 依它選畫法）、color 徽章底色
#   desc  效果說明、line 阿撿的一句話
# =====================================================================

const SELL_DIV := 3                  # 賣回給阿撿：買價的 1/3
const SLOTS_START := 4
const SLOTS_MAX := 6
const SHELF_PRICES := [120, 200]      # 第 5、6 格架子的價錢
const SHOP_SLOTS := 2                 # 補給站道具貨架幾格
const SHOP_SEED_BASE := 9300
const SHOP_SEED_STEP := 41
const LOOT_SEED_BASE := 9100
const LOOT_SEED_STEP := 37
const LOOT_N := 3

# 稀有度分兩組，互不重疊：
#   補給站貨架只抽 SHOP_WEIGHT 列出的稀有度；魔王戰利品只抽 LOOT_WEIGHT 列出的（魔王專屬，補給站買不到）。
#   專屬＝第 3、6 關都有；傳說＝第 6 關起才有，而且那一關保證至少 1 件。
const RARITIES := ["common", "uncommon", "rare", "boss", "legend"]
const SHOP_WEIGHT := {"common": 70, "uncommon": 24, "rare": 6}
const LOOT_WEIGHT := {"boss": 85, "legend": 15}
const RAR_NAME := {"common": "普通", "uncommon": "少見", "rare": "稀有", "boss": "專屬", "legend": "傳說"}
const RAR_COLOR := {"common": Color("#c9cede"), "uncommon": Color("#4ecb9a"), "rare": Color("#d81b70"), "boss": Color("#a98bff"), "legend": Color("#ffd23f")}
const SCHOOL_NAME := {"nail": "群獸流", "split": "繁殖流", "mult": "王者流"}

const RELICS := {
	# ---------- 普通 ----------
	"feed_bucket": {
		"name": "飼料桶", "rar": "common", "price": 55, "icon": "bucket", "color": Color("#c98b4a"),
		"mods": {"pts_land": 2}, "pop": "約 +5", "schools": ["nail"],
		"desc": "陸地夥伴被撞時約 +5 聲勢。",
		"line": "「扣扣藏起來的飼料，我全挖出來了。」",
	},
	"sunshade": {
		"name": "拆下來的遮陽棚", "rar": "common", "price": 50, "icon": "awning", "color": Color("#8fd3ff"),
		"mods": {"pts_sky": 3}, "pop": "約 +7", "schools": ["split", "mult"],
		"desc": "天空夥伴被撞時約 +7 聲勢。",
		"line": "「園長拆掉的遮陽棚，鳥兒拿來當彈床。」",
	},
	"fish_net": {
		"name": "水族館撈網", "rar": "common", "price": 50, "icon": "net", "color": Color("#5b8fd8"),
		"mods": {"pts_sea": 3}, "pop": "約 +7", "schools": [],
		"desc": "海洋夥伴被撞時約 +7 聲勢。",
		"line": "「撈過魚，現在撈小豬。」",
	},
	"opening_ribbon": {
		"name": "開幕彩帶", "rar": "common", "price": 45, "icon": "ribbon", "color": Color("#ff7ac8"),
		"on": "land", "eff": "first_land_pts", "val": 30.0, "pop": "+30", "schools": [],
		"desc": "每關第 1 隻小豬落進終點站時 +30 聲勢（再乘倍率）。",
		"line": "「開幕典禮剩下的彩帶，第一棒就給它剪下去。」",
	},
	"piggy_bank": {
		"name": "園區撲滿", "rar": "common", "price": 60, "icon": "piggy", "color": Color("#ff9bb8"),
		"on": "level_clear", "eff": "interest", "val": 20.0, "cap": 5, "pop": "+代幣", "schools": [],
		"desc": "園區解放時，手上每 20 代幣多 1 代幣（最多 +5）",
		"line": "「撲滿上印著園長的臉，動物們很愛搖它。」",
	},
	"rubber_gloves": {
		"name": "絕緣手套", "rar": "common", "price": 45, "icon": "glove", "color": Color("#ffd23f"),
		"mods": {"no_drain_pts": 1}, "pop": "免疫！", "schools": [],
		"desc": "撞到電擊柵欄不扣聲勢（接力照扣）。",
		"line": "「電鰻說：早說嘛，我就不用一直被偷接。」",
	},
	# ---------- 少見 ----------
	"whistle": {
		"name": "沒收的哨子", "rar": "uncommon", "price": 115, "icon": "whistle", "color": Color("#c9cede"),
		"mods": {"combo_start": 5}, "pop": "接力 5", "schools": ["nail"],
		"desc": "每隻小豬出發時，接力就有 5。",
		"line": "「哨子主任的哨子，現在換動物吹。」",
	},
	"incubator": {
		"name": "育嬰室保溫燈", "rar": "uncommon", "price": 120, "icon": "lamp", "color": Color("#ff8a3d"),
		"mods": {"split_decay": 0.15}, "pop": "保溫", "schools": ["split"],
		"desc": "援軍小豬每層的聲勢從 45% 提高到 60%。",
		"line": "「兔媽媽說：保溫燈開著，寶寶都有精神。」",
	},
	"paper_crown": {
		"name": "紙糊皇冠", "rar": "uncommon", "price": 130, "icon": "crown", "color": Color("#ffd166"),
		"mods": {"mult_start": 0.20}, "pop": "倍率 +0.2", "schools": ["mult"],
		"desc": "每隻小豬的起始倍率 +0.2。",
		"line": "「紀念品店的兒童皇冠，戴上去誰都像明星。」",
	},
	"paint_bucket": {
		"name": "油漆桶", "rar": "uncommon", "price": 110, "icon": "paint", "color": Color("#7b4bd8"),
		"on": "level_start", "eff": "paint_low", "n": 2, "val": 1.0, "pop": "刷成 ×1", "schools": [],
		"desc": "每關開局，把倍率最低的 2 格終點站漆成 ×1。",
		"line": "「園方自己的油漆，刷掉他們的爛格子剛好。」",
	},
	# ---------- 稀有 ----------
	"protest_horn": {
		"name": "抗議大聲公", "rar": "rare", "price": 240, "icon": "horn", "color": Color("#e8273a"),
		"on": "land", "eff": "land_combo_pts", "val": 1.0, "cap": 150, "pop": "喊！", "schools": ["nail", "split"],
		"desc": "小豬落進終點站時，每 1 接力 +1 聲勢（最多 +150，再乘倍率）。",
		"line": "「一喊全園都聽得到。」",
	},
	# ---------- 傳說（魔王專屬，只在第 6 關起的三選一） ----------
	"office_key": {
		"name": "園長辦公室鑰匙", "rar": "legend", "price": 330, "icon": "key", "color": Color("#ffd23f"),
		"mods": {"balls": 1}, "pop": "+1 隻", "schools": [],
		"desc": "每關多 1 隻小豬（5 → 6 隻，宵禁 3 → 4 隻）",
		"line": "「猴子偷過一次被沒收，這次搶回來了。」",
	},
	# ---------- 普通（v4.67） ----------
	"lost_found": {
		"name": "失物招領箱", "rar": "common", "price": 50, "icon": "box", "color": Color("#d9a35b"),
		"mods": {"stone_coins": 2}, "pop": "+2 代幣", "schools": ["nail"],
		"desc": "撞碎園方鐵樁時 +2 代幣。",
		"line": "「箱子裡全是遊客掉的零錢。」",
	},
	"nonslip_sock": {
		"name": "止滑襪", "rar": "common", "price": 45, "icon": "sock", "color": Color("#9fe0a8"),
		"mods": {"slow_resist": 0.5}, "pop": "止滑！", "schools": [],
		"desc": "吸震墊、黏鼠板的減速效果只剩一半。",
		"line": "「紀念品店的嬰兒襪，剛好套在小豬腳上。」",
	},
	"small_cage": {
		"name": "拆下來的小籠子", "rar": "common", "price": 55, "icon": "cage", "color": Color("#8c96ad"),
		"on": "flat", "eff": "thin_deck_pts", "min": 8, "val": 2.0, "pop": "約 +5", "schools": ["mult"],
		"desc": "牌組 8 張以下時，夥伴被撞約 +5 聲勢。",
		"line": "「籠子越小越氣，越氣越有力。」",
	},
	"last_ticket": {
		"name": "末班車票", "rar": "common", "price": 50, "icon": "ticket", "color": Color("#ffb347"),
		"on": "ball_begin", "eff": "last_mult", "ord": 1, "val": 0.15, "pop": "×1.15", "schools": ["mult"],
		"desc": "每關最後 1 隻小豬的起始倍率 ×1.15。",
		"line": "「末班車，不搭就沒了。」",
	},
	"name_tag": {
		"name": "員工名牌", "rar": "common", "price": 60, "icon": "tag", "color": Color("#5fb0e8"),
		"mods": {"dispatch_start": 1}, "pop": "+1 派遣", "schools": [],
		"desc": "每關第 1 隻小豬的派遣點 +1。",
		"line": "「掛上名牌，冒充飼育員混進後台。」",
	},
	"scar_badge": {
		"name": "傷疤徽章", "rar": "common", "price": 45, "icon": "scar", "color": Color("#e86a6a"),
		"on": "flat", "eff": "scar_pts", "val": 1.0, "cap": 4, "pop": "+傷疤", "schools": [],
		"desc": "這場每有 1 隻小豬沒進終點站，之後夥伴被撞約 +2 聲勢（最多約 +10）。",
		"line": "「越挫越勇，疤痕就是勳章。」",
	},
	# ---------- 少見（v4.67） ----------
	"relay_baton": {
		"name": "接力棒", "rar": "uncommon", "price": 120, "icon": "baton", "color": Color("#ff6b5a"),
		"on": "hit", "eff": "combo_mult", "min": 12, "val": 0.3, "pop": "×1.3", "schools": ["nail"],
		"desc": "一投的接力達到 12 時，倍率 ×1.3（每投一次）。",
		"line": "「運動會的接力棒，這次傳給小豬。」",
	},
	"herd_flag": {
		"name": "草原旗幟", "rar": "uncommon", "price": 120, "icon": "flag", "color": Color("#7cc96a"),
		"on": "flat", "eff": "herd_pts", "region": "land", "min": 5, "val": 4.0, "pop": "約 +10", "schools": ["nail"],
		"desc": "機台上陸地夥伴 5 隻以上時，陸地夥伴被撞約 +10 聲勢。",
		"line": "「插在草原區的抗爭旗，大家看到就來了。」",
	},
	"tri_ticket": {
		"name": "三區聯票", "rar": "uncommon", "price": 120, "icon": "tri_ticket", "color": Color("#ffd166"),
		"on": "flat", "eff": "herd_pts", "region": "any", "need": ["sky", "land", "sea"], "min": 1, "val": 3.0, "pop": "約 +7", "schools": [],
		"desc": "機台上同時有天空、陸地、海洋夥伴時，所有夥伴被撞約 +7 聲勢（終點站動物算海洋）。",
		"line": "「一張票逛三區，現在三區一起上街。」",
	},
	"hoof_stamp": {
		"name": "象腳印章", "rar": "uncommon", "price": 110, "icon": "stamp", "color": Color("#9aa7b8"),
		"mods": {"charge_mul": 0.15, "charge_combo": 3}, "pop": "衝！", "schools": ["nail"],
		"desc": "大象、犀牛、蝙蝠甩出小豬的速度 ×1.15，並 +3 接力。",
		"line": "「遊客集章本上的大象章，蓋下去就是一腳。」",
	},
	"box_cutter": {
		"name": "美工刀", "rar": "uncommon", "price": 100, "icon": "cutter", "color": Color("#ffd23f"),
		"mods": {"seal_less": 2}, "pop": "割！", "schools": [],
		"desc": "魔王關的終點站封條少 2 張。",
		"line": "「割封條專用，園方的膠帶一劃就開。」",
	},
	"bolt_cutter": {
		"name": "鐵剪", "rar": "uncommon", "price": 110, "icon": "pliers", "color": Color("#e8273a"),
		"mods": {"chip_add": 1}, "pop": "剪！", "schools": [],
		"desc": "撞園方鐵樁、園方設施時多削 1 點耐久。",
		"line": "「維修部的鐵剪，剪過柵欄也剪過園長的領帶。」",
	},
	"member_card": {
		"name": "阿撿的會員卡", "rar": "uncommon", "price": 100, "icon": "card", "color": Color("#b58bff"),
		"mods": {"reroll_off": 10, "sell_half": 1}, "pop": "熟客價", "schools": [],
		"desc": "翻垃圾桶便宜 10 代幣，送走夥伴的手續費減半。",
		"line": "「熟客價，別說出去。」",
	},
	"extra_bowl": {
		"name": "多一個飯碗", "rar": "uncommon", "price": 130, "icon": "bowl", "color": Color("#f0c987"),
		"mods": {"dispatch_cap": 1}, "pop": "+1 上限", "schools": ["split"],
		"desc": "派遣點上限 +1。",
		"line": "「多一個碗，就能多叫一個夥伴來吃飯。」",
	},
	# ---------- 稀有（v4.67） ----------
	"swivel_chair": {
		"name": "園長的旋轉椅", "rar": "rare", "price": 250, "icon": "chair", "color": Color("#7b4bd8"),
		"mods": {"mult_start": 0.3}, "pop": "倍率 +0.3", "schools": ["mult"],
		"desc": "每隻小豬的起始倍率 +0.3。",
		"line": "「從辦公室偷出來的，坐上去轉三圈就想當老大。」",
	},
	"family_photo": {
		"name": "全家福", "rar": "rare", "price": 225, "icon": "photo", "color": Color("#8ee6c8"),
		"on": "split", "eff": "crowd_pts", "min": 3, "val": 60.0, "pop": "全家 +60", "schools": ["split"],
		"desc": "機台上同時有 3 隻以上小豬時，每隻 +60 聲勢（每投一次）。",
		"line": "「兔媽媽說：一家人就是要整整齊齊。」",
	},
	"life_ring": {
		"name": "救生圈", "rar": "rare", "price": 235, "icon": "ring", "color": Color("#ff5a4e"),
		"on": "miss", "eff": "miss_save", "uses": 2, "val": 1.0, "pop": "救起來！", "schools": [],
		"desc": "每關 2 次：沒進終點站的小豬，改算落在 ×1 的格子。",
		"line": "「水族館的救生圈，掉下去也撈得回來。」",
	},
	"wishing_coin": {
		"name": "許願池硬幣", "rar": "rare", "price": 230, "icon": "coin", "color": Color("#ffcf3a"),
		"on": "level_start", "eff": "paint_high", "ord": 2, "val": 1.5, "pop": "+1.5", "schools": ["mult"],
		"desc": "每關開局，倍率最高的那格終點站再 +1.5。",
		"line": "「從許願池撈起來的，願望是園長滾蛋。」",
	},
	"petition": {
		"name": "連署書", "rar": "rare", "price": 220, "icon": "scroll", "color": Color("#f6e7c1"),
		"on": "land", "eff": "boss_land_mul", "val": 0.15, "pop": "連署", "schools": [],
		"desc": "每打倒一個魔王，之後小豬落地的聲勢 +15%。",
		"line": "「打倒一個主管就多一頁簽名。」",
	},
	# ---------- 傳說、專屬（v4.67；魔王專屬，補給站不賣） ----------
	"golden_trough": {
		"name": "金飼料盆", "rar": "legend", "price": 330, "icon": "trough", "color": Color("#ffd23f"),
		"mods": {"pts_mul": 0.5}, "pop": "×1.5", "schools": [],
		"desc": "所有夥伴被撞時的聲勢 ×1.5。",
		"line": "「園長拿來裝自己點心的盆子，現在大家一起吃。」",
	},
	"coin_vault": {
		"name": "園長的金庫", "rar": "boss", "price": 270, "icon": "safe", "color": Color("#c9cede"),
		"mods": {"coin_mul": 1}, "pop": "×2 代幣", "schools": [],
		"desc": "機台上撿到的代幣 ×2。",
		"line": "「門票錢全在這裡，現在是大家的了。」",
	},
	# ---------- 專屬（魔王戰利品，補給站不賣；都是改玩法的效果） ----------
	"handover_log": {
		"name": "夜班交接簿", "rar": "boss", "price": 270, "icon": "notebook", "color": Color("#4f7fd0"),
		"on": "ball_begin", "eff": "combo_keep", "val": 0.5, "cap": 15, "pop": "交接！", "schools": ["nail"],
		"desc": "下一隻小豬出發時，接手上一隻留下的一半接力（最多 15，換關重算）。",
		"line": "「上一班撞到哪，下一班就從哪接著撞。」",
	},
	"overtime_sheet": {
		"name": "加班簽到表", "rar": "boss", "price": 270, "icon": "clock", "color": Color("#ff9a5c"),
		"on": "ball_begin", "eff": "ball_ramp", "val": 0.15, "pop": "加班！", "schools": ["mult"],
		"desc": "同一關裡，每派出 1 隻小豬，後面小豬的起始倍率 +0.15。",
		"line": "「加班沒加薪，火氣倒是越加越大。」",
	},
	"floor_plan": {
		"name": "園區平面圖", "rar": "boss", "price": 270, "icon": "plan", "color": Color("#6fa8dc"),
		"on": "level_start", "eff": "paint_spread", "ord": 1, "pop": "打通！", "schools": [],
		"desc": "每關開局，倍率最高那格終點站的左右鄰格，也變成一樣的倍率。",
		"line": "「圖上畫得清清楚楚，隔壁那面牆是假的。」",
	},
	"ground_hammer": {
		"name": "動土典禮鐵鎚", "rar": "boss", "price": 270, "icon": "hammer", "color": Color("#e0a03a"),
		"mods": {"haz_break_pts": 200}, "pop": "拆！", "schools": [],
		"desc": "小豬拆掉園方設施時，除了原本的獎勵，再 +200 聲勢（鐵樁不算）。",
		"line": "「開工時敲過一下，現在輪到小豬敲回去。」",
	},
	"transfer_order": {
		"name": "人事調動令", "rar": "boss", "price": 270, "icon": "order", "color": Color("#c77dd8"),
		"mods": {"dispatch_gain": 1, "dispatch_cap": 1}, "pop": "+1 派遣", "schools": ["nail", "split"],
		"desc": "每隻小豬補充的派遣點 +1，派遣點上限也 +1。",
		"line": "「蓋了章就算數，管他是誰蓋的。」",
	},
	# ---------- 傳說（魔王專屬，第 6 關起） ----------
	"photocopier": {
		"name": "園長的影印機", "rar": "legend", "price": 330, "icon": "copier", "color": Color("#8ee6c8"),
		"on": "hit", "eff": "hit_split", "pop": "影印！", "schools": ["split"],
		"desc": "每隻小豬第一次撞到夥伴時，多印出 1 隻援軍小豬。",
		"line": "「本來印的是罰單，現在印小豬。」",
	},
	"broadcast_desk": {
		"name": "全園廣播台", "rar": "legend", "price": 330, "icon": "mic", "color": Color("#e8574a"),
		"mods": {"combo_hit": 1}, "pop": "接力 +1", "schools": ["nail"],
		"desc": "小豬每次撞到夥伴，接力都再多 +1。",
		"line": "「全園注意，全園注意，今晚換我們廣播。」",
	},
}


static func def(id: String) -> Dictionary:
	return RELICS.get(id, {})


static func ids() -> Array:
	return RELICS.keys()


static func rar(id: String) -> String:
	return String(def(id).get("rar", "common"))


static func mod(id: String, key: String) -> float:
	return float((def(id).get("mods", {}) as Dictionary).get(key, 0.0))


# 魔王專屬：只從魔王戰利品拿得到，補給站不賣
static func is_loot(id: String) -> bool:
	return LOOT_WEIGHT.has(rar(id))


static func price(id: String) -> int:
	return int(def(id).get("price", 0))


# 賣回給阿撿：買價的 1/3（無條件捨去）
static func sell_price(id: String) -> int:
	return price(id) / SELL_DIV


# 依權重抽稀有度（weights：rar → 權重）
static func roll_rar(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0
	for k in weights:
		total += int(weights[k])
	var r := rng.randi_range(1, maxi(1, total))
	for k in RARITIES:
		if not weights.has(k):
			continue
		r -= int(weights[k])
		if r <= 0:
			return String(k)
	return "common"


# 從 pool（id 陣列）中抽一件稀有度為 rr 的；沒有就從 fallback 稀有度清單裡抽（照順序找）
static func pick(rng: RandomNumberGenerator, pool: Array, rr: String, fallback: Array) -> String:
	for want in [rr] + fallback:
		var cand: Array = []
		for id in pool:
			if rar(String(id)) == String(want):
				cand.append(String(id))
		if not cand.is_empty():
			cand.sort()
			return String(cand[rng.randi_range(0, cand.size() - 1)])
	return ""


# 補給站道具貨架：SHOP_SLOTS 件，不重複、不賣已持有的、不賣魔王專屬（備援稀有度也只有這三級）
static func roll_shop(rng: RandomNumberGenerator, owned: Array) -> Array:
	var pool: Array = []
	for id in RELICS:
		if SHOP_WEIGHT.has(rar(String(id))) and not owned.has(String(id)):
			pool.append(String(id))
	var out: Array = []
	for i in SHOP_SLOTS:
		var id := pick(rng, pool, roll_rar(rng, SHOP_WEIGHT), ["common", "uncommon", "rare"])
		if id == "":
			break
		out.append(id)
		pool.erase(id)
	return out


# 魔王戰利品：LOOT_N 件不重複、排除已持有，全部是魔王專屬；專屬拿光了就少給，絕不拿一般道具湊數。
#   第 6 關起（lv >= 2×boss_every）第 1 件保證傳說，其餘照 LOOT_WEIGHT；之前只出「專屬」。
#   種子＝關卡＋派系＋持有的道具：同樣的狀況重開會抽到一樣的，不同派系、不同架子看得到不同的專屬道具。
static func roll_loot(lv: int, owned: Array, boss_every: int = 3, school: String = "") -> Array:
	var rng := RandomNumberGenerator.new()
	var held: Array = owned.duplicate()
	held.sort()
	rng.seed = LOOT_SEED_BASE + lv * LOOT_SEED_STEP + (school + "|" + ",".join(PackedStringArray(held))).hash()
	var late := lv >= 2 * boss_every
	var pool: Array = []
	for id in RELICS:
		if is_loot(String(id)) and not owned.has(String(id)) and (late or rar(String(id)) != "legend"):
			pool.append(String(id))
	var out: Array = []
	while out.size() < LOOT_N and not pool.is_empty():
		var want := "boss"
		if late:
			want = "legend" if out.is_empty() else roll_rar(rng, LOOT_WEIGHT)
		var id := pick(rng, pool, want, ["boss", "legend"])
		if id == "":
			break
		out.append(id)
		pool.erase(id)
	return out
