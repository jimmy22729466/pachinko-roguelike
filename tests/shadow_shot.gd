extends Node2D

# 動物影子驗收截圖：影子永遠在所有本體後面、輪廓跟本體一致
#   godot --path . "res://tests/shadow_shot.tscn"
#   shadow_hand    手牌台：海膽跟犰狳走到重疊、大象點數不足（灰罩沿輪廓）、麻雀往左走（翻面）
#   shadow_board   盤面：圓身、徽章、斜桿、大象、麻雀貼在一起，影子不落在隔壁身上
#   shadow_ghost   拖曳預覽：大象轉 30 度
#   shadow_zoo     動物園
#   shadow_zoo_list  動物園清單

const DB = preload("res://scripts/v4/part_db.gd")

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
	game.hand.clear()
	for id in ["urchin", "armadillo", "sparrow", "elephant", "hedgehog"]:
		game.hand.append({"id": id, "placed": false, "rot": 0})
	game.place_left = 2
	await _frames(2)
	_pin([150.0, 182.0, 330.0, 470.0, 600.0], [0.0, 0.0, -1.0, 0.0, 0.0])
	await _save("shadow_hand")

	game.place_left = 99
	for it in [["hedgehog", Vector2(150, 640), 0], ["armadillo", Vector2(200, 640), 0], ["lion", Vector2(270, 640), 0],
			["rabbit", Vector2(150, 700), 0], ["turtle", Vector2(230, 720), 30], ["elephant", Vector2(330, 720), 30],
			["mole", Vector2(420, 640), 0], ["monkey", Vector2(480, 640), 0], ["rhino", Vector2(440, 780), 0],
			["sparrow", Vector2(200, 480), 0], ["peacock", Vector2(260, 480), 0], ["parrot", Vector2(330, 480), 0]]:
		_put(String(it[0]), it[1], int(it[2]))
	await _save("shadow_board")

	game.drag_idx = 3
	game.drag_rot = 30
	game._drag_update(Vector2(480, 860))
	await _save("shadow_ghost")
	game._hold_cancel()

	game._zoo_open()
	await _frames(40)
	await _save("shadow_zoo")
	game.zoo.mode = "list"
	game.zoo._apply_visibility()
	await _save("shadow_zoo_list")
	print("SHOT DONE")
	get_tree().quit()


# 固定手牌位置與走路方向（目標放很遠，才會維持走路姿勢）
func _pin(xs: Array, dirs: Array) -> void:
	for i in xs.size():
		game.hand_walk[i]["x"] = xs[i]
		game.hand_walk[i]["tx"] = xs[i] + float(dirs[i]) * 100.0
		game.hand_walk[i]["wait"] = 0.0 if float(dirs[i]) != 0.0 else 99.0
		game.hand_walk[i]["dir"] = dirs[i]


func _put(id: String, pos: Vector2, rot: int) -> void:
	if not DB.PARTS.has(id):
		print("SHOT NO ID ", id)
		return
	var sp: Dictionary = game.board.solve_free(id, rot, pos, -1, [])
	if game.board.place_free(id, sp["pos"], rot, -1) < 0:
		print("SHOT PUT FAIL ", id)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.message_t = 0.0
	await _frames(12)
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	print("saved " + name)
