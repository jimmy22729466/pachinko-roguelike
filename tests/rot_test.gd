extends Node2D

# 自由旋轉截圖：把三角板／長條板擺成不同角度，確認 15 度旋轉的畫法與旋轉後邊界框
#   godot --path <proj> res://tests/rot_test.tscn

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
	game.debug = true
	await _frames(6)
	var b = game.board
	for a in [0, 15, 30, 45, 60, 75]:
		print("foot plate@", a, "=", b.foot("turtle", a), "  wedge=", b.foot("rhino", a))
	b.place("rhino", 1, 5, 15)
	b.place("rhino", 8, 5, 45)
	b.place("turtle", 1, 10, 30)
	b.place("turtle", 6, 10, 45)
	b.place("turtle", 1, 15, 75)
	b.place("turtle", 8, 15, 0)
	await _frames(12)
	await _save("v4_33_rot_box")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
