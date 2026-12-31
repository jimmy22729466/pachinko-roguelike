extends Node2D
# 發射拋物線探針：空盤上每一格力道各發一顆，真的 _launch＋物理，跟 LaunchRail.simulate 預測逐點比對
#   印：離手點／離手速度、弧頂、y=239 與 y=390 的 x、y=390 之前有沒有碰到屋頂或左牆、實跑與預測最大差距
#   加 draw=1（要有畫面、不要 --headless）會把實際飛行路線疊在盤面上存成 shots/launch_arcs.png
# 跑法：godot --headless --fixed-fps 120 --path . res://tests/launch_probe.tscn

const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const LR = preload("res://scripts/v4/launch_rail.gd")
const Y_REF := 390.0
# 使用者手繪的五條曲線（弧頂、經過點；弱到強，讀圖誤差約 ±15 px），第一條從洞口附近 (627,192) 開始
const TARGETS := [[Vector2(501, 126), Vector2(375, 363)], [Vector2(470, 117), Vector2(308, 405)],
	[Vector2(451, 113), Vector2(257, 417)], [Vector2(420, 97), Vector2(147, 408)], [Vector2(355, 104), Vector2(71, 396)]]
const SHOT_POWERS := [0.45, 0.6, 0.7, 0.9, 1.0]
const COLS := [Color("#ffd23f"), Color("#5fe3e8"), Color("#ff8fc0"), Color("#ffffff"), Color("#ff7a3d")]

var game: Node2D
var fails := 0


func _check(name: String, ok: bool, info := "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


# 在路線上找第一次往下穿過高度 y 的 x；沒到就回傳 -1
func _x_at(pts: PackedVector2Array, y: float) -> float:
	for i in range(1, pts.size()):
		if pts[i - 1].y < y and pts[i].y >= y:
			return lerpf(pts[i - 1].x, pts[i].x, (y - pts[i - 1].y) / (pts[i].y - pts[i - 1].y))
	return -1.0


# 發一顆，回傳 {rel, vel, pts, lane}；pts 從離手那一點開始
func _shoot(pw: float, btype := "basic", y_end := Y_REF + 30.0) -> Dictionary:
	game.balls.clear_all()
	game.board.reset()
	game.score.begin_shot()
	await get_tree().physics_frame
	game._launch(pw)
	var b: RigidBody2D = game.balls.balls[-1]
	if btype != "basic":
		b.free()
		game.balls.balls.clear()
		b = game.balls.spawn(Vector2(G.RAIL_CH_X, G.LAUNCH_Y), Vector2.ZERO, BDB.tint(btype), 0, {}, btype)
		b.freeze = true
		b.set_meta("lrail", {"st": "lane", "s": 0.0, "v": G.launch_speed(pw)})
	var out := {"rel": Vector2.ZERO, "vel": Vector2.ZERO, "pts": PackedVector2Array(), "lane": PackedVector2Array()}
	var pts := PackedVector2Array()
	var lane := PackedVector2Array()
	for f in 480:
		await get_tree().physics_frame
		if not is_instance_valid(b) or bool(b.get_meta("settled")):
			break
		if b.has_meta("lrail"):
			lane.append(b.position)
			continue
		if pts.is_empty():
			out["rel"] = lane[lane.size() - 1] if lane.size() > 0 else b.position
			out["vel"] = b.linear_velocity
		pts.append(b.position)
		if b.position.y > y_end:
			break
	out["pts"] = pts
	out["lane"] = lane
	return out


func _ready() -> void:
	var draw := OS.get_cmdline_user_args().has("draw=1")
	var vp: Node = self
	if draw:
		vp = SubViewport.new()
		(vp as SubViewport).size = Vector2i(720, 1430)
		(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	game.intro_t = 0.0
	game.coins.clear()
	await get_tree().process_frame
	game.set_process(false)
	if draw:
		await _draw_shot(vp as SubViewport)
		get_tree().quit()
		return

	var nr = LR.new()
	var xs: Array = []
	print("power | 離手點 | 離手速度 | 弧頂 | x@239 | x@390 | 預測x@390 | 最大差 | 屋頂 | 左牆")
	for i in range(1, 11):
		var pw := float(i) / 10.0
		var r: Dictionary = await _shoot(pw)
		var pts: PackedVector2Array = r["pts"]
		if pts.size() < 3:
			print("%.1f | 沒有離手（滑回拉把）" % pw)
			_check("enter_%.1f" % pw, false)
			continue
		var apex := pts[0]
		var roof := false
		var left := false
		for p in pts:
			if p.y < apex.y:
				apex = p
			if p.y <= Y_REF:
				roof = roof or p.y <= G.RAIL_FLAT_Y + 0.5
				left = left or p.x <= G.RAIL_LEFT_X + 2.0
		var sim: Dictionary = nr.simulate(G.launch_speed(pw), 1.0 / 120.0, Y_REF + 30.0)
		var fl: PackedVector2Array = sim["flight"]
		var diff := 0.0
		for p in pts:      # 每個實際位置離預測折線多遠
			var best := INF
			for k in range(1, fl.size()):
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, fl[k - 1], fl[k])))
			if p.y <= Y_REF:
				diff = maxf(diff, best)
		var x390 := _x_at(pts, Y_REF)
		xs.append(x390)
		print("%.1f | (%.0f,%.0f) | (%.0f,%.0f) | (%.0f,%.0f) | %.0f | %.0f | %.0f | %.2f | %s | %s" % [pw,
			pts[0].x, pts[0].y, (r["vel"] as Vector2).x, (r["vel"] as Vector2).y, apex.x, apex.y,
			_x_at(pts, G.FY0), x390, _x_at(fl, Y_REF), diff, "碰" if roof else "-", "碰" if left else "-"])
		_check("arc_%.1f" % pw, not roof and not left and diff < 1.0 and x390 > 0.0, "diff=%.2f" % diff)
	# 力道越大落點越左，而且間隔平均（沒有好幾格擠在同一欄）
	var lo := INF
	var hi := -INF
	for i in range(1, xs.size()):
		var d := float(xs[i - 1]) - float(xs[i])
		lo = minf(lo, d)
		hi = maxf(hi, d)
	_check("spread_even", xs.size() == 10 and lo > 40.0 and hi < 60.0, "每格間隔 %.1f～%.1f" % [lo, hi])
	# 每個球種（半徑不同）最輕與最重都不能被牆頂或屋頂帶偏
	for t in BDB.TYPES.keys():
		for pw in [0.06, 1.0]:
			var a: Dictionary = await _shoot(pw, String(t))
			var c: Dictionary = await _shoot(pw)
			var xa := _x_at(a["pts"], Y_REF)
			var xc := _x_at(c["pts"], Y_REF)
			_check("type_%s_%.2f" % [t, pw], xa > 0.0 and absf(xa - xc) < 1.0, "x=%.1f 基本=%.1f" % [xa, xc])
	print("PROBE RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()


# 實際飛行路線疊圖：空盤＋5 種力道，紅虛線是手繪目標
func _draw_shot(vp: SubViewport) -> void:
	var over := Node2D.new()
	over.z_index = 4000
	vp.add_child(over)
	var rows: Array = []
	for pw in SHOT_POWERS:
		var r: Dictionary = await _shoot(pw, "basic", 1040.0)
		rows.append([pw, r["lane"], r["pts"]])
	game.balls.clear_all()
	game.state = "build"
	game.cam_zoom = 1.0
	game.cam.zoom = Vector2.ONE
	game.cam.position = Vector2(360, 715)
	var font: Font = game._get_ui_font()
	over.draw.connect(func():
		# 虛線＝手繪目標：以弧頂為頂點、分別通過洞口與經過點的兩段拋物線
		for tg in TARGETS:
			var ap: Vector2 = tg[0]
			var ta := PackedVector2Array()
			for e2 in [Vector2(627, 192), tg[1]]:
				var seg := PackedVector2Array()
				for k in 25:
					var u := float(k) / 24.0
					seg.append(Vector2(lerpf(ap.x, e2.x, u), ap.y + (e2.y - ap.y) * u * u))
				if ta.is_empty():
					seg.reverse()
				ta.append_array(seg)
			for k in range(0, ta.size() - 1, 2):
				over.draw_line(ta[k], ta[k + 1], Color("#ff2b2b"), 4.0)
			over.draw_circle(tg[1], 6.0, Color("#ff2b2b"))
		for i in rows.size():
			var pts: PackedVector2Array = (rows[i][1] as PackedVector2Array).duplicate()
			pts.append_array(rows[i][2])
			over.draw_polyline(pts, Color("#17142b"), 8.0, true)
			over.draw_polyline(pts, COLS[i], 4.0, true)
			for k in range(0, (rows[i][2] as PackedVector2Array).size(), 6):
				over.draw_circle(rows[i][2][k], 5.0, COLS[i])
			var e: Vector2 = pts[pts.size() - 1]
			over.draw_string_outline(font, e + Vector2(-14 + (30 if i == 3 else 0), 26), "%.2f" % float(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 8, Color("#17142b"))
			over.draw_string(font, e + Vector2(-14 + (30 if i == 3 else 0), 26), "%.2f" % float(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, COLS[i]))
	over.queue_redraw()
	game.queue_redraw()
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/launch_arcs.png")
	print("SHOT DONE")
