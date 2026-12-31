extends Node2D

# 打擊回饋截圖（要開視窗）：godot --path . "res://tests/impact_shot.tscn"
#   feel_levels     第 0～4 級並列：上排＝壓到最扁的瞬間、下排＝彈開（同一個撞法）
#   feel_stop4      第 4 級停頓當下：飛行鏡頭、模糊、衝擊線、算式條
#   feel_stop3      第 3 級停頓當下：不模糊
#   feel_fade / feel_open4   彈開途中與清乾淨之後
#   feel_panel / feel_panel_seed / feel_info   測試關衝勁頁、固定種子提示、飛行中的疊加資訊

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const M = preload("res://scripts/v4/momentum.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	game.intro_t = 0.0
	await _frames(60)
	await _levels()
	await _level_shot(4, "feel_stop4", true)
	await _level_shot(3, "feel_stop3", false)
	await _panel()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _save(name: String) -> void:
	(await _grab()).save_png("res://shots/%s.png" % name)
	print("saved ", name)


const TARGETS := ["elephant", "hedgehog", "turtle", "sparrow"]


# 盤面擺四隻：貼圖（大象、麻雀）與程序繪製（刺蝟、烏龜），小豬從左上斜撞大象
func _setup(raw: float) -> Array:
	game.balls.clear_all()
	game.board.reset()
	game.coins.clear()
	game.fx.clear()
	game.floaters.clear()
	game.sfx_words.clear()
	game.score.begin_shot()
	game.state = "build"
	game._reset_time()
	var idx: Array = []
	idx.append(game.board.place("elephant", 6, 20, 0))
	idx.append(game.board.place("hedgehog", 16, 20, 0))
	idx.append(game.board.place("turtle", 18, 27, 30))
	idx.append(game.board.place("sparrow", 17, 13, 0))
	await _frames(2)
	return idx


func _shoot(p: Dictionary, raw: float, from: Vector2) -> RigidBody2D:
	var c: Vector2 = game.board.raw_center_of(p)
	var b: RigidBody2D = game._spawn_shot(c + from, -from.normalized() * 1100.0)
	b.gravity_scale = 0.0
	b.set_meta("raw", raw)
	return b


# 每一級對四隻各撞一次，裁下來拼成一張
func _levels() -> void:
	var cell := Vector2i(190, 190)
	var sheet := Image.create(cell.x * 5, cell.y * 8, false, Image.FORMAT_RGBA8)
	for lv in 5:
		for ti in 4:
			var idx: Array = await _setup(0.0)
			var p: Dictionary = game.board.parts[idx[ti]]
			_shoot(p, [0.0, 21.0, 51.0, 126.0, 301.0][lv], Vector2(-90, -110))
			var guard := 0
			while not p.has("sq") and guard < 300:
				guard += 1
				await get_tree().process_frame
			var c: Vector2 = game.board.raw_center_of(p)
			await _frames(1)
			for k in 2:
				if k == 1:
					var t0: float = game.fx_clock
					while game.fx_clock - float(p.get("sq", {"t0": t0})["t0"]) < float(M.STOP_SEC[lv]) + 0.05:
						await get_tree().process_frame
				var at: Vector2 = game.get_canvas_transform() * (c + Vector2(-18, -18))
				var img: Image = await _grab()
				sheet.blit_rect(img, Rect2i(Vector2i(at) - cell / 2, cell), Vector2i(cell.x * lv, cell.y * (ti * 2 + k)))
	sheet.save_png("res://shots/feel_levels.png")
	print("saved feel_levels")


# 照正式流程飛一段再撞，鏡頭是真的放大狀態
func _level_shot(lv: int, name: String, after: bool) -> void:
	await _setup(0.0)
	for q in [["hedgehog", 3, 16], ["hedgehog", 22, 26], ["armadillo", 19, 29], ["snail", 3, 30], ["frog", 22, 18]]:
		game.board.place(String(q[0]), int(q[1]), int(q[2]), 0)
	for i in 14:
		game.board.place_seed("stone", 1 + (i * 5) % 26, 17 + (i * 7) % 16)
	await _frames(2)
	var p: Dictionary = game.board.parts[0]
	var b := _shoot(p, [0.0, 21.0, 51.0, 126.0, 301.0][lv], Vector2(-60, -380))
	game.score.combo = 32
	b.linear_velocity *= 0.55
	for k in 300:
		await get_tree().process_frame
		if p.has("sq"):
			break
	await _frames(3)
	var shot: Image = await _grab()
	if after:
		while game.time_fx.has("stop"):
			await get_tree().process_frame
		var fade: Image = await _grab()
		while game.impact_fx.visible:
			await get_tree().process_frame
		await _save("feel_open4")
		fade.save_png("res://shots/feel_fade.png")
	shot.save_png("res://shots/%s.png" % name)


func _panel() -> void:
	game._toggle_test()
	game.intro_t = 0.0
	await _frames(60)
	var t: Node2D = game.tools
	t.act("open")
	t.act("page:feel")
	t.act("mul:-")
	t.act("tune:height4:+")
	await _frames(100)
	await _save("feel_panel")
	t.act("seed")
	await _frames(3)
	await _save("feel_panel_seed")
	t.act("seed")
	t.act("feel0")
	t.act("open")
	t.act("data")
	t.act("level:4")
	t.act("rate:1.40")
	t.set_pegs(false)
	var i: int = game.board.place("elephant", 8, 22, 0)
	t.drop(game.board.raw_center_of(game.board.parts[i]) + Vector2(-20, -330), Vector2(0, 500))
	for k in 300:
		await get_tree().process_frame
		if game.board.parts[i].has("sq"):
			break
	await _frames(16)
	await _save("feel_info")
	game._toggle_test()
