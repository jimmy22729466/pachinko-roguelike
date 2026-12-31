extends Node

# v4.79 彈回高度（headless，真的盤面＋真的小豬）：從動物正上方 500 px 放下，量第一次彈回多高
#   godot --headless --fixed-fps 120 --path . "res://tests/bounce_test.tscn"
#   height_*  關掉逐幀邏輯只看物理材質（＝第 2 級）：水獺、刺蝟、犰狳 80%，青蛙 91%；所有球種相同
#   lv*_*     開著逐幀邏輯、小豬在第 0～4 級：一般／很彈／鐵樁／吸震墊的彈回高度照 momentum.gd 的表（容許 ±3 個百分點）
#   左右牆正面撞剩 70% 速度（容許 ±2%），第 0 級與第 4 級相同

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const M = preload("res://scripts/v4/momentum.gd")
const DROP := 500.0
const WANT := {"otter": 0.80, "hedgehog": 0.80, "armadillo": 0.80, "frog": 0.91}
# 規格表（刻意寫死，不讀 momentum.gd）
const LV_RAW := [-20.0, 22.0, 60.0, 160.0, 700.0]   # 碰到的那一下會先加聲勢（青蛙超過 20），加完要留在同一級
const LV_WANT := {"armadillo": [0.65, 0.73, 0.80, 0.87, 0.92], "hedgehog": [0.65, 0.73, 0.80, 0.87, 0.92],
	"stone": [0.65, 0.73, 0.80, 0.87, 0.92], "frog": [0.80, 0.86, 0.91, 0.95, 0.97], "pad": [0.01, 0.01, 0.01, 0.01, 0.01]}

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


# lv < 0：關掉 ball_mgr 的逐幀邏輯與碰撞效果，只留物理；lv 0～4：逐幀邏輯照跑，小豬帶著那一級的聲勢
func _drop(id: String, btype: String, lv := -1) -> float:
	game.board.reset()
	var idx := -1
	if bool(DB.def(id).get("wild", false)):
		idx = game.board.place_hazard(id, 10, 30, 0) if bool(DB.def(id).get("hazard", false)) else game.board.place_seed(id, 10, 30)
	for row in range(G.ROWS - 1, -1, -1):
		if idx < 0 and game.board.can_place(id, 10, row, game.board.foot(id, 0).x, game.board.foot(id, 0).y):
			idx = game.board.place(id, 10, row, 0)
	if idx < 0:
		return -1.0
	var ctr: Vector2 = game.board.raw_center_of(game.board.parts[idx])
	await get_tree().physics_frame
	await get_tree().physics_frame
	var b: RigidBody2D = game.balls.spawn(ctr + Vector2(0, -DROP), Vector2.ZERO, BDB.tint(btype), 0, {}, btype)
	if lv < 0:
		for c in b.body_entered.get_connections():
			b.body_entered.disconnect(c["callable"])
	else:
		b.set_meta("raw", LV_RAW[lv])
		b.set_meta("used", {idx: true})   # 動物效果關掉，只看彈力
	var y0 := b.position.y
	var low := y0
	var top := INF
	for f in 600:
		await get_tree().physics_frame
		var y := b.position.y
		if top == INF and b.linear_velocity.y >= 0.0:
			low = maxf(low, y)
		else:
			if y > top:
				break
			top = y
	game.balls.balls.erase(b)
	b.free()
	return (low - top) / (low - y0)


# 左右牆都要彈回七成：實際跑 ball_mgr 的逐幀邏輯，掃速度、起點（＝撞牆那一幀的對齊）、角度、最小與最大的球
func _wall_sweep() -> void:
	game.board.reset()
	game.balls.set_physics_process(true)
	await get_tree().physics_frame
	for btype in ["basic", _by_radius(false), _by_radius(true)]:
		var br := float(BDB.def(btype)["r"])
		for ang in [0.0, 1.0]:                # vy／vx：正面、45°
			var res := {}
			for sx in [-1.0, 1.0]:
				var lo := INF
				var hi := -INF
				var tan_lo := INF
				var out := 0
				var n := 0
				var face: float = G.WALL_LEFT + br if sx < 0.0 else G.FX1 - 2.0 - br
				for sp in range(200, 2001, 50):
					var six: Array = []
					for k in 6:               # 同時 6 顆（互不碰撞），起點各差 1/6 幀的路程
						var step := float(sp) / 120.0
						var q: RigidBody2D = game.balls.spawn(Vector2(face - sx * step * (4.0 + float(k) / 6.0), 500.0),
							Vector2(float(sp) * sx, float(sp) * ang), BDB.tint(btype), 0, {}, btype)
						q.gravity_scale = 0.0
						q.set_meta("lrail_done", true)
						six.append(q)
					for f in 12:
						await get_tree().physics_frame
						for q in six:
							if q.position.x < G.WALL_LEFT or q.position.x > G.FX1:
								out += 1
					for q in six:
						n += 1
						lo = minf(lo, -q.linear_velocity.x * sx / float(sp))
						hi = maxf(hi, -q.linear_velocity.x * sx / float(sp))
						tan_lo = minf(tan_lo, q.linear_velocity.y / float(sp))
					game.balls.clear_all()
					await get_tree().physics_frame
				res[sx] = tan_lo
				_check("wall70_%s_r%d_%s" % ["left" if sx < 0.0 else "right", int(br), "45deg" if ang > 0.0 else "front"],
					lo > 0.68 and hi < 0.72 and out == 0, "ratio=%.3f..%.3f vy=%.3f n=%d 穿牆=%d" % [lo, hi, tan_lo, n, out])
			_check("wall_same_vy_r%d_%s" % [int(br), "45deg" if ang > 0.0 else "front"], absf(float(res[-1.0]) - float(res[1.0])) < 0.01)


func _by_radius(biggest: bool) -> String:
	var best := "basic"
	for t in BDB.TYPES.keys():
		var d := float(BDB.def(t)["r"]) - float(BDB.def(best)["r"])
		if (d > 0.0) if biggest else (d < 0.0):
			best = String(t)
	return best


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	game.set_process(false)
	game.balls.set_physics_process(false)
	Engine.time_scale = 1.0
	for id in WANT:
		var h: float = await _drop(id, "basic")
		_check("height_" + String(id), absf(h - float(WANT[id])) <= 0.02,
			"bounce=%.2f h=%.3f want=%.2f" % [float(DB.def(id)["bounce"]), h, float(WANT[id])])
	game.balls.set_physics_process(true)
	for id in LV_WANT:
		for lv in 5:
			var hl: float = await _drop(id, "basic", lv)
			_check("lv%d_%s" % [lv, id], absf(hl - float(LV_WANT[id][lv])) <= 0.03, "h=%.3f want=%.2f" % [hl, float(LV_WANT[id][lv])])
	for lv in [0, 4]:
		var bw: RigidBody2D = game.balls.spawn(Vector2(340.0, 500.0), Vector2(-900.0, 0.0), BDB.tint("basic"), 0, {}, "basic")
		bw.gravity_scale = 0.0
		bw.set_meta("raw", LV_RAW[lv])
		var vb := 0.0
		for f in 120:
			await get_tree().physics_frame
			if bw.linear_velocity.x > 0.0:
				break
			vb = absf(bw.linear_velocity.x)
		_check("lv%d_wall" % lv, absf(bw.linear_velocity.x / vb - 0.70) <= 0.02, "keep=%.3f" % (bw.linear_velocity.x / vb))
		game.balls.balls.erase(bw)
		bw.free()
	game.balls.set_physics_process(false)
	var lo := INF
	var hi := -INF
	for t in ["basic"] + BDB.SPECIALS:
		if absf(float(BDB.def(t).get("r", 25.0)) - 25.0) > 0.01:
			continue
		var h2: float = await _drop("hedgehog", t)
		lo = minf(lo, h2)
		hi = maxf(hi, h2)
	_check("same_for_all_balls", hi - lo < 0.01, "%.3f..%.3f" % [lo, hi])
	# 說明視窗寫的要跟實際彈回高度一致
	for tip in [["armadillo", "彈回 65～92%"], ["stone", "彈回 65～92%"], ["snake", "彈回 80～97%"], ["pad", "幾乎不彈"]]:
		var txt: String = game._effect_summary(DB.def(tip[0]))
		_check("tip_" + String(tip[0]), txt.contains(tip[1]) and not txt.contains("反彈 0"), txt)
	for sx in [-1.0, 1.0]:
		game.board.reset()
		await get_tree().physics_frame
		var w: RigidBody2D = game.balls.spawn(Vector2(340.0, 500.0), Vector2(900.0 * sx, 0.0), BDB.tint("basic"), 0, {}, "basic")
		w.gravity_scale = 0.0
		var before := 0.0
		for f in 120:
			await get_tree().physics_frame
			if w.linear_velocity.x * sx < 0.0:
				break
			before = absf(w.linear_velocity.x)
		var keep: float = absf(w.linear_velocity.x) / maxf(before, 1.0)
		_check("wall_%s" % ("left" if sx < 0.0 else "right"), w.linear_velocity.x * sx < 0.0 and absf(keep - 0.70) <= 0.02, "keep=%.3f" % keep)
		game.balls.balls.erase(w)
		w.free()
	await _wall_sweep()
	# 空盤真發射：每格力道都要掉進盤面；路線不該隨 BALL_SPEED 改變，時間才會
	game.balls.set_physics_process(true)
	var land_x: Array = []
	for pw in [0.1, 0.4, 0.7, 0.85, 1.0, 1.0]:
		game.board.reset()
		await get_tree().physics_frame
		game._launch(pw)
		var b: RigidBody2D = game.balls.balls[-1]
		var t0 := -1.0
		var info := "沒進盤面"
		var ok := false
		var apex := INF
		for f in 480:
			await get_tree().physics_frame
			if not is_instance_valid(b) or bool(b.get_meta("settled")):
				break
			if b.freeze:
				continue
			if t0 < 0.0:
				t0 = f
			apex = minf(apex, b.position.y)
			if b.position.x < G.FX1 and b.position.y > G.FY0 + 400.0:
				ok = true
				land_x.append(b.position)
				info = "x=%.0f apex=%.0f t=%.2fs v=%.0f" % [b.position.x, apex, (f - t0) / 120.0, b.linear_velocity.length()]
				break
		_check("launch_%.2f" % pw, ok, info)
		game.balls.clear_all()
		await get_tree().process_frame
	# 同一個力道連發兩次，路線要一模一樣（首球決定性）
	var same: bool = land_x.size() == 6 and (land_x[4] as Vector2).distance_to(land_x[5]) < 0.01
	_check("launch_repeat", same, str(land_x.slice(4)))
	# 低於有效力道：爬不到洞口就滑回拉把（免費重拉、不消耗一顆球）
	game.board.reset()
	await get_tree().physics_frame
	game._launch(0.05)
	var lb: RigidBody2D = game.balls.balls[-1]
	var returned := false
	var entered := false
	for f in 360:
		await get_tree().physics_frame
		if not is_instance_valid(lb):
			returned = true
			break
		if not lb.has_meta("lrail") and lb.position.y > G.FY0 + 300.0:
			entered = true
			break
	_check("low_power_back_to_plunger", returned and not entered, "entered=%s" % str(entered))
	game.balls.clear_all()
	await get_tree().process_frame
	# 高速不能穿過薄的碰撞體：以實際量到的最高球速再快三成，正面撞最細的動物、側牆
	game.balls.set_physics_process(false)
	for id in ["otter", "hedgehog", "stone", "wall"]:
		game.board.reset()
		var tgt := Vector2(G.FX0, 600.0)
		if id != "wall":
			var pi := -1
			for row in range(G.ROWS - 1, -1, -1):
				if id == "stone":
					pi = game.board.place_seed(id, 10, 20)
				elif game.board.can_place(id, 10, row, game.board.foot(id, 0).x, game.board.foot(id, 0).y):
					pi = game.board.place(id, 10, row, 0)
				if pi >= 0:
					break
			tgt = game.board.raw_center_of(game.board.parts[pi])
		await get_tree().physics_frame
		await get_tree().physics_frame
		var dir := Vector2.LEFT if id == "wall" else Vector2.DOWN
		var through := 0
		for k in 8:
			var f: RigidBody2D = game.balls.spawn(tgt - dir * (200.0 + 2.3 * k), dir * 2200.0, BDB.tint("basic"), 0, {}, "basic")
			for c in f.body_entered.get_connections():
				f.body_entered.disconnect(c["callable"])
			for i in 30:
				await get_tree().physics_frame
				if (f.position - tgt).dot(dir) > 0.0:
					through += 1
					break
			game.balls.balls.erase(f)
			f.free()
		_check("no_tunnel_" + String(id), through == 0, "through=%d/8" % through)
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()
