extends Node2D

# 掙扎截圖（要開視窗）：godot --path . "res://tests/struggle_shot.tscn"
#   struggle_poses  每列一隻，真的拖在盤面上：剛抓起來後每 0.12 秒一格，共 8 格（2 倍解析度）
#   struggle_live   整個盤面的拖曳畫面：放得下、放不下、點一下手牌抓著，各取用力的那一刻
#   struggle_zoo    動物園裡抓在手上

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const IDS := ["elephant", "sparrow", "hedgehog", "giraffe", "monkey", "sardine"]

var vp: SubViewport
var game: Node2D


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
	await _poses()
	await _live()
	await _zoo()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _crop(img: Image, c: Vector2, size: Vector2i) -> Image:
	return img.get_region(Rect2i((Vector2i(c * 2.0) - size / 2).clamp(Vector2i.ZERO, img.get_size() - size), size))


func _pick(id: String, to: Vector2) -> Vector2:
	game.board.reset()
	game.ban_rects.clear()
	game.coins.clear()
	var fp: Vector2i = game.board.foot(id, 0)
	var row := {"sky": 4, "sea": 35}.get(String(DB.def(id)["region"]), 20) as int
	var i: int = game.board.place(id, 8, row, 0)
	await _frames(2)
	var c: Vector2 = game.board.raw_center_of(game.board.parts[i])
	game._on_press(c)
	game._pointer_move(c + to)
	await _frames(60)
	return c + to


# 把掙扎的時鐘撥到第 sec 秒再拍
func _at(sec: float) -> Image:
	await get_tree().process_frame
	game.hold_t = sec
	game.queue_redraw()
	game.overlay.queue_redraw()
	return await _grab()


func _poses() -> void:
	var cell := Vector2i(230, 230)
	var sheet := Image.create(cell.x * 8, cell.y * IDS.size(), false, Image.FORMAT_RGBA8)
	for n in IDS.size():
		var at: Vector2 = await _pick(IDS[n], Vector2(70, 30))
		for k in 8:
			sheet.blit_rect(_crop(await _at(0.04 + 0.12 * float(k)), at, cell), Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * k, cell.y * n))
		game._move_hold_cancel()
		await _frames(40)
	sheet.save_png("res://shots/struggle_poses.png")
	print("saved struggle_poses")


func _live() -> void:
	var cell := Vector2i(700, 700)
	var sheet := Image.create(cell.x * 3, cell.y, false, Image.FORMAT_RGBA8)
	var at: Vector2 = await _pick("monkey", Vector2(90, 40))
	sheet.blit_rect(_crop(await _at(0.16), at, cell), Rect2i(Vector2i.ZERO, cell), Vector2i.ZERO)
	game._move_hold_cancel()
	await _frames(40)
	at = await _pick("elephant", Vector2(90, -330))
	sheet.blit_rect(_crop(await _at(0.20), at, cell), Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x, 0))
	game._move_hold_cancel()
	await _frames(40)
	at = game._hand_stand(0)
	game._on_press(at)
	game._on_release(at)
	await _frames(3)
	sheet.blit_rect(_crop(await _at(0.16), at, cell), Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * 2, 0))
	game._hold_cancel()
	sheet.save_png("res://shots/struggle_live.png")
	print("saved struggle_live")


func _zoo() -> void:
	await _frames(40)
	game._zoo_open()
	await _frames(60)
	var zoo = game.zoo
	var node = null
	for box in [zoo.c_land, zoo.c_sky]:
		for n in box.get_children():
			if node == null and "id" in n:
				node = n
	zoo._grab(node, node.position)
	await _frames(8)
	(await _grab()).get_region(Rect2i(0, 0, 1440, 2000)).save_png("res://shots/struggle_zoo.png")
	print("saved struggle_zoo ", node.id)
