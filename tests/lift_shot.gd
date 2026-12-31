extends Node2D

# 動物拿起來之後，原地不能再留一隻：驗收截圖（每張都用真正的按下／移動／放開流程）
#   godot --path . "res://tests/lift_shot.tscn"
#   lift_hand         手牌拿起犰狳、拖到陸區：手牌台那一格空掉
#   lift_hand_bad     手牌拿起犰狳、拖到海區（放不下）：手牌台那一格仍然空著
#   lift_hand_quiet   手牌按著、還沒拖動：看得到原地那一隻（黃圈）
#   pull_seq          手牌拖上盤面的連續數格（左→右）；pull_back 是放不下放開後滑回手牌台
#   lift_hand_cancel  放不下放開：犰狳回到手牌台
#   lift_board        盤面犰狳拿起搬動：原位空掉
#   lift_board_quiet  盤面犰狳拖到手牌台上：跟著手指，沒有紅框警告（放開＝滑回原位）
#   lift_board_cancel 抓著按 Esc：回到原位
#   lift_zone         拿起終點站動物：原本的洞口空掉
#   lift_zone_drop    終點站動物放到新位置：小木條讓開新位置、補回舊位置
#   lift_field        拿起穿過型動物：預覽看得到動物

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
	await _frames(6)
	game.start_run("nail")
	game.intro_t = 0.0
	await _frames(10)
	game.deck.discard_pile = []
	game.deck.draw_pile = ["elephant", "crab", "lion", "armadillo", "sparrow"]
	game.hand.clear()
	game._refill_hand()
	game.place_left = 99
	await _frames(10)

	var hi := -1
	for i in game.hand.size():
		if String(game.hand[i]["id"]) == "armadillo":
			hi = i
	var from := Vector2(game._hand_at_x(hi), game.HAND_Y + 27.0)
	game._on_press(from)
	await _save("lift_hand_quiet")
	game._pointer_move(Vector2(420, 700))
	await _save("lift_hand")
	game._pointer_move(Vector2(420, 960))
	await _save("lift_hand_bad")
	await _seq("pull_back", Vector2.INF, Vector2(420, 960), 8, 3)
	await _save("lift_hand_cancel")
	for i in game.hand.size():
		if String(game.hand[i]["id"]) == "crab":
			from = Vector2(game._hand_at_x(i), game.HAND_Y + 27.0)
	game._on_press(from + Vector2(12, 6))
	await _seq("pull_seq", from + Vector2(12, 6), Vector2(400, 1000), 8, 3)
	game._pointer_move(from)
	game._on_release(from)
	await _frames(40)

	var pi := _put("armadillo", Vector2(200, 700))
	var home: Vector2 = game.board.center_of(game.board.parts[pi])
	game._on_press(home)
	game._pointer_move(Vector2(440, 720))
	await _save("lift_board")
	game._pointer_move(Vector2(440, 1180))
	await _save("lift_board_quiet")
	game._on_release(Vector2(440, 1180))
	game._on_press(home)
	game._on_release(home)
	game._pointer_move(Vector2(440, 720))
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	game._unhandled_input(key)
	await _save("lift_board_cancel")

	var zi := _put("clam", Vector2(150, 1070))
	home = game.board.raw_rect_of(game.board.parts[zi]).get_center()
	game._on_press(home)
	game._pointer_move(Vector2(440, 1060))
	await _save("lift_zone")
	game._on_release(Vector2(440, 1060))
	await _save("lift_zone_drop")

	var fi := _put("penguin", Vector2(200, 960))
	home = game.board.center_of(game.board.parts[fi])
	game._on_press(home)
	game._pointer_move(Vector2(460, 980))
	await _save("lift_field")

	print("SHOT DONE")
	get_tree().quit()


# 連續數格拼成一張：from 有值＝從 from 拖到 to；INF＝在 to 放開，看牠自己回去
func _seq(name: String, from: Vector2, to: Vector2, n: int, every: int) -> void:
	var crop := Rect2i(180 if from == Vector2.INF else 350, 900, 300, 330)
	var sheet := Image.create(crop.size.x * 4, crop.size.y * ceili(n / 4.0), false, Image.FORMAT_RGBA8)
	if from == Vector2.INF:
		game._on_release(to)
	for k in n:
		for j in every:
			if from != Vector2.INF:
				game._pointer_move(from.lerp(to, float(k * every + j) / float(n * every - 1)))
			await get_tree().process_frame
		game.message_t = 0.0
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, crop, Vector2i(k % 4 * crop.size.x, k / 4 * crop.size.y))
	sheet.save_png(out + name + ".png")
	print("saved " + name)


func _put(id: String, pos: Vector2) -> int:
	var sp: Dictionary = game.board.solve_free(id, 0, pos, -1, [])
	var i: int = game.board.place_free(id, sp["pos"], 0, -1)
	if i < 0:
		print("SHOT PUT FAIL ", id)
	return i


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.message_t = 0.0
	await _frames(12)
	game.queue_redraw()
	game.overlay.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	print("saved " + name)
