extends RefCounted

# =====================================================================
# 衝勁：一投越撞越猛（數值表，全部是靜態函式，不存局內狀態）
#
#   接力管速度（整投共用）：有效接力 → 遊戲速率。只改時間快慢，不改球路（套用在 game 的時間控制器）
#   聲勢管彈力（每隻小豬各自算）：累積撞擊聲勢 raw → 第 0～4 級 → 彈回高度、最低彈開速度、動物推出力道
#                             （套用在 ball_mgr：_bounce_step、_push_late、throw_mul）
#   打擊回饋：回饋級 → 停頓、變形、後退、震動（純演出）
#
#   正式數值是下面的常數。測試關可以用 set_ov() 蓋掉其中幾項，clear_ov() 還原；
#   讀數值一律走函式，才會吃到覆寫。關閉測試關、開新的一般局都會呼叫 clear_ov()。
# =====================================================================

const LEVELS := 5
const BASE_LV := 2                 # 零件物理材質用這一級；其他級在碰撞後照比例修正
const STEPS := 120                 # 每「遊戲秒」的物理步數：速率、停頓、慢動作怎麼變，每一步都剛好 1/120 遊戲秒
const STEP := 1.0 / 120.0

# --- 接力 → 遊戲速率：[有效接力, 速率]，節點之間線性內插 ---
const RATE := [[4.0, 0.85], [10.0, 1.00], [20.0, 1.15], [30.0, 1.25], [50.0, 1.40]]
const RATE_EASE := 0.25            # 速率約幾秒（真實時間）移到新值

# --- 累積撞擊聲勢 → 聲勢級：達到這個數字就是第 n 級 ---
const LEVEL_AT := [0.0, 20.0, 50.0, 125.0, 300.0]

# --- 彈力（零件分級照資料 bounce：很彈 ≥ HIGH_AT、吸震 < SOFT_AT、其餘是一般）---
const HIGH_AT := 0.85
const SOFT_AT := 0.30
const HEIGHT_BASE := [0.65, 0.73, 0.80, 0.87, 0.92]     # 一般零件：彈回高度占落下高度
const HEIGHT_HIGH := [0.80, 0.86, 0.91, 0.95, 0.97]     # 很彈的零件
# 最低彈開速度 px/s：斜撞、慢速撞上時的「擊飛感」主要靠這個；一般零件約可彈起 39／69／127／221／373 px
const PUSH_BASE := [420.0, 560.0, 760.0, 1000.0, 1300.0]
const PUSH_HIGH := [560.0, 740.0, 980.0, 1220.0, 1450.0]
const THROW := [0.85, 0.93, 1.00, 1.08, 1.15]           # 動物推出小豬的速度倍率

# --- 打擊回饋（依回饋級）---
const FEEL_GAIN := 30.0            # 單次聲勢達到這個數，回饋級再加一級（彈力不變）
const FEEL_MISC_MAX := 1           # 鐵樁、園方設施的回饋最高級
const STOP_SEC := [0.0, 0.0, 0.05, 0.09, 0.14]          # 停頓（真實秒數）
const STOP_MUL := 0.05             # 停頓時的時間倍率
const STOP_GAP := 0.35             # 兩次停頓的開始至少相隔（真實秒數）
const STOP_SHOT_MAX := 1.2         # 每投停頓合計上限（真實秒數）
const SQUASH := [[0.85, 1.15], [0.70, 1.36], [0.62, 1.45], [0.56, 1.55], [0.50, 1.65]]   # 小豬變形範圍
const PART_SQUASH := [0.03, 0.08, 0.14, 0.20, 0.26]     # 夥伴壓扁比例
const KNOCK := [4.0, 8.0, 14.0, 20.0, 26.0]             # 夥伴後退 px（純視覺）
const SHAKE := [0.5, 1.5, 3.0, 5.0, 8.0]                # 震動振幅

# --- 慢動作（連鎖反應）---
const SLOWMO_MUL := 0.2
const SLOWMO_SEC := 0.3

# --- 測試關覆寫 ---
#   rate_lock  鎖定接力速率（例 1.40）      level_lock 鎖定聲勢級（0～4）
#   rate_min   基礎速率                    rate_max   最高速率
#   height0    一般零件第 0 級彈回高度       height4    一般零件第 4 級彈回高度
#   level_mul  聲勢門檻倍率：第 1～4 級的門檻一起乘（0.25＝四分之一的聲勢就升級）
#   push_mul   最低彈開速度倍率：各級一起乘
#   改端點時中間各級等比例跟著變；很彈的零件照「少彈回的部分」同比例變
const OV_KEYS := ["rate_lock", "level_lock", "rate_min", "rate_max", "height0", "height4", "level_mul", "push_mul"]
const HEIGHT_MAX := 0.98           # 覆寫時的上限：任何一級都不能彈回原高度

static var _ov := {}


static func set_ov(key: String, v: float) -> void:
	if OV_KEYS.has(key):
		_ov[key] = v


static func unset_ov(key: String) -> void:
	_ov.erase(key)


static func clear_ov() -> void:
	_ov.clear()


static func has_ov(key: String = "") -> bool:
	return not _ov.is_empty() if key == "" else _ov.has(key)


# 目前生效的端點值（面板顯示用）；沒有覆寫就是正式數值，兩個 lock 沒鎖時回 -1
static func ov(key: String) -> float:
	if _ov.has(key):
		return float(_ov[key])
	match key:
		"rate_min":
			return float(RATE[0][1])
		"rate_max":
			return float(RATE[RATE.size() - 1][1])
		"height0":
			return float(HEIGHT_BASE[0])
		"height4":
			return float(HEIGHT_BASE[LEVELS - 1])
		"level_mul", "push_mul":
			return 1.0
	return -1.0


# 把原本在 a0～b0 之間的 v 等比例搬到 a1～b1
static func _remap(v: float, a0: float, b0: float, a1: float, b1: float) -> float:
	return v if a0 == a1 and b0 == b1 else a1 + (v - a0) * (b1 - a1) / (b0 - a0)


# 有效接力 → 遊戲速率
static func rate(relay: float) -> float:
	if _ov.has("rate_lock"):
		return float(_ov["rate_lock"])
	var n := RATE.size()
	var v := float(RATE[n - 1][1])
	if relay <= float(RATE[0][0]):
		v = float(RATE[0][1])
	else:
		for i in range(1, n):
			if relay < float(RATE[i][0]):
				var k := (relay - float(RATE[i - 1][0])) / (float(RATE[i][0]) - float(RATE[i - 1][0]))
				v = lerpf(float(RATE[i - 1][1]), float(RATE[i][1]), k)
				break
	return _remap(v, float(RATE[0][1]), float(RATE[n - 1][1]), ov("rate_min"), ov("rate_max"))


# 速率朝目標平滑移動一步（sec＝真實秒數）
static func ease_rate(now: float, target: float, sec: float) -> float:
	var v := lerpf(now, target, 1.0 - exp(-sec * 4.0 / RATE_EASE))
	return target if absf(v - target) < 0.003 else v


# 累積撞擊聲勢 → 聲勢級 0～4
static func level(raw: float) -> int:
	if _ov.has("level_lock"):
		return clampi(int(_ov["level_lock"]), 0, LEVELS - 1)
	var lv := 0
	var mul := ov("level_mul")
	for i in range(1, LEVELS):
		if raw >= float(LEVEL_AT[i]) * mul:
			lv = i
	return lv


# 彈回高度（占落下高度）；吸震的零件照資料值，不分級
static func height(bounce: float, lv: int) -> float:
	if bounce < SOFT_AT:
		return bounce * bounce
	var h := float(HEIGHT_BASE[lv])
	var h2 := clampf(_remap(h, float(HEIGHT_BASE[0]), float(HEIGHT_BASE[LEVELS - 1]), ov("height0"), ov("height4")), 0.05, HEIGHT_MAX)
	if bounce < HIGH_AT:
		return h2
	return clampf(1.0 - (1.0 - float(HEIGHT_HIGH[lv])) * (1.0 - h2) / (1.0 - h), 0.05, HEIGHT_MAX)


# 零件物理材質用的彈回高度：固定第 BASE_LV 級的正式數值，不吃覆寫（材質只在生成時寫一次）
static func base_height(bounce: float) -> float:
	if bounce < SOFT_AT:
		return bounce * bounce
	return float(HEIGHT_HIGH[BASE_LV] if bounce >= HIGH_AT else HEIGHT_BASE[BASE_LV])


# 碰撞後離開速度要乘多少，才會從材質的第 BASE_LV 級變成第 lv 級
static func bounce_ratio(bounce: float, lv: int) -> float:
	return 1.0 if bounce < SOFT_AT else sqrt(height(bounce, lv) / base_height(bounce))


# 最低彈開速度（px/s；0＝不推）
static func push(bounce: float, lv: int) -> float:
	if bounce < SOFT_AT:
		return 0.0
	return float(PUSH_HIGH[lv] if bounce >= HIGH_AT else PUSH_BASE[lv]) * ov("push_mul")


# 動物推出小豬的速度倍率
static func throw_mul(lv: int) -> float:
	return float(THROW[lv])


# 回饋級：小豬的聲勢級，單次高聲勢再加一級；鐵樁與園方設施最高 FEEL_MISC_MAX
static func feel_level(lv: int, gain: float, partner: bool = true) -> int:
	var f := mini(LEVELS - 1, lv + (1 if gain >= FEEL_GAIN else 0))
	return f if partner else mini(FEEL_MISC_MAX, f)
