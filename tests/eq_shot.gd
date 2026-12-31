extends Node2D

# 算式條截圖（接力 × 聲勢 ＝ 碰撞總分）：一般飛行、還沒接到、援軍多隻、魔王關管理費、大數字、結算、收起後
#   godot --path <proj> res://tests/eq_shot.tscn -- [out=資料夾]

const RDB = preload("res://scripts/v4/relic_db.gd")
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
	for i in 6:
		await get_tree().process_frame
	game.start_run("nail")
	game.set_process(false)
	game.balls.set_physics_process(false)
	# 小豬還在發射軌道上：接力 0
	_scene(1, 0, 0, 0.0, [Vector2(675, 900)], 0.0, 0)
	await _save("eq_rail")
	_scene(1, 0, 7, 0.0, [Vector2(300, 420)], 133.0, 2400)
	await _save("eq_fly")
	# 飄字：進站、黏鼠板、聲勢倍率
	_scene(8, 0, 6, 0.0, [Vector2(300, 700)], 133.0, 2400)
	game.on_ball_landed(Vector2(200, 1040), 345.0, {}, 1.5)
	game.on_ball_landed(Vector2(470, 1040), 1345.0, {"id": "whale"}, 2.5)
	game.on_hazard_effect(game.balls.balls[0], {}, game.DB.def("glue"), {"combo": 6, "before": 12, "after": 6})
	game.on_ball_mult(game.balls.balls[0], 1.15)
	await _save("eq_floats")
	_scene(4, 2, 45, 1234.6, [Vector2(330, 600), Vector2(200, 380), Vector2(480, 720), Vector2(250, 860), Vector2(420, 940)], 611.0, 5200)
	await _save("eq_multi")
	_scene(9, 6, 24, 812.3, [Vector2(300, 1000), Vector2(500, 900)], 388.0, 4300)
	await _save("eq_boss_tax")
	_scene(4, 2, 128, 1234.6, [Vector2(330, 600), Vector2(200, 380)], 611.0, 5200)
	await _save("eq_relay3")
	_scene(9, 6, 158, 41234.6, [Vector2(520, 110), Vector2(300, 400)], 9611.0, 1234567)
	await _save("eq_big")
	# 結算：跑分中、蓋章、收起
	_scene(9, 6, 24, 2812.35, [], 0.0, 4300, "settle")
	game.state_t = 0.30
	await _save("eq_settle_run")
	game.state_t = 0.75
	await _save("eq_settle_done")
	_scene(9, 6, 9, 0.0, [], 0.0, 4300, "settle")
	game.state_t = 0.9
	await _save("eq_settle_miss")
	_scene(9, 6, 32, 9123.4, [], 0.0, 0, "settle")
	game.target = 9876543.0
	game._after_shot()
	await _save("eq_after")
	game.level_scores = [123456.0, 223456.0, 323456.0, 423456.0, 523456.0, 623456.0, 723456.0, 823456.0, 1923456.0]
	game.ball_scores = [123456.0, 99999.0, 543210.0, 123456.0, 654321.0]
	game.state = "over"
	await _save("eq_over_big")
	game.state = "levelclear"
	await _save("eq_clear_big")
	get_tree().quit()


func _scene(lv: int, nr: int, combo: int, banked: float, at: Array, raw: float, cum: int, st: String = "flying") -> void:
	game.balls.clear_all()
	game.relics = RDB.RELICS.keys().slice(0, nr)
	game.relic_slots = maxi(game.relic_slots, nr)
	game._sync_relics()
	game.level = lv
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.relic_fx.clear()
	game.floaters.clear()
	game.level_score = float(cum)
	game.score.combo = combo
	game.score.hype_pool = banked
	for i in at.size():
		var b: RigidBody2D = game.balls.spawn(at[i], Vector2.ZERO)
		b.freeze = true
		b.set_meta("raw", raw)
		b.set_meta("hits", 5 if raw > 0.0 else 0)
		b.set_meta("splits", mini(i, 1))
	game.state = st
	game.state_t = 0.0
	game._update_cam(20.0)


func _save(name: String) -> void:
	await get_tree().create_timer(0.2).timeout
	game.queue_redraw()
	game.overlay.queue_redraw()
	game.balls.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	var e: Dictionary = game._shot_eq()
	print("saved %s  %d × %s ×%.2f = %d" % [name, e["relay"], e["hype_s"], game.score_tax, e["score"]])
