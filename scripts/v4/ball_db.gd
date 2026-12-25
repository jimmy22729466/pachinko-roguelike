extends RefCounted

# =====================================================================
# 球種資料庫（資料驅動，新增球種只要在這裡加一筆）
#
# 所有球種的質量與物理彈性都一樣（ball_mgr.BALL_MASS、預設材質；v4.41 統一，v4.69 曾開放覆寫、v4.78 收回），
# 球種只決定外觀、半徑和「會做什麼」：
#   r     半徑
#   gain_mul    撞擊分倍率（金幣珠、倍率珠的撞擊分比較低）
#   settle_mul  落地結算倍率（金幣珠靠這條賺）
#   eff   行為種類（ball_mgr 依它分派，不看 id）：
#         confetti／ember 留痕｜blade 削起始釘耐久｜spider 射絲｜hive 碰撞分裂｜beat 碰撞加連擊
#         mult 碰撞疊倍率｜coin 撿金幣加倍｜fuse 引信自爆｜lucky 碰撞好運｜bag 進洞加成｜空字串 無特殊行為
#   行為參數（未填時用 param() 呼叫端的預設值，等同基本珠）：
#     peg_chip 削起始釘耐久（1）、coin_mul 撿金幣倍率（1）
#     split_p 碰撞分裂機率｜hit_combo 每次碰撞額外連擊｜hit_mult 每次碰撞的倍率步進
#     luck_p／luck_pts／luck_combo／luck_mult／luck_w 好運機率、三種結果與權重
#     mark_gap／mark_life／mark_pts／mark_combo 痕跡間距、壽命與踩到時的加分、加連擊（痕跡不改球速）
#     pocket_pts_mul／pocket_mult_add 進洞時洞口點數倍率、洞口倍率加成
#     fuse_t／burst_vx／burst_vy／burst_combo 引信秒數與炸飛速度
#     web_speed／web_keep 蜘蛛絲最低速度與保留比例
#   color 配件顏色（小豬身體一律粉紅，配件用這個色；見 pig_art.gd）、tag 單字標記
#   pig_name 故事名稱（STORY.md 4.1，「不同專長的小豬」）；name 保留功能名。取用請用 pig_name()
# =====================================================================

const BASIC := "basic"
const CONFETTI := "confetti"
const BAG := "bag"
const BLADE := "blade"
const SPIDER := "spider"
const HIVE := "hive"
const BEAT := "beat"
const EMBER := "ember"
const MULT := "mult"
const COIN := "coin"
const FUSE := "fuse"
const LUCKY := "lucky"

const SPECIALS := [CONFETTI, BAG, BLADE, SPIDER, HIVE, BEAT, EMBER, MULT, COIN, FUSE, LUCKY]

const TYPES := {
	"basic": {
		"pig_name": "圓仔", "name": "基本珠", "tag": "基", "color": Color("#d9e6f8"),
		"r": 25.0, "eff": "",
		"desc": "標準小豬。沒有特殊能力，但最穩定。",
	},
	"confetti": {
		"pig_name": "啦啦隊小豬", "name": "彩帶珠", "tag": "彩", "color": Color("#ff7ac8"),
		"r": 25.0, "eff": "confetti",
		"mark_gap": 46.0, "mark_life": 26.0, "mark_pts": 30.0, "mark_combo": 0,
		"desc": "沿路撒彩帶：後面的小豬踩到一片就 +30 聲勢（彩帶 26 秒，踩過就消失），自己不吃自己的彩帶。",
	},
	"bag": {
		"pig_name": "撲滿小豬", "name": "福袋珠", "tag": "袋", "color": Color("#e8473f"),
		"r": 25.0, "eff": "bag", "pocket_pts_mul": 3.0, "pocket_mult_add": 0.5,
		"desc": "落進終點站時，終點站點數 ×3、終點站倍率 +0.5；沒進站就跟基本珠一樣。先把終點站擺好再發射。",
	},
	"blade": {
		"pig_name": "鉗子小豬", "name": "刀珠", "tag": "刀", "color": Color("#9fe8ff"),
		"r": 26.0, "peg_chip": 2, "eff": "blade",
		"desc": "帶刀輪：撞到鐵樁一次削 2 點耐久（一般小豬只削 1），鐵樁倒下還會給分。",
	},
	"spider": {
		"pig_name": "繩索小豬", "name": "蜘蛛珠", "tag": "蛛", "color": Color("#c9a6ff"),
		"r": 22.0, "eff": "spider", "web_speed": 820.0, "web_keep": 0.9,
		"desc": "飛行中可以指定一次方向，射出蜘蛛絲把小豬拉過去——救球、改路線用。",
	},
	"hive": {
		"pig_name": "八胞胎", "name": "蜂巢珠", "tag": "巢", "color": Color("#e6a34a"),
		"r": 24.0, "eff": "hive", "split_p": 0.45,
		"desc": "撞到夥伴有 45% 機率分裂出一顆援軍（最多兩層），適合鋪大量碰撞。",
	},
	"beat": {
		"pig_name": "鼓手小豬", "name": "節拍珠", "tag": "拍", "color": Color("#5ed6ff"),
		"r": 24.0, "eff": "beat", "hit_combo": 1,
		"desc": "每次撞到夥伴額外 +1 接力，碰撞越多，最後乘上聲勢的接力就越高。",
	},
	"ember": {
		"pig_name": "火把小豬", "name": "火焰珠", "tag": "火", "color": Color("#ff8a3d"),
		"r": 25.0, "eff": "ember",
		"mark_gap": 42.0, "mark_life": 8.0, "mark_combo": 2,
		"desc": "沿路留火痕：後面的小豬壓到就 +2 接力（火痕 8 秒，踩過就消失），自己不吃自己的火痕。",
	},
	"mult": {
		"pig_name": "大聲公小豬", "name": "倍率珠", "tag": "倍", "color": Color("#fff0a0"),
		"r": 24.0, "gain_mul": 0.7, "eff": "mult", "hit_mult": 1.06,
		"desc": "每次撞擊讓小豬倍率 ×1.06，但撞擊聲勢只有 70%——靠量滾倍率。",
	},
	"coin": {
		"pig_name": "口袋小豬", "name": "金幣珠", "tag": "幣", "color": Color("#ffcf3a"),
		"r": 25.0, "gain_mul": 0.6, "settle_mul": 2.0, "eff": "coin", "coin_mul": 2,
		"desc": "撞擊聲勢只有 60%，但落地結算 ×2.0、吃到代幣還雙倍：專門用來掃代幣存補給站。",
	},
	"fuse": {
		"pig_name": "鞭炮小豬", "name": "炸藥珠", "tag": "炸", "color": Color("#ff6b5a"),
		"r": 26.0, "eff": "fuse",
		"fuse_t": 1.6, "burst_vx": 360.0, "burst_vy": [-900.0, -560.0], "burst_combo": 2,
		"desc": "飛 1.6 秒自爆，把小豬炸向盤面上方亂飛一次，常常直接改寫整條路線。",
	},
	"lucky": {
		"pig_name": "四葉草小豬", "name": "幸運珠", "tag": "運", "color": Color("#cfff7a"),
		"r": 23.0, "eff": "lucky",
		"luck_p": 0.10, "luck_pts": 60.0, "luck_combo": 3, "luck_mult": 1.05, "luck_w": [0.40, 0.35, 0.25],
		"desc": "每次撞擊 10% 觸發隨機好運：+60 聲勢／+3 接力／倍率 ×1.05。",
	},
}


# 執行期加入的球種（測試或之後的模組用）；同 id 會蓋過 TYPES
static var extra_types: Dictionary = {}


static func register(id: String, data: Dictionary) -> void:
	extra_types[id] = data


static func unregister(id: String) -> void:
	extra_types.erase(id)


static func def(id: String) -> Dictionary:
	if extra_types.has(id):
		return extra_types[id]
	return TYPES.get(id, TYPES["basic"])


# 行為參數：球種沒填就回傳 fallback（呼叫端給的預設值就是基本珠的行為）
static func param(id: String, key: String, fallback: Variant) -> Variant:
	return def(id).get(key, fallback)


# 故事名稱（例：刀珠 → 鉗子小豬）；沒填就回傳功能名 name
static func pig_name(id: String) -> String:
	var d := def(id)
	return String(d.get("pig_name", d.get("name", "")))


static func radius(id: String) -> float:
	return float(def(id).get("r", 25.0))


static func eff(id: String) -> String:
	return String(def(id).get("eff", ""))


static func tint(id: String) -> Color:
	return (def(id).get("color", Color("#d9e6f8")) as Color)


static func gain_mul(id: String) -> float:
	return float(def(id).get("gain_mul", 1.0))


static func settle_mul(id: String) -> float:
	return float(def(id).get("settle_mul", 1.0))
