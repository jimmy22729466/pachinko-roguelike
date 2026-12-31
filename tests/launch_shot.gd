extends Node2D

# 發射驗收截圖：① 待發射畫面（含 100% / 58% 兩條預測虛線）
#   ② 力道 100% 全程  ③ 力道 58% 全程
#   跑法：godot --path . res://tests/launch_shot.tscn

const SHOT_W := 720
const SHOT_H := 1430

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for d in ["res://shots/v65_seq_a/", "res://shots/v65_seq_b/"]:
		DirAccess.make_dir_recursive_absolute(d)
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(d + f))
	vp = SubViewport.new()
	vp.size = Vector2i(SHOT_W, SHOT_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	for i in 4:
		await get_tree().process_frame
	game.start_run("nail")
	game.board.reset()
	game.coins.clear()
	if "intro_t" in game:
		game.intro_t = 0.0
	if game.cam:
		game.cam.position = Vector2(360, 715)
	# ① 待發射：預測虛線
	game.state = "aim"
	game.pull = 1.0
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/v65_preview.png")
	# ② / ③ 兩段飛行（v6.5：鏡頭固定在整機台，看得到整條貼軌路線，不跟球放大）
	for cfg in [[1.0, "res://shots/v65_seq_a/", "a"], [0.58, "res://shots/v65_seq_b/", "b"]]:
		game.balls.clear_all()
		game.state = "build"
		game.score.begin_shot()
		game._launch(float(cfg[0]))
		game.set_process(false)      # 關掉 _process 的鏡頭追球，截圖才看得到整台機器
		game.cam_zoom = 1.0
		game.cam.zoom = Vector2.ONE
		game.cam.position = Vector2(360, 715)
		var n := 0
		for i in 240:
			await get_tree().physics_frame
			game.queue_redraw()
			if i % 12 == 0:
				var bp := Vector2.ZERO
				if game.balls.balls.size() > 0:
					bp = (game.balls.balls[0] as Node2D).position
				print("%s i=%d balls=%d pos=%s" % [cfg[2], i, game.balls.balls.size(), str(bp)])
			if i % 2 == 0 and n < 90:
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("%sf%03d.png" % [cfg[1], n])
				n += 1
		print("%s 段完成 %d 張" % [cfg[2], n])
		game.set_process(true)
	print("SHOT DONE")
	get_tree().quit()

