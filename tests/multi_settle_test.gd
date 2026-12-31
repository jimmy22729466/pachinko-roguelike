extends Node

# 一投結算流程回歸測試：進站只收資料 → 全部離場 → 等 TALLY_WAIT → 演出 → 只入帳一次
#   godot --headless --fixed-fps 120 --path . "res://tests/multi_settle_test.tscn"
# 小豬走真正的物理掉進終點站；「沒進站」直接呼叫 _settle（怎麼判定由 stuck_test 顧）。

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")

var game: Node2D = null
var bm = null
var fails := 0


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(3)
	bm = game.balls

	await _test_single()
	await _test_two_near()
	await _test_two_far()
	await _test_stuck_and_land()
	await _test_all_miss()
	await _test_life_ring()
	await _test_star()
	await _test_breakdown()
	await _test_skip()
	await _test_restart()
	await _test_mode()

	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------------
func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _near(a: float, b: float) -> bool:
	return absf(a - b) <= maxf(0.001, absf(b) * 1e-9)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# 乾淨盤面、不會過關，直接進飛行
func _setup(combo: int, tax := 1.0) -> void:
	game.start_run("nail")
	game.board.reset()
	game.coins.clear()
	game.intro_t = 0.0
	_begin(combo, tax)


func _begin(combo: int, tax := 1.0) -> void:
	game.target = 1.0e12
	game.score_tax = tax
	bm.shot_born = 0
	game.last_miss = {}
	game.score.begin_shot()
	game.score.add_combo(combo)
	game.state = "flying"
	game.state_t = 0.0


func _ball(x: float, y: float, raw: float, hits := 0, splits := 0, btype := "basic") -> RigidBody2D:
	var b: RigidBody2D = bm.spawn(Vector2(x, y), Vector2(0, 100), Color.WHITE, splits, {}, btype)
	b.set_meta("raw", raw)
	b.set_meta("hits", hits)
	return b


# 跑到回擺盤為止，記下過程
#   early 還有小豬在場卻離開 flying 的幀數｜wait 全部離場到開播的秒數｜tally 有沒有開播｜shot 開播時的 tally_shot
func _run() -> Dictionary:
	var r := {"early": 0, "wait": -1.0, "tally": false, "shot": {}, "timeout": true, "pool": 0.0, "live": 0.0}
	var gone := 0.0
	for i in 6000:
		var dt := get_process_delta_time()
		if bm.alive_count() > 0:
			if game.state != "flying":
				r["early"] += 1
			gone = 0.0
		elif game.state == "settle":
			gone += dt
			r["pool"] = game.score.hype_pool
			r["live"] = game._live_shot()
		if game.state == "tally" and not bool(r["tally"]):
			r["tally"] = true
			r["wait"] = gone
			r["shot"] = game.tally_shot.duplicate()
		if game.state == "build":
			r["timeout"] = false
			break
		await get_tree().process_frame
	return r


func _product(q: Dictionary) -> float:
	return (float(q["raw"]) + float(q["base"]) + float(q["extra"])) * float(q["ball_mult"]) * float(q["pmul"]) \
		* float(q["settle_mul"]) * float(q["split_mul"]) * float(q["carry_mul"])


# 每一筆拆解乘回 total、總和經接力與管理費等於入帳、只入帳一次、池子不殘留
func _check_books(name: String, r: Dictionary, n_balls: int, idx := 1) -> void:
	var s: Dictionary = r["shot"]
	var list: Array = s.get("balls", [])
	var ok := list.size() == n_balls
	var sum := 0.0
	for q in list:
		sum += float(q["total"])
		var adds := float(q["other"])
		for e in q["tally"]:
			adds += float(e["add"])
		ok = ok and _near(_product(q), float(q["total"])) and _near(adds, float(q["raw"]))
	_check(name + "_breakdown", ok, "n=%d" % list.size())
	var gross := roundf(float(s.get("relay", 0)) * sum)
	var tax := float(s.get("score_tax", 1.0))
	var want := roundf(gross * tax) if tax < 0.999 else gross
	_check(name + "_books", bool(r["tally"]) and not bool(r["timeout"]) and want > 0.0 and _near(sum, float(r["pool"]))
		and want == float(s["shot"]) and want == float(r["live"]) and game.ball_scores.size() == idx
		and float(game.ball_scores[idx - 1]) == want, "sum=%.2f want=%.0f scores=%s" % [sum, want, str(game.ball_scores)])
	_check(name + "_flow", int(r["early"]) == 0 and absf(float(r["wait"]) - game.TALLY_WAIT) < 0.05 and game.ball_index == idx
		and game.score.hype_pool == 0.0 and game.score.combo == 0 and game.tally_queue.is_empty() and not game.tally_on,
		"early=%d wait=%.3f idx=%d pool=%.1f" % [int(r["early"]), float(r["wait"]), game.ball_index, game.score.hype_pool])


# ---------------------------------------------------------------------
func _test_single() -> void:
	_setup(10)
	_ball(300, 1000, 200.0, 5)
	_check_books("single", await _run(), 1)


func _test_two_near() -> void:
	_setup(10)
	_ball(200, 1000, 200.0, 5)
	_ball(500, 1000, 100.0)
	_check_books("near", await _run(), 2)


# 第二隻在第一隻進站很久以後才落地（以前會漏到下一投），中間一直是 flying、資料先收著
func _test_two_far() -> void:
	_setup(10, 0.85)
	_ball(200, 1000, 200.0, 5)
	var b := _ball(500, 300, 100.0)
	b.freeze = true
	await _frames(480)
	_check("far_hold", game.state == "flying" and game.tally_queue.size() == 1 and game.ball_scores.is_empty()
		and game.score.hype_pool > 0.0, "state=%s queue=%d" % [game.state, game.tally_queue.size()])
	game.score.add_combo(5)   # 後來的接力，先進站的也吃得到
	b.freeze = false
	var r := await _run()
	_check_books("far", r, 2)
	_check("far_relay", int(r["shot"].get("relay", 0)) == 15, "relay=%s" % str(r["shot"].get("relay", 0)))
	# 下一投不混進上一投的聲勢
	_begin(1)
	_ball(300, 1000, 0.0)
	_check_books("far_next", await _run(), 1, 2)


func _test_stuck_and_land() -> void:
	for why in [bm.SETTLE_STUCK, "出界", bm.SETTLE_LANDED]:
		var name: String = {"停止": "stuck", "出界": "out", "洞口": "sealed"}[String(why)]
		_setup(7, 0.85)
		_ball(200, 1000, 200.0, 5)
		var c := _ball(500, 300, 60.0)       # 還在飛：不受影響
		c.freeze = true
		await _frames(120)
		var b := _ball(400, 400, 333.0, 4)
		b.freeze = true
		var pool: float = game.score.hype_pool
		var hype: float = bm.live_hype()
		var live: float = game._live_shot()
		var est: float = bm.ball_value(b)
		if name == "sealed":
			b.position = Vector2(400, G.LAND_Y)
			game.board.slot_seals[game.board.slot_index(400.0)] = true
		bm._settle(b, String(why))
		var m: Dictionary = game.last_miss
		_check(name + "_lost", pool > 0.0 and game.score.hype_pool == pool and game.level_score == 0.0
			and float(m["hype"]) == est and _near(hype - bm.live_hype(), est)
			and float(m["shot"]) == live - game._live_shot() and float(m["shot"]) > 0.0,
			"hype=%.2f shot=%.0f live=%.0f->%.0f" % [m["hype"], m["shot"], live, game._live_shot()])
		c.freeze = false
		_check_books(name, await _run(), 2)
		game.board.slot_seals.clear()


func _test_all_miss() -> void:
	_setup(10)
	var b := _ball(300, 400, 200.0)
	var c := _ball(400, 400, 100.0)
	bm._settle(b, bm.SETTLE_STUCK)
	bm._settle(c, "出界")
	_check("miss_to_zero", game._live_shot() == 0.0 and float(game.last_miss["shot"]) == roundf(10.0 * 170.0), str(game.last_miss))
	var r := await _run()
	_check("all_miss", not bool(r["tally"]) and not bool(r["timeout"]) and game.ball_scores == [0.0]
		and game.ball_index == 1, "scores=%s state=%s" % [str(game.ball_scores), game.state])


func _test_life_ring() -> void:
	_setup(6)
	game.relics.append("life_ring")
	game.relic_used.clear()
	var miss0: int = game.miss_total
	_ball(200, 1000, 50.0)
	var b := _ball(400, 400, 100.0, 3)
	bm._settle(b, "出界")
	_check("ring_no_miss", game.last_miss.is_empty() and game.miss_total == miss0, "")
	var r := await _run()
	_check_books("ring", r, 2)
	var saved := 0
	for q in r["shot"].get("balls", []):
		if bool(q["saved"]):
			saved += 1
	_check("ring_saved", saved == 1, "saved=%d" % saved)


# 海星援軍：進站的當下才生出來，也要等牠離場
func _test_star() -> void:
	_setup(4)
	var f: Vector2i = game.board.foot("starfish", 0)
	var si: int = game.board.place("starfish", 6, G.ROWS - f.y, 0)
	_ball(game.board.raw_center_of(game.board.parts[si]).x, 1000, 50.0)
	var r := await _run()
	var n: int = (r["shot"].get("balls", []) as Array).size()
	_check("star_kids", n >= 2, "n=%d" % n)
	_check_books("star", r, n)


# 倍率、球種、分身、搬運、道具加成、碰撞記帳 40 筆上限、設施扣分都要拆得回來
func _test_breakdown() -> void:
	_setup(9, 0.85)
	var ids: Array = [game.board.place("hedgehog", 4, 18, 0), game.board.place("hedgehog", 20, 18, 0)]
	game.score.relay_mul = 1.5
	game.score.ball_mult = 1.7
	var a := _ball(200, 1000, 0.0, 45, 1, "coin")
	a.set_meta("move_n", 2)
	for i in 45:
		var gain := 10.0 + float(i)
		a.set_meta("raw", float(a.get_meta("raw")) + gain)
		bm._tally_note(a, int(ids[i % 2]), game.board.parts[int(ids[i % 2])], gain)
	var c := _ball(500, 1000, 80.0, 2)
	bm._tally_note(c, int(ids[0]), game.board.parts[int(ids[0])], 200.0)   # 撞到 200，之後被設施扣掉 120
	var r := await _run()
	_check_books("mix", r, 2)
	var got := {}
	for q in r["shot"].get("balls", []):
		got[int(q["hits"])] = q
	var qa: Dictionary = got.get(45, {})
	var qc: Dictionary = got.get(2, {})
	# 滿 40 筆之後，跟最後一筆同一隻又在 90ms 內的（第 42、44 下）仍併進最後一筆，剩下 50+52+54 進 other
	_check("mix_other", (qa.get("tally", []) as Array).size() == 40 and _near(float(qa.get("other", 0.0)), 156.0)
		and _near(float(qc.get("other", 0.0)), -120.0), "a=%s c=%s" % [str(qa.get("other")), str(qc.get("other"))])
	_check("mix_factors", _near(float(qa.get("ball_mult", 0)), 1.7) and _near(float(qa.get("settle_mul", 0)), 2.0)
		and _near(float(qa.get("split_mul", 0)), 0.45) and _near(float(qa.get("carry_mul", 0)), 1.44), "")


# 一直快轉也只入帳一次
func _test_skip() -> void:
	_setup(5)
	_ball(200, 1000, 100.0)
	_ball(500, 1000, 100.0)
	var want := -1.0
	var guard := 0
	while game.state != "build" and guard < 3000:
		if game.state == "tally":
			want = float(game.tally_shot["shot"])
			game.tally_skip = true
		await get_tree().process_frame
		guard += 1
	await _frames(300)
	_check("skip_once", game.ball_scores == [want] and game.ball_index == 1 and game.level_score == want, str(game.ball_scores))


# 演出播到一半開新局：舊協程不能在新局入帳，也不能留下暗場；新局的第一投照常播
func _test_restart() -> void:
	for cut in [2, 40, 70, 100, 130]:
		_setup(5)
		var pi: int = game.board.place("hedgehog", 4, 18, 0)
		for x in [200, 500]:
			var b := _ball(x, 1000, 100.0)
			bm._tally_note(b, pi, game.board.parts[pi], 100.0)
		while game.state != "tally":
			await get_tree().process_frame
		await _frames(cut)
		var mid: String = game.state
		game.start_run("nail")
		await _frames(1)
		var clean: bool = game.tally_intro == 0.0 and not game.tally_on
		_begin(3)
		game.board.reset()
		_ball(300, 1000, 40.0)
		var r := await _run()
		_check("restart_%d" % cut, mid == "tally" and clean, "mid=%s intro=%.2f" % [mid, game.tally_intro])
		_check_books("restart_%d" % cut, r, 1)
	# 不開新投，放著等也不會入帳
	_setup(5)
	_ball(200, 1000, 100.0)
	while game.state != "tally":
		await get_tree().process_frame
	await _frames(30)
	game.start_run("nail")
	await _frames(600)
	_check("restart_idle", game.state == "build" and game.ball_index == 0 and game.level_score == 0.0
		and game.ball_scores.is_empty() and game.tally_intro == 0.0 and game.tally_dim == 0.0,
		"state=%s idx=%d dim=%.2f" % [game.state, game.ball_index, game.tally_dim])


# 演出中切測試關：不入帳；測試關自己的投不播演出
func _test_mode() -> void:
	_setup(5)
	_ball(200, 1000, 100.0)
	while game.state != "tally":
		await get_tree().process_frame
	await _frames(30)
	game._toggle_test()
	await _frames(400)
	_check("toggle_clean", game.state == "build" and game.ball_scores.is_empty() and game.level_score == 0.0, str(game.ball_scores))
	game.board.reset()
	_begin(5)
	_ball(200, 1000, 100.0)
	var r := await _run()
	_check("test_mode_no_tally", not bool(r["tally"]) and game.ball_scores.size() == 1 and float(game.ball_scores[0]) > 0.0,
		str(game.ball_scores))
	game._toggle_test()
