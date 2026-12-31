extends Node

# v4.85 固定推力（headless，真的盤面＋真的小豬＋真的 ball_mgr 逐幀邏輯）：
#   godot --headless --fixed-fps 120 --path . "res://tests/push_test.tscn"            # 判對錯
#   godot --headless --fixed-fps 120 --path . "res://tests/push_test.tscn" -- sweep=1 # 另外逐隻動物列表（只印數字）
#   rest_*   小豬靜置貼在零件正上方 → 以該級速度離開；slow_* 慢慢落下（15 px）一樣
#   side_*   從側面慢慢碰上（無重力）→ 沿法線被推開
#   以上都用第 2 級的小豬；push_lv*_* 是第 0～4 級 × 一般／很彈／吸震墊
#   fast_*   高處落下 → 彈回高度照第 2 級（80%／91%），推力沒有加進快撞
#   flat_* / nest_*  平躺的長條、兩隻動物（或動物與側牆）之間：4 秒內離開、不沒收，一次救援都不用
#   trap_*   會卡住小豬、要靠救援的凹槽（TRAPS）：救援方向是隨機的，所以各跑 TRAP_N 次看比例——
#            每次都要有結果（離開或沒收）、救援不超過 2 次、至少 TRAP_FREE 的比例離開。
#            亂數每次重設種子；單一種子的結果有偶然性，所以不能只看一次
#   again_*  連續撞同一個東西，第 2 次起不推；中間撞過牆、別的零件就恢復。分裂、接住、搬動、索引重用各一項
#   rescue_* 卡住最多救援 2 次，再卡住就沒收
# 動物效果先標成「已觸發」，只量推力本身。

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const GRAV := 980.0 * G.BALL_GRAVITY
# 麻雀（靠左牆）與孔雀之間的縫 42 px，比小豬（50 px）窄：正中央放下會卡約 2.9 秒才救援
const TRAPS := {"trap_sky": [["sparrow", 1, 12], ["peacock", 5, 11]]}
# 規格表（刻意寫死，不讀 momentum.gd）
const LV_RAW := [-20.0, 22.0, 60.0, 160.0, 700.0]   # 碰到的那一下會先加聲勢（青蛙超過 20）、要留在同一級
const LV_PUSH := {"armadillo": [420.0, 560.0, 760.0, 1000.0, 1300.0], "frog": [560.0, 740.0, 980.0, 1220.0, 1450.0],
	"pad": [0.0, 0.0, 0.0, 0.0, 0.0]}
const TRAP_N := 24
const TRAP_FREE := 0.6   # 實測 0.88～1.0（看用哪批種子）

var game: Node2D = null
var bm = null
var board = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _put(id: String, cx: int, cy: int, rot := 0) -> int:
	var d: Dictionary = DB.def(id)
	if bool(d.get("hazard", false)):
		return board.place_hazard(id, cx, cy, rot)
	if bool(d.get("wild", false)):
		return board.place_seed(id, cx, cy)
	return board.place(id, cx, cy, rot)


func _place_any(id: String, rot := 0) -> int:
	var d: Dictionary = DB.def(id)
	if bool(d.get("wild", false)):
		return _put(id, 13, 20, rot)
	var f: Vector2i = board.foot(id, rot)
	for off in range(0, 21):
		for row in [20 - off, 20 + off]:
			if row >= 0 and row < G.ROWS and board.can_place(id, 12, row, f.x, f.y, -1, rot):
				return _put(id, 12, row, rot)
	return -1


func _settle_board() -> void:
	board.recalc_boost()
	await get_tree().physics_frame
	await get_tree().physics_frame


# 從正上方往下掃，找出小豬剛好貼在盤面上的位置
func _touch(x: float, from_y: float) -> Vector2:
	var q := PhysicsShapeQueryParameters2D.new()
	var c := CircleShape2D.new()
	c.radius = G.BALL_R
	q.shape = c
	q.transform = Transform2D(0.0, Vector2(x, from_y))
	q.motion = Vector2(0.0, 600.0)
	q.collision_mask = 2
	var r: PackedFloat32Array = game.get_world_2d().direct_space_state.cast_motion(q)
	return Vector2(x, from_y + 600.0 * r[0])


# 撞柵欄會扣 40 聲勢：量柵欄時先補上，扣完才還在同一級
func _has_fence() -> bool:
	return board.parts.any(func(p): return board.alive(p) and String(p["id"]) == "fence")


func _ball(pos: Vector2, vel := Vector2.ZERO, btype := "basic", lv := 2) -> RigidBody2D:
	var used := {}
	for p in board.parts:
		used[int(p["idx"])] = true
	var b: RigidBody2D = bm.spawn(pos, vel, BDB.tint(btype), 0, used, btype)
	b.set_meta("raw", LV_RAW[lv] + (40.0 if _has_fence() else 0.0))
	return b


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


func _hp_full() -> void:
	for p in board.parts:
		if p.has("hp"):
			p["hp"] = 99


# 跑 sec 秒：回傳往 dir 的最高速度、貼著零件的幀數、離開起點 60 px 的時間、救援次數
func _watch(b: RigidBody2D, dir: Vector2, sec: float) -> Dictionary:
	var p0 := b.position
	var o := {"vmax": 0.0, "touch": 0, "away": -1.0, "nudge": 0, "pushes": 0}
	var last := 0.0
	for f in int(sec * 120.0):
		await get_tree().physics_frame
		if not is_instance_valid(b) or bool(b.get_meta("settled")):
			if float(o["away"]) < 0.0:
				o["away"] = f / 120.0
			break
		var v := b.linear_velocity.dot(dir)
		o["vmax"] = maxf(float(o["vmax"]), v)
		if v - last > 200.0:
			o["pushes"] = int(o["pushes"]) + 1
		last = v
		if b.get_contact_count() > 0:
			o["touch"] = int(o["touch"]) + 1
		if float(o["away"]) < 0.0 and b.position.distance_to(p0) > 60.0:
			o["away"] = (f + 1) / 120.0
		o["nudge"] = int(b.get_meta("nudge"))
	return o


func _ready() -> void:
	seed(4850)
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	board = game.board
	game.set_process(false)
	game.coins.clear()
	Engine.time_scale = 1.0
	if "sweep=1" in OS.get_cmdline_user_args():
		await _sweep()
		get_tree().quit()
		return
	var lo: float = LV_PUSH["armadillo"][2]
	var hi: float = LV_PUSH["frog"][2]
	var got := {}
	for row in [["armadillo", lo], ["hedgehog", lo], ["otter", lo], ["stone", lo], ["fence", lo], ["camera", lo],
			["frog", hi], ["bat", hi], ["pad", 0.0]]:
		var id := String(row[0])
		var want := float(row[1])
		for mode in ["rest", "slow", "side"]:
			board.reset()
			var idx := _place_any(id)
			_hp_full()
			await _settle_board()
			var ctr: Vector2 = board.raw_center_of(board.parts[idx])
			var b: RigidBody2D
			var dir := Vector2.UP
			if mode == "side" and id == "bat":
				continue   # 蝙蝠側面是斜邊，法線不是水平
			if mode == "side":
				# 從右邊慢慢靠上去（低於一般級推力），不受重力
				dir = Vector2.RIGHT
				b = _ball(ctr + Vector2(110.0, 0.0), Vector2(-160.0, 0.0))
				b.gravity_scale = 0.0
			else:
				b = _ball(_touch(ctr.x, ctr.y - 200.0) + Vector2(0.0, -15.0 if mode == "slow" else 0.0))
			var o: Dictionary = await _watch(b, dir, 0.5)   # 0.6 秒後會有靜止救援，量之前就停
			_kill(b)
			var v := float(o["vmax"])
			var ok := absf(v - want) <= want * 0.06 if want > 0.0 else v < 60.0
			got[id + mode] = v
			_check("%s_%s" % [mode, id], ok, "離開速度=%.0f（該級 %.0f）貼著 %d 幀" % [v, want, int(o["touch"])])
	_check("high_pushes_harder", float(got["frogrest"]) > float(got["armadillorest"]) * 1.2,
		"%.0f > %.0f" % [float(got["frogrest"]), float(got["armadillorest"])])

	# 各聲勢級（量到的是下一步的速度，少了一步重力約 19 px/s）
	for id in LV_PUSH:
		for lv in 5:
			board.reset()
			var il := _place_any(id)
			await _settle_board()
			var cl: Vector2 = board.raw_center_of(board.parts[il])
			var bl: RigidBody2D = _ball(_touch(cl.x, cl.y - 200.0), Vector2.ZERO, "basic", lv)
			var ol: Dictionary = await _watch(bl, Vector2.UP, 0.4)
			_kill(bl)
			var wl: float = LV_PUSH[id][lv]
			var vl := float(ol["vmax"])
			_check("push_lv%d_%s" % [lv, id], absf(vl - wl) <= 22.0 if wl > 0.0 else vl < 60.0, "離開速度=%.0f（%.0f）" % [vl, wl])

	# 所有球種同一個推力
	var a0 := INF
	var a1 := -INF
	for t in ["basic"] + BDB.SPECIALS:
		board.reset()
		var idx2 := _place_any("armadillo")
		await _settle_board()
		var c2: Vector2 = board.raw_center_of(board.parts[idx2])
		var b2: RigidBody2D = _ball(_touch(c2.x, c2.y - 200.0), Vector2.ZERO, t)
		var o2: Dictionary = await _watch(b2, Vector2.UP, 0.3)
		_kill(b2)
		a0 = minf(a0, float(o2["vmax"]))
		a1 = maxf(a1, float(o2["vmax"]))
	_check("same_for_all_balls", a1 - a0 < 12.0 and a0 > 200.0, "%.0f..%.0f" % [a0, a1])

	# 快撞：彈回高度不變（逐幀邏輯開著）
	for row in [["armadillo", 0.80], ["stone", 0.80], ["fence", 0.80], ["frog", 0.91], ["pad", 0.01]]:
		board.reset()
		var i3 := _place_any(String(row[0]))
		_hp_full()
		await _settle_board()
		var c3: Vector2 = board.raw_center_of(board.parts[i3])
		var t3 := _touch(c3.x, c3.y - 200.0)
		var b3: RigidBody2D = _ball(t3 + Vector2(0.0, -300.0))
		var h := await _rebound(b3, t3.y)
		_kill(b3)
		_check("fast_" + String(row[0]), absf(h - float(row[1])) <= 0.02, "h=%.3f want=%.2f" % [h, float(row[1])])

	# 平躺的長條、兩根鐵樁之間：4 秒內要離開，不靠救援
	# nest_*：實際對局量到會來回跳的凹槽（[動物, 欄, 列]，W＝靠左牆那側）
	var nests := {
		"nest_stone": [["stone", 12, 20], ["stone", 14, 20]],
		"nest_land": [["hedgehog", 12, 20], ["armadillo", 14, 22]],
		"nest_wall": [["armadillo", 3, 20]],
		"nest_high": [["frog", 10, 24], ["frog", 15, 24]],
	}
	for cs in ["flat_fence", "flat_otter"] + nests.keys():
		for dx in [0.0, 4.0]:
			board.reset()
			var c4: Vector2
			if nests.has(cs):
				var xs := 0.0
				for q in nests[cs]:
					var qi: int = board.parts.size()
					if bool(DB.def(String(q[0])).get("wild", false)):
						board.place_seed(String(q[0]), int(q[1]), int(q[2]))
					else:
						# 只要碰撞體，不管分區：直接放到指定格
						board.place(String(q[0]), int(q[1]), int(q[2]), 0)
					c4 = board.raw_center_of(board.parts[qi])
					xs += c4.x / float(nests[cs].size())
				if cs == "nest_wall":
					xs = (G.FX0 + c4.x) * 0.5
				c4.x = xs
			else:
				var i4 := _place_any(String(cs).substr(5))
				c4 = board.raw_center_of(board.parts[i4])
			_hp_full()
			await _settle_board()
			var b4: RigidBody2D = _ball(_touch(c4.x + dx, c4.y - 200.0))
			var miss0: int = game.miss_total
			var o4: Dictionary = await _watch(b4, Vector2.UP, 4.0)
			var gone: bool = not is_instance_valid(b4) or b4.position.y > c4.y + 60.0
			_kill(b4)
			var kept: bool = game.miss_total == miss0
			_check("%s_%d" % [cs, int(dx)], gone and kept and int(o4["nudge"]) == 0, "沒收=%s %s" % [not kept, str(o4)])
	await _test_traps()
	await _test_again(lo)
	await _test_rescue()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()


func _test_traps() -> void:
	for cs in TRAPS:
		for dx in [0.0, 4.0]:
			var free := 0
			var lost := 0
			var quick := 0
			var nmax := 0
			for k in TRAP_N:
				board.reset()
				var c := Vector2.ZERO
				for q in TRAPS[cs]:
					var i: int = board.place(String(q[0]), int(q[1]), int(q[2]), 0)
					var qc: Vector2 = board.raw_center_of(board.parts[i])
					c = Vector2(c.x + qc.x / float(TRAPS[cs].size()), qc.y)
				await _settle_board()
				seed(4850 + k)
				var b: RigidBody2D = _ball(_touch(c.x + dx, c.y - 200.0))
				var miss0: int = game.miss_total
				# 三次卡住判定（各 3 秒）加上彈跳時間，超過就算沒有結果
				for f in 20 * 120:
					await get_tree().physics_frame
					if not is_instance_valid(b) or bool(b.get_meta("settled")):
						break
					nmax = maxi(nmax, int(b.get_meta("nudge")))
					if b.position.y > c.y + 60.0:
						free += 1
						if int(b.get_meta("nudge")) == 0:
							quick += 1
						break
				if game.miss_total != miss0:
					lost += 1
				_kill(b)
			_check("%s_%d" % [cs, int(dx)], free + lost == TRAP_N and nmax <= bm.MAX_NUDGE and free >= int(TRAP_N * TRAP_FREE),
				"%d 次：離開 %d（不用救援 %d）、沒收 %d、最多救援 %d 次" % [TRAP_N, free, quick, lost, nmax])


# 直接改位置：物理伺服器也要一起改，不然下一步會被蓋回去
func _move(b: RigidBody2D, pos: Vector2) -> void:
	b.position = pos
	PhysicsServer2D.body_set_state(b.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, pos))


# 把小豬移到 from、用 vel 慢慢碰一次，回傳碰到之後往 dir 的最高速度（沒碰到回 -1）
func _bump(b: RigidBody2D, from: Vector2, vel: Vector2, dir: Vector2) -> float:
	_move(b, from)
	b.linear_velocity = vel
	b.angular_velocity = 0.0
	b.set_meta("trk", [])
	var top := -1.0
	var left := 8   # 碰到後只看幾幀，別讓牠飛去撞到別的東西
	for f in 60:
		await get_tree().physics_frame
		if b.get_contact_count() > 0:
			top = maxf(top, 0.0)
		if top >= 0.0:
			top = maxf(top, b.linear_velocity.dot(dir))
			left -= 1
			if left <= 0:
				break
	return top


# 連續撞同一個東西：第 2 次起不推（只剩原本的反彈，慢慢碰 160 px/s 彈回不到 160）
func _test_again(lo: float) -> void:
	const IN := Vector2(-160.0, 0.0)
	board.reset()
	var a := _place_any("armadillo")
	var pa: Dictionary = board.parts[a]
	# 刺蝟擺在同一區、離遠一點
	var h: int = board.place("hedgehog", 4, int(pa["cy"]), 0)
	await _settle_board()
	var at: Vector2 = board.raw_center_of(pa) + Vector2(70.0, 0.0)
	var at_h: Vector2 = board.raw_center_of(board.parts[h]) + Vector2(70.0, 0.0)
	var b: RigidBody2D = _ball(at)
	b.gravity_scale = 0.0
	var pushed := func(v: float) -> bool: return absf(v - lo) <= lo * 0.06
	var plain := func(v: float) -> bool: return v >= 0.0 and v < 161.0
	var v1 := await _bump(b, at, IN, Vector2.RIGHT)
	var v2 := await _bump(b, at, IN, Vector2.RIGHT)
	var v3 := await _bump(b, at, IN, Vector2.RIGHT)
	_check("again_same", pushed.call(v1) and plain.call(v2) and plain.call(v3), "第1～3次離開=%.0f／%.0f／%.0f" % [v1, v2, v3])
	var w := await _bump(b, Vector2(G.FX1 - 40.0, at.y), Vector2(160.0, 0.0), Vector2.LEFT)
	v1 = await _bump(b, at, IN, Vector2.RIGHT)
	v2 = await _bump(b, at, IN, Vector2.RIGHT)
	_check("again_after_wall", plain.call(w) and pushed.call(v1) and plain.call(v2), "牆=%.0f 之後=%.0f 再一次=%.0f" % [w, v1, v2])
	var vh := await _bump(b, at_h, IN, Vector2.RIGHT)
	v1 = await _bump(b, at, IN, Vector2.RIGHT)
	vh = minf(vh, await _bump(b, at_h, IN, Vector2.RIGHT))
	_check("again_alternate", pushed.call(v1) and pushed.call(vh), "刺蝟=%.0f 犰狳=%.0f" % [vh, v1])
	# 一直往零件上壓：只推一次
	_move(b, at)
	b.linear_velocity = IN * 2.0
	await get_tree().physics_frame
	var n := 0
	for f in 60:
		await get_tree().physics_frame
		if b.linear_velocity.x > lo * 0.8:
			n += 1
		b.linear_velocity = IN * 2.0
	_check("again_pressed_once", n == 1, "推了 %d 次" % n)
	# 被接住再放開、中間沒撞到別的：還是同一個東西
	v1 = await _bump(b, at_h, IN, Vector2.RIGHT)
	var cd: Dictionary = DB.def("hedgehog").duplicate()
	cd.merge({"hold": 0.1, "throw": 100.0, "aim": "up"}, true)
	bm._catch_late(b, h, cd)
	var held: bool = bm.is_held(b)
	for f in 40:
		await get_tree().physics_frame
	v2 = await _bump(b, at_h, IN, Vector2.RIGHT)
	_check("again_after_catch", held and not bm.is_held(b) and pushed.call(v1) and plain.call(v2), "接住前=%.0f 放開後=%.0f" % [v1, v2])
	# 分裂出來的小豬從空白記錄開始（聲勢也從 0＝第 0 級），原本那隻的記錄不變
	bm._split(b)
	var kid: RigidBody2D = bm.balls[bm.balls.size() - 1]
	var kid_lv0: bool = bm.ball_level(kid) == 0 and bm.ball_level(b) == 2
	kid.set_meta("raw", LV_RAW[2])
	kid.gravity_scale = 0.0
	_move(b, Vector2(300.0, 200.0))
	b.linear_velocity = Vector2.ZERO
	v1 = await _bump(kid, at_h, IN, Vector2.RIGHT)
	var is_kid := kid != b
	_kill(kid)
	v2 = await _bump(b, at_h, IN, Vector2.RIGHT)
	_check("again_split", is_kid and kid_lv0 and pushed.call(v1) and plain.call(v2), "分身=%.0f 本尊=%.0f" % [v1, v2])
	# 動物搬走：還是同一隻
	var moved: bool = board.move_to(h, 6, int(pa["cy"]), 0)
	await _settle_board()
	at_h = board.raw_center_of(board.parts[h]) + Vector2(70.0, 0.0)
	v1 = await _bump(b, at_h, IN, Vector2.RIGHT)
	_check("again_moved", moved and plain.call(v1), "搬走後=%.0f" % v1)
	# 盤面清空後索引重用：是別的東西
	board.reset()
	_place_any("stone")
	var h2: int = board.place("hedgehog", 6, int(pa["cy"]), 0)
	await _settle_board()
	v1 = await _bump(b, at_h, IN, Vector2.RIGHT)
	_check("again_index_reused", h2 == h and pushed.call(v1), "索引 %d→%d 離開=%.0f" % [h, h2, v1])
	_kill(b)
	# 同一步同時碰到兩根鐵樁：第一次推；原樣再碰一次不推
	board.reset()
	_hp_full()
	var s1: int = board.place_seed("stone", 12, 20)
	var s2: int = board.place_seed("stone", 14, 20)
	_hp_full()
	await _settle_board()
	var c1: Vector2 = board.raw_center_of(board.parts[s1])
	var c2: Vector2 = board.raw_center_of(board.parts[s2])
	var up := _touch((c1.x + c2.x) * 0.5, c1.y - 200.0) + Vector2(0.0, -10.0)
	b = _ball(up)
	b.gravity_scale = 0.0
	v1 = await _bump(b, up, Vector2(0.0, 160.0), Vector2.UP)
	var both: int = (b.get_meta("touch_last") as Array).size()
	v2 = await _bump(b, up, Vector2(0.0, 160.0), Vector2.UP)
	_check("again_two_at_once", both == 2 and v1 > 250.0 and plain.call(v2), "同時碰 %d 個 第1次=%.0f 第2次=%.0f" % [both, v1, v2])
	_kill(b)


# 懸空不動的小豬：靜止救援推一把後又把牠定住，看救援幾次、最後是不是沒收
func _test_rescue() -> void:
	board.reset()
	await _settle_board()
	var b: RigidBody2D = _ball(Vector2(300.0, 500.0))
	b.gravity_scale = 0.0
	var miss0: int = game.miss_total
	var n := 0
	var sec := -1.0
	for f in 1200:
		await get_tree().physics_frame
		if not is_instance_valid(b) or bool(b.get_meta("settled")):
			sec = f / 120.0
			break
		n = maxi(n, int(b.get_meta("nudge")))
		b.linear_velocity = Vector2.ZERO
		b.set_meta("stk", 0.0)   # 只測靜止救援：位移停滯的脫困（_anchor_stuck）會把次數歸零，兩套混在一起結果看亂數
	_check("rescue_max_2", n == 2 and sec > 0.0 and game.miss_total == miss0 + 1, "救援 %d 次，%.2f 秒沒收" % [n, sec])


func _rebound(b: RigidBody2D, y1: float) -> float:
	var y0 := b.position.y
	var top := INF
	for f in 400:
		await get_tree().physics_frame
		if b.linear_velocity.y < 0.0:
			top = minf(top, b.position.y)
		elif top < INF:
			break
	return (y1 - top) / (y1 - y0) if top < INF else 0.0


# 逐隻會碰撞的動物與設施 × 角度 × 落點：輕輕放上去 3 秒，看貼多久、多久離開、救援幾次
func _sweep() -> void:
	var tot := {"n": 0, "touch": 0, "nudge": 0, "never": 0}
	for id in DB.PARTS:
		var d: Dictionary = DB.def(String(id))
		if int(d["layer"]) != DB.L_MID or not board.PG.has_collider(d):
			continue
		var n := 0
		var touch := 0
		var nudge := 0
		var never := 0
		var away := 0.0
		var vm := 0.0
		for rot in [0, 30, 45, 90, 135, 180, 210, 270, 315]:
			for dx in [-14.0, 0.0, 14.0]:
				board.reset()
				var idx := _place_any(String(id), rot)
				if idx < 0:
					continue
				_hp_full()
				await _settle_board()
				var ctr: Vector2 = board.raw_center_of(board.parts[idx])
				var b: RigidBody2D = _ball(_touch(ctr.x + dx, ctr.y - 260.0) + Vector2(0.0, -2.0))
				var o: Dictionary = await _watch(b, Vector2.UP, 3.0)
				_kill(b)
				n += 1
				touch += int(o["touch"])
				nudge += int(o["nudge"])
				if float(o["away"]) < 0.0 or float(o["away"]) > 1.0:
					never += 1
				away += float(o["away"]) if float(o["away"]) >= 0.0 else 3.0
				vm = maxf(vm, float(o["vmax"]))
		if n == 0:
			continue
		tot["n"] += n
		tot["touch"] += touch
		tot["nudge"] += nudge
		tot["never"] += never
		print("SWEEP %-14s bounce=%.2f n=%d 貼著=%.0f幀 離開60px=%.2fs 超過1秒=%d 救援=%d vmax=%.0f" % [id, float(d["bounce"]), n,
			float(touch) / n, away / n, never, nudge, vm])
	print("SWEEP 全部 n=%d 貼著=%.0f幀 超過1秒=%d 救援=%d" % [tot["n"], float(tot["touch"]) / tot["n"], tot["never"], tot["nudge"]])
