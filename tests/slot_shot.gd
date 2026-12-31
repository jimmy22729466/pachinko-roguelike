extends Node2D

# 集球槽數字與手牌台拖放的驗收截圖
#   godot --path . "res://tests/slot_shot.tscn"
#   slot_numbers   上到下：空槽、每種終點站動物、每格都有球（橫木板與球都不能擋到數字）
#   drag_over_pigs 拖著動物停在「待命小豬」上：沒有小豬說明
#   hover_tip      說明視窗：盤面最上面一隻、手牌走離格子的一隻、指標停在牠原本的格子上（不該有說明）
#   tray_drop      手牌台內左右拖放：拿起前 → 拖到右邊放開 → 0.5 秒後

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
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
	var land := Rect2i(20, 1040, 640, 86)
	var rows: Array = [await _grab(land)]
	var zones: Array = DB.card_ids().filter(func(q): return String(DB.def(q)["shape"]) == "zone")
	var cx := 0
	for id in zones:
		var w: int = game.board.foot(String(id), 0).x
		if cx + w > G.COLS:
			rows.append(await _grab(land))
			game.board.reset()
			cx = 0
		game.board.place(String(id), cx, G.ROWS - game.board.foot(String(id), 0).y, 0)
		cx += w + 1
	rows.append(await _grab(land))
	for s in G.LAND_CELLS:
		for k in 1 + s % 5:
			var b = game.balls.spawn(Vector2(game.catch_bin.slot_center(s)), Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
			game.balls.balls.erase(b)
			game.catch_bin.catch_ball(b, s)
	await _frames(40)
	rows.append(await _grab(land))
	game.board.reset()
	game.board.slot_seals[2] = true
	rows.append(await _grab(land))
	_sheet(rows, "slot_numbers", true)
	game.board.slot_seals.clear()

	game.hand = [{"id": "armadillo", "placed": false, "rot": 0}, {"id": "sparrow", "placed": false, "rot": 0},
		{"id": "crab", "placed": false, "rot": 0}]
	game.place_left = 99
	await _frames(4)
	var from: Vector2 = game._hand_stand(2)
	game._on_press(from)
	for k in 12:
		game._pointer_move(from.lerp(game._ball_dot_pos(3), float(k + 1) / 12.0))
		await _frames(1)
	await _frames(15)
	(await _grab(Rect2i(0, 880, 720, 370))).save_png("res://shots/drag_over_pigs.png")
	game._pointer_move(from)
	game._on_release(from)
	await _frames(40)

	var tray := Rect2i(20, 1120, 680, 120)
	rows = [await _grab(tray)]
	from = game._hand_stand(0)
	game._on_press(from)
	for k in 20:
		game._pointer_move(from.lerp(Vector2(610, 1180), float(k + 1) / 20.0))
		await _frames(1)
	await _frames(8)
	rows.append(await _grab(tray))
	game._on_release(Vector2(610, 1180))
	await _frames(30)
	rows.append(await _grab(tray))
	_sheet(rows, "tray_drop", false)
	# 說明視窗：尖角指著動物現在的位置
	game.hand = []
	for id in ["rhino", "hedgehog", "armadillo", "sparrow"]:
		game.hand.append({"id": id, "placed": false, "rot": 0})
	var eagle: int = game.board.place("eagle", 4, 0, 0)
	await _frames(3)
	for i in 4:
		game.hand_walk[i]["wait"] = 99.0
	game.hand_walk[2]["x"] = 545.0
	game.hand_walk[3]["x"] = 590.0
	var bottom := Rect2i(0, 640, 720, 610)
	rows = []
	for at in [game._hand_stand(3), Vector2(470, 1177), game._hand_stand(0)]:
		game._pointer_move(at)
		rows.append(await _grab(bottom))
	game._pointer_move(game.board.raw_center_of(game.board.parts[eagle]))
	rows.append(await _grab(Rect2i(0, 60, 720, 610)))
	_sheet(rows, "hover_tip", false)
	print("SHOT DONE")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _grab(r: Rect2i) -> Image:
	game.message_t = 0.0
	await _frames(3)
	await RenderingServer.frame_post_draw
	return vp.get_texture().get_image().get_region(r)


func _sheet(rows: Array, name: String, big: bool) -> void:
	var h: int = rows[0].get_height()
	var sheet := Image.create(rows[0].get_width(), (h + 6) * rows.size(), false, rows[0].get_format())
	for i in rows.size():
		sheet.blit_rect(rows[i], Rect2i(0, 0, sheet.get_width(), h), Vector2i(0, i * (h + 6)))
	if big:
		sheet.resize(sheet.get_width() * 2, sheet.get_height() * 2, Image.INTERPOLATE_NEAREST)
	sheet.save_png("res://shots/%s.png" % name)
