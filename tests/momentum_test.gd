extends Node

# 衝勁回歸測試（接力管速度、聲勢管彈力；headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/momentum_test.tscn"
# 彈回高度與最低彈開速度的逐級實測在 bounce_test、push_test；這裡測其餘：
#   rate_* / level_* / throw_* / feel_*   數值表逐點比對規格（數字刻意寫死，不讀常數）
#   ov_*        測試關覆寫層：端點、中間各級、還原、一般遊戲不吃
#   time_*      時間控制器：每步恆為 1/120、起步 0.85、漸變約 0.25 秒、停頓與慢動作的真實長度與還原
#   repeat_*    連續撞同一個零件也照級數彈；會轉的零件扣掉接觸點速度
#   cool_*      冷卻中夾一次停頓不重複計分
#   off_*       零件後退 26 px 時，效果的起點與方向不變
#   path_*      固定種子鎖 0.85／1.40／不鎖、有無停頓：路線、碰撞順序、分數逐位元相同

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const M = preload("res://scripts/v4/momentum.gd")
const Trace = preload("res://tests/path_trace.gd")
const FRAME := 1.0 / 120.0    # --fixed-fps 120：每個畫面幀的真實秒數

var game: Node2D = null
var bm = null
var board = null
var fails := 0
var hits: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	board = game.board
	_test_tables()
	_test_ov()
	await _test_level_live()
	await _test_time()
	await _test_repeat()
	await _test_rotor()
	await _test_cooldown()
	await _test_off()
	await _test_path()
	var old := game
	remove_child(old)
	_check("time_exit", Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120)
	old.queue_free()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()


func _near(a: float, b: float, eps := 0.0001) -> bool:
	return absf(a - b) <= eps


func _test_tables() -> void:
	var bad := ""
	for q in [[0, 0.85], [1, 0.85], [4, 0.85], [7, 0.925], [10, 1.0], [15, 1.075], [20, 1.15], [25, 1.2], [30, 1.25], [40, 1.325], [50, 1.4], [500, 1.4]]:
		if not _near(M.rate(float(q[0])), float(q[1])):
			bad += " %s→%.3f" % [q[0], M.rate(float(q[0]))]
	_check("rate_table", bad == "", bad)
	bad = ""
	for q in [[0, 0], [19.9, 0], [20, 1], [49.9, 1], [50, 2], [124.9, 2], [125, 3], [299.9, 3], [300, 4], [99999, 4]]:
		if M.level(float(q[0])) != int(q[1]):
			bad += " %s→%d" % [q[0], M.level(float(q[0]))]
	_check("level_table", bad == "", bad)
	bad = ""
	for lv in 5:
		var want := [[0.65, 0.73, 0.80, 0.87, 0.92][lv], [0.80, 0.86, 0.91, 0.95, 0.97][lv], [420, 560, 760, 1000, 1300][lv],
			[560, 740, 980, 1220, 1450][lv], [0.85, 0.93, 1.0, 1.08, 1.15][lv], [0.0, 0.0, 0.05, 0.09, 0.14][lv],
			[0.03, 0.08, 0.14, 0.20, 0.26][lv], [4, 8, 14, 20, 26][lv], [0.5, 1.5, 3.0, 5.0, 8.0][lv]]
		var got := [M.height(0.7, lv), M.height(0.9, lv), M.push(0.3, lv), M.push(0.85, lv), M.throw_mul(lv), M.STOP_SEC[lv],
			M.PART_SQUASH[lv], M.KNOCK[lv], M.SHAKE[lv]]
		for i in want.size():
			if not _near(float(want[i]), float(got[i])):
				bad += " 第%d級[%d]=%.3f" % [lv, i, float(got[i])]
		if not _near(M.height(0.1, lv), 0.01) or M.push(0.1, lv) != 0.0 or M.bounce_ratio(0.1, lv) != 1.0:
			bad += " 吸震墊%d" % lv
	_check("level_values", bad == "" and M.SQUASH == [[0.85, 1.15], [0.70, 1.36], [0.62, 1.45], [0.56, 1.55], [0.50, 1.65]], bad)
	_check("feel_level", M.feel_level(0, 10.0) == 0 and M.feel_level(0, 30.0) == 1 and M.feel_level(4, 99.0) == 4
		and M.feel_level(3, 30.0) == 4 and M.feel_level(4, 99.0, false) == 1 and M.feel_level(0, 0.0, false) == 0)
	# 接住再丟 750：第 0／2／4 級 1155／1359／1563 px/s
	var got2: Array = []
	for raw in [0.0, 100.0, 600.0]:
		var b: RigidBody2D = bm.spawn(Vector2(300, 300), Vector2.ZERO, Color.WHITE, 0, {}, "basic")
		b.set_meta("raw", raw)
		got2.append(roundi(750.0 * bm.impulse(b)))
		bm.balls.erase(b)
		b.free()
	_check("throw_impulse", absi(got2[0] - 1155) <= 1 and absi(got2[1] - 1359) <= 1 and absi(got2[2] - 1563) <= 1, str(got2))


func _test_ov() -> void:
	M.set_ov("rate_min", 0.7)
	M.set_ov("rate_max", 1.8)
	M.set_ov("height0", 0.5)
	M.set_ov("height4", 0.95)
	var ok := _near(M.rate(0.0), 0.7) and _near(M.rate(99.0), 1.8) and _near(M.rate(20.0), 0.7 + (1.15 - 0.85) * 1.1 / 0.55) \
		and _near(M.height(0.7, 0), 0.5) and _near(M.height(0.7, 4), 0.95) and M.height(0.7, 2) > 0.5 and M.height(0.7, 2) < 0.95 \
		and M.height(0.9, 0) < 0.80 and M.height(0.9, 4) > 0.97 and M.height(0.9, 4) < 1.0 and _near(M.base_height(0.7), 0.80)
	_check("ov_ends", ok, "%.3f %.3f %.3f" % [M.rate(20.0), M.height(0.7, 2), M.height(0.9, 4)])
	M.set_ov("rate_lock", 1.4)
	M.set_ov("level_lock", 4)
	_check("ov_lock", _near(M.rate(0.0), 1.4) and M.level(0.0) == 4)
	M.set_ov("nope", 1.0)
	game.start_run("nail")   # 一般遊戲開新局：覆寫全清掉
	_check("ov_cleared", not M.has_ov() and _near(M.rate(0.0), 0.85) and M.level(0.0) == 0 and _near(M.height(0.7, 0), 0.65))


# 真的撞一下：剛發生的這次碰撞也算；扣聲勢降級；援軍第 0 級；丟出、分裂
func _test_level_live() -> void:
	bm.set_physics_process(false)
	board.reset()
	var hi: int = board.place("hedgehog", 10, 20, 0)
	var b: RigidBody2D = bm.spawn(Vector2(300, 300), Vector2.ZERO, Color.WHITE, 0, {hi: true}, "basic")
	b.set_meta("raw", 49.0)
	var before: int = bm.ball_level(b)
	bm._on_body(board.bodies[hi], b)
	_check("level_includes_hit", before == 1 and bm.ball_level(b) == 2, "raw=%.0f" % float(b.get_meta("raw")))
	b.set_meta("raw", 75.0)
	var fe: int = board.place_hazard("fence", 16, 24, 0)
	bm._hazard_effect(b, board.parts[fe], DB.def("fence"))
	_check("level_drops", bm.ball_level(b) == 1, "raw=%.0f" % float(b.get_meta("raw")))
	b.set_meta("raw", 700.0)
	b.linear_velocity = Vector2.ZERO
	bm._split(b)
	var kid: RigidBody2D = bm.balls[-1]
	_check("level_split", kid != b and bm.ball_level(b) == 4 and bm.ball_level(kid) == 0
		and absf(kid.linear_velocity.x) <= 160.0 * G.BALL_SPEED and kid.linear_velocity.y <= 90.0 * G.BALL_SPEED)
	# 洞口吐回不吃聲勢級
	bm._spit_back(b, {"spit": "same"})
	_check("level_spit", _near(b.linear_velocity.length(), 880.0 * G.BALL_SPEED, 1.0), "%.0f" % b.linear_velocity.length())
	# 丟出的速度看放手當下的級數
	b.set_meta("raw", 0.0)
	b.set_meta("settled", false)
	var kd: Dictionary = DB.def("hedgehog").duplicate()
	kd.merge({"hold": 0.05, "throw": 750.0, "aim": "up"}, true)
	bm._catch_late(b, hi, kd)
	var v0: float = ((b.get_meta("hold") as Dictionary)["vel"] as Vector2).length()
	b.set_meta("raw", 600.0)
	for k in 8:
		if bm.is_held(b):
			bm._advance_hold(b, M.STEP)
	_check("throw_live", _near(v0, 1155.5, 1.0) and _near(b.linear_velocity.length(), 1563.3, 1.0), "%.0f→%.0f" % [v0, b.linear_velocity.length()])
	bm.clear_all()
	bm.set_physics_process(true)
	await get_tree().process_frame


func _step_ok() -> bool:
	return is_equal_approx(Engine.time_scale * 120.0, float(Engine.physics_ticks_per_second))


func _fly() -> RigidBody2D:
	game.state = "build"
	var b: RigidBody2D = game._spawn_shot(Vector2(340, 200), Vector2.ZERO)
	b.gravity_scale = 0.0
	return b


func _test_time() -> void:
	board.reset()
	game.coins.clear()
	game.score.begin_shot()
	_check("time_idle", Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120)
	var b := _fly()
	_check("time_start", _near(game.time_rate, 0.85) and Engine.physics_ticks_per_second == 102 and _step_ok(), "ticks=%d" % Engine.physics_ticks_per_second)
	# 接力 15 → 30：約 0.25 秒內由 1.075 升到 1.25，不跳
	game.score.combo = 15
	for k in 120:
		await get_tree().process_frame
	var r0: float = game.time_rate
	game.score.combo = 30
	var last := r0
	var jump := 0.0
	var need := -1.0
	var bad := 0
	for k in 60:
		await get_tree().process_frame
		jump = maxf(jump, game.time_rate - last)
		last = game.time_rate
		bad += 0 if _step_ok() else 1
		if need < 0.0 and absf(game.time_rate - 1.25) < 0.01:
			need = float(k + 1) * FRAME
	_check("time_ease", _near(r0, 1.075, 0.001) and _near(last, 1.25, 0.001) and jump < 0.05 and need > 0.12 and need < 0.3 and bad == 0,
		"%.3f→%.3f 用 %.2f 秒，單幀最多 %.3f" % [r0, last, need, jump])
	# 停頓：真實 0.14 秒、倍率 0.05，結束後一幀內回到原速率，中間不會連跳好幾步
	var n0: int = bm.step_n
	game._hit_stop(0.14)
	var dur := 0
	var burst := 0
	var in_stop := -1
	for k in 60:
		var s0: int = bm.step_n
		await get_tree().process_frame
		await get_tree().process_frame   # 這兩幀合起來最多該走 3 步（120 fps、×1.25）
		burst = maxi(burst, bm.step_n - s0)
		if game.time_fx.has("stop"):
			dur += 2
			in_stop = bm.step_n - n0
			bad += 0 if _step_ok() and Engine.time_scale < 0.08 else 1
	_check("time_stop", absf(float(dur) * FRAME - 0.14) < 0.03 and in_stop <= 3 and burst <= 5 and bad == 0 and _near(game.time_rate, 1.25, 0.001)
		and Engine.physics_ticks_per_second == 150, "停 %.3f 秒、停頓中走 %d 步、兩幀最多 %d 步" % [float(dur) * FRAME, in_stop, burst])
	# 慢動作：0.2 倍、0.3 秒；期間重擊不另外停；結束回到當時的接力速率
	game._slowmo()
	var slow := Engine.time_scale
	game._hit_stop(0.14)
	var only: bool = not game.time_fx.has("stop") and _near(Engine.time_scale, slow)
	game.score.combo = 50
	dur = 0
	for k in 120:
		await get_tree().process_frame
		dur += 1 if game.slowmo_on else 0
	_check("time_slowmo", only and _near(slow, 0.25, 0.005) and absf(float(dur) * FRAME - 0.3) < 0.03 and Engine.physics_ticks_per_second == 168
		and _step_ok(), "%.3f，%.3f 秒 → %.3f" % [slow, float(dur) * FRAME, Engine.time_scale])
	# 兩個效果同時存在取較小的
	game.time_fx_add("a", 0.5, 1.0)
	game.time_fx_add("b", 0.1, 1.0)
	var both := Engine.time_scale
	game.time_fx_end("b")
	var one := Engine.time_scale
	game.time_fx_end("a")
	_check("time_min", _near(both, 0.14, 0.005) and _near(one, 0.7, 0.005) and _near(Engine.time_scale, 1.4, 0.005), "%.3f %.3f %.3f" % [both, one, Engine.time_scale])
	# 離開飛行：速率與停頓一起結束
	game._hit_stop(5.0)
	bm.balls.erase(b)
	b.free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("time_land", game.state != "flying" and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120 and game.time_fx.is_empty(), game.state)
	# 下一投從 0.85 開始；飛到一半開新局也還原
	game.score.begin_shot()
	_fly()
	var again: float = game.time_rate
	game.score.combo = 50
	for k in 60:
		await get_tree().process_frame
	game._slowmo()
	game.start_run("nail")
	_check("time_new", _near(again, 0.85) and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120 and not game.slowmo_on)
	# 力道不足滾回來：也回到 ×1.00
	_fly()
	bm._return_to_plunger(bm.balls[-1])
	_check("time_back", game.state == "build" and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120)
	await get_tree().process_frame


# 第 0 級連續撞同一隻：第 2 次沒有推力，但彈回仍是第 0 級的 65%
func _test_repeat() -> void:
	game.set_process(false)
	board.reset()
	await get_tree().physics_frame
	var hi: int = board.place("hedgehog", 10, 28, 0)
	await get_tree().physics_frame
	var c: Vector2 = board.raw_center_of(board.parts[hi])
	for lv in [0, 4]:
		var b: RigidBody2D = bm.spawn(c + Vector2(0, -400), Vector2.ZERO, Color.WHITE, 0, {hi: true}, "basic")
		b.set_meta("raw", 600.0 if lv == 4 else 0.0)
		var tops: Array = []
		var low: float = c.y - bm.part_extent(board.parts[hi], Vector2.UP) - float(b.get_meta("br"))   # 剛好碰到的高度
		var y := b.position.y
		var up := false
		for f in 900:
			await get_tree().physics_frame
			if lv == 0:
				b.set_meta("raw", 0.0)
			var now := b.position.y
			if now < y:
				up = true
			elif up:
				up = false
				tops.append(low - y)
				if tops.size() >= 2:
					break
			y = now
		bm.balls.erase(b)
		b.free()
		var h2 := float(tops[1]) / float(tops[0])
		_check("repeat_lv%d" % lv, absf(h2 - (0.65 if lv == 0 else 0.92)) <= 0.03, "第 2 次彈回 %.3f" % h2)
	game.set_process(true)


# 會轉的零件：只有「相對於接觸點」的離開速度照級數縮放
func _test_rotor() -> void:
	var seen := 0
	var worst := 0.0
	var turned := 0.0
	board.reset()
	await get_tree().physics_frame
	var ri: int = board.place("hummingbird", 10, 6, 0)
	await get_tree().physics_frame
	var c: Vector2 = board.raw_center_of(board.parts[ri])
	for k in 24:
		var a := TAU * float(k) / 24.0
		var b: RigidBody2D = bm.spawn(c + Vector2.from_angle(a) * 130.0, Vector2.from_angle(a + 0.12) * -1900.0, Color.WHITE, 0, {ri: true}, "basic")
		b.gravity_scale = 0.0
		b.linear_damp = 0.0
		b.set_meta("raw", 700.0)
		var rec := {}
		b.body_entered.connect(func(o: Node) -> void:
			if rec.is_empty() and o.has_meta("pi"):
				var st := PhysicsServer2D.body_get_direct_state(b.get_rid())
				for i in st.get_contact_count():
					if st.get_contact_collider_id(i) == o.get_instance_id():
						var n: Vector2 = (b.position - b.linear_velocity * M.STEP - st.get_contact_collider_position(i)).normalized()
						rec["n"] = n
						rec["sv"] = st.get_contact_collider_velocity_at_position(i).dot(n)
						rec["v"] = b.linear_velocity.dot(n))
		for f in 40:
			await get_tree().physics_frame
			if rec.has("v"):
				break
		if rec.has("v") and float(rec["v"]) - float(rec["sv"]) > 1300.0:   # 比第 4 級最低彈開速度快，才量得到倍率
			await get_tree().physics_frame
			var out0 := float(rec["v"]) - float(rec["sv"])
			var out1 := b.linear_velocity.dot(rec["n"]) - float(rec["sv"])
			worst = maxf(worst, absf(out1 / out0 - sqrt(0.92 / 0.80)))
			turned = maxf(turned, absf(float(rec["sv"])))
			seen += 1
		bm.balls.erase(b)
		b.free()
	_check("repeat_rotor", seen >= 3 and worst < 0.01 and turned > 20.0, "量到 %d 次，倍率最多差 %.4f，接觸點速度最高 %.0f" % [seen, worst, turned])


# 冷卻中遇到停頓：遊戲時間才過 0.05 秒，再碰不計分；滿 0.15 秒就計分
func _test_cooldown() -> void:
	board.reset()
	game.score.begin_shot()
	var hi: int = board.place("hedgehog", 10, 28, 0)
	var b := _fly()
	b.set_meta("used", {hi: true})
	bm._on_body(board.bodies[hi], b)
	var h1 := int(b.get_meta("hits"))
	game._hit_stop(0.14)
	while game.time_fx.has("stop"):
		await get_tree().process_frame
	OS.delay_msec(200)   # 系統時鐘早就超過 150 毫秒
	var s0: int = bm.step_n
	while bm.step_n < s0 + 4:
		await get_tree().physics_frame
	bm._on_body(board.bodies[hi], b)
	var h2 := int(b.get_meta("hits"))
	while bm.step_n < s0 + 18:
		await get_tree().physics_frame
	bm._on_body(board.bodies[hi], b)
	_check("cool_hit_stop", h1 == 1 and h2 == 1 and int(b.get_meta("hits")) == 2, "%d %d %d" % [h1, h2, int(b.get_meta("hits"))])
	bm.clear_all()
	game.start_run("nail")
	await get_tree().process_frame


# 每隻會改小豬速度或位置的動物：零件後退 26 px 時跟靜止時的結果一模一樣
func _test_off() -> void:
	bm.set_physics_process(false)
	game.set_process(false)
	var bad := ""
	var n := 0
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		if String(d["eff"]) in ["roar", "echo"]:
			continue
		var res: Array = []
		for off in [Vector2.ZERO, Vector2(26, 0), Vector2(-18, 18)]:
			bm.clear_all()
			board.reset()
			var rows: Vector2i = DB.region_rows_of(String(d.get("region", "land")))
			var fp: Vector2i = board.foot(String(id), 0)
			var pi := -1
			for row in range(rows.x, rows.y + 1):
				if board.can_place(String(id), 10, row, fp.x, fp.y):
					pi = board.place(String(id), 10, row, 0)
					break
			if pi < 0:
				break
			var mate: int = board.place("hedgehog", 20, 24, 0)
			var p: Dictionary = board.parts[pi]
			p["off"] = off
			board.parts[mate]["off"] = off
			game.score.begin_shot()
			seed(77)
			var ctr: Vector2 = board.raw_center_of(p)
			var b: RigidBody2D = bm.spawn(ctr + Vector2(9, -30), Vector2(120, 400), Color.WHITE, 0, {}, "basic")
			if board.bodies.has(pi):
				bm._on_body(board.bodies[pi], b)
			for k in 3:
				bm._apply_fields(b, board.fields())
			await get_tree().process_frame
			var row_out: Array = [b.linear_velocity, b.position, float(b.get_meta("raw")), game.score.relay(), bm.balls.size()]
			if b.has_meta("hold"):
				row_out.append([b.get_meta("hold")["to"], b.get_meta("hold")["vel"]])
			if b.has_meta("gpath"):
				row_out.append(b.get_meta("gpath"))
			res.append(row_out)
		if res.size() == 3:
			n += 1
			if res[0] != res[1] or res[0] != res[2]:
				bad += " %s" % id
	_check("off_effects", bad == "" and n >= 25, "%d 種 %s" % [n, bad])
	bm.clear_all()
	bm.set_physics_process(true)
	game.set_process(true)
	game.start_run("nail")
	await get_tree().process_frame


# 固定種子（_time_locked）時速率照常；停頓在固定種子時不觸發，所以另外用 time_fx_add 直接登記
func _one_shot(lock: float, stops: bool) -> Array:
	for k in 2:
		await get_tree().process_frame
	game.tools.load_board(0)
	if lock > 0.0:
		M.set_ov("rate_lock", lock)
	else:
		M.unset_ov("rate_lock")
	var i0: int = bm.step_n
	hits = []
	game.confetti_marks.clear()   # 痕跡會留到下一投
	game.ember_marks.clear()
	game.fire()
	game._launch(0.75)
	var b: RigidBody2D = bm.balls[-1]
	var trace := Trace.new()
	trace.start(bm, b)
	b.body_entered.connect(func(o: Node) -> void: hits.append([bm.step_n - i0, int(o.get_meta("pi", -1))]))
	var rmax := 0.0
	var last := -1
	while game.state != "build":
		await get_tree().process_frame
		if game.state == "flying":
			rmax = maxf(rmax, Engine.time_scale)
			if stops and hits.size() != last:
				last = hits.size()
				game.time_fx_add("stop", M.STOP_MUL, 0.09)
	trace.stop()
	return [game.shot_paths[-1], hits, game.ball_scores[-1], rmax, trace.rows]


func _test_path() -> void:
	game.visible = false   # 不畫畫面，跑快一點
	game.overlay.visible = false
	game._toggle_test()
	var t: Node2D = game.tools
	t.layer.visible = false
	t.act("lv:4")
	t.clear_animals()
	t.set_pegs(true)
	var n := 0
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		if String(id) == "lion" or String(d["eff"]) in ["split", "pocket_copy", "portal"]:
			continue
		var fp: Vector2i = board.foot(String(id), 0)
		for k in 400:
			var c := Vector2i((n * 7 + k * 5) % (G.COLS - fp.x), (n * 11 + k * 3) % (G.ROWS - fp.y + 1))
			var room: Rect2 = G.cell_rect(c.x, c.y, fp.x, fp.y).grow(G.BALL_R * 2.0 + 6.0)
			var near := false
			for q in board.parts:
				near = near or (board.alive(q) and not bool(q.get("seed", false)) and board.raw_rect_of(q).intersects(room))
			if not near and board.can_place(String(id), c.x, c.y, fp.x, fp.y):
				board.place(String(id), c.x, c.y, 0)
				n += 1
				break
	t.save_board(0)
	t.act("seed")
	var same := ""
	var total := 0
	var top := 0.0
	var ties := 0   # 引擎在多點接觸那一步解出不同結果的比對（見 path_trace.gd）：不計入，但不能太多
	for bt in ["basic", "lucky", "confetti", "fuse"]:
		t.ball_type = bt
		for sv in [1, 2]:
			t.seed_val = sv
			var a: Array = await _one_shot(0.85, false)
			total += (a[1] as Array).size()
			for q in [["1.40", 1.4, false], ["不鎖", 0.0, false], ["停頓", 1.4, true]]:
				var r: Array = await _one_shot(float(q[1]), bool(q[2]))
				top = maxf(top, float(r[3]))
				if Trace.engine_split(a[4], r[4]):
					ties += 1
				elif a[0] != r[0] or a[1] != r[1] or a[2] != r[2]:
					same += " %s種子%d鎖%s(%d/%d 撞, %.0f/%.0f)" % [bt, sv, q[0], a[1].size(), r[1].size(), a[2], r[2]]
	_check("path_same", same == "" and total > 60 and top > 1.35 and ties <= 8, "盤面 %d 隻，8 種投法共 %d 次接觸，最高速率 %.2f，24 次比對中引擎多點接觸分岔 %d 次 %s" % [n, total, top, ties, same])
	game._toggle_test()
	_check("path_restore", not M.has_ov() and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120)
