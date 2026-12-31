extends Node

# 隱藏測試關的「測試工具」面板回歸測試：
#   godot --headless --fixed-fps 120 --path . res://tests/test_tools_test.tscn
# 每項功能、面板點擊不穿透、關閉後完全還原（印 CHECK 與 RESULT）

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const M = preload("res://scripts/v4/momentum.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")
const STATES = preload("res://scripts/v4/states.gd")

var game: Node2D = null
var t: Node2D = null
var bad := 0


func _ready() -> void:
	await _new_game()
	_test_off_by_default()
	game._toggle_test()
	t = game.tools
	await _frames(2)
	_test_panel()
	_test_keys()
	_test_hand()
	await _test_shot()
	await _test_drop()
	await _test_repeat()
	await _test_time()
	await _test_feel()
	_test_board()
	_test_levels()
	await _test_relics()
	await _test_info()
	await _test_seed()
	await _test_restore()
	print("RESULT %s" % ("OK" if bad == 0 else "FAIL %d" % bad))
	get_tree().quit()


func _new_game() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(1)
	game.start_run("nail")
	game.intro_t = 0.0
	# 鏡頭從 (360,640) 滑到正中間要一小段時間，等它到位，畫面座標才等於盤面座標
	await _frames(400)
	print("  canvas ", game.get_canvas_transform())


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		bad += 1
	print("CHECK %s %s  %s" % [name, "OK" if ok else "FAIL", info])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# 走正式的輸入路徑：點面板上某個按鈕的正中間
func _tap(id: String) -> void:
	if not t.open:
		_click(t.TAB_BTN.get_center())
	for it in t.items():
		if String(it["id"]) == id:
			_click((it["r"] as Rect2).get_center())
			return
	_check("tap_" + id, false, "面板上沒有這個按鈕")


func _click(screen: Vector2) -> void:
	_press_at(game.get_canvas_transform().affine_inverse() * screen)


# 盤面座標（鏡頭放大時跟畫面座標不同）
func _press_at(p: Vector2) -> void:
	game._on_press(p)
	game._on_release(p)


func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	game._unhandled_input(e)


func _ball() -> RigidBody2D:
	return game.balls.balls[0] if game.balls.balls.size() > 0 else null


func _until_build(limit := 6000) -> void:
	for i in limit:
		if game.state == "build":
			return
		await get_tree().physics_frame


func _test_off_by_default() -> void:
	_check("off_default", game.tools == null and game.time_base == 1.0 and not M.has_ov()
		and game._btn_at(Vector2(24, 680)) == "", "")


# 面板開合、分頁、按鈕大小、點擊不穿透
func _test_panel() -> void:
	_check("panel_closed", not t.open and game._btn_at(t.TAB_BTN.get_center()) == "tt:open", "")
	_click(t.TAB_BTN.get_center())
	_check("panel_open", t.open, "")
	var small := ""
	var lap := ""
	for pg in t.PAGES:
		_tap("page:" + String(pg[0]))
		if t.page != String(pg[0]):
			small += "page " + String(pg[0])
		var its: Array = t.items()
		for i in its.size():
			var r: Rect2 = its[i]["r"]
			if r.size.y < 40.0 or r.size.x < 40.0 or not t.PANEL.encloses(r):
				small += " " + String(its[i]["id"])
			for j in i:
				if r.intersects(its[j]["r"]):
					lap += " %s×%s" % [its[i]["id"], its[j]["id"]]
	_check("panel_buttons", small == "" and lap == "", small + lap)
	# 面板蓋住手牌與發射鈕：點下去只有面板有反應
	_tap("page:info")
	var gap := Vector2(360, t.ROW_Y - 3.0)
	_check("panel_dead_area", game._btn_at(gap) == "" and t.covers(gap), "")
	_click(gap)
	_click(game.BTN_MAIN.get_center())
	var h: Vector2 = game._hand_rect(2).get_center()
	_click(h)
	_check("panel_no_through", game.state == "build" and game.drag_idx < 0 and not game.drag_hold
		and game.hover_card < 0, "state=%s drag=%d" % [game.state, game.drag_idx])
	# 盤面在面板打開時照樣能點
	var idx: int = game.board.place("elephant", 10, 20, 0)
	_click(game.board.raw_center_of(game.board.parts[idx]))
	_check("panel_board_usable", game.move_hold and game.move_idx == idx, "")
	_key(KEY_ESCAPE)
	game.board.remove_idx(idx)
	_tap("open")
	_check("panel_fold", not t.open, "")
	_click(h)
	_check("panel_fold_hand", game.drag_idx == 2, "drag=%d" % game.drag_idx)
	_key(KEY_ESCAPE)


func _test_keys() -> void:
	var before := [t.open, t.seeded, t.show_body, t.show_data, t.show_log]
	for k in [KEY_T, KEY_Y, KEY_O, KEY_U, KEY_I]:
		_key(k)
	var ok: bool = [t.open, t.seeded, t.show_body, t.show_data, t.show_log] == before.map(func(v): return not v)
	for k in [KEY_T, KEY_Y, KEY_O, KEY_U, KEY_I]:
		_key(k)
	_check("keys_toggle", ok and [t.open, t.seeded, t.show_body, t.show_data, t.show_log] == before, "")
	# 既有按鍵不被吃掉
	var eaten := ""
	for k in [KEY_Q, KEY_E, KEY_R, KEY_C, KEY_P, KEY_1, KEY_2, KEY_3, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_TAB,
			KEY_ESCAPE, KEY_ENTER, KEY_SPACE, KEY_F1, KEY_F2]:
		if t.key(k):
			eaten += " " + OS.get_keycode_string(k)
	_check("keys_no_conflict", eaten == "", eaten)


# 39 張夥伴卡都在手牌裡，終點站與效果帶真的擺得下去
func _test_hand() -> void:
	var pool: Array = game.test_pool()
	var miss: Array = []
	for id in DB.card_ids():
		if not pool.has(String(id)):
			miss.append(id)
	_check("hand_all", miss.is_empty() and pool.size() == DB.card_ids().size() and pool.size() == 39, "pool=%d miss=%s" % [pool.size(), miss])
	t.set_pegs(false)
	var fail: Array = []
	for pg in game.test_pages():
		game.test_page = pg
		for i in game.TEST_HAND:
			game._refill_hand()
			if i >= game.hand.size():
				break
			var id := String(game.hand[i]["id"])
			var fp: Vector2i = game.board.foot(id, 0)
			var rows: Vector2i = DB.region_rows_of(DB.region_of(id))
			var at: Vector2 = G.cell_center(8, rows.x + 1, fp.x, fp.y)
			game._on_press(game._hand_rect(i).get_center())
			game.drag_tap_ok = false
			game._drag_update(at)
			game._on_release(at)
			var got := false
			for p in game.board.parts:
				got = got or (game.board.alive(p) and String(p["id"]) == id)
			if not got:
				fail.append(id)
			t.clear_animals()
	_check("hand_placeable", fail.is_empty(), str(fail))
	game.test_page = 0
	game._refill_hand()
	t.set_pegs(true)


func _test_shot() -> void:
	_tap("page:shot")
	var wrong := ""
	for id in BDB.TYPES:
		_tap("ball:" + String(id))
		if game.cur_ball_type() != String(id):
			wrong += " " + String(id)
	_tap("ball:blade")
	for k in STATES.KIND:
		_tap("state:" + String(k))
	_tap("thorn")
	_tap("filings")
	_tap("fire")
	for i in 60:
		if game.state == "flying":
			break
		await get_tree().process_frame
	var b := _ball()
	_check("shot_type", wrong == "" and b != null and String(b.get_meta("btype")) == "blade", wrong)
	_check("shot_states", b != null and STATES.list_of(b) == STATES.KIND and int(b.get_meta("thorns")) > 0
		and float(b.get_meta("thorn_bonus")) > 0.0 and int(b.get_meta("filings")) == 2, str(STATES.list_of(b)))
	_tap("recall")
	_check("shot_recall", game.state == "build" and game.balls.alive_count() == 0 and game.ball_index == 0, "")
	for k in STATES.KIND:
		_tap("state:" + String(k))
	_tap("thorn")
	_tap("filings")
	_tap("filings")
	_tap("ball:blade")
	_check("shot_clear", t.give.is_empty() and not t.thorn and t.filings == 0 and t.ball_type == "", "")
	_tap("open")


func _test_drop() -> void:
	t.clear_animals()
	t.set_pegs(false)
	_key(KEY_D)
	var ok := true
	for e in t.DIRS:
		t.act("dir:" + String(e[0]))
		_press_at(Vector2(300, 500))
		var b := _ball()
		var v: Vector2 = (e[2] as Vector2) * t.DROP_SPEED
		ok = ok and game.state == "flying" and b != null and b.position.distance_to(Vector2(300, 500)) < 0.01 \
			and b.linear_velocity.is_equal_approx(v)
		t.act("recall")
	_check("drop_dirs", ok, "")
	# 走完正式的結算
	t.act("dir:still")
	var n: int = game.ball_scores.size()
	_press_at(Vector2(300, 300))
	await _phys(20)
	_press_at(Vector2(450, 300))   # 飛行中再加投一隻
	var two: int = game.balls.alive_count()
	await _until_build()
	_check("drop_settle", two == 2 and game.state == "build" and game.ball_scores.size() == n + 1
		and float(game.ball_scores[n]) > 0.0, "balls=%d shot=%s" % [two, str(game.ball_scores)])
	# 投在夥伴身上：不投
	var idx: int = game.board.place("elephant", 10, 20, 0)
	_press_at(game.board.raw_center_of(game.board.parts[idx]))
	_check("drop_blocked", game.state == "build" and game.balls.alive_count() == 0 and game.move_idx < 0, "")
	_key(KEY_ESCAPE)
	_check("drop_esc", t.tap_mode == "", "")
	t.clear_animals()


func _test_repeat() -> void:
	t.ball_type = "blade"
	game.fire()
	game._launch(0.6)
	# v6.2 起發射是貼軌物理：力道存在 lrail 的初速 v（舊版的 gvel 只剩長頸鹿導引在用）
	var v1 := float((_ball().get_meta("lrail") as Dictionary)["v"])
	t.act("recall")
	t.ball_type = ""
	_key(KEY_F)
	var b := _ball()
	_check("repeat_rail", b != null and String(b.get_meta("btype")) == "blade"
		and is_equal_approx(v1, G.launch_speed(0.6)) and is_equal_approx(float((b.get_meta("lrail") as Dictionary)["v"]), v1)
		and t.ball_type == "", "v=%.1f" % v1)
	t.act("recall")
	t.drop(Vector2(200, 400), Vector2(0, 300))
	t.act("recall")
	_key(KEY_F)
	b = _ball()
	_check("repeat_drop", b != null and b.position.is_equal_approx(Vector2(200, 400))
		and b.linear_velocity.is_equal_approx(Vector2(0, 300)), "")
	t.act("recall")
	await _frames(1)


func _test_time() -> void:
	t.drop(Vector2(300, 260), Vector2.ZERO)
	await _phys(10)
	_key(KEY_Z)
	await _phys(3)
	var b := _ball()
	var p0 := b.position
	var life := float(b.get_meta("life"))
	await _phys(30)
	_check("time_pause", t.paused and b.position == p0 and float(b.get_meta("life")) == life, "")
	_key(KEY_PERIOD)
	await _phys(5)
	var d1 := float(b.get_meta("life")) - life
	_check("time_step", b.position.y > p0.y and is_equal_approx(d1, 1.0 / 120.0), "dy=%.3f dt=%.5f" % [b.position.y - p0.y, d1])
	_key(KEY_Z)
	await _phys(5)
	_check("time_resume", b.position.y > p0.y + 1.0 and not t.paused, "")
	t.act("recall")
	# 倍速：每一步長度不變
	var bad_s := ""
	for s in t.SPEEDS:
		t.set_speed(float(s))
		if not is_equal_approx(Engine.time_scale, float(s)) \
				or not is_equal_approx(Engine.time_scale / float(Engine.physics_ticks_per_second), 1.0 / 120.0):
			bad_s += " %s" % s
	_check("time_speeds", bad_s == "", bad_s)
	# 頓幀與微子彈時間乘在倍速上，結束回到倍速
	t.set_speed(0.5)
	M.set_ov("rate_lock", 1.0)   # 接力速率另外在 momentum_test 測
	t.drop(Vector2(300, 260), Vector2.ZERO)
	game._hit_stop(0.05)
	var hs := Engine.time_scale
	await _frames(40)   # 每幀 1/120 秒
	var after := Engine.time_scale
	_check("time_hit_stop", is_equal_approx(hs, M.STOP_MUL * 0.5) and is_equal_approx(after, 0.5), "%.3f→%.3f" % [hs, after])
	game._slowmo()
	var sm := Engine.time_scale
	t.set_speed(2.0)   # 慢動作進行中換倍速
	var sm2 := Engine.time_scale
	await _frames(60)
	_check("time_slowmo", is_equal_approx(sm, 0.1) and is_equal_approx(sm2, 0.4) and is_equal_approx(Engine.time_scale, 2.0)
		and not game.slowmo_on, "%.2f %.2f→%.2f" % [sm, sm2, Engine.time_scale])
	t.act("recall")
	t.set_speed(1.0)
	M.clear_ov()


func _alive(f: Callable) -> int:
	var n := 0
	for p in game.board.parts:
		if game.board.alive(p) and f.call(p):
			n += 1
	return n


func _snap() -> Array:
	var out: Array = []
	for p in game.board.parts:
		if game.board.alive(p):
			out.append([p["id"], p["cx"], p["cy"], p["rot"], p["cw"], p["ch"], p.get("hp", 0), p.get("len_mul", 1.0), p["layer"]])
	return out


func _test_board() -> void:
	var peg := func(p): return bool(p.get("seed", false)) and not bool(p.get("hazard", false))
	var haz := func(p): return bool(p.get("hazard", false))
	var ani := func(p): return not bool(p.get("seed", false))
	t.set_pegs(true)
	var pegs0 := _alive(peg)
	var at0 := _snap()
	t.act("sow")
	var moved := _snap() != at0
	t.act("pegs")
	var off_n := _alive(peg)
	t.act("lv:2")
	var off_lv := _alive(peg)
	t.act("pegs")
	_check("pegs", pegs0 > 0 and moved and off_n == 0 and off_lv == 0 and _alive(peg) > 0, "%d/%d/%d" % [pegs0, off_n, off_lv])
	t.act("nohaz")
	# 6 種設施
	var placed := ""
	for id in DB.HAZARD_FIELD_IDS:
		t.act("haz:" + String(id))
		var rows: Vector2i = DB.region_rows(String(id))
		var spot := Vector2.ZERO
		var fp: Vector2i = game.board.foot(String(id), t.haz_rot)
		for cy in range(rows.x, rows.y - fp.y):
			for cx in range(0, G.COLS - fp.x):
				if spot == Vector2.ZERO and game.board.can_place(String(id), cx, cy, fp.x, fp.y, -1, t.haz_rot):
					spot = G.cell_center(cx, cy, fp.x, fp.y)
		_press_at(spot)
		if not game.hazard_ids().has(String(id)):
			placed += " 放%s" % id
	_check("hazards_place", placed == "" and _alive(haz) == 5, placed)
	var fence: Dictionary = {}
	for p in game.board.parts:
		if String(p["id"]) == "fence" and game.board.alive(p):
			fence = p
	t.act("haz:fence")
	_press_at(game.board.raw_center_of(fence))
	_check("hazards_remove", not game.hazard_ids().has("fence"), "")
	t.act("haz:seal")
	_press_at(Vector2(G.FX0 + 5.0, 600))
	var sealed: bool = game.board.slot_seals.has(0)
	_press_at(Vector2(G.FX0 + 5.0, 600))
	_check("hazards_seal", sealed and game.board.slot_seals.is_empty(), "")
	_press_at(Vector2(G.FX0 + 5.0, 600))
	t.tap_mode = ""
	# 存、改、讀
	var a: int = game.board.place("turtle", 14, 22, 35)
	game.board.place("eel" if DB.def("eel")["shape"] == "zone" else "clam", 4, G.ROWS - game.board.foot("eel", 0).y, 0)
	game.board.grow_bar(a, 1)
	var want := _snap()
	t.act("save:1")
	t.act("wipe")
	_check("board_wipe", _alive(ani) == 0 and _alive(haz) > 0 and _alive(peg) > 0, "")
	t.act("nohaz")
	t.act("lv:5")
	t.act("load:1")
	var got := _snap()
	_check("board_save_load", got == want and game.board.slot_seals.has(0) and game.level == 5, "%d/%d" % [got.size(), want.size()])
	t.act("load:2")
	_check("board_load_empty", _snap() == want, "")


func _test_levels() -> void:
	var wrong := ""
	for lv in range(1, 10):
		t.act("lv:%d" % lv)
		if game.level != lv or game.state != "build" or game.boss != (lv % 3 == 0) \
				or game.boss_mods.is_empty() == game.boss or game.balls_max != game.TEST_DISPATCH or game.place_left != game.TEST_DISPATCH \
				or not is_equal_approx(game.target, game.level_target(lv, game.boss, game._has_boss_mod("fewballs"))) \
				or game.coins.is_empty() or (lv >= 3 and game.hazard_ids().is_empty()) or game.board.slot_seals.is_empty() == (lv in [6, 9]):
			wrong += " %d" % lv
	_check("levels", wrong == "", wrong)
	t.act("field")
	t.act("lv:9")
	_check("level_clean", game.coins.is_empty() and game.hazard_ids().is_empty() and game.boss, "")
	t.act("field")
	t.act("lv:6")
	var idx: int = game.board.place("elephant", 10, 20, 45)
	var want := _snap()
	t.act("coin:1000")
	t.act("shop")
	var in_shop: bool = game.state == "shop" and game.shop_items.size() > 0 and game.coin_total == 1000
	_press_at(game.SHOP_LEAVE.get_center())
	_check("shop_back", in_shop and game.state == "build" and game.level == 6 and _snap() == want
		and game.hand.size() == game.TEST_HAND, "state=%s lv=%d" % [game.state, game.level])
	t.act("loot")
	var in_loot: bool = game.state == "loot" and game.loot_items.size() == 3
	_key(KEY_M)
	_check("loot_back", in_loot and game.state == "build" and game.level == 6 and _snap() == want, "")
	t.act("loot")
	game.take_loot(0)
	var took: int = game.relics.size()
	_key(KEY_ESCAPE)
	_check("loot_take", took == 1 and game.state == "build" and game.level == 6, "")
	t.act("norelic")
	t.act("coin:0")
	_check("coin_zero", game.coin_total == 0, "")
	game.board.remove_idx(idx)


func _test_relics() -> void:
	t.act("lv:1")
	var ids: Array = RDB.ids()
	for id in ids:
		t.toggle_relic(String(id))
	_check("relic_all", game.relics.size() == 40 and ids.size() == 40 and game.relic_slots == RDB.SLOTS_START
		and is_equal_approx(game.balls.charge_mul, game.relic_mod("charge_mul")) and game.balls.charge_mul > 0.0
		and game.score.combo == int(game.relic_mod("combo_start")) and game.score.combo > 0, "n=%d combo=%d" % [game.relics.size(), game.score.combo])
	await _frames(2)
	t.toggle_relic(String(ids[0]))
	_check("relic_one_off", game.relics.size() == 39 and not game.has_relic(String(ids[0])), "")
	t.act("norelic")
	_check("relic_clear", game.relics.is_empty() and game.balls.charge_mul == 0.0 and game.score.combo == 0
		and game.score.region_pts.is_empty(), "")


func _test_info() -> void:
	t.show_body = true
	t.show_data = true
	t.show_log = true
	t.set_pegs(false)
	game.board.place("elephant", 12, 20, 0)
	t.give = ["wet"]
	t.drop(game.board.raw_center_of(game.board.parts[game.board.parts.size() - 1]) + Vector2(4, -160), Vector2.ZERO)
	await _frames(3)
	await _until_build()
	var text := "\n".join(t.log_lines)
	_check("log_lines", text.contains("撞" + String(DB.def("elephant")["name"])) and text.contains("聲勢 +") and text.contains("接力 +")
		and text.contains("這一投"), "%d 行　%s" % [t.log_lines.size(), t.log_lines[t.log_lines.size() / 2]])
	t.show_body = false
	t.show_data = false
	t.show_log = false
	t.give = []
	t.clear_animals()


# 事件字串開頭的「3.30秒」：這一投結束那筆在畫面幀才記，不同速率下會差 0.01 秒（路線與分數仍要完全一樣）
func _no_time(lines: Array) -> Array:
	var out: Array = []
	for s in lines:
		out.append(String(s).split("秒 ")[-1] if String(s).find("秒 ") >= 0 else String(s))
	return out


func _path_of_shot(power: float) -> Array:
	await _frames(2)   # 跟真的操作一樣從畫面幀開始，不在物理步中間
	t.load_board(0)
	game.fire()
	game._launch(power)
	await _until_build()
	return [game.shot_paths[game.shot_paths.size() - 1], game.ball_scores[game.ball_scores.size() - 1], t.log_lines.duplicate()]


const SEED_POWER := 0.75


# 固定種子：同樣的盤面、同樣的投法 → 路線、事件與分數完全一樣（含機率球種、轉盤、2 倍速）。
# 小豬同一步碰到兩個東西時，引擎解接觸的順序會帶來約 1e-4 的速度誤差，之後會慢慢走樣（引擎限制）；
# 所以盤面的夥伴彼此隔開一隻小豬的寬度，球種也不用會分裂的
func _test_seed() -> void:
	t.act("lv:4")
	t.clear_animals()
	# 含轉盤與鞦韆；獅子的換位有自己的亂數，不放
	t.set_pegs(false)
	var n := 0
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		if String(id) == "lion" or String(d["eff"]) in ["split", "pocket_copy", "portal"]:
			continue
		var fp: Vector2i = game.board.foot(String(id), 0)
		var done := false
		for k in 400:
			var c := Vector2i((n * 7 + k * 5) % (G.COLS - fp.x), (n * 11 + k * 3) % (G.ROWS - fp.y + 1))
			var room: Rect2 = G.cell_rect(c.x, c.y, fp.x, fp.y).grow(G.BALL_R * 2.0 + 6.0)
			var near := false
			for q in game.board.parts:
				near = near or (game.board.alive(q) and game.board.raw_rect_of(q).intersects(room))
			if not done and not near and game.board.can_place(String(id), c.x, c.y, fp.x, fp.y):
				game.board.place(String(id), c.x, c.y, 0)
				done = true
				n += 1
	t.save_board(0)
	t.act("seed")
	t.ball_type = "lucky"
	var a: Array = await _path_of_shot(SEED_POWER)
	var b: Array = await _path_of_shot(SEED_POWER)
	var d2: Array = await _path_of_shot(SEED_POWER)
	_check("seed_repro_later", d2[0] == a[0] and d2[1] == a[1] and _no_time(d2[2]) == _no_time(a[2]), "分數 %s" % d2[1])
	t.set_speed(2.0)
	var c: Array = await _path_of_shot(SEED_POWER)
	t.set_speed(1.0)
	if a != b:
		for i in mini(a[2].size(), b[2].size()):
			if a[2][i] != b[2][i]:
				print("  第一次：%s\n  第二次：%s" % [a[2][i], b[2][i]])
				break
	_check("seed_repro", a[0] == b[0] and a[1] == b[1] and _no_time(a[2]) == _no_time(b[2]) and (a[2] as Array).size() > 12 and game.board.rotors.size() > 0,
		"盤面 %d 隻　分數 %s／%s　事件 %d 筆" % [n, a[1], b[1], (a[2] as Array).size()])
	# 換種子結果要不同：某一條路線可能剛好擲不出差別，所以每個種子各打三種力道，
	# 任兩個種子的整串路線與事件都不能一樣
	var runs: Array = []
	for sv in [1, 9, 3, 4]:
		t.seed_val = sv
		var one: Array = []
		for pw in [0.6, 0.75, 0.85]:
			one.append(await _path_of_shot(pw))
		runs.append(one)
	t.seed_val = 1
	var same := ""
	for i in runs.size():
		for j in range(i + 1, runs.size()):
			if runs[i] == runs[j]:
				same += "%d=%d " % [i, j]
	_check("seed_other", same == "", same + str(runs.map(func(q): return q.map(func(w): return w[1]))))
	if a != c:
		for i in mini(a[2].size(), c[2].size()):
			if a[2][i] != c[2][i]:
				print("  1×：%s\n  2×：%s" % [a[2][i], c[2][i]])
				break
	_check("seed_repro_2x", a[0] == c[0] and a[1] == c[1] and _no_time(a[2]) == _no_time(c[2]), "分數 %s／%s" % [a[1], c[1]])
	# 固定種子時沒有頓幀與微子彈時間（它們照真實時間計）
	t.drop(Vector2(300, 260), Vector2.ZERO)
	game._hit_stop(0.05)
	for i in 5:
		game._note_reaction()
	_check("seed_no_slow", is_equal_approx(Engine.time_scale, game.time_rate) and game.time_fx.is_empty(), "")
	t.act("recall")
	seed(1)
	var r0 := randi()
	t.before_shot()
	_check("seed_applied", randi() == r0, "")
	t.seed_val = 2
	t.before_shot()
	_check("seed_changes", randi() != r0, "")


func _defaults() -> bool:
	return Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120 and game.time_base == 1.0


func _mess() -> void:
	t.act("lv:6")
	t.ball_type = "blade"
	t.give = ["wet", "volt"]
	t.thorn = true
	t.filings = 4
	t.toggle_relic(String(RDB.ids()[0]))
	t.act("coin:1000")
	t.set_speed(0.25)
	t.act("seed")
	t.act("pegs")
	t.act("body")
	t.act("data")
	t.act("log")
	t.act("level:4")
	t.act("mul:-")
	t.act("drop")
	t.open = true
	t.drop(Vector2(300, 400), Vector2.ZERO)


# 衝勁頁：鎖定、調整、還原、疊加資訊；沒有固定種子時第一下就能看到第 4 級停頓與模糊
func _test_feel() -> void:
	_tap("page:feel")
	_tap("rate:1.40")
	_tap("level:4")
	_check("feel_lock", is_equal_approx(M.rate(0.0), 1.4) and M.level(0.0) == 4, "")
	_tap("rate:-1")
	_tap("level:-1")
	_check("feel_unlock", not M.has_ov(), "")
	for id in ["tune:rate_min:-", "tune:rate_max:+", "tune:height0:-", "tune:height4:+", "mul:-", "mul:-", "push:+", "push:+"]:
		_tap(id)
	_check("feel_tune", is_equal_approx(M.rate(0.0), 0.8) and is_equal_approx(M.rate(99.0), 1.45) and is_equal_approx(M.height(0.7, 0), 0.63)
		and is_equal_approx(M.height(0.7, 4), 0.94) and is_equal_approx(M.ov("level_mul"), 0.5)
		and M.level(9.0) == 0 and M.level(10.0) == 1 and M.level(150.0) == 4 and is_equal_approx(M.push(0.7, 4), 1950.0), "%.2f %.2f %.2f" % [M.rate(0.0), M.rate(99.0), M.ov("level_mul")])
	for i in 40:
		t.act("tune:rate_min:+")
		t.act("tune:height0:+")
	var hi: bool = M.ov("rate_min") <= M.ov("rate_max") and M.ov("height0") <= M.ov("height4")
	for i in 40:
		t.act("tune:rate_max:-")
		t.act("mul:-")
	_check("feel_limits", hi and M.ov("rate_max") >= M.ov("rate_min") and is_equal_approx(M.ov("level_mul"), 0.1), "")
	_tap("feel0")
	_check("feel_reset", not M.has_ov() and is_equal_approx(M.rate(0.0), 0.85) and M.level(50.0) == 2 and M.level(49.0) == 1 and is_equal_approx(M.push(0.7, 4), 1300.0), "")
	# 提示：固定種子時這一頁多一顆關種子的鈕
	t.seeded = true
	var tip: bool = t.items().any(func(it): return String(it["id"]) == "seed")
	_tap("seed")
	_check("feel_seed_hint", tip and not t.seeded, "")
	# 鎖第 4 級，從大象正上方放下：第一下就停頓、模糊、最扁
	var idx: int = game.board.place("elephant", 10, 20, 0)
	_tap("level:4")
	t.drop(game.board.raw_center_of(game.board.parts[idx]) - Vector2(0, 220), Vector2(0, 600))
	var blur := false
	var used := 0.0
	for i in 200:
		await get_tree().process_frame
		blur = blur or game.impact_fx.visible
		used = game.stop_used
	_check("feel_play4", blur and used > 0.13, "停 %.2f 秒" % used)
	if _ball() != null:
		_ball().set_meta("raw", 45.0)
		t.act("level:-1")
		var s1: String = t.level_text(_ball())
		_ball().set_meta("raw", 60.0)
		_check("feel_info", s1.contains("第 1 級") and s1.contains("／50") and t.level_text(_ball()).contains("第 2 級")
			and t.momentum_text().contains("停頓"), s1 + "｜" + t.momentum_text())
	t.act("recall")
	game.board.remove_idx(idx)
	M.clear_ov()
	_tap("page:info")
	_tap("open")


# 關掉測試關：開新局、所有設定還原、存檔留著；慢動作與暫停進行中關掉也不殘留
func _test_restore() -> void:
	game._toggle_test()
	game._toggle_test()
	game._toggle_test()
	await _frames(1)
	var plain := _snap()
	var hand0: Array = game.hand.map(func(h): return h["id"])
	var coins0: int = game.coins.size()
	game._toggle_test()
	_mess()
	await _phys(3)
	game._slowmo()
	_key(KEY_Z)
	await _phys(3)
	_key(KEY_F2)
	var ok_now := _defaults()
	_check("off_time", ok_now, "scale=%.3f ticks=%d" % [Engine.time_scale, Engine.physics_ticks_per_second])
	_check("off_tools", not t.on and not t.visible and not t.layer.visible and t.ball_type == "" and t.give.is_empty() and not t.thorn
		and t.filings == 0 and not t.seeded and not t.no_pegs and t.tap_mode == "" and not t.show_body and not t.show_data
		and not t.show_log and not t.paused and t.last.is_empty() and t.log_lines.is_empty(), "")
	_check("off_run", not game.test_mode and game.state == "build" and game.level == 1 and game.balls_max == 5
		and game.coin_total == 0 and game.relics.is_empty() and game.cur_ball_type() == "basic" and game.balls.alive_count() == 0
		and not M.has_ov() and game.score.region_pts.is_empty(), "")
	_check("off_same_level", _snap() == plain and game.hand.map(func(h): return h["id"]) == hand0 and game.coins.size() == coins0, "")
	_check("off_saves_kept", not (t.saves[0] as Dictionary).is_empty(), "")
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("off_after_slowmo", _defaults() and not game.slowmo_on, "scale=%.3f" % Engine.time_scale)
	# 物理真的還在跑、正常發射照常結算
	game.fire()
	game._launch(1.0)
	await _phys(120)
	_check("off_physics", _ball() == null or _ball().position.y != G.LAUNCH_Y, "")
	_check("off_input", game._btn_at(t.TAB_BTN.get_center()) == "" and not t.press(Vector2(300, 500)), "")
	var sc := Engine.time_scale
	game._hit_stop(0.05)
	_check("off_hit_stop", game.state != "flying" or Engine.time_scale <= M.STOP_MUL * 1.4 + 0.01, "%.2f→%.2f" % [sc, Engine.time_scale])
	await _frames(40)
	_check("off_hit_stop_end", absf(Engine.time_scale - game.time_rate) < 0.005 and Engine.time_scale >= 0.85, "%.3f" % Engine.time_scale)
	# 沒用過固定種子就不動全域亂數；用過的要重新打亂
	seed(77)
	var r0 := [randi(), randi()]
	seed(77)
	game._toggle_test()
	game._toggle_test()
	_check("off_rng_untouched", [randi(), randi()] == r0, "")
	game._toggle_test()
	t.seeded = true
	t.before_shot()
	game._toggle_test()
	seed(1)
	var fixed := randi()
	game._toggle_test()
	t.seeded = true
	t.before_shot()
	game._toggle_test()
	_check("off_rng_random", randi() != fixed, "")
	# 測試關裡直接開新局：倍速是工具的設定，留著；關掉後開新局才還原
	game._toggle_test()
	t.set_speed(2.0)
	game.start_run("mult")
	var in_test := Engine.time_scale
	game._toggle_test()
	game.start_run("nail")
	_check("off_new_run", in_test == 2.0 and _defaults(), "")
	# 關閉場景（還開著測試關、暫停、慢動作中）
	game._toggle_test()
	_mess()
	game._slowmo()
	t.set_paused(true)
	await _phys(3)
	var old := game
	remove_child(old)
	var now_ok := Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120
	old.queue_free()
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("free_scene", now_ok and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120,
		"scale=%.3f ticks=%d" % [Engine.time_scale, Engine.physics_ticks_per_second])
	# 物理伺服器有恢復：新的一局小豬會動
	await _new_game()
	game.fire()
	game._launch(1.0)
	await _phys(60)
	_check("free_scene_physics", _ball() == null or _ball().position.x < 600.0, "")
