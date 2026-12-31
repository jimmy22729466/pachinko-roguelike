extends Node

# v6.5 外框（平頂＋左右兩個 90° 小圓角）碰撞驗收（headless，真的盤面＋真的小豬）
#   godot --headless --fixed-fps 120 --quit-after 5000 --path . "res://tests/roof_test.tscn"
#   驗：自由落體的球往上飛會撞到平頂天花板／兩個小圓角，絕不穿出外框；滿力發射是拋物線：不碰屋頂，掉到天空區中段才到左緣

const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const RIN := G.RAIL_R_PATH      # 71：球心可達的圓角半徑
const FLAT := G.RAIL_FLAT_Y     # 132：球心貼在平頂時的高度
const LEFTX := G.RAIL_LEFT_X    # 80：左側內壁的球心 x
const RIGHTX := G.RAIL_CH_X     # 675：右側（發射道內牆）的球心 x

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


# 從 pos 以 vel 丟一顆球；回傳 {miny, minx, maxx, touch_flat, touch_corner, lasty}
func _fly(pos: Vector2, vel: Vector2, frames: int) -> Dictionary:
	game.board.reset()
	await get_tree().physics_frame
	var b: RigidBody2D = game.balls.spawn(pos, vel, BDB.tint("basic"), 0, {}, "basic")
	for c in b.body_entered.get_connections():
		b.body_entered.disconnect(c["callable"])
	var ctr_tr := Vector2(G.CORNER_TR_X, G.CORNER_Y)
	var ctr_tl := Vector2(G.CORNER_TL_X, G.CORNER_Y)
	var miny := INF
	var minx := INF
	var maxx := -INF
	var lasty := pos.y
	var touch_flat := false
	var touch_corner := false
	for f in frames:
		await get_tree().physics_frame
		if not is_instance_valid(b):
			break
		miny = minf(miny, b.position.y)
		minx = minf(minx, b.position.x)
		maxx = maxf(maxx, b.position.x)
		if b.position.y < G.CORNER_Y:
			if b.position.y <= FLAT + 2.0:
				touch_flat = true
			if b.position.distance_to(ctr_tr) >= RIN - 1.5 or b.position.distance_to(ctr_tl) >= RIN - 1.5:
				touch_corner = true
		lasty = b.position.y
	game.balls.balls.erase(b)
	if is_instance_valid(b):
		b.free()
	return {"miny": miny, "minx": minx, "maxx": maxx, "lasty": lasty,
		"touch_flat": touch_flat, "touch_corner": touch_corner}


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	game.set_process(false)
	Engine.time_scale = 1.0
	print("ROOF flat=%.0f r=%.1f 左牆球心 x=%.0f 右牆球心 x=%.0f" % [FLAT, RIN, LEFTX, RIGHTX])

	# ① 正中央往上丟：撞平頂後掉回盤面，球心不得高於平頂
	var a: Dictionary = await _fly(Vector2(380, 700), Vector2(0, -2100), 260)
	_check("flat_hit", a["touch_flat"], "miny=%.1f touch=%s" % [a["miny"], a["touch_flat"]])
	_check("flat_top", a["miny"] >= FLAT - 16.0 and a["miny"] <= FLAT + 40.0, "miny=%.1f 平頂=%.0f" % [a["miny"], FLAT])
	_check("flat_falls_back", a["lasty"] > 400.0, "lasty=%.1f" % a["lasty"])

	# ② 斜撞左上小圓角：沿圓角滑，不得鑽出外框
	var b2: Dictionary = await _fly(Vector2(240, 760), Vector2(-1400, -2100), 260)
	_check("left_corner", b2["touch_corner"] and b2["minx"] >= LEFTX - 6.0,
		"minx=%.1f miny=%.1f touch=%s" % [b2["minx"], b2["miny"], b2["touch_corner"]])

	# ③ 斜撞右上小圓角（對稱）
	var c3: Dictionary = await _fly(Vector2(560, 760), Vector2(1400, -2100), 260)
	_check("right_corner", c3["touch_corner"] and c3["maxx"] <= RIGHTX + 6.0,
		"maxx=%.1f miny=%.1f touch=%s" % [c3["maxx"], c3["miny"], c3["touch_corner"]])

	# ④ 貼著左牆往上：不得鑽出左外框
	var d4: Dictionary = await _fly(Vector2(LEFTX + 10.0, 900), Vector2(-60, -1900), 260)
	_check("hug_left_wall", d4["minx"] >= LEFTX - 4.0, "minx=%.1f miny=%.1f" % [d4["minx"], d4["miny"]])

	# ⑤ 極速正面撞平頂：一幀最多超出一點點，不能整顆穿過框（框厚 15）
	var e5: Dictionary = await _fly(Vector2(380, 700), Vector2(0, -3600), 260)
	_check("no_tunnel", e5["miny"] >= FLAT - 30.0, "miny=%.1f" % e5["miny"])

	# ⑥ 滿力發射：不碰屋頂，往下掉了一段才碰到左緣
	game.board.reset()
	await get_tree().physics_frame
	var sp: RigidBody2D = game.balls.spawn(Vector2(G.RAIL_CH_X, G.LAUNCH_Y), Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
	sp.freeze = true                 # 跟 game._launch 一樣：貼軌期間凍結剛體，位置由軌道決定
	sp.set_meta("lrail", {"st": "lane", "s": 0.0, "v": G.LAUNCH_V_MAX})
	var miny2 := INF
	var minx2 := INF
	var exited := false
	var left_y := -1.0      # 第一次到左緣時的高度
	for f in 320:
		await get_tree().physics_frame
		if not is_instance_valid(sp):
			break
		miny2 = minf(miny2, sp.position.y)
		if sp.has_meta("lrail_done"):
			exited = true
			minx2 = minf(minx2, sp.position.x)
			if left_y < 0.0 and sp.position.x <= LEFTX + 4.0:
				left_y = sp.position.y
	_check("full_power_under_roof", exited and miny2 > FLAT + 1.0 and miny2 <= FLAT + 30.0, "miny=%.1f 出軌=%s" % [miny2, exited])
	_check("full_power_left", minx2 <= LEFTX + 24.0 and left_y > 360.0, "最左 x=%.1f（左欄球心 %.0f），到左緣時 y=%.0f" % [minx2, LEFTX, left_y])
	game.balls.balls.erase(sp)
	if is_instance_valid(sp):
		sp.free()

	# ⑦ 格子：屋頂整個在盤面上方，0 格被吃掉；左上角照樣能擺
	var bad: Array = []
	for cx in G.COLS:
		for cy in 12:
			if game.board.blocked_cell(cx, cy):
				bad.append(Vector2i(cx, cy))
	print("ROOF blocked_cells=%d %s" % [bad.size(), str(bad)])
	_check("roof_cell_count", bad.is_empty(), "n=%d" % bad.size())
	var chk_ok: Dictionary = game.board.place_check("sparrow", 0, 0, 1, 1, -1, 0, [], true)
	_check("roof_allow_corner", bool(chk_ok.get("ok", false)), str(chk_ok.get("reason")))

	print("ROOF RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()
