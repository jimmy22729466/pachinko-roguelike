extends RefCounted

# =====================================================================
# ScoreManager：連擊、彈珠倍率、事件紀錄（同一投的所有球共用）
#
# 計分公式（接力 × 聲勢 ＝ 分數）：
#   撞擊聲勢 = round(夥伴點數(含群居／成長／道具加成) × pts_mul × 聚光燈加成 × HIT_SCALE) × 球種 gain_mul
#              （接力不在這裡乘，只在最後乘一次）
#   落地聲勢 = (這隻小豬的撞擊聲勢總和 + 70×(1+0.06×碰撞次數) + 終點站點數)
#              × 小豬倍率(≤mult_cap) × 終點站倍率 × 球種 settle_mul × 0.45^分裂層數
#              唯一實作在 ball_mgr.gd 的 ball_value()；進站後存進 hype_pool，沒進站＝0
#   整投分數 = 有效接力 relay() × hype_pool，全部小豬結算完才算（shot_score；用當時的接力）
#   HUD 的即時值走 ball_mgr.shot_state()，跟結算同一套函式。
#
# 接力沒有上限；防止爆炸靠碰撞次數上限（每隻 70、每投 96）、小豬倍率上限、同一零件對同一顆球只觸發一次。
# =====================================================================

const HIT_SCALE := 2.4
const BALL_MULT_CAP := 99.0   # v5.0：拿掉原本的 ×2.2 硬上限，改由「疲勞次數／迴圈深度」防爆

# 每「投」（含所有分裂球）最多計算的碰撞次數，避免分裂流無限滾分
const SHOT_HIT_CAP := 96

var combo := 0
var combo_best := 0
var relay_mul := 1.0              # v5.0 ×接力：獨立乘算（孔雀、沙丁魚、滑道接駁…）
var ball_mult := 1.0
var hype_pool := 0.0              # 這一投已經進站的聲勢總和（還沒乘接力）
var hits_total := 0
var events: Array = []
# 抗爭道具（v4.65）：game._sync_relics() 寫入；沒有道具時等於原本的公式
var region_pts := {}              # 區域 → 夥伴被撞時本身聲勢 +N（飼料桶、遮陽棚、撈網）
var mult_cap := BALL_MULT_CAP     # v4.67 倍率上限（道具可用 mult_cap 放寬，目前沒有道具提供）
var combo_hit := 0                # 撞到夥伴時接力再 +N（全園廣播台）
var pts_mul := 1.0                # v4.67 夥伴聲勢倍率（金飼料盆）
var flat_pts := 0.0               # v4.67 夥伴被撞時一律 +N（小籠子、傷疤徽章；game 每隻小豬重算）
var herd: Array = []              # v4.67 [{id, region, need, min, val}]：need 每一區夥伴都達 min 隻時，region 區（any＝全部）+val（草原旗幟、三區聯票）
var region_count := Callable()    # v4.67 回傳 {區域: 機台上夥伴數}（game 接到 board.region_counts）


func begin_shot() -> void:
	combo = 0
	ball_mult = 1.0
	relay_mul = 1.0
	hype_pool = 0.0
	hits_total = 0
	events.clear()


# 有效接力＝(＋接力 加法墊高，最少 1) × (×接力 獨立乘算)
func relay() -> int:
	return maxi(1, roundi(float(maxi(combo, 1)) * relay_mul))


# ×接力（獨立乘算）：孔雀開屏、沙丁魚群、滑道接駁都走這裡
func add_relay_mul(v: float) -> void:
	relay_mul = maxf(0.05, relay_mul * v)


# 整投分數＝有效接力 × 聲勢（結算傳 hype_pool，飛行中傳 ball_mgr.live_hype()）
func shot_score(hype: float) -> float:
	return roundf(float(relay()) * hype)


func add_combo(n: int) -> void:
	combo += n
	combo_best = maxi(combo_best, combo)


# 這隻動物目前的點數：資料 pts ＋群居加成（board 算好快取在 flock_add）＋本關成長（grow_add）
static func part_pts(p: Dictionary, d: Dictionary) -> float:
	return float(d["pts"]) + float(p.get("flock_add", 0.0)) + float(p.get("grow_add", 0.0))


# 抗爭道具的區域加成：只給夥伴（鐵樁、設施不算）
func relic_pts(p: Dictionary, d: Dictionary) -> float:
	if bool(p.get("seed", false)):
		return 0.0
	var rg := String(d.get("region", ""))
	var v := flat_pts + float(region_pts.get(rg, 0.0))
	for h in herd:
		if herd_active(h, rg):
			v += float(h["val"])
	return v


# 草原旗幟這類「達成條件才加」的加成，對 rg 區的夥伴目前有沒有生效（計分與回饋共用）
func herd_active(h: Dictionary, rg: String) -> bool:
	if not region_count.is_valid() or not String(h["region"]) in ["any", rg]:
		return false
	var cnt: Dictionary = region_count.call()
	for need in h["need"]:
		if int(cnt.get(String(need), 0)) < int(h["min"]):
			return false
	return true


func hit(p: Dictionary, d: Dictionary) -> float:
	var pm := pts_mul if not bool(p.get("seed", false)) else 1.0
	var gain := roundf((part_pts(p, d) + relic_pts(p, d)) * pm * float(p["boost"]) * HIT_SCALE)
	hits_total += 1
	add_combo(int(d["combo"]) + int(p.get("combo_add", 0)) + (combo_hit if not bool(p.get("seed", false)) else 0))
	if events.size() < 400:
		events.append({"id": String(p["id"]), "gain": gain, "combo": combo})
	return gain


func reset_run() -> void:
	combo = 0
	combo_best = 0
	ball_mult = 1.0
	relay_mul = 1.0
	hype_pool = 0.0
	hits_total = 0
	events.clear()


# 碰撞計分是否已達本投上限
func hits_capped() -> bool:
	return hits_total >= SHOT_HIT_CAP
