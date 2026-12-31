extends Node2D

# 命中特效截圖：手動觸發一次大分命中，抓閃白／擊退／星花／零件浮分
#   godot --path <proj> res://tests/hitfx_test.tscn

const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const OUT := "res://shots/"

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	await _frames(4)
	game.auto_build(5)
	# 挑一個中層大零件當被打的目標
	var pi := -1
	for i in game.board.parts.size():
		var p: Dictionary = game.board.parts[i]
		if int(p["layer"]) == DB.L_MID and game.board.alive(p) and String(p["id"]) != "stone":
			pi = i
			break
	if pi < 0:
		for i in game.board.parts.size():
			if game.board.alive(game.board.parts[i]):
				pi = i
				break
	var p2: Dictionary = game.board.parts[pi]
	var c: Vector2 = game.board.center_of(p2)
	game.balls.spawn(c + Vector2(-40, -90), Vector2(320, 260), BDB.tint("basic"), 0, {}, "basic")
	await _frames(3)
	game.on_ball_hit(game.balls.balls[0], p2, DB.def(String(p2["id"])), 52.0)
	await _frames(2)
	await _save("v4_24_hit_fx")
	Engine.time_scale = 1.0
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
