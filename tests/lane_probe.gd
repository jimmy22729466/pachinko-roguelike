extends Node

# 發射口探針：檢查「洞口」周圍哪些格子可以擺零件，並印出球從出口到第一次碰撞的軌跡。
#   godot --headless --fixed-fps 120 --path . res://tests/lane_probe.tscn

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var game: Node2D = null


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	# 出口＝離手點
	var ex := G.MOUTH.x
	var ey := G.MOUTH.y
	print("EXIT_POINT x=%.1f y=%.1f col=%.1f row=%.1f (COLS=%d ROWS=%d)" % [
		ex, ey, (ex - G.FX0) / G.CELL, (ey - G.FY0) / G.CELL, G.COLS, G.ROWS])
	# 洞口周圍 2x2 動物還能不能擺
	for c in [[24, 1], [23, 1], [22, 2], [21, 3], [20, 4], [19, 5], [18, 6], [16, 2], [20, 8]]:
		print("FIT sparrow at (%d,%d) = %s" % [int(c[0]), int(c[1]),
			str(game.board.can_place("sparrow", int(c[0]), int(c[1]), 4, 4))])
	# 擺在洞口正前方（舊版最肥的位），打一顆全力球
	game.board.reset()
	game.state = "build"
	if "intro_t" in game:
		game.intro_t = 0.0
	var idx: int = game.board.place("sparrow", 20, 4, 0, -1)
	print("PLACE sparrow(20,4) idx=%d" % idx)
	game.score.begin_shot()
	var pw := 1.0
	for a0 in OS.get_cmdline_user_args():
		if String(a0).begins_with("power="):
			pw = float(String(a0).substr(6))
	print("POWER %.2f" % pw)
	game._launch(pw)
	var b: RigidBody2D = null
	for i in 400:
		await get_tree().physics_frame
		if b == null:
			if game.balls.balls.size() > 0:
				b = game.balls.balls[0]
			continue
		if not is_instance_valid(b):
			break
		if i % 4 == 0 and i <= 160:
			print("t=%.2f pos=(%.0f,%.0f) col=%.1f row=%.1f v=(%.0f,%.0f)" % [
				float(i) / 120.0, b.position.x, b.position.y,
				(b.position.x - G.FX0) / G.CELL, (b.position.y - G.FY0) / G.CELL,
				b.linear_velocity.x, b.linear_velocity.y])
		if int(b.get_meta("hits")) > 0:
			print("HIT t=%.2f col=%.1f row=%.1f" % [float(i) / 120.0,
				(b.position.x - G.FX0) / G.CELL, (b.position.y - G.FY0) / G.CELL])
			break
	print("PROBE done")
	get_tree().quit()