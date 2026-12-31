extends Node2D

# v4.76：大象「象鼻吸球 → 沿象鼻方向噴射」的檢查
#   elephant_suck      撞上後球被吸住（freeze＋hold），且 fire 圖示被觸發
#   elephant_aim_up    rot 0（象鼻朝上）→ 噴射速度方向朝上
#   elephant_aim_rot   旋轉 90° → 噴射方向跟著轉，速度大小不變
#   elephant_size      佔格與碰撞參數沒變（3×2、bounce 0.88、pts 10、combo 2）
#   elephant_sprite    兩張貼圖都載得到
# godot --headless --fixed-fps 120 --path . "res://tests/elephant_test.tscn"

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var game: Node2D
var fails := 0
var dummies: Array = []


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(6)
	game.debug = true
	game.start_run("nail")
	await _frames(10)
	game.state = "build"
	game.intro_t = 0.0
	await _frames(2)

	var board = game.board
	var land: Vector2i = DB.region_rows_of("land")

	# ---- 參數沒變 ----
	var d: Dictionary = DB.def("elephant")
	_check("elephant_size", int(d["w"]) == 3 * G.GS and int(d["h"]) == 2 * G.GS and float(d["bounce"]) == 0.88
		and float(d["pts"]) == 10.0 and int(d["combo"]) == 2, "w=%d h=%d bounce=%s" % [int(d["w"]), int(d["h"]), d["bounce"]])
	_check("elephant_sprite", ART_OK(), "idle/fire")

	# ---- 吸球 + 朝上噴 ----
	board.reset()
	var ei: int = board.place("elephant", 10, land.x + 4, 0)
	var p: Dictionary = board.parts[ei]
	var ec: Vector2 = board.raw_center_of(p)
	game.score.begin_shot()
	var b: RigidBody2D = game.balls.spawn(ec + Vector2(0, 26), Vector2(0, -260))
	game.balls._on_body(_dummy(ei), b)
	await _frames(2)
	_check("elephant_suck", bool(b.freeze) and b.has_meta("hold"), "freeze=%s hold=%s" % [b.freeze, b.has_meta("hold")])
	_check("elephant_fire_state", int(p.get("fire_ms", 0)) > 0, "fire_ms=%s" % p.get("fire_ms"))
	var hv: Vector2 = (b.get_meta("hold") as Dictionary)["vel"]
	var want := Vector2(0, -1) * float(d["throw"]) * 1.25 * G.BALL_SPEED * 0.93   # 撞上這一下升到第 1 級：推出力道 ×0.93（momentum.THROW）
	_check("elephant_aim_up", hv.distance_to(want) < 1.0, "v=%s want=%s" % [hv, want])
	var dur := float((b.get_meta("hold") as Dictionary)["dur"])
	await _wait(dur + 0.3)
	_check("elephant_launched", not b.freeze and b.linear_velocity.y < -600.0, "v=%s" % b.linear_velocity)
	game.balls.clear_all()

	# ---- 旋轉 90°：噴射方向跟著轉 ----
	board.reset()
	var ei2: int = board.place("elephant", 16, land.x + 6, 90)
	var p2: Dictionary = board.parts[ei2]
	var ec2: Vector2 = board.raw_center_of(p2)
	game.score.begin_shot()
	var b2: RigidBody2D = game.balls.spawn(ec2 + Vector2(-26, 0), Vector2(260, 0))
	game.balls._on_body(_dummy(ei2), b2)
	await _frames(2)
	var hv2: Vector2 = (b2.get_meta("hold") as Dictionary)["vel"] if b2.has_meta("hold") else Vector2.ZERO
	# rot 90° → 面向 (1,0)（象鼻朝右）
	_check("elephant_aim_rot", hv2.x > 600.0 and absf(hv2.y) < 1.0 and absf(hv2.length() - want.length()) < 1.0,
		"v=%s" % hv2)
	game.balls.clear_all()

	if fails == 0:
		print("ELEPHANT ALL OK")
	else:
		print("ELEPHANT FAILS ", fails)
	get_tree().quit()


func ART_OK() -> bool:
	var a: Texture2D = load("res://art/elephant_idle.png")
	var b: Texture2D = load("res://art/elephant_fire.png")
	return a != null and b != null


func _dummy(idx: int) -> Node:
	var n := Node.new()
	n.set_meta("pi", idx)
	dummies.append(n)
	return n


func _check(name: String, ok: bool, info: String = "") -> void:
	if ok:
		print("CHECK ", name, " OK ", info)
	else:
		fails += 1
		print("CHECK ", name, " FAIL ", info)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	var t := 0.0
	while t < sec:
		t += 1.0 / 120.0
		await get_tree().process_frame