extends RefCounted

# =====================================================================
# v5.0 小豬狀態系統（5 種狀態，直接畫在小豬身上）
#
#   slime  黏液：掛上時速度立刻 ×0.62，期間可以黏刺（流星錘）、背麻雀、留下導電膠
#   wet    濕透：略重加速（重力 ×1.12），可和電鰻連鎖導電、過企鵝結成冰球
#   fishy  魚腥：捕食者（老鷹／海豚／河馬／鯨魚）吸附半徑 ×2
#   volt   帶電：撞鐵樁秒碎；撞硬殼變電容、撞旋轉動物甩電球、撞濕／黏的動物連鎖感電
#   heavy  超重：體積 ×1.5（外觀）＋質量 ×1.35；撞硬物或犀牛引發地面震波
#
# 設計原則：
#   1. 狀態只是「計時器＋副作用」，不放任何分數邏輯；分數一律走 score_mgr 既有公式。
#   2. 重力與質量只在 apply_physics() 依目前狀態重算；狀態一有變動（掛上、移除、到期、分身繼承）就呼叫它，
#      不要在別處直接寫，否則會漏掉還原。
#   3. 畫在 BallVisual 上（見 ball_mgr 的 BallVisual._draw → STATES.draw）。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")
const BASE_MASS := 0.70    # 跟 ball_mgr.BALL_MASS 同值

const KIND := ["slime", "wet", "fishy", "volt", "heavy"]
const NAME := {
	"slime": "黏液", "wet": "濕透", "fishy": "魚腥", "volt": "帶電", "heavy": "超重",
}
const COLOR := {
	"slime": Color("#5ce6a2"), "wet": Color("#5fb8ff"), "fishy": Color("#ff8fb1"),
	"volt": Color("#ffe066"), "heavy": Color("#b07cff"),
}
const LIFE := {"slime": 6.0, "wet": 6.0, "fishy": 6.0, "volt": 5.0, "heavy": 5.0}
const WET_GRAV := 1.12
const SLIME_SLOW := 0.62   # 黏液減速：穿過蝸牛（ball_mgr 的 decel）與沾上黏液的當下各乘一次
const HEAVY_MASS := 1.35
const HEAVY_LOOK := 1.5


static func _dict(b: Node) -> Dictionary:
	if not b.has_meta("st"):
		b.set_meta("st", {})
	return b.get_meta("st")


static func add(b: Node, kind: String, t: float = -1.0) -> bool:
	if b == null or not is_instance_valid(b):
		return false
	var d := _dict(b)
	var life := t if t > 0.0 else float(LIFE.get(kind, 5.0))
	d[kind] = maxf(float(d.get(kind, 0.0)), life)
	# 一次性副作用只在掛上的當下生效；持續性的（重力、質量）交給 apply_physics
	if kind == "slime":
		b.linear_velocity *= SLIME_SLOW
	apply_physics(b)
	return true


# 依目前狀態重算重力與質量（可以重複呼叫，不會疊加）
# 逆風扇吹起的期間（meta fan_left）以風扇的重力為準，等 ball_mgr._fan_step 結束時再呼叫這裡恢復
static func apply_physics(b: RigidBody2D) -> void:
	b.mass = BASE_MASS * (HEAVY_MASS if has(b, "heavy") else 1.0)
	if not b.has_meta("fan_left"):
		b.gravity_scale = G.BALL_GRAVITY * (WET_GRAV if has(b, "wet") else 1.0)


static func has(b: Node, kind: String) -> bool:
	if b == null or not is_instance_valid(b) or not b.has_meta("st"):
		return false
	return float((b.get_meta("st") as Dictionary).get(kind, 0.0)) > 0.0


static func clear(b: Node, kind: String) -> void:
	if b == null or not is_instance_valid(b) or not b.has_meta("st"):
		return
	if (b.get_meta("st") as Dictionary).erase(kind):
		apply_physics(b)


# 只把時間補回滿（帶電撞鐵樁秒碎但「不耗電」用這個）
static func refresh(b: Node, kind: String) -> void:
	if not has(b, kind):
		return
	(b.get_meta("st") as Dictionary)[kind] = float(LIFE.get(kind, 5.0))


# 目前有哪些狀態（給 UI／測試讀）
static func list_of(b: Node) -> Array:
	var out: Array = []
	for k in KIND:
		if has(b, k):
			out.append(k)
	return out


# 每幀倒數；到期就還原副作用
static func tick(b: Node, delta: float) -> void:
	if b == null or not is_instance_valid(b) or not b.has_meta("st"):
		return
	var d: Dictionary = b.get_meta("st")
	if d.is_empty():
		return
	var expired := false
	for k in KIND:
		if not d.has(k):
			continue
		var left := float(d[k]) - delta
		if left <= 0.0:
			d.erase(k)
			expired = true
		else:
			d[k] = left
	if expired:
		apply_physics(b)


# 外觀半徑倍率（超重時畫得比較大；碰撞半徑不動，避免物理漂移）
static func look_scale(b: Node) -> float:
	return HEAVY_LOOK if has(b, "heavy") else 1.0


# ---------------------------------------------------------------------
# 把小豬身上的狀態畫出來：外圈光環＋各自的記號
#   slime 綠色下垂的黏液滴｜wet 藍色水珠｜fishy 粉紅臭味波浪｜volt 黃色閃電｜heavy 紫色粗外框
# ---------------------------------------------------------------------
static func draw(ci: CanvasItem, at: Vector2, r: float, b: Node, t: float) -> void:
	var kinds := list_of(b)
	if kinds.is_empty():
		return
	for k in kinds:
		var col: Color = COLOR[k]
		var pulse := 0.75 + 0.25 * sin(t * 9.0 + float(KIND.find(k)))
		ci.draw_arc(at, r + 4.0, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.55 * pulse), 2.4, true)
	match kinds[kinds.size() - 1]:
		"slime":
			for i in 3:
				var a := t * 1.6 + float(i) * TAU / 3.0
				var p := at + Vector2(cos(a), sin(a)) * (r * 0.85)
				ci.draw_circle(p, 2.6, Color(0.36, 0.90, 0.63, 0.85))
		"wet":
			for i in 3:
				var p2 := at + Vector2(-r * 0.5 + float(i) * r * 0.5, r * 0.55 + sin(t * 6.0 + i) * 2.0)
				ci.draw_circle(p2, 2.2, Color(0.37, 0.72, 1.0, 0.9))
		"fishy":
			for i in 2:
				var y := at.y - r * 0.6 - float(i) * 7.0
				var pts := PackedVector2Array()
				for s in 5:
					pts.append(Vector2(at.x - 9.0 + float(s) * 4.5, y + sin(t * 7.0 + float(s) * 1.3) * 2.2))
				ci.draw_polyline(pts, Color(1.0, 0.56, 0.69, 0.8), 2.0)
		"volt":
			var zig := PackedVector2Array([
				at + Vector2(-6.0, -r - 8.0), at + Vector2(2.0, -r - 2.0), at + Vector2(-2.0, -r - 2.0),
				at + Vector2(6.0, -r + 4.0),
			])
			ci.draw_polyline(zig, Color(1.0, 0.88, 0.40, 0.95), 3.0)
		"heavy":
			ci.draw_arc(at, r + 8.0, 0.0, TAU, 32, Color(0.69, 0.49, 1.0, 0.55), 4.0, true)