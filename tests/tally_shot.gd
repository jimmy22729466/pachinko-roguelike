extends Node2D

# 結算演出與沒進站扣分的截圖（要有顯示器）
#   godot --path . res://tests/tally_shot.tscn -- [out=資料夾]

const G = preload("res://scripts/v4/geom.gd")

var out := ProjectSettings.globalize_path("res://shots/")
var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _wait(6)
	game.sfx_on = false

	# 一般一投：鯨魚 +N、×2.5
	_setup(12, 1, 60000.0)
	var a := _ball(180, 230.0)
	var far := _ball(560, 120.0)            # 在畫面外卡住的小豬
	game.balls.balls.erase(far)
	game.balls.balls.append(far)
	a.position = Vector2(180, 420)
	far.position = Vector2(590, 1000)
	await _wait(60)
	await _save("tally_fly")
	game.balls._settle(far, game.balls.SETTLE_STUCK)
	await _wait(9)
	await _save("tally_miss_zoom")
	var pk: Dictionary = game.board.pocket_at(230.0)
	_land(a, 230.0)
	await _wait(45)
	await _save("tally_settle")
	print("pocket=", pk.get("id", ""))
	await _shoot("tally_whale", {"move": 27, "hold": 12, "add": 14, "mul": 15, "breath": 24, "total": 25})
	# ×0.5：扣分
	_setup(9, 1, 20000.0)
	game.board.slot_muls[8] = 0.5
	_land(_ball(500, 150.0), 505.0)
	await _shoot("tally_half", {"look": 12, "mul": 15, "total": 25})
	# 沒有加減分
	_setup(4, 1, 6000.0)
	game.board.slot_muls[8] = 1.0
	_land(_ball(500, 100.0), 505.0)
	await _shoot("tally_none", {"none": 20})
	# 三隻＋管理費＋魔王關
	_setup(34, 6, 90000.0)
	game.score_tax = 0.85
	for i in game.board.slot_muls.size():
		game.board.slot_muls[i] = [0.25, 1.5, 5.0, 2.0][i % 4]
	for x in [360.0, 430.0, 580.0]:
		_land(_ball(x, 300.0, "coin" if x > 400.0 else "basic"), x)
	await _shoot("tally_multi", {"move": 27, "look": 14, "mul": 15, "total": 25}, 1)
	# 突破線、大數字
	_setup(158, 6, 1234567.0)
	game.level_score = 700000.0
	for i in game.board.slot_muls.size():
		game.board.slot_muls[i] = 5.0
	_land(_ball(400, 1500.0), 430.0)
	await _shoot("tally_break", {"mul": 20, "total": 35})
	# 兩隻同時沒進站（鏡頭未放大、貼邊、一隻封條）
	_setup(20, 6, 50000.0)
	_ball(300, 200.0)
	await _wait(1)
	for x in [605.0, 600.0]:
		var b := _ball(x, 5000.0 if x > 602.0 else 0.0)
		b.position = Vector2(x, 1080.0)
		game.balls._settle(b, "出界" if x > 602.0 else game.balls.SETTLE_SEALED)
	await _wait(10)
	await _save("tally_miss_two")
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _setup(combo: int, level: int, target: float) -> void:
	game.start_run("nail")
	game.level = level
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.target = target
	if level == 1:
		game.board.place("whale", 5, 37, 0)
	game.score.begin_shot()
	game.score.add_combo(combo)
	game.relics.clear()
	game.state = "flying"
	game.state_t = 0.0


func _ball(x: float, raw: float, btype := "basic") -> RigidBody2D:
	var b: RigidBody2D = game.balls.spawn(Vector2(x, 500.0), Vector2.ZERO, Color.WHITE, 0, {}, btype)
	b.freeze = true
	b.set_meta("raw", raw)
	b.set_meta("hits", 6)
	return b


func _land(b: RigidBody2D, x: float) -> void:
	b.position = Vector2(x, G.LAND_Y + 4.0)
	b.set_meta("reentry", {"whale": 9})
	game.balls._settle(b, game.balls.SETTLE_LANDED)


# 播完一整套，走到指定步驟的第幾幀就存一張。nth：同一種步驟取第幾個（從 0 起）
func _shoot(name: String, at: Dictionary, nth := 0) -> void:
	var seen := {}
	var cur: Dictionary = {}
	var f := 0
	while game.state in ["flying", "settle", "tally"]:
		await get_tree().process_frame
		if game.state != "tally":
			continue
		if not is_same(cur, game.tally_step):
			cur = game.tally_step
			f = 0
			var k := String(cur["k"])
			seen[k] = int(seen.get(k, -1)) + 1
		f += 1
		var kk := String(cur["k"])
		if at.has(kk) and f == int(at[kk]) and int(seen[kk]) == (nth if kk in ["look", "mul"] else 0):
			await _save("%s_%s" % [name, kk])


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	print("saved ", name)
