extends Node2D

# 啾啾眼截圖（要開視窗）：godot --path . "res://tests/ow_shot.tscn"
#   ow_board_1／2   全部動物在盤面上的樣子：左＝平常、右＝> <（2 倍解析度）
#   ow_hand         全部動物的肖像（手上抓著時畫的那一套）：左＝平常、右＝> <
#   ow_sprite       大象、麻雀放大：每張圖平常／> <／壓扁＋旋轉
#   ow_rot          斜擺與轉過頭的動物
#   ow_live         真的操作：拖手牌、拖盤面大象、撞到刺蝟、撞到麻雀（停頓當下與 0.3 秒後）

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const ART = preload("res://scripts/v4/animal_art.gd")
const ZART = preload("res://scripts/v4/zoo_art.gd")

var vp: SubViewport
var game: Node2D


class Sheet extends Node2D:
	var painter: Callable
	func _draw() -> void:
		painter.call(self)


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1440, 2860)
	vp.size_2d_override = Vector2i(720, 1430)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	game.intro_t = 0.0
	await _frames(60)
	var ids: Array = DB.card_ids()
	await _board_sheet(ids.slice(0, 20), 0, "ow_board_1")
	await _board_sheet(ids.slice(20), 0, "ow_board_2")
	await _board_sheet(["elephant", "sparrow", "giraffe", "snake", "penguin", "sardine", "rhino", "croc", "turtle"], 125, "ow_rot")
	await _live()
	await _paint("ow_hand", Vector2i(1500, 1500), _paint_hand)
	await _paint("ow_sprite", Vector2i(1500, 1700), _paint_sprite)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _grab(v: SubViewport = null) -> Image:
	await RenderingServer.frame_post_draw
	var img := (v if v != null else vp).get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _clean() -> void:
	game.balls.clear_all()
	game.board.reset()
	game.coins.clear()
	game.fx.clear()
	game.floaters.clear()
	game.sfx_words.clear()
	game.ban_rects.clear()
	game.state = "build"
	game._reset_time()


func _put(id: String, rot: int) -> int:
	var fp: Vector2i = game.board.foot(id, rot)
	if String(DB.def(id)["shape"]) == "zone":
		return game.board.place(id, 12, G.ROWS - fp.y, rot)
	for off in 41:
		for cy in [20 - off, 20 + off]:
			if cy >= 0 and game.board.can_place(id, 12, cy, fp.x, fp.y, -1, rot):
				return game.board.place(id, 12, cy, rot)
	return -1


func _crop(img: Image, c: Vector2, size: Vector2i) -> Image:
	var at := Vector2i(game.get_canvas_transform() * c * 2.0) - size / 2
	return img.get_region(Rect2i(at.clamp(Vector2i.ZERO, img.get_size() - size), size))


func _board_sheet(ids: Array, rot: int, file: String) -> void:
	var cell := Vector2i(300, 220)
	var sheet := Image.create(cell.x * 6, cell.y * ceili(ids.size() / 3.0), false, Image.FORMAT_RGBA8)
	for n in ids.size():
		_clean()
		var i := _put(String(ids[n]), rot)
		if i < 0:
			print("放不下 ", ids[n])
			continue
		var p: Dictionary = game.board.parts[i]
		await _frames(3)
		for k in 2:
			p["ow_end"] = 1e9 if k == 1 else 0.0
			await _frames(2)
			var im := _crop(await _grab(), game.board.center_of(p) + Vector2(0, 10 if game.board.center_of(p).y > G.FIELD_BOTTOM - 45 else 0), cell)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * (n % 3 * 2 + k), cell.y * (n / 3)))
	sheet.save_png("res://shots/%s.png" % file)
	print("saved ", file)


func _paint(file: String, size: Vector2i, f: Callable) -> void:
	var v := SubViewport.new()
	v.size = size
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(v)
	var s := Sheet.new()
	s.painter = f
	v.add_child(s)
	await _frames(3)
	(await _grab(v)).save_png("res://shots/%s.png" % file)
	print("saved ", file)


func _paint_hand(ci: Node2D) -> void:
	ci.draw_rect(Rect2(0, 0, 1500, 1500), Color("#b9b6cf"))
	var ids: Array = DB.card_ids()
	for n in ids.size():
		var d: Dictionary = DB.def(String(ids[n]))
		var k := minf(1.5, 125.0 / maxf(ZART.zoo_size(d).x, ZART.zoo_size(d).y))
		for j in 2:
			ci.draw_set_transform(Vector2(75 + 150 * (n % 5 * 2 + j), 92 + 185 * (n / 5)), 0.0, Vector2(k, k))
			ZART.draw_portrait(ci, d, 0.0, j == 1)
	ci.draw_set_transform(Vector2.ZERO)


func _paint_sprite(ci: Node2D) -> void:
	ci.draw_rect(Rect2(0, 0, 1500, 1700), Color("#7a6fa0"))
	var row := 0
	for q in [["elephant", "idle"], ["elephant", "fire"], ["sparrow", "idle"], ["sparrow", "open"], ["sparrow", "hit"]]:
		var eyes: Dictionary = DB.def(q[0])["sprite_eyes"]
		var y := 170.0 + 340.0 * float(row)
		ci.draw_set_transform(Vector2(200, y))
		ART.sprite(ci, q[0], q[1], 330.0)
		ci.draw_set_transform(Vector2(570, y))
		ART.sprite(ci, q[0], q[1], 330.0, 1.0, Vector2.ONE, Color.WHITE, eyes)
		ci.draw_set_transform(Vector2(940, y), deg_to_rad(125.0))
		ART.sprite(ci, q[0], q[1], 330.0, 1.0, Vector2(1.24, 0.84), Color.WHITE, eyes)
		ci.draw_set_transform(Vector2(1210, y), 0.0, Vector2(-1, 1))
		ART.sprite(ci, q[0], q[1], 137.0, 1.0, Vector2.ONE, Color.WHITE, eyes)
		ci.draw_set_transform(Vector2(1370, y))
		ART.sprite(ci, q[0], q[1], 67.0, 1.0, Vector2.ONE, Color.WHITE, eyes)
		row += 1
	ci.draw_set_transform(Vector2.ZERO)


func _hand_card(id: String) -> Dictionary:
	var c: Dictionary = (game.hand[0] as Dictionary).duplicate(true)
	c["id"] = id
	c["placed"] = false
	c["rot"] = 0
	return c


# 四格：拖手牌的狐狸到盤面、拖盤面大象、刺蝟與麻雀各兩格：停頓當下、撞後 0.3 秒
func _live() -> void:
	var cell := Vector2i(640, 560)
	var sheet := Image.create(cell.x * 2, cell.y * 3, false, Image.FORMAT_RGBA8)
	_clean()
	game.place_left = 99
	game.hand[0] = _hand_card("monkey")
	_put("hedgehog", 0)
	await _frames(3)
	var from: Vector2 = game._hand_rect(0).get_center()
	game._on_press(from)
	for k in 40:
		game._pointer_move(from.lerp(Vector2(330, 640), float(k + 1) / 40.0))
		await _frames(1)
	await _frames(30)
	var ims: Array = [_crop(await _grab(), Vector2(330, 640), cell)]
	game._hold_cancel()
	await _frames(60)
	_clean()
	var e: int = game.board.place("elephant", 10, 24, 0)
	await _frames(3)
	var c: Vector2 = game.board.center_of(game.board.parts[e])
	game._on_press(c)
	for k in 30:
		game._pointer_move(c + Vector2(60, -40) * float(k + 1) / 30.0)
		await _frames(1)
	await _frames(20)
	ims.append(_crop(await _grab(), c + Vector2(60, -40), cell))
	game._move_hold_cancel()
	for id in ["hedgehog", "sparrow"]:
		_clean()
		var p: Dictionary = game.board.parts[game.board.place(id, 12, 13 if id == "sparrow" else 24, 0)]
		await _frames(2)
		var pc: Vector2 = game.board.raw_center_of(p)
		game.score.begin_shot()
		var b: RigidBody2D = game._spawn_shot(pc + Vector2(-90, -110), Vector2(900, 1100))
		b.gravity_scale = 0.0
		b.set_meta("raw", 301.0)
		while not p.has("sq"):
			await _frames(1)
		var t0: float = game.fx_clock
		for at in [0.06, 0.30]:
			while game.fx_clock - t0 < at:
				await _frames(1)
			ims.append(_crop(await _grab(), pc, cell))
	for k in 6:
		sheet.blit_rect(ims[k], Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * (k % 2), cell.y * (k / 2)))
	sheet.save_png("res://shots/ow_live.png")
	print("saved ow_live")
	_clean()
