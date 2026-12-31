extends "res://tests/multi_settle_test.gd"

# 結算演出（TALLY）：碰撞總分不提早爆雷、演出起點＝算式條最後的數字、碰撞總分＋各項加減＝入帳、
#   各情境秒數、快轉、F2、頓幀殘留、沒進站扣分
#   godot --headless --fixed-fps 60 --path . "res://tests/tally_test.tscn"

const TP = preload("res://scripts/v4/tally_plan.gd")


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(3)
	bm = game.balls

	await _test_no_spoiler()
	await _test_scenes()
	await _test_tap()
	await _test_f2()
	await _test_time_scale()
	await _test_miss()

	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)


# 算式條顯示的碰撞總分；同時確認「接力 × 聲勢 × 管理費」照著乘就是它
func _bar() -> float:
	var e: Dictionary = game._shot_eq()
	if roundf(String(e["hype_s"]).to_float() * float(e["relay"]) * game.score_tax) != float(e["score"]):
		_check("bar_eq", false, str(e))
	return float(e["score"])


# ---------------------------------------------------------------------
# 進站前後碰撞總分不跳（倍率、洞口加成、救生圈都不能提早露出來）
func _test_no_spoiler() -> void:
	for tax in [1.0, 0.85]:
		for sm in [0.25, 2.0, 5.0]:
			_setup(9, tax)
			for i in game.board.slot_muls.size():
				game.board.slot_muls[i] = sm
			game.score.ball_mult = 1.3
			game.relics.append("opening_ribbon")
			var hold := _ball(500, 400, 61.7, 3)     # 一直在飛，讓狀態留在 flying
			hold.freeze = true
			var b := _ball(200, 400, 207.3, 5, 0, "coin")
			b.freeze = true
			var a := _bar()
			b.position = Vector2(200, G.LAND_Y + 4.0)
			bm._settle(b, bm.SETTLE_LANDED)
			var c := _bar()
			_check("still_x%s_%.2f" % [sm, tax], absf(a - c) <= 1.0 and absf(game._live_shot() - c) > 1.0 and game.tally_queue.size() == 1,
				"碰撞總分 %.0f → %.0f（實際 %.0f）" % [a, c, game._live_shot()])
	_setup(6)
	game.relics.append("life_ring")
	game.relic_used.clear()
	var r := _ball(400, 400, 100.0, 3)
	var before := _bar()
	bm._settle(r, "出界")
	_check("still_ring", absf(before - _bar()) <= 1.0 and game.tally_queue.size() == 1, "%.0f → %.0f" % [before, _bar()])
	# 洞口動物的點數與倍率也留到演出
	_setup(6)
	var f: Vector2i = game.board.foot("whale", 0)
	var pi: int = game.board.place("whale", 6, G.ROWS - f.y, 0)
	var w := _ball(300, 400, 100.0, 3)
	w.set_meta("reentry", {"whale": 9})
	before = _bar()
	w.position = Vector2(game.board.raw_center_of(game.board.parts[pi]).x, G.LAND_Y + 4.0)
	bm._settle(w, bm.SETTLE_LANDED)
	_check("still_whale", absf(before - _bar()) <= 1.0 and game._live_shot() > before * 2.0,
		"%.0f → %.0f（實際 %.0f）" % [before, _bar(), game._live_shot()])


# ---------------------------------------------------------------------
# 一隻小豬的演出資料
func _pig(raw: float, o := {}) -> Dictionary:
	var q := {"tally": [], "other": raw, "raw": raw, "base": 13.0, "extra": 0.0, "hits": 3,
		"ball_mult": 1.0, "pmul": 1.0, "settle_mul": 1.0, "split_mul": 1.0, "carry_mul": 1.0,
		"slot": 3, "pocket": {}, "saved": false, "btype": "basic"}
	q.merge(o, true)
	q["total"] = _product(q)
	return q


func _load(pigs: Array) -> void:
	var pool := 0.0
	for q in pigs:
		pool += float(q["total"])
	game.score.hype_pool = pool
	game.tally_queue = pigs.duplicate()
	game.state = "settle"
	game.state_t = 0.0


# 把資料塞進佇列、跑完整套 settle → tally → 入帳
#   items 應該演幾項｜pct 這投分數佔突破線的比例｜lo～hi 演出秒數（從移動開始算）
func _play(name: String, pigs: Array, items: int, relay: int, pct: float, tax: float, lo: float, hi: float, breaks := false) -> void:
	_setup(relay, tax)
	_load(pigs)
	var shot: float = game._shot_final()["shot"]
	game.target = shot / pct
	if breaks:
		game.level_score = game.target - shot * 0.5
	var before: float = game.level_score
	var sec := 0.0
	var bar := -1.0
	var first := ""
	var last := ""
	var title_ok := true
	var seen := {}      # 每個終點站倍率的章實際看得到幾秒
	while not game.state in ["build", "levelclear"]:
		await get_tree().process_frame
		if game.state == "settle":
			bar = _bar()
		if game.state != "tally":
			continue
		sec += get_process_delta_time()
		if first == "":
			first = game.tally_text()
		title_ok = title_ok and (game._tally_done() == (String(game.tally_step["k"]) == "total"))
		last = game.tally_text()
		if String(game.tally_tag.get("n", "")) != "":
			var key: int = game.tally_chips.size()
			seen[key] = float(seen.get(key, 0.0)) + get_process_delta_time()
	var v := bar
	var n := 0
	var ok := true
	for st in game.tally_shot["steps"]:
		if st.has("n"):
			n += 1
			v += float(st["n"])
			ok = ok and float(st["n"]) != 0.0 and v == float(st["to"])
	_check(name + "_items", ok and n == items and v == shot, "碰撞 %.0f，%d 項 → %.0f" % [bar, n, v])
	_check(name + "_books", first == str(int(bar)) and last == str(int(shot)) and float(game.ball_scores[0]) == shot
		and game.level_score - before == shot and game.ball_index == 1 and game.tally_queue.is_empty() and title_ok,
		"起點 %s／算式條 %.0f　面板 %s／入帳 %s" % [first, bar, last, str(game.ball_scores[0])])
	if pigs.size() == 1 and not seen.is_empty():
		_check(name + "_mul_seen", float(seen.values().min()) >= 1.3, "倍率章停留 %.2f 秒" % float(seen.values().min()))
	_check(name + "_time", sec >= lo and sec <= hi, "%.2f 秒（級 %d）" % [sec, game.tally_tier])


func _test_scenes() -> void:
	await _play("plain", [_pig(150)], 0, 6, 0.2, 1.0, 2.5, 3.2)
	await _play("x2", [_pig(150, {"pmul": 2.0})], 1, 6, 0.2, 1.0, 4.8, 5.5)
	await _play("x05", [_pig(150, {"pmul": 0.5})], 1, 6, 0.2, 1.0, 4.5, 5.2)
	await _play("extra", [_pig(150, {"pmul": 1.5, "extra": 60.0, "ball_mult": 1.7})], 2, 12, 0.2, 1.0, 5.2, 6.3)
	await _play("extra_only", [_pig(150, {"extra": 40.0})], 1, 12, 0.2, 1.0, 3.2, 4.2)
	await _play("small", [_pig(20, {"pmul": 0.5})], 1, 4, 0.02, 1.0, 3.6, 4.5)
	await _play("big", [_pig(900, {"pmul": 5.0})], 1, 24, 0.6, 1.0, 5.4, 6.4)
	await _play("break", [_pig(400, {"pmul": 2.0})], 1, 18, 0.2, 1.0, 5.0, 6.1, true)
	await _play("three", [_pig(300, {"pmul": 2.0}), _pig(80, {"pmul": 0.5, "split_mul": 0.45}), _pig(120)], 2, 21, 0.3, 1.0, 5.0, 8.1)
	await _play("tax3", [_pig(333.3, {"pmul": 1.25, "extra": 77.7}), _pig(41.9, {"pmul": 5.0, "split_mul": 0.45}),
		_pig(99.9, {"pmul": 0.25, "carry_mul": 1.44, "settle_mul": 2.0})], 4, 13, 0.6, 0.85, 7.5, 12.1)
	var many: Array = []
	for i in 9:
		many.append(_pig(40.0 + 17.3 * i, {"pmul": [0.5, 1.5, 2.0][i % 3], "extra": 30.0}))
	await _play("nine", many, 18, 40, 0.3, 1.0, 10.5, 12.3)
	await _play("ring", [_pig(120, {"pmul": 0.5, "saved": true})], 1, 9, 0.1, 1.0, 4.5, 5.2)
	await _play("tiny_zero", [_pig(0, {"base": 0.2, "pmul": 0.5})], 0, 1, 0.1, 1.0, 2.5, 3.2)


# ---------------------------------------------------------------------
func _event(e: InputEvent) -> void:
	game._unhandled_input(e)


func _click() -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = Vector2(300, 600)
		_event(e)


# 快轉：第一次跳到總分並停住，第二次立即收場；只入帳一次
func _test_tap() -> void:
	for cut in [2, 30, 90, 140]:
		for taps in [1, 2]:
			_setup(8)
			_load([_pig(200, {"pmul": 2.0}), _pig(80, {"pmul": 1.5}), _pig(90, {"extra": 50.0})])
			var shot: float = game._shot_final()["shot"]
			game.target = shot * 5.0
			while game.state != "tally":
				await get_tree().process_frame
			await _frames(cut)
			_click()
			await _frames(3)
			var jumped: bool = game.state == "tally" and game._tally_done() and game.tally_text() == str(int(shot))
			var hold := 0.0
			if taps == 2:
				_click()
			while game.state == "tally" and hold < 20.0:
				hold += get_process_delta_time()
				await get_tree().process_frame
			await _frames(200)
			_check("tap%d_%d" % [taps, cut], jumped and game.ball_scores == [shot] and game.ball_index == 1 and game.state == "build"
				and (hold > 0.5 and hold < 1.0 if taps == 1 else hold < 0.25), "停留 %.2f 秒" % hold)
	# 總分剛蓋下的瞬間點下去：還是看得到 SKIP_HOLD 秒
	_setup(8)
	_load([_pig(50)])
	game.target = 1.0e5
	while game.state != "tally" or not game._tally_done():
		await get_tree().process_frame
	_click()
	var left := 0.0
	while game.state == "tally":
		left += get_process_delta_time()
		await get_tree().process_frame
	_check("tap_on_total", left > 0.5 and game.ball_scores.size() == 1, "%.2f 秒" % left)
	# 滾輪、長按重複不算快轉
	_setup(8)
	_load([_pig(50)])
	while game.state != "tally":
		await get_tree().process_frame
	var w := InputEventMouseButton.new()
	w.button_index = MOUSE_BUTTON_WHEEL_UP
	w.pressed = true
	_event(w)
	var k := InputEventKey.new()
	k.keycode = KEY_SPACE
	k.pressed = true
	k.echo = true
	_event(k)
	_check("tap_ignore", not game.tally_skip, "")


func _test_f2() -> void:
	_setup(5)
	_load([_pig(120)])
	while game.state != "tally":
		await get_tree().process_frame
	await _frames(40)
	var e := InputEventKey.new()
	e.keycode = KEY_F2
	e.pressed = true
	_event(e)
	await _frames(3)
	_check("f2", game.test_mode and game.state == "build" and not game.tally_on and game.ball_scores.is_empty(), game.state)
	await _frames(400)
	_check("f2_clean", game.ball_scores.is_empty() and game.level_score == 0.0 and game.tally_intro == 0.0, "")
	game._toggle_test()


# 時間倍率殘留（頓幀）不會拖長演出
func _test_time_scale() -> void:
	_setup(5)
	_load([_pig(150, {"pmul": 2.0})])
	game.target = float(game._shot_final()["shot"]) * 5.0
	while game.state != "tally":
		await get_tree().process_frame
	game.time_fx_add("test", 0.3, 60.0)
	var real := 0.0
	while game.state == "tally":
		await get_tree().process_frame
		real += get_process_delta_time() / 0.3
	game.time_fx_end("test")
	_check("time_scale", real > 4.8 and real < 5.6, "%.2f 秒" % real)


# 沒進站：扣分牌的數字＝算式條少掉的量，並從舊值往下掉；已進站的倍率不影響這個數字
func _test_miss() -> void:
	_setup(7, 0.85)
	for i in game.board.slot_muls.size():
		game.board.slot_muls[i] = 5.0
	var a := _ball(200, G.LAND_Y + 4.0, 200.0, 2)
	bm._settle(a, bm.SETTLE_LANDED)
	var c := _ball(500, 300, 60.0)
	c.freeze = true
	for why in [bm.SETTLE_STUCK, "出界", bm.SETTLE_SEALED]:
		var b := _ball(400, 400, 333.0, 4)
		b.freeze = true
		await _frames(120)
		var old := _bar()
		bm._settle(b, String(why))
		var m: Dictionary = game.miss_fx.back()
		var top: float = _bar() + game._miss_left()
		await _frames(8)
		var mid: float = _bar() + game._miss_left()
		await _frames(60)
		_check("miss_" + String(m["why"]), absf(float(m["n"]) - (old - _bar())) <= 1.0 and int(m["n"]) > 0
			and absf(top - old) <= 1.0 and mid < old and mid > _bar() and game._miss_left() == 0.0,
			"-%d：%.0f → %.0f → %.0f" % [int(m["n"]), top, mid, _bar()])
	await _frames(120)
	game.on_ball_missed(Vector2(-300, 3000), "出界", 0.2, 0.3)
	_check("miss_zero", int(game.miss_fx.back()["n"]) == 0 and game._miss_left() == 0.0, "")
	game.start_run("nail")
	_check("miss_reset", game.miss_fx.is_empty(), "")
