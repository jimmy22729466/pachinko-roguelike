extends Node

# 打擊回饋回歸測試（停頓、壓扁、後退、模糊；headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/impact_test.tscn"
#   feel_*   各級後退、壓扁、震動照表；鐵樁與設施最高第 1 級、不停頓
#   stop_*   連續重擊只停一次、同一刻只算一次、每投 1.2 秒、慢動作中不停、音爆同一套限額
#   pose_*   真的撞一下：停頓中定格在壓扁、貼著夥伴；停完拉長彈開；後退沿撞進來的方向
#   text_*   停頓時浮字與音效字讓開小豬與夥伴、互不重疊、不出範圍；沒停頓時不動
#   blur_*   只在第 4 級停頓出現，會退掉，離開飛行與清場就清掉
#   ow_*     啾啾眼（> <）：撞到就閉、停頓不算在 0.45 秒內、到時睜開；抓起來閉著、放下與取消睜開
#   struggle_*  抓著時的掙扎：每隻有動有喘、落點與角度不變、放開立刻歸零
#   path_*   固定種子，有無停頓與演出：路線、碰撞順序、分數逐位元相同

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const M = preload("res://scripts/v4/momentum.gd")
const Trace = preload("res://tests/path_trace.gd")

var game: Node2D = null
var bm = null
var board = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(1)
	game.start_run("nail")
	await _frames(2)
	bm = game.balls
	board = game.board
	await _test_feel()
	await _test_stop()
	await _test_pose()
	await _test_text()
	await _test_blur()
	await _test_ow()
	await _test_struggle()
	await _test_path()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()


# 清空盤面、放一隻刺蝟，天上停一隻不受重力的小豬
func _fly(raw: float) -> Array:
	bm.clear_all()
	board.reset()
	game.coins.clear()
	game.score.begin_shot()
	game.state = "build"
	var i: int = board.place("hedgehog", 10, 20, 0)
	var b: RigidBody2D = game._spawn_shot(Vector2(300, 300), Vector2.ZERO)
	b.gravity_scale = 0.0
	b.set_meta("raw", raw)
	game.shake_amp = 0.0
	await _frames(3)
	return [b, board.parts[i]]


func _hit(b: RigidBody2D, p: Dictionary, gain := 10.0) -> void:
	b.set_meta("v_in", Vector2(0, 500))
	p["off"] = Vector2.ZERO
	p.erase("sq")
	game.on_ball_hit(b, p, DB.def(String(p["id"])), gain)


func _test_feel() -> void:
	var bad := ""
	for lv in 5:
		var f: Array = await _fly([0.0, 20.0, 50.0, 125.0, 300.0][lv])
		_hit(f[0], f[1])
		var p: Dictionary = f[1]
		if (p["off"] as Vector2).distance_to(Vector2(0, [4, 8, 14, 20, 26][lv])) > 0.01 \
				or not is_equal_approx(float(p["sq"]["amt"]), [0.03, 0.08, 0.14, 0.20, 0.26][lv]) \
				or not is_equal_approx(game.shake_amp, [0.5, 1.5, 3.0, 5.0, 8.0][lv]) \
				or not is_equal_approx(game.stop_len, [0.0, 0.0, 0.05, 0.09, 0.14][lv]):
			bad += " 第%d級 off=%s sq=%s shake=%.1f stop=%.2f" % [lv, p["off"], p["sq"], game.shake_amp, game.stop_len]
	_check("feel_levels", bad == "", bad)
	var g: Array = await _fly(0.0)
	_hit(g[0], g[1], 30.0)
	_check("feel_gain", is_equal_approx(float(g[1]["sq"]["amt"]), 0.08))
	for k in 6:
		game._add_shake(8.0)
	_check("feel_shake_cap", game.shake_amp == 8.0 and game.SHAKE_CAP == 8.0 and game.SHAKE_EVT <= M.SHAKE[2])
	# 鐵樁、設施：第 4 級的小豬也只有第 1 級回饋
	var f2: Array = await _fly(700.0)
	var peg: Dictionary = board.parts[board.place_seed("stone", 4, 24)]
	_hit(f2[0], peg, 99.0)
	var peg_ok: bool = not game.time_fx.has("stop") and (peg["off"] as Vector2).length() <= 8.01 and float(peg["sq"]["amt"]) == 0.08 \
		and game.shake_amp <= 1.51 and not game.impact_fx.visible
	_check("feel_peg", peg_ok, "%s %.1f" % [peg["off"], game.shake_amp])
	var pad: Dictionary = board.parts[board.place_hazard("pad", 16, 24, 0)]
	(f2[0] as RigidBody2D).set_meta("v_in", Vector2(300, 0))
	bm._hazard_hit(f2[0], pad, DB.def("pad"), int(pad["idx"]))
	_check("feel_hazard", not game.time_fx.has("stop") and is_equal_approx((pad["off"] as Vector2).x, 8.0) and float(pad["sq"]["amt"]) == 0.08)


# 等演出時鐘走 sec 秒（--fixed-fps 下引擎在停頓中給的 delta 會偏小，不能用幀數換算），順便累計停頓秒數
var _stopped := 0.0
func _run(sec: float) -> void:
	var t0: float = game.fx_clock
	while game.fx_clock - t0 < sec:
		var was: float = game.fx_clock
		var on: bool = game.time_fx.has("stop")
		await get_tree().process_frame
		if on:
			_stopped += game.fx_clock - was


func _test_stop() -> void:
	var f: Array = await _fly(700.0)
	_hit(f[0], f[1])
	var at: float = game.stop_at
	var first: bool = game.time_fx.has("stop")
	await _run(0.2)
	_hit(f[0], f[1])
	_check("stop_once", first and not game.time_fx.has("stop") and game.stop_at == at and (f[1]["off"] as Vector2).length() > 25.0
		and float(f[1]["sq"]["amt"]) == 0.26 and game.shake_amp == 8.0)
	await _run(0.2)
	_hit(f[0], f[1])
	_check("stop_again", game.time_fx.has("stop") and game.stop_at > at)
	# 同一刻兩隻小豬：只算一次，取較長的
	f = await _fly(60.0)
	_hit(f[0], f[1])
	var len1: float = game.stop_len
	(f[0] as RigidBody2D).set_meta("raw", 700.0)
	_hit(f[0], f[1])
	_hit(f[0], f[1])
	var left := float(game.time_fx["stop"]["left"])
	await _run(0.3)
	_check("stop_same_time", len1 == 0.05 and is_equal_approx(left, 0.14) and game.stop_used < 0.16, "合計 %.3f" % game.stop_used)
	# 每投上限：不停地重擊
	f = await _fly(700.0)
	_stopped = 0.0
	var n := 0
	for i in 60:
		var was: float = game.stop_at
		_hit(f[0], f[1])
		n += 1 if game.stop_at != was else 0
		await _run(0.1)
	_check("stop_cap", _stopped <= 1.2 and game.stop_used <= 1.2 and _stopped > 0.9 and n == 8, "停 %d 次共 %.3f 秒（記帳 %.3f）" % [n, _stopped, game.stop_used])
	f = await _fly(700.0)
	_check("stop_new_shot", game.stop_used == 0.0)
	# 慢動作中不停，長度照舊
	game._slowmo()
	var slow := Engine.time_scale
	_hit(f[0], f[1])
	_check("stop_slowmo", not game.time_fx.has("stop") and Engine.time_scale == slow and not game.impact_fx.visible)
	await _run(0.5)
	# 音爆吃同一套限額
	var u0: float = game.stop_used
	game.on_sonic(f[0], Vector2(300, 300), 900.0)
	var on: bool = game.time_fx.has("stop") and is_equal_approx(game.stop_len, 0.05)
	await _run(0.1)
	var u1: float = game.stop_used
	_hit(f[0], f[1])
	_check("stop_sonic", on and u1 > u0 and not game.time_fx.has("stop") and u1 - u0 < 0.07, "%.3f" % (u1 - u0))


func _test_pose() -> void:
	var f: Array = await _fly(700.0)
	var b: RigidBody2D = f[0]
	var p: Dictionary = f[1]
	var c: Vector2 = board.raw_center_of(p)
	var vis: Node2D = null
	for q in b.get_children():
		if "along" in q:
			vis = q
	b.position = c + Vector2(-150, -150)
	b.linear_velocity = Vector2(800, 800)
	var raw0: Vector2 = board.raw_center_of(p)
	for i in 120:
		await get_tree().process_frame
		if game.time_fx.has("stop"):
			break
	var off: Vector2 = p["off"]
	await _frames(6)
	var a := Vector2(vis.along, vis.across)
	var d0: Vector2 = vis.global_position
	var out := b.linear_velocity
	await _frames(5)
	var d1: Vector2 = vis.global_position
	var still: bool = game.time_fx.has("stop") and d0.distance_to(d1) < 2.5 and is_equal_approx(a.x, 0.5) and is_equal_approx(a.y, 1.65)
	_check("pose_freeze", still and out.dot(Vector2(1, 1)) < 0.0, "變形 %s，停頓中移動 %.2f px，已反彈速度 %s" % [a, d0.distance_to(d1), out.round()])
	_check("pose_knock", off.normalized().dot(Vector2(1, 1).normalized()) > 0.99 and off.length() > 25.0, str(off))
	# 小豬被壓扁的那一側正好貼著夥伴退後、壓扁後的表面
	var e: Dictionary = b.get_meta("impact")
	var skin: Vector2 = game._part_squash(p) * ((e["at"] as Vector2) + (p["off"] as Vector2))
	var gap: float = (d1 - skin).dot(e["n"]) - float(b.get_meta("br")) * 0.5
	_check("pose_touch", absf(gap) < 1.5, "空隙 %.2f px" % gap)
	var top := 0.0
	for i in 30:
		await get_tree().process_frame
		if not game.time_fx.has("stop"):
			top = maxf(top, vis.along)
	_check("pose_stretch", top > 1.4 and top <= 1.65, "%.2f" % top)
	await _frames(60)
	_check("pose_rest", game._part_squash(p) == Transform2D.IDENTITY and not p.has("sq") and (p["off"] as Vector2) == Vector2.ZERO
		and board.raw_center_of(p) == raw0 and vis.global_position.distance_to(bm._draw_base(b)) < 15.0,   # 停頓結束後接回真正的位置（容許差一個畫面幀）
		"off=%s sq=%s d=%.3f" % [p["off"], p.get("sq", {}), vis.global_position.distance_to(bm._draw_base(b))])


func _test_text() -> void:
	var font: Font = game._get_ui_font()
	var words := ["30 接力・烈焰", "音爆拆遷！×1", "震波！", "硬殼共振 ×2", "接力 +2"]
	var bad := ""
	# 盤面左緣、中間、右緣各一隻：旁邊不夠放就換邊
	for cx in [0, 13, 25]:
		var f: Array = await _fly(700.0)
		var b: RigidBody2D = f[0]
		var p: Dictionary = board.parts[board.place("hedgehog", cx, 28, 0)]
		var c: Vector2 = board.raw_center_of(p)
		b.position = c + Vector2(0, -48)
		await _frames(60)   # 鏡頭跟過去
		b.position = c + Vector2(0, -48)
		b.linear_velocity = Vector2.ZERO
		game.floaters.clear()
		game.sfx_words.clear()
		_hit(b, p)
		for i in words.size():
			game._add_float(b.position + Vector2(0, -30 + 4 * i), words[i], Color.WHITE, 18)
		game._add_sfx(c + Vector2(0, -34), "吸！", Color.WHITE, 24)
		game._dodge_texts(font)
		await _frames(4)
		var body: Rect2 = Rect2(game.impact_pos(b, b.position), Vector2.ZERO).grow(25.0).merge(board.rect_of(p))
		var rs: Array = []
		for q in game.floaters + game.sfx_words:
			var r: Rect2 = game._text_rect(font, q, game._text_at(font, q))
			if r.intersects(body) or not game._text_area().grow(0.5).encloses(r):
				bad += " %d:%s%s" % [cx, q.get("text", q.get("w")), r]
			for o in rs:
				if r.intersects(o):
					bad += " %d:重疊 %s" % [cx, q.get("text", q.get("w"))]
			rs.append(r)
		if rs.size() < 6 or not game.time_fx.has("stop"):
			bad += " %d:少字 %d" % [cx, rs.size()]
	var plain: Array = await _fly(0.0)
	game.floaters.clear()
	_hit(plain[0], plain[1])
	game._add_float(board.raw_center_of(plain[1]), "震波！", Color.WHITE, 18)
	game._dodge_texts(font)
	var q0: Dictionary = game.floaters[-1]
	_check("text_dodge", bad == "" and not q0.has("dodge") and game._text_at(font, q0) == q0["p"], bad)
	game.floaters.clear()
	game.sfx_words.clear()


func _test_blur() -> void:
	var fx: Node2D = game.impact_fx
	var f: Array = await _fly(150.0)
	_hit(f[0], f[1])
	var lv3: bool = game.time_fx.has("stop") and not fx.visible
	await _run(0.4)
	(f[0] as RigidBody2D).set_meta("raw", 700.0)
	_hit(f[0], f[1])
	await _frames(6)
	var peak: float = fx.power()
	var center: Vector2 = fx.mat.get_shader_parameter("center")
	await _run(0.14)
	var mid: float = fx.power()
	await _run(0.2)
	_check("blur_level4", lv3 and peak == 1.0 and center.distance_to((f[0] as RigidBody2D).position) < 30.0 and mid < 1.0 and mid > 0.0
		and not fx.visible, "最強 %.2f，停完剛過 %.2f" % [peak, mid])
	_hit(f[0], f[1])   # 距上次開始不到 0.35 秒以外 → 會停；再下一下就略過
	await _run(0.25)
	fx.clear()
	_hit(f[0], f[1])
	_check("blur_skipped", not game.time_fx.has("stop") and not fx.visible)
	await _run(0.3)
	_hit(f[0], f[1])
	var on: bool = fx.visible
	bm.balls.erase(f[0])
	(f[0] as Node).free()
	await _frames(2)
	_check("blur_land", on and game.state != "flying" and not fx.visible, game.state)
	f = await _fly(700.0)
	_hit(f[0], f[1])
	on = fx.visible
	game.start_run("nail")
	_check("blur_new_run", on and not fx.visible and Engine.time_scale == 1.0)
	await _frames(1)


# 手牌台上的動物會走動、會疊在一起：讓牠們各站各的格子不動，按下去才一定是想抓的那隻
func _line_up() -> void:
	game._sync_hand_walk()
	for i in game.hand.size():
		var st: Dictionary = game.hand_walk[i]
		st["x"] = game._hand_rect(i).get_center().x
		st["tx"] = st["x"]
		st["wait"] = 1e9


# 手上那隻現在的掙扎姿勢
func _pose() -> Dictionary:
	return game._struggle(game._ghost_id()) if game._ghost_ow() else game.ZART.STRUGGLE_REST


func _test_ow() -> void:
	# 被撞：第 4 級停 0.14 秒，停頓外再閉 0.45 秒；中途再撞就重新算
	var f: Array = await _fly(700.0)
	var p: Dictionary = f[1]
	var before: bool = game._part_ow(p)
	_hit(f[0], p)
	var on: bool = game._part_ow(p)
	var held := true
	while game.time_fx.has("stop"):
		held = held and game._part_ow(p)
		await get_tree().process_frame
	await _run(0.38)
	var late: bool = game._part_ow(p)
	await _run(0.12)
	_check("ow_hit", not before and on and held and late and not game._part_ow(p))
	_hit(f[0], p)
	await _run(0.4)
	_hit(f[0], p)
	await _run(0.35)
	var ext: bool = game._part_ow(p)
	await _run(0.3)
	_check("ow_extend", ext and not game._part_ow(p))
	# 鐵樁、設施沒有臉；穿過型、終點站、被接住也算被撞
	var peg: Dictionary = board.parts[board.place_seed("stone", 4, 24)]
	_hit(f[0], peg)
	var fish: Dictionary = board.parts[board.place("sardine", 4, 36, 0)]
	game.on_field_trigger(f[0], board.center_of(fish), DB.def("sardine"), fish)
	var star: Dictionary = board.parts[board.place("starfish", 10, 40, 0)]
	game.on_pocket_enter(star)
	_check("ow_kinds", not game._part_ow(peg) and game._part_ow(fish) and game._part_ow(star))
	# 每種有貼圖的動物都有眼睛位置；被打到那張本來就是 > <
	var bad := ""
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		if d.has("sprite") and (d.get("sprite_eyes", {}) as Dictionary).get("idle", []).size() != 2:
			bad += " " + String(id)
	_check("ow_sprites", bad == "", bad)

	# 拖盤面上的動物
	bm.clear_all()
	game._reset_time()
	game.state = "build"
	await _frames(2)
	var i: int = p["idx"]
	var c: Vector2 = board.raw_center_of(p)
	game._on_press(c)
	await _frames(2)
	var tap: bool = game._ghost_ow()          # 還沒移動：可能只是點一下轉向
	game._pointer_move(c + Vector2(60, 0))
	await _frames(2)
	var drag: bool = game._ghost_ow() and game._part_lifted(i)
	game._on_release(c + Vector2(60, 0))
	var put: bool = game._ghost_ow()
	await _run(1.0)
	c = board.raw_center_of(p)
	game._on_press(c)
	game._on_release(c)
	game._on_press(c)
	game._on_release(c)                        # 原地點兩下＝轉 45°
	await _frames(2)
	_check("ow_board_drag", not tap and drag and not put and not game._ghost_ow() and not game._part_ow(p) and int(p["rot"]) == 45,
		"tap=%s drag=%s put=%s rot=%d" % [tap, drag, put, int(p["rot"])])
	await _run(1.0)
	c = board.raw_center_of(p)
	game._on_press(c)
	game._pointer_move(c + Vector2(0, -900))   # 拖出盤面外：放不下
	await _frames(2)
	drag = game._ghost_ow() and not game.drag_valid
	game._on_release(c + Vector2(0, -900))
	put = game._ghost_ow()
	game._pointer_move(c)
	await _run(1.0)
	game._on_press(c)
	game._pointer_move(c + Vector2(50, 0))
	var again: bool = game._ghost_ow()
	game._move_hold_cancel()
	_check("ow_board_cancel", drag and not put and again and not game._ghost_ow() and board.raw_center_of(p).distance_to(c) < 0.01,
		"drag=%s put=%s again=%s" % [drag, put, again])
	await _run(1.0)

	# 從手牌拖出來：取消、再放下
	game.place_left = 99
	var out := []
	for k in 2:
		_line_up()
		var hc: Vector2 = game._hand_stand(0)
		game._on_press(hc)
		out.append(game._ghost_ow())
		game._pointer_move(hc + Vector2(0, -40))
		await _frames(2)
		out.append(game._ghost_ow())
		if k == 0:
			game._cancel_stale_drag()
		else:
			game._on_release(hc + Vector2(0, -4000))
		out.append(game._ghost_ow())
		await _run(1.2)
	_check("ow_hand_drag", out == [false, true, false, false, true, false] and not game.ghost_on, str(out))
	# 走動到疊在一起時，抓到的是畫在上層的那隻（遊戲本來就這樣），閉眼與掙扎的也是牠
	_line_up()
	game.hand_walk[1]["x"] = game.hand_walk[0]["x"]
	var both: Vector2 = game._hand_stand(0)
	game._on_press(both)
	game._pointer_move(both + Vector2(0, -40))
	await _frames(2)
	_check("ow_hand_overlap", game.drag_idx == 1 and game._ghost_ow() and game._ghost_id() == String(game.hand[1]["id"]), "抓到第 %d 隻" % game.drag_idx)
	game._cancel_stale_drag()
	await _run(1.2)
	_line_up()
	var spot := Vector2(-1, 0)
	var id0 := String(game.hand[0]["id"])
	var fp: Vector2i = board.foot(id0, 0)
	for cy in G.ROWS:
		if spot.x < 0 and board.can_place(id0, 1, cy, fp.x, fp.y):
			spot = Vector2(G.FX0, G.FY0) + (Vector2(1, cy) + Vector2(fp) * 0.5) * G.CELL
	var n0: int = game.hand.size()
	game._on_press(game._hand_stand(0))
	var got: int = game.drag_idx
	game._pointer_move(spot)
	await _frames(2)
	var up: bool = game._ghost_ow()
	var fit: bool = game.drag_valid
	game._on_release(spot)
	_check("ow_hand_place", got == 0 and fit and up and game.hand.size() == n0 - 1 and not game._ghost_ow() and not game._part_ow(board.parts[-1]),
		"%s 抓到第 %d 隻 放得下=%s 閉眼=%s 手牌 %d→%d %s" % [id0, got, fit, up, n0, game.hand.size(), game.drag_check.get("reason", "")])
	await _run(1.0)


# 掙扎：抓著時一直有動、有喘息；提示用的落點、角度、合法與否完全不變；放開立刻歸零
func _test_struggle() -> void:
	var bad := ""
	var paces := {}
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		var top := 0.0
		var first := 0.0
		var late := 0.0
		var rest := 0
		var fall := Vector2.ZERO
		for k in 1200:
			var t := float(k) / 120.0
			var s: Dictionary = game.ZART.struggle(String(id), d, t)
			var r := absf(float(s["rot"]))
			top = maxf(top, r)
			first = maxf(first, r if t < 1.0 else 0.0)
			late = maxf(late, r if t > 7.0 else 0.0)
			rest += 1 if is_zero_approx(float(s["force"])) else 0
			fall = fall.max((s["shift"] as Vector2).abs())
		paces[snappedf(float(rest) / 1200.0, 0.001)] = true
		if top > deg_to_rad(10.0) or first < 0.08 or late < 0.04 or late >= first or rest < 240 or rest > 700 or fall.x > 4.0 or fall.y > 7.0:
			bad += " %s(%.2f/%.2f/%.2f 喘 %d %s)" % [id, top, first, late, rest, fall]
	_check("struggle_shape", bad == "" and paces.size() > 20 and game.ZART.struggle("elephant", DB.def("elephant"), -1.0) == game.ZART.STRUGGLE_REST,
		"%d 種節奏 %s" % [paces.size(), bad])

	board.reset()
	game.state = "build"
	var i: int = board.place("elephant", 8, 20, 0)
	await _frames(2)
	var c: Vector2 = board.raw_center_of(board.parts[i])
	game._on_press(c)
	await _frames(3)
	var still: bool = game.hold_t < 0.0
	game._pointer_move(c + Vector2(80, 40))
	await _run(0.5)
	var goal: Vector2 = game.drag_pos
	var vis: Vector2 = game.ghost_vis
	var turn: float = game.ghost_ang
	var fix := true
	var lo := 9.0
	var hi := -9.0
	seed(77)
	var t0: float = game.fx_clock
	while game.fx_clock - t0 < 2.0:
		await get_tree().process_frame
		var r := float(_pose()["rot"])
		lo = minf(lo, r)
		hi = maxf(hi, r)
		fix = fix and game.drag_pos == goal and game.drag_valid and game.ghost_vis.distance_to(vis) < 1.0 and is_equal_approx(game.ghost_ang, turn) and game.move_rot == 0
	var after := randf()
	seed(77)
	_check("struggle_drag", still and fix and lo < -0.05 and hi > 0.05 and after == randf(), "still=%s fix=%s %.3f～%.3f" % [still, fix, lo, hi])
	game._on_release(c + Vector2(80, 40))
	var zero: bool = _pose() == game.ZART.STRUGGLE_REST
	await _frames(1)
	_check("struggle_drop", zero and game.hold_t < 0.0 and board.raw_center_of(board.parts[i]).distance_to(goal) < 0.01
		and int(board.parts[i]["rot"]) == 0)
	await _run(1.0)
	# 點一下手牌抓著、還沒拉走：在手牌台上掙扎；取消就停
	_line_up()
	game._on_press(game._hand_stand(0))
	game._on_release(game._hand_stand(0))
	await _run(0.3)
	var held: bool = game.drag_hold and game.hold_t > 0.2 and not game.ghost_on
	game._hold_cancel()
	await _frames(1)
	_check("struggle_hand_hold", held and game.hold_t < 0.0)


# 出發時用固定種子，出發後關掉「固定種子」＝同樣的亂數，但停頓、模糊照常演出
func _shot(sv: int, power: float, fx: bool, vis := false, ow := false) -> Array:
	var t: Node2D = game.tools
	await _frames(2)
	t.load_board(0)
	game.visible = vis
	if ow:   # 整投都閉著眼
		for p in board.parts:
			p["ow_end"] = 1e9
	t.seeded = true
	t.seed_val = sv
	var hits: Array = []
	var i0: int = bm.step_n
	game.fire()
	game._launch(power)
	t.seeded = not fx
	var b: RigidBody2D = bm.balls[-1]
	var trace := Trace.new()
	trace.start(bm, b)
	b.body_entered.connect(func(o: Node) -> void: hits.append([bm.step_n - i0, int(o.get_meta("pi", -1))]))
	var blur := 0
	var used := 0.0
	while game.state != "build":
		await get_tree().process_frame
		blur += 1 if game.impact_fx.visible else 0
		used = maxf(used, game.stop_used)
	trace.stop()
	game.visible = false
	return [game.shot_paths[-1], hits, game.ball_scores[-1], used, blur, trace.rows]


func _test_path() -> void:
	game._toggle_test()
	var t: Node2D = game.tools
	t.layer.visible = false
	game.visible = false   # 不畫畫面，跑快一點
	t.act("lv:4")
	t.clear_animals()
	t.set_pegs(true)
	var n := 0
	for id in ["hedgehog", "elephant", "turtle", "armadillo", "snake", "sparrow", "rhino", "frog", "crab", "penguin"]:
		var fp: Vector2i = board.foot(id, 0)
		for k in 400:
			var c := Vector2i((n * 7 + k * 5) % (G.COLS - fp.x), (n * 11 + k * 3) % (G.ROWS - fp.y + 1))
			if board.can_place(id, c.x, c.y, fp.x, fp.y):
				board.place(id, c.x, c.y, 0)
				n += 1
				break
	t.save_board(0)
	t.ball_type = "basic"   # 不照球組：換了球種就不是同一種投法
	t.act("level:4")
	var bad := ""
	var total := 0
	var stop := 0.0
	var blur := 0
	var ties := 0
	for sv in 5:
		var pw: float = [0.55, 0.65, 0.75, 0.85, 1.0][sv]
		var a: Array = await _shot(sv + 1, pw, false)
		var r: Array = await _shot(sv + 1, pw, true)
		total += (a[1] as Array).size()
		stop += float(r[3])
		blur += int(r[4])
		print("  力道 %.2f：%d 次接觸，%.0f 分" % [pw, (a[1] as Array).size(), float(a[2])])
		if Trace.engine_split(a[5], r[5]):
			ties += 1
		elif a[0] != r[0] or a[1] != r[1] or a[2] != r[2] or float(a[3]) != 0.0 or int(a[4]) != 0:
			for z in mini(a[1].size(), r[1].size()):
				if a[1][z] != r[1][z]:
					bad += " 分歧 %s／%s" % [a[1].slice(maxi(0, z - 1), z + 3), r[1].slice(maxi(0, z - 1), z + 3)]
					break
			bad += " 種子%d(%d/%d 撞, %.0f/%.0f)" % [sv, a[1].size(), r[1].size(), a[2], r[2]]
	_check("path_same", bad == "" and total > 20 and stop > 0.3 and blur > 0 and ties <= 1, "%d 次接觸，有演出那邊共停 %.2f 秒、模糊 %d 幀，引擎多點接觸分岔 %d 次 %s" % [total, stop, blur, ties, bad])
	# 閉眼與否都真的畫出來，差別只在表情
	var p0: Array = await _shot(3, 0.75, false, true)
	var p1: Array = await _shot(3, 0.75, false, true, true)
	_check("path_ow", p0[0] == p1[0] and p0[1] == p1[1] and p0[2] == p1[2] and (p0[1] as Array).size() > 3, "%d 次接觸" % (p0[1] as Array).size())
	game._toggle_test()
