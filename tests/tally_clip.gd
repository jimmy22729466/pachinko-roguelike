extends Node2D

# v7.1 驗收（真實一投）：走遊戲自己的 _launch() 發球，讓小豬真的飛、真的撞、真的進洞，
#   錄下「暗場 → 逐拍點亮＋跑道滾動 → 倍率爆開 → 才切回擺零件」。
#   godot --path <proj> res://tests/tally_clip.tscn -- [mode=rich|weak] [power=1.0] [out=資料夾]

const G = preload("res://scripts/v4/geom.gd")

var out := ProjectSettings.globalize_path("res://shots/_tally_real/")
var mode := "rich"
var power := 1.0
var vp: SubViewport
var game: Node2D
var frame := 0
var marks := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
		elif a.begins_with("power="):
			power = float(a.substr(6))
		elif a.begins_with("mode="):
			mode = a.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _wait(6)
	game.start_run("nail")
	game.intro_t = 0.0
	game.message_t = 0.0
	await _wait(6)
	# 第一關（突破線 6000）
	game.board.reset()
	var put := 0
	var holes := 0
	if mode == "rich":
		# 獅子＋螃蟹交錯：小豬沿途被彈來彈去，拍數多；底部整排鯨魚（×2.5）接球
		for p in [[1, 12, "lion"], [3, 16, "crab"], [5, 20, "lion"],
				[7, 24, "crab"], [4, 28, "lion"], [2, 32, "crab"]]:
			if game.board.place(String(p[2]), int(p[0]), int(p[1]), 0):
				put += 1
		for cx in [0, 3, 6, 9, 12, 15, 18, 21, 24]:
			if game.board.place("whale", int(cx), 37, 0):
				holes += 1
	else:
		# 弱投：只放 2 隻動物＋電鰻（×1.5），這投不會破關，演出結束會回到擺零件階段
		for p in [[1, 11, "crab"], [3, 15, "frog"]]:
			if game.board.place(String(p[2]), int(p[0]), int(p[1]), 0):
				put += 1
		for cx in [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24]:
			if game.board.place("eel", int(cx), 37, 0):
				holes += 1
	# 錄影用：把突破線暫時拉高，讓這一投結束後能在畫面裡看到「回到擺零件階段」；
	#   物理、碰撞、計分、結算演出全部照正式流程，沒有塞任何假路徑或假分數。
	game.target = 999999.0
	game.sfx_debug = true
	print("CLIP mode=%s lv=%d target=%d parts=%d holes=%d" % [mode, game.level, int(game.target), put, holes])
	game.state = "aim"
	game.queue_redraw()
	await _record(14)

	# 真的發射（走遊戲自己的發射流程，不是手動 spawn／settle、也不是塞假路徑）
	game._launch(power)
	marks["launch"] = frame
	print("CLIP launch power=%.2f" % power)

	var t := 0
	while t < 60 * 22:
		await _record(1)
		t += 1
		if game.state == "tally" and not marks.has("tally"):
			marks["tally"] = frame
			print("CLIP tally @f%d steps=%d shot=%d" % [frame,
				game.tally_shot["steps"].size(), int(game.tally_shot["shot"])])
		if game.state == "build" and marks.has("tally"):
			marks["build"] = frame
			print("CLIP back to build @f%d (+%d frames of tally) lscore=%d/%d" % [
				frame, frame - int(marks["tally"]), int(game.level_score), int(game.target)])
			break
		if game.state == "levelclear" or game.state == "over":
			print("CLIP level ended state=%s @f%d ball=%d/%d lscore=%d/%d" % [
				game.state, frame, game.ball_index, game.balls_max,
				int(game.level_score), int(game.target)])
			break
	await _record(36)
	print("CLIP DONE frames=%d bin=%d" % [frame, game.catch_bin.total()])
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _record(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(out + "f%04d.png" % frame)
		frame += 1
