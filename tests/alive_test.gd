extends Node

# v6.9 候選動物「活體」節奏回歸測試
#   godot --headless --fixed-fps 120 --quit-after 900 --path . "res://tests/alive_test.tscn"
# 驗：手牌／商店／擺放預覽用的 _alive_pose 是純計算（不建節點、不動物理）、
#     小鳥用跳的、大隻只呼吸、每隻相位錯開、Squash & Stretch 體積守恆、
#     而且節奏跟動物園共用同一套 ZooArt.tempo_of

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const ZART = preload("res://scripts/v4/zoo_art.gd")
const ART = preload("res://scripts/v4/animal_art.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	game.prologue_seen = true
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame

	# 找兩隻天區動物（看相位是否錯開）＋一隻大隻陸地動物
	var birds: Array = []
	var big := ""
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		var area := int(d.get("w", 1)) * int(d.get("h", 1))
		if String(d.get("region", "")) == "sky" and birds.size() < 2:
			birds.append(String(id))
		if big == "" and String(d.get("region", "")) == "land" and area >= 4:
			big = String(id)
	_check("alive_found_targets", birds.size() == 2 and big != "",
		"birds=%s big=%s" % [str(birds), big])
	if birds.size() < 2 or big == "":
		print("ALIVE RESULT FAIL (%d fail)" % fails)
		get_tree().quit()
		return

	var bird := String(birds[0])
	var bird2 := String(birds[1])

	# ① 純計算：同一時間點呼叫兩次要完全一樣
	var p0: Dictionary = game._alive_pose(bird, 1.234)
	var p1: Dictionary = game._alive_pose(bird, 1.234)
	_check("alive_deterministic",
		is_equal_approx(float(p0["hop"]), float(p1["hop"]))
		and is_equal_approx(float(p0["kx"]), float(p1["kx"]))
		and is_equal_approx(float(p0["ky"]), float(p1["ky"])))

	# ② Squash & Stretch 體積守恆（橫脹縱縮加起來維持 2）
	var vol_ok := true
	for k in 60:
		var pk: Dictionary = game._alive_pose(bird, float(k) * 0.05)
		if absf(float(pk["kx"]) + float(pk["ky"]) - 2.0) > 0.001:
			vol_ok = false
	_check("alive_volume", vol_ok, "kx+ky=%.4f" % (float(p0["kx"]) + float(p0["ky"])))

	# ③ 小鳥會跳（一段時間內 hop 有高有低）；大隻只呼吸、不跳
	var bmin := 1e9
	var bmax := -1e9
	var hmax := -1e9
	for k in 240:
		var tt := float(k) * 0.02
		var pb: Dictionary = game._alive_pose(bird, tt)
		bmin = minf(bmin, float(pb["hop"]))
		bmax = maxf(bmax, float(pb["hop"]))
		var ph: Dictionary = game._alive_pose(big, tt)
		hmax = maxf(hmax, float(ph["hop"]))
	_check("alive_bird_hops", bmax - bmin > 3.0, "hop %.1f~%.1f" % [bmin, bmax])
	_check("alive_big_no_hop", hmax < 0.01, "hop max=%.2f" % hmax)

	# ④ 同一時刻兩隻小鳥的姿態不一樣（相位錯開，整排手牌不會同步呼吸）
	var pa: Dictionary = game._alive_pose(bird, 2.0)
	var pb2: Dictionary = game._alive_pose(bird2, 2.0)
	_check("alive_phase_off", not is_equal_approx(float(pa["kx"]), float(pb2["kx"])),
		"kx %.4f vs %.4f" % [float(pa["kx"]), float(pb2["kx"])])

	# ⑤ 節奏來源跟動物園同一套（tempo_of 只有一份，zoo_ui 直接轉呼叫）
	var tp := ZART.tempo_of(bird, DB.def(bird))
	var tp_big := ZART.tempo_of(big, DB.def(big))
	_check("alive_tempo_shared",
		float(tp["hop_amp"]) > 0.0 and float(tp_big["hop_amp"]) <= 0.0,
		"bird hop_amp=%.1f big hop_amp=%.1f" % [float(tp["hop_amp"]), float(tp_big["hop_amp"])])
	var zoo_tp: Dictionary = game.zoo._tempo_of(bird, DB.def(bird))
	_check("alive_zoo_same", float(zoo_tp["speed"]) == float(tp["speed"]))

	# ⑥ 純計算不長節點：連算 60 次，場景子節點數不變（不偷偷生成展示節點／碰撞體）
	var n0 := game.get_child_count()
	for k in 60:
		game._alive_pose(bird, float(k) * 0.03)
	_check("alive_no_nodes", game.get_child_count() == n0, "children %d → %d" % [n0, game.get_child_count()])

	# ⑦ 動物園那套幾何尺寸沒被動到（候選動畫只在繪製層，改不到盤面定義）
	var d_bird: Dictionary = DB.def(bird)
	_check("alive_geom_intact",
		ZART.foot_px(d_bird) == Vector2(float(int(d_bird["w"])) * float(game.G.CELL),
			float(int(d_bird["h"])) * float(game.G.CELL)))

	# ⑧ 節奏：悠閒、有停頓；跟隻數、測試倍速無關；步伐跟著走過的距離
	var slow_ok := true
	var hop_info := ""
	for hid in DB.card_ids():
		var ht: Dictionary = ZART.tempo_of(String(hid), DB.def(String(hid)))
		if float(ht["hop_amp"]) <= 0.0:
			continue
		var hops := 0
		var air := 0
		var up0 := false
		for k in 2000:                       # 20 秒
			var up: bool = float(game._alive_pose(String(hid), float(k) * 0.01)["hop"]) > 0.01
			air += int(up)
			hops += int(up and not up0)
			up0 = up
		if hops < 5 or hops > 15 or air > 1000 or float(ht["hop_amp"]) > 20.0:
			slow_ok = false
			hop_info += "%s %d 下 " % [String(hid), hops]
	_check("pace_hops_rest", slow_ok, hop_info)
	var gaps := {}
	for hid in ["woodpecker", "sparrow", "hummingbird", "peacock", "bat", "parrot"]:
		if DB.PARTS.has(hid):
			gaps["%.2f" % float(ZART.tempo_of(hid, DB.def(hid))["hop_gap"])] = true
	_check("pace_each_own", gaps.size() >= 3, "%d 種停頓" % gaps.size())
	var spd := [_walk_speed(1, 1.0), _walk_speed(8, 1.0), _walk_speed(8, 2.0)]
	_check("pace_not_scaled", spd[0] > 5.0 and spd[0] <= game.HAND_SPEED_HI + 0.5
		and absf(spd[0] - spd[1]) < 0.5 and absf(spd[1] - spd[2]) < 0.5, "1 隻／8 隻／8 隻 2 倍速 %s px/s" % str(spd))
	_check("pace_step_by_distance", is_zero_approx(ZART.step_curve(ZART.WALK_STRIDE * 3.0, false))
		and is_equal_approx(ZART.step_curve(ZART.HOP_STRIDE * 1.5, true), 1.0))

	# ⑩ 從手牌台拉到盤面：畫面位置、大小逐格連續，每一格都剛好一隻，放手落點跟指標算出來的一樣
	game.state = "build"
	game.intro_t = 0.0
	game.ban_rects = []
	for gid in ["armadillo", "elephant", "sparrow", "clam", "penguin"]:
		game.board.reset()
		game.place_left = 99
		game.hand = [{"id": gid, "placed": false, "rot": 0}, {"id": "rabbit", "placed": false, "rot": 0}]
		game._tick_hand_walk(0.0)
		var reg: Vector2i = DB.region_rows_of(String(DB.regions_of(gid)[0]))
		var stand: Vector2 = game._hand_stand(0)
		var grab := stand + Vector2(14, 8)
		var drop := Vector2(330, G.FY0 + (float(reg.x + reg.y) * 0.5) * G.CELL)
		if String(DB.def(gid)["shape"]) == "zone":
			drop.y = G.FIELD_BOTTOM - 10.0
		game._on_press(grab)
		_vis_reset(gid)
		for k in 60:                         # 1 秒內拉上去
			game._pointer_move(grab.lerp(drop, smoothstep(0.0, 1.0, float(k + 1) / 60.0)))
			_vis_step(gid)
		_check("pull_%s_smooth" % gid, vis_bad == "", vis_bad if vis_bad != "" else "最大一格 %.1f px" % vis_max)
		var want: Vector2 = game.drag_pos
		_check("pull_%s_no_lag" % gid, game.ghost_vis.distance_to(want) < 6.0, "離落點 %.1f px" % game.ghost_vis.distance_to(want))
		_vis_reset(gid)
		game._on_release(drop)
		var gp: int = game.board.part_count() - 1
		_check("pull_%s_lands" % gid, gp >= 0 and game.board.center_of(game.board.parts[gp]).distance_to(want) < 0.5)
		for k in 30:
			_vis_step(gid)
		_check("pull_%s_drop_smooth" % gid, vis_bad == "" and not game.ghost_on, vis_bad)
	# 放不下、取消、拖回手牌台：都要滑回手牌台原位
	for how in ["bad", "esc", "tray"]:
		game.board.reset()
		game.hand = [{"id": "armadillo", "placed": false, "rot": 0}]
		game._tick_hand_walk(0.0)
		var g0: Vector2 = game._hand_stand(0)
		game._on_press(g0)
		if how == "esc":
			game._on_release(g0)          # 點一下抓著，才能按 Esc 放回
		_vis_reset("armadillo")
		var far: Vector2 = Vector2(420, 960) if how != "tray" else Vector2(560, 1190)
		for k in 40:
			game._pointer_move(g0.lerp(far, float(k + 1) / 40.0))
			_vis_step("armadillo")
		if how == "esc":
			game._unhandled_input(_esc())
		else:
			game._on_release(far)
		for k in 60:
			_vis_step("armadillo")
		_check("return_%s_smooth" % how, vis_bad == "" and not game.ghost_on and game.hand.size() == 1
			and game.board.part_count() == 0, vis_bad)
	# 盤面夥伴：從原位接手、放開滑到定點
	game.hand = [{"id": "rabbit", "placed": false, "rot": 0}]
	var ms: Dictionary = game.board.solve_free("armadillo", 0, Vector2(200, 700), -1, [])
	var mi: int = game.board.place_free("armadillo", ms["pos"], 0, -1)
	var m0: Vector2 = game.board.center_of(game.board.parts[mi])
	game._on_press(m0 + Vector2(6, 6))
	_vis_reset("armadillo")
	for k in 40:
		game._pointer_move((m0 + Vector2(6, 6)).lerp(Vector2(440, 1180), float(k + 1) / 40.0))
		_vis_step("armadillo")
	game._on_release(Vector2(440, 1180))
	for k in 60:
		_vis_step("armadillo")
	_check("move_back_smooth", vis_bad == "" and not game.ghost_on
		and game.board.center_of(game.board.parts[mi]).distance_to(m0) < 0.5, vis_bad)
	game.board.reset()

	# ⑨ v6.9.2 手牌拆框：動物自由站在手牌台上，縮放要塞得進格子、晃動不會走出自己的命中範圍
	var fit_ok := true
	var fit_info := ""
	for id2 in DB.card_ids():
		var d2: Dictionary = DB.def(String(id2))
		var kk: float = game._hand_beast_k(d2)
		var box: Vector2 = ZART.zoo_size(d2) * kk
		if box.x > 78.5 or box.y > 36.5 or kk > 1.0001:
			fit_ok = false
			fit_info = "%s %.0fx%.0f" % [String(id2), box.x, box.y]
	_check("hand_beast_fits", fit_ok, fit_info)
	var roam_ok := true
	var moved := 0.0
	var x0: float = game._hand_at_x(0)
	var panel: Rect2 = game._hand_panel()
	for k2 in 900:
		game._tick_hand_walk(1.0 / 60.0)
		var x0b: float = game._hand_at_x(0)
		moved = maxf(moved, absf(x0b - x0))
		for j in game.hand.size():
			var xj: float = game._hand_at_x(j)
			if xj < panel.position.x - 1.0 or xj > panel.end.x + 1.0:
				roam_ok = false
	_check("hand_roam_across_shelf", roam_ok and moved > 20.0, "移動 %.1f px" % moved)
	# 動物走到哪就抓得到哪：把第一隻推到最右邊，點牠身上要回傳第 0 張
	var far_x: float = panel.end.x - 40.0
	if game.hand_walk.size() > 0:
		game.hand_walk[0]["x"] = far_x
		game.hand_walk[0]["tx"] = far_x
	var hit: int = game._hand_hit(Vector2(far_x, game.HAND_Y + 25.0))
	_check("hand_hit_follows_animal", hit == 0, "hit=%d" % hit)

	# ⑪ 拿起來之後原地不留第二隻：手上（預覽）與原地必須剛好只顯示一邊
	game.state = "build"
	game.intro_t = 0.0
	game.ban_rects = []
	game.place_left = 99
	game.hand = [{"id": "armadillo", "placed": false, "rot": 0}]
	game._tick_hand_walk(0.0)
	var hp := Vector2(game._hand_at_x(0), game.HAND_Y + 27.0)
	game._on_press(hp)
	_check("lift_hand_press_home", game.drag_idx == 0 and game.drag_quiet and not game._hand_lifted(0))
	game._pointer_move(hp + Vector2(30, 4))
	_check("lift_hand_follows_in_tray", game.drag_quiet and game._hand_lifted(0) and game._drag_block_text() == "")
	game._pointer_move(Vector2(420, 700))
	_check("lift_hand_hidden", game._hand_lifted(0) and not game.drag_quiet)
	game._pointer_move(Vector2(420, 960))
	_check("lift_hand_hidden_bad", game._hand_lifted(0) and not game.drag_valid)
	game._on_release(Vector2(420, 960))
	_glide()
	_check("lift_hand_back", game.hand.size() == 1 and not game._hand_lifted(0))
	game._on_press(hp)          # 點一下抓著，再按 Esc
	game._on_release(hp)
	game._pointer_move(Vector2(420, 700))
	_check("lift_hold_hidden", game.drag_hold and game._hand_lifted(0))
	game._unhandled_input(_esc())
	_glide()
	_check("lift_hold_back", not game._hand_lifted(0))

	# 盤面夥伴：實體、穿過型、終點站都要試
	for it in [["armadillo", Vector2(200, 700), Vector2(440, 720)],
			["penguin", Vector2(200, 900), Vector2(440, 920)],
			["clam", Vector2(150, 1070), Vector2(440, 1060)]]:
		var lid := String(it[0])
		var sp: Dictionary = game.board.solve_free(lid, 0, it[1], -1, [])
		var pi: int = game.board.place_free(lid, sp["pos"], 0, -1)
		if pi < 0:
			_check("lift_board_%s_setup" % lid, false)
			continue
		var home: Vector2 = game.board.center_of(game.board.parts[pi])
		_check("lift_board_%s_rest" % lid, not game._part_lifted(pi))
		game._begin_move(pi, home)
		_check("lift_board_%s_hidden" % lid, game._part_lifted(pi))
		game._pointer_move(it[2])
		_check("lift_board_%s_only_one" % lid, game._part_lifted(pi) and not game._part_lifted(pi - 1))
		game._pointer_move(Vector2(440, 1180))
		_check("lift_board_%s_follows_in_tray" % lid, game.drag_quiet and game._part_lifted(pi))
		game._on_release(Vector2(440, 1180))
		_glide()
		_check("lift_board_%s_back" % lid, not game._part_lifted(pi)
			and game.board.center_of(game.board.parts[pi]).distance_to(home) < 0.5)
		# 原地點兩下＝轉 45°（或轉不過去），結束後都要看得到
		game._begin_move(pi, home)
		game._on_release(home)
		game._on_press(home)
		game._on_release(home)
		_glide()
		_check("lift_board_%s_tap_back" % lid, game.move_idx < 0 and not game._part_lifted(pi))

	# 集球槽的小木條：洞口動物拿起、搬走、取消、放下後，畫面要立刻跟上，不能切過牠的身體
	var bin = game.catch_bin
	game.board.reset()
	await _bin_frame()
	_check("bin_all", (bin.drawn_x as Array).size() == G.LAND_CELLS - 1, "%d 根" % bin.drawn_x.size())
	var cs: Dictionary = game.board.solve_free("clam", 0, Vector2(150, 1070), -1, [])
	var ci: int = game.board.place_free("clam", cs["pos"], 0, -1)
	await _bin_frame()
	var home_n: int = bin.drawn_x.size()
	var home_c: Vector2 = game.board.raw_center_of(game.board.parts[ci])
	_check("bin_placed", home_n < G.LAND_CELLS - 1 and _bin_clear(ci), "%d 根" % home_n)
	game._begin_move(ci, home_c)
	game._pointer_move(Vector2(440, 1060))
	await _bin_frame()
	_check("bin_lifted", game._part_lifted(ci) and bin.drawn_x.size() == G.LAND_CELLS - 1, "%d 根" % bin.drawn_x.size())
	game._unhandled_input(_esc())
	game._on_release(Vector2(440, 1180))
	await _bin_frame()
	_check("bin_cancelled", game.move_idx < 0 and bin.drawn_x.size() == home_n and _bin_clear(ci), "%d 根" % bin.drawn_x.size())
	game._begin_move(ci, home_c)
	game._pointer_move(Vector2(440, 1060))
	game._on_release(Vector2(440, 1060))
	await _bin_frame()
	var moved_x: float = game.board.raw_center_of(game.board.parts[ci]).x
	_check("bin_moved", absf(moved_x - home_c.x) > 100.0 and _bin_clear(ci) and bin.drawn_x.has(G.FX0 + bin.slot_w()),
		"%.0f→%.0f" % [home_c.x, moved_x])
	game.board.remove_idx(ci)
	await _bin_frame()
	_check("bin_removed", bin.drawn_x.size() == G.LAND_CELLS - 1, "%d 根" % bin.drawn_x.size())

	# 槽牌上的數字：橫木板與進槽的球都不能蓋到
	_check("slot_num_clear", game.SLOT_NUM_Y + 1.0 <= bin.slot_ball_pos(0, 0).y - bin.ROW_A_R
		and game.SLOT_NUM_Y < bin.LIP_TOP - 3.0 and game.SLOT_NUM_Y - 10.0 > game.SLOT_TOP,
		"字底 %.0f 球頂 %.0f 木板 %.0f" % [game.SLOT_NUM_Y, bin.slot_ball_pos(0, 0).y - bin.ROW_A_R, bin.LIP_TOP])

	await _tray_drop_checks()
	await _hover_checks()

	# ⑫ 影子輪廓：每隻都要能填色、沒有疊色，而且蓋得住後方特徵（刺、耳朵、翅膀…）
	var bad_fill: Array = []
	var bad_fit: Array = []
	var bad_split: Array = []
	for sid in DB.card_ids():
		var sd: Dictionary = DB.def(String(sid))
		if String(sd.get("sprite", "")) != "":
			continue          # 貼圖型的影子就是同一張圖染黑，形狀一定相同
		var sshape := String(sd["shape"])
		for tt in [0.0, 0.26, 0.78]:
			var shapes: Array = [ZART.outline(sd, tt)]
			if not sshape in ["field", "zone", "poly", "arc", "rotor"]:
				shapes.append(game._part_outline({"id": sid}, sd, tt))
			for polys in shapes:
				if polys.is_empty():
					bad_fill.append(sid)
				# 可以是分開的幾塊（倉鼠的耳朵沒貼到身體），但不能互相重疊，不然半透明會疊出深色
				for a in polys.size():
					for b in range(a + 1, polys.size()):
						if not Geometry2D.intersect_polygons(polys[a], polys[b]).is_empty():
							bad_split.append(sid)
				for q in polys:
					if Geometry2D.triangulate_polygon(q).is_empty():
						bad_fill.append(sid)
			if sshape in ["circle", "badge"]:
				var sr := maxf(8.0, float(sd.get("r", 20.0)))
				var tq := ART.flap_time(ART.flap_step(sd.get("look", {}), tt))
				for it in ART.back_items(sd.get("look", {}), Vector2.ZERO, sr, Color.WHITE, tq):
					for v in it.get("pts", []):
						var inside := false
						for q in shapes[0]:
							inside = inside or Geometry2D.is_point_in_polygon(v, q)
						if not inside:
							bad_fit.append(sid)
	_check("shadow_fillable", bad_fill.is_empty(), str(bad_fill))
	_check("shadow_no_overlap", bad_split.is_empty(), str(bad_split))
	_check("shadow_covers_features", bad_fit.is_empty(), str(bad_fit))

	print("ALIVE RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()


# 讓集球槽跑一次 _process 與重畫
func _bin_frame() -> void:
	_glide()
	await get_tree().process_frame
	await get_tree().process_frame


# 畫面上的小木條有沒有避開第 i 隻夥伴
func _bin_clear(i: int) -> bool:
	var r: Rect2 = game.board.raw_rect_of(game.board.parts[i]).grow(-3.0)
	for x in game.catch_bin.drawn_x:
		if x > r.position.x and x < r.end.x:
			return false
	return true


# 在手牌台上拖來拖去：放開就留在那裡；拖曳中不跳說明
func _tray_drop_checks() -> void:
	game.board.reset()
	game.place_left = 5
	var ids := ["armadillo", "sparrow", "crab"]
	game.hand = []
	for id in ids:
		game.hand.append({"id": id, "placed": false, "rot": 0})
	game._tick_hand_walk(0.0)
	var piles := str(game.deck.draw_pile) + str(game.deck.discard_pile)
	seed(77)
	var want := randi()
	seed(77)
	var panel: Rect2 = game._hand_panel()
	var hold := false
	for it in [["right", Vector2(520, 1200)], ["left", Vector2(180, 1140)], ["edge", Vector2(716, 1190)], ["hold", Vector2(300, 1190)]]:
		var from: Vector2 = game._hand_stand(0)
		var to: Vector2 = it[1]
		hold = String(it[0]) == "hold"
		game._on_press(from)
		if hold:
			game._on_release(from)           # 點一下抓著，再點手牌台放下
		_vis_reset("armadillo")
		for k in 30:
			game._pointer_move(from.lerp(to, float(k + 1) / 30.0))
			_vis_step("armadillo")
		if hold:
			game._on_press(to)
		game._on_release(to)
		for k in 60:
			_vis_step("armadillo")
		var hw: float = game._hand_half_w(DB.def("armadillo"))
		var x: float = game._hand_at_x(0)
		_check("tray_drop_%s" % it[0], vis_bad == "" and not game.ghost_on and game.drag_idx < 0
			and absf(x - clampf(to.x, panel.position.x + 10.0 + hw, panel.end.x - 10.0 - hw)) < 0.5, "x=%.0f %s" % [x, vis_bad])
	var spot: float = game._hand_at_x(0)
	var far := 0.0
	var walked := 0.0
	for k in 60 * 40:
		game._tick_hand_walk(1.0 / 60.0)
		far = maxf(far, absf(game._hand_at_x(0) - spot))
	walked = float(game.hand_walk[0]["dist"])
	_check("tray_drop_roams_here", walked > 20.0 and far <= 150.5, "走了 %.0f px、最遠 %.0f px" % [walked, far])
	_check("tray_drop_no_cost", game.place_left == 5 and game.board.part_count() == 0
		and game.hand.map(func(h): return h["id"]) == ids and str(game.deck.draw_pile) + str(game.deck.discard_pile) == piles)
	_check("tray_drop_keeps_seed", randi() == want)
	# 只點一下、又點原地：沒有拖動，位置不變
	var p0: Vector2 = game._hand_stand(1)
	game._on_press(p0)
	game._on_release(p0)
	game._on_press(p0)
	game._on_release(p0)
	_check("tray_tap_stays", is_equal_approx(game._hand_at_x(1), p0.x) and not bool(game.hand_walk[1].get("moved", false)))
	game._unhandled_input(_esc())
	# 換手牌照常重排
	game.hand.append({"id": "lion", "placed": false, "rot": 0})
	game._tick_hand_walk(0.0)
	_check("tray_reset_on_new_hand", is_equal_approx(game._hand_at_x(0), game._hand_rect(0).get_center().x))

	# 拖著經過待命小豬：不跳說明；放下後指標沒移開也不跳；移開再回來、或直接點，照舊
	var pig: Vector2 = game._ball_dot_pos(game.ball_index)
	game._pointer_move(Vector2(300, 500))
	game._pointer_move(pig)
	_check("pig_tip_normal", game.hover_ball == game.ball_index)
	game._pointer_move(Vector2(300, 500))
	game._on_press(game._hand_stand(0))
	game._pointer_move(pig)
	_check("pig_tip_not_while_drag", game.hover_ball == -1 and game.hover_idx == -1 and game.hover_card == -1 and game.hover_relic == "")
	game._on_release(pig)
	game._pointer_move(pig + Vector2(2, 0))
	_check("pig_tip_not_after_drop", game.hover_ball == -1)
	game._on_press(pig)
	_check("pig_tip_tap", game.hover_ball == game.ball_index)
	game._on_release(pig)
	game._pointer_move(Vector2(300, 500))
	game._pointer_move(pig)
	_check("pig_tip_again", game.hover_ball == game.ball_index)
	game._pointer_move(Vector2(300, 500))
	game.board.reset()
	_glide()


# 說明視窗只看「現在畫出來的身體」：空地、標籤、舊格子、舊位置都不算
func _hover_checks() -> void:
	game.state = "build"
	game.board.reset()
	game.place_left = 99
	game.hand = []
	for id in ["rhino", "hedgehog", "armadillo", "sparrow"]:
		game.hand.append({"id": id, "placed": false, "rot": 0})
	game._tick_hand_walk(0.0)
	var slot: Vector2 = game._hand_rect(3).get_center()
	var body: Vector2 = game._hand_stand(3)
	game._pointer_move(body)
	_check("hover_body", game.hover_card == 3)
	game._pointer_move(Vector2((game._hand_at_x(1) + game._hand_at_x(2)) * 0.5, body.y))
	_check("hover_gap_none", game.hover_card == -1)
	game._pointer_move(Vector2(body.x, game.HAND_Y + 64.0))
	_check("hover_label_none", game.hover_card == -1)
	# 走到別的地方：原本的格子不算，牠現在的位置才算
	_stand(3, body.x - 170.0)
	var old_ok := true
	for at in [slot, body, body + Vector2(30, 0), slot + Vector2(-40, 20)]:
		game._pointer_move(at)
		old_ok = old_ok and game.hover_card == -1
		game._on_press(at)
		old_ok = old_ok and game.drag_idx < 0
		game._on_release(at)
	_check("hover_old_slot_none", old_ok)
	# 拖走放下，指標回到原本的地方
	var from: Vector2 = game._hand_stand(0)
	game._on_press(from)
	for k in 20:
		game._pointer_move(from.lerp(Vector2(640, 1180), float(k + 1) / 20.0))
	game._on_release(Vector2(640, 1180))
	_glide()
	game._refresh_hover()
	_check("hover_after_drop_quiet", game.hover_card == -1 and game._hand_hit(Vector2(640, 1177)) == 0)
	game._pointer_move(from)
	_check("hover_after_drop_old_none", game.hover_card == -1)
	game._pointer_move(Vector2(640, 1177))
	_check("hover_after_drop_new", game.hover_card == 0)
	# 指標不動，動物自己走開 → 收掉；走過來 → 打開
	for i in 4:
		_stand(i, 60.0 + 200.0 * float(i))
	_stand(2, 300.0)
	game._pointer_move(game._hand_stand(2))
	var on: bool = game.hover_card == 2
	game.hand_walk[2]["tx"] = 420.0
	game.hand_walk[2]["wait"] = 0.0
	var gone := -1.0
	for k in 600:
		game._tick_hand_walk(1.0 / 60.0)
		game._refresh_hover()
		if game.hover_card != 2:
			gone = absf(game._hand_at_x(2) - 300.0)
			break
	var hw: float = _reach("armadillo").x
	_check("hover_closes_when_walks", on and game.hover_card == -1 and gone > 0.0 and gone < hw + 8.0, "離開 %.0f px（半寬 %.0f）" % [gone, hw])
	_stand(2, 300.0)
	game._refresh_hover()
	_check("hover_opens_when_arrives", game.hover_card == 2)
	# 手指離開後：走開照樣收，但不會自己替別隻打開
	game.ptr_up = true
	_stand(2, 460.0)
	game._refresh_hover()
	var closed: bool = game.hover_card == -1
	_stand(2, 300.0)
	game._refresh_hover()
	_check("hover_touch_up_no_open", closed and game.hover_card == -1)
	game.ptr_up = false
	# 兩隻重疊：看得到的那隻（後畫的）為準；各自露出來的地方指各自
	_stand(2, 400.0)
	_stand(3, 412.0)
	game._pointer_move(Vector2(412, body.y))
	var top: bool = game.hover_card == 3
	game._on_press(Vector2(412, body.y))
	top = top and game.drag_idx == 3
	game._on_release(Vector2(412, body.y))
	game._unhandled_input(_esc())
	game._pointer_move(Vector2(400.0 - hw + 3.0, body.y))
	_check("hover_overlap", top and game.hover_card == 2, "card=%d" % game.hover_card)
	# 指標離開視窗、換到別的畫面
	game._pointer_move(game._hand_stand(1))
	on = game.hover_card == 1
	game.notification(NOTIFICATION_WM_MOUSE_EXIT)
	game._refresh_hover()
	_check("hover_window_exit", on and game.hover_card == -1)
	game._pointer_move(game._hand_stand(1))
	game.state = "aim"
	game._refresh_hover()
	_check("hover_other_state", game.hover_card == -1)
	game.state = "build"
	# 手指：滑鼠點不到的地方，手指還是抓得到牠現在的位置附近
	var near: Vector2 = game._hand_stand(1) + Vector2(0, 32)
	game._on_press(near)
	var mouse: int = game.drag_idx
	game._on_release(near)
	game.ptr_touch = true
	game._on_press(near)
	_check("touch_looser", mouse < 0 and game.drag_idx == 1 and game.hover_card == -1)
	game._on_release(near)
	game._unhandled_input(_esc())
	game.ptr_touch = false

	# 每一隻：畫出來的輪廓碰得到，離輪廓 8 px 以上碰不到；說明視窗不蓋住牠、尖角指得到牠
	var bad: Array = []
	var bad_tip: Array = []
	for id in DB.card_ids():
		game.hand = [{"id": id, "placed": false, "rot": 0}]
		game._tick_hand_walk(0.0)
		for x in [70.0, 360.0, 650.0]:
			_stand(0, x)
			var c: Vector2 = game._hand_stand(0)
			var half := _reach(id)
			# 蛇是彎的，中心是空的：改點弧身上的一點
			var on_body := c
			if String(DB.def(id)["shape"]) == "arc":
				var g: Dictionary = PG.arc_points(DB.def(id), Vector2.ZERO, 0, 14)
				var m: int = g["outer"].size() / 2
				on_body = c + ((g["outer"][m] as Vector2) + (g["inner"][m] as Vector2)) * 0.5 * float(game._hand_beast_k(DB.def(id)))
			if game._hand_hit(on_body) != 0:
				bad.append(id)
			for off in [Vector2(half.x + 8.0, 0), Vector2(-half.x - 8.0, 0), Vector2(0, half.y + 8.0), Vector2(0, 37)]:
				if game._hand_hit(c + off) >= 0:
					bad.append("%s%s" % [id, off])
			game._pointer_move(Vector2(300, 500))
			game._pointer_move(on_body)
			var who: Rect2 = game._tip_target()
			var box: Rect2 = game._tip_box(who, Vector2(372, 300))
			if box.intersects(who) or c.x < box.position.x + 18.0 or c.x > box.end.x - 18.0:
				bad_tip.append(id)
	_check("hover_every_hand", bad.is_empty(), str(bad))
	_check("tip_points_at_hand", bad_tip.is_empty(), str(bad_tip))
	# 盤面：斜放、圓身的外框空角不算
	bad = []
	bad_tip = []
	for id in DB.card_ids():
		for rot in [0, 30]:
			game.board.reset()
			var spot := Vector2i(-1, -1)
			var fp: Vector2i = game.board.foot(id, rot)
			for cy in G.ROWS:
				if spot.x < 0 and game.board.can_place(id, 9, cy, fp.x, fp.y, -1, rot):
					spot = Vector2i(9, cy)
			if spot.x < 0:
				continue
			var pi: int = game.board.place(id, spot.x, spot.y, rot)
			var p: Dictionary = game.board.parts[pi]
			var r: Rect2 = game.board.raw_rect_of(p)
			game._pointer_move(game.board.raw_center_of(p))
			if game.hover_idx != pi:
				bad.append(id)
				continue
			var who: Rect2 = game._tip_target()
			var box: Rect2 = game._tip_box(who, Vector2(372, 300))
			if box.intersects(who) or box.position.y < 0.0 or box.end.y > G.VIEW_H:
				bad_tip.append(id)
			for off in [Vector2(r.size.x * 0.5 + 24.0, 0), Vector2(0, -r.size.y * 0.5 - 40.0)]:
				if game._part_hit(r.get_center() + off) >= 0:
					bad.append("%s@%d%s" % [id, rot, off])
	_check("hover_every_part", bad.is_empty(), str(bad))
	_check("tip_clear_of_part", bad_tip.is_empty(), str(bad_tip))
	game.board.reset()
	var gi: int = game.board.place("giraffe", 8, 20, 30)
	var gr: Rect2 = game.board.raw_rect_of(game.board.parts[gi])
	var corners := 0
	for c in [gr.position, gr.end, Vector2(gr.position.x, gr.end.y), Vector2(gr.end.x, gr.position.y)]:
		game._pointer_move(c + (gr.get_center() - c).normalized() * 4.0)
		corners += int(game.hover_idx >= 0)
	_check("hover_tilted_corner_none", corners <= 2, "corners=%d" % corners)   # 對角兩端是牠的頭尾
	game._pointer_move(Vector2(300, 500))
	game.board.reset()
	await get_tree().process_frame


# 手牌台上這隻從中心往外最遠畫到哪（px）
func _reach(id: String) -> Vector2:
	var d: Dictionary = DB.def(id)
	var out := ZART.foot_px(d) * 0.5
	if ART.sprite_kind(d) != "":
		out = Vector2.ONE * ART.sprite_width(ART.sprite_kind(d), ZART.foot_px(d).x) * 0.5
	else:
		for s in [-4, 0, 4]:
			for q in ZART.outline(d, ART.flap_time(s)):
				for v in q:
					out = out.max((v as Vector2).abs())
	return out * float(game._hand_beast_k(d))


# 讓手牌第 i 隻直接站到 x，停在那裡
func _stand(i: int, x: float) -> void:
	var st: Dictionary = game.hand_walk[i]
	st["x"] = x
	st["tx"] = x
	st["home"] = x
	st["moved"] = true
	st["wait"] = 99.0


# 讓放開的那隻滑到定點
func _glide() -> void:
	for k in 90:
		if game.drag_idx < 0 and game.move_idx < 0:
			game._tick_ghost_walk(1.0 / 60.0)


# 手牌台上走動的速度（px/s）
func _walk_speed(n: int, scale: float) -> float:
	game.hand = []
	for i in n:
		game.hand.append({"id": "sparrow", "placed": false, "rot": 0})
	game._tick_hand_walk(0.0)
	var st: Dictionary = game.hand_walk[0]
	st["wait"] = 0.0
	st["tx"] = float(st["x"]) + 60.0
	var x := float(st["x"])
	Engine.time_scale = scale
	for k in 30:
		game._tick_hand_walk(scale / 60.0)
	Engine.time_scale = 1.0
	return (float(st["x"]) - x) * 2.0


# 逐格看「畫面上那一隻」在哪、多大：手上（預覽）與原地剛好只有一邊在畫
var vis_pos := Vector2.ZERO
var vis_k := 0.0
var vis_ptr := Vector2.ZERO
var vis_max := 0.0
var vis_bad := ""


func _vis_now(id: String) -> Array:
	var found: Array = []
	if game.ghost_on:
		found.append([game.ghost_vis, game.ghost_k])
	for i in game.hand.size():
		if String(game.hand[i]["id"]) == id and not game._hand_lifted(i):
			found.append([game._hand_stand(i), game._hand_beast_k(DB.def(id)) * (1.10 if game.drag_idx == i else 1.0)])
	for i in game.board.parts.size():
		if game.board.alive(game.board.parts[i]) and not game._part_lifted(i):
			found.append([game.board.center_of(game.board.parts[i]), 1.0])
	return found


func _vis_reset(id: String) -> void:
	vis_bad = ""
	vis_max = 0.0
	var v := _vis_now(id)
	if v.size() != 1:
		vis_bad = "一開始有 %d 隻" % v.size()
		return
	vis_pos = v[0][0]
	vis_k = v[0][1]
	vis_ptr = game.ghost_ptr


# 一格 1/60 秒：位移最多是「手指這一格移動的量＋自己追上去的 45 px」，大小最多變 0.25
func _vis_step(id: String) -> void:
	game._tick_ghost_walk(1.0 / 60.0)
	game._tick_hand_walk(1.0 / 60.0)
	var v := _vis_now(id)
	if v.size() != 1:
		vis_bad += "同時 %d 隻；" % v.size()
		return
	var step: float = vis_pos.distance_to(v[0][0])
	var ptr: float = vis_ptr.distance_to(game.ghost_ptr)
	vis_max = maxf(vis_max, step)
	if step > ptr + 45.0:
		vis_bad += "跳 %.0f px；" % step
	if absf(float(v[0][1]) - vis_k) > 0.25:
		vis_bad += "大小 %.2f→%.2f；" % [vis_k, float(v[0][1])]
	vis_pos = v[0][0]
	vis_k = v[0][1]
	vis_ptr = game.ghost_ptr


func _esc() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	return key
