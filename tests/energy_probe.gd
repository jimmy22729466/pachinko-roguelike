extends Node

# 速度衰減量測（headless）：真的盤面＋真的發射，記錄每次撞擊前後的速度、撞後彈起高度、撞擊數、飛行時間、救援
#   godot --headless --fixed-fps 120 --path . "res://tests/energy_probe.tscn" -- runs=4
# 只印數字不判對錯；調初速、重力、彈性時前後各跑一次對照。高度跟 BALL_SPEED 無關，可以直接比。
# 可彈高＝撞後往上的速度夠飛多高（不管途中又撞到什麼）；實際彈起＝到下一次撞擊前升了多少；往上彈的＝可彈高至少一顆小豬半徑。
# 撞擊數用模擬時間去抖（跟遊戲內的 HIT_COOLDOWN_MS 一樣是遊戲時間）。

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const POWERS := [0.35, 0.55, 0.75, 0.9, 1.0]
const COOLDOWN := 0.11

var game: Node2D = null
var runs := 4
var verbose := false  # verbose=1 逐筆列出撞牆與救援現場（最近 8 次撞到誰）
var recs := {}        # ball -> 這顆的紀錄
var shots: Array = []
var hits: Array = []  # {kind, vin, vout, vn_in, vn_out, k(第幾撞), rise}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("runs="):
			runs = int(a.substr(5))
		elif a == "verbose=1":
			verbose = true
	process_physics_priority = 1000   # 最後跑：記到的是「這一步物理開始前」的速度
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.balls.child_entered_tree.connect(_on_child)
	for sc in 3:
		for lv in [1, 4]:
			for r in runs:
				seed(1000 * sc + 100 * lv + r)
				game.start_run(String(DB.SCHOOLS[sc]["id"]))
				if lv > 1:
					game.level = lv
					game._start_level()
				game.target = 1e9
				await get_tree().physics_frame
				for s in POWERS.size():
					if game.state != "build":
						break
					game.auto_build()
					game._recycle_hand()
					await get_tree().physics_frame
					await _shot(float(POWERS[(s + r) % POWERS.size()]))
	_report()
	get_tree().quit()


func _shot(pw: float) -> void:
	var idx: int = game.ball_index
	game._launch(pw)
	var n := 0
	while n < 120 * 60 and game.ball_index == idx and game.state in ["flying", "aim"]:
		await get_tree().physics_frame
		n += 1
	for id in recs:
		var c: Dictionary = recs[id]
		_close(c)
		if bool(c["first"]):
			shots.append(c)
	recs.clear()
	# 等結算動畫回到擺盤
	n = 0
	while n < 1200 and game.state != "build" and game.state != "over":
		await get_tree().physics_frame
		n += 1


func _on_child(b: Node) -> void:
	if not (b is RigidBody2D):
		return
	# 這時 spawn() 已經接好碰撞訊號：拆掉重接，讓量測排在動物效果之前（量到純反彈）
	var cbs: Array = []
	for c in b.body_entered.get_connections():
		cbs.append(c["callable"])
		b.body_entered.disconnect(c["callable"])
	var c2 := {"b": b, "v": Vector2.ZERO, "t": 0.0, "air": 0.0, "n": 0, "wall": 0, "last": {}, "first": recs.is_empty(),
		"open": null, "vsum": 0.0, "vmax": 0.0, "entry": 0.0, "nudge": 0, "end": "", "v1": 0.0, "v2": 0.0}
	recs[b.get_instance_id()] = c2
	b.body_entered.connect(_hit.bind(c2))
	for cb in cbs:
		b.body_entered.connect(cb)


func _physics_process(delta: float) -> void:
	for id in recs:
		var c: Dictionary = recs[id]
		var b = c["b"]
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		c["frozen"] = b.freeze
		if b.freeze:
			_close(c)   # 被接住／導引：這次彈起不算
			continue
		var v: Vector2 = b.linear_velocity
		c["v"] = v
		c["t"] = float(c["t"]) + delta
		c["vsum"] = float(c["vsum"]) + v.length() * delta
		if float(c["t"]) < 0.02:
			c["entry"] = v.length()
		c["vmax"] = maxf(float(c["vmax"]), v.length())
		if verbose and int(b.get_meta("nudge")) > int(c["nudge"]):
			print("NUDGE 發=%d 第%d次 t=%.2f pos=%s v=%s 最近=%s" % [shots.size(), int(b.get_meta("nudge")), c["t"],
				str(b.position.round()), str(v.round()), str((c.get("log", []) as Array).slice(-8))])
		c["nudge"] = int(b.get_meta("nudge"))
		c["y"] = b.position.y
		if c["open"] != null:
			c["open"]["top"] = minf(float(c["open"]["top"]), b.position.y)


func _close(c: Dictionary) -> void:
	if c["open"] != null:
		var o: Dictionary = c["open"]
		o["rise"] = float(o["y"]) - float(o["top"])
		c["open"] = null


func _hit(body: Node, c: Dictionary) -> void:
	var b: RigidBody2D = c["b"]
	if b.freeze or bool(c.get("frozen", false)):
		return
	if float(c["t"]) < 0.05:
		return   # 離軌瞬間擦到通道內牆，不算撞擊
	var key := body.get_instance_id()
	if float(c["t"]) - float(c["last"].get(key, -9.0)) < COOLDOWN:
		return
	c["last"][key] = float(c["t"])
	_close(c)
	var vin: Vector2 = c["v"]
	var vout := b.linear_velocity
	var nrm := (vout - vin).normalized()
	var kind := "wall"
	if body.has_meta("pi"):
		var d: Dictionary = DB.def(String(game.board.parts[int(body.get_meta("pi"))]["id"]))
		c["n"] = int(c["n"]) + 1
		if not c.has("log"):
			c["log"] = []
		c["log"].append("%.2f %s@%s" % [c["t"], d["name"], str(body.position.round())])
		kind = "peg" if String(d.get("eff", "")) == "score" and bool(d.get("wild", false)) else ("hi" if float(d["bounce"]) >= 0.85 else "base")
		if bool(d.get("hazard", false)):
			kind = "hazard"
	else:
		c["wall"] = int(c["wall"]) + 1
	var h := {"kind": kind, "vin": vin.length(), "vout": vout.length(), "ni": -vin.dot(nrm), "no": vout.dot(nrm),
		"k": int(c["n"]) + int(c["wall"]), "y": b.position.y, "top": b.position.y, "rise": -1.0,
		"up": pow(maxf(0.0, -vout.y), 2.0) / (2.0 * 980.0 * G.BALL_GRAVITY), "t": c["t"]}
	if verbose and kind == "wall":
		print("WALL t=%.3f k=%d pos=%s vin=%s vout=%s body=%s" % [c["t"], h["k"], str(b.position.round()), str(vin.round()), str(vout.round()), str(body.position.round())])
	hits.append(h)
	c["open"] = h


func _avg(a: Array, key: String) -> float:
	var s := 0.0
	for h in a:
		s += float(h[key])
	return s / maxf(1.0, a.size())


func _med(a: Array, key: String) -> float:
	var v: Array = []
	for h in a:
		v.append(float(h[key]))
	v.sort()
	return float(v[v.size() / 2]) if v.size() > 0 else 0.0


func _line(name: String, a: Array) -> void:
	if a.is_empty():
		return
	var rr := 0.0
	var rn := 0.0
	var nn := 0
	var ups := 0
	for h in a:
		rr += float(h["vout"]) / maxf(1.0, float(h["vin"]))
		if float(h["ni"]) > 100.0:
			rn += float(h["no"]) / float(h["ni"])
			nn += 1
		if float(h["up"]) >= 25.0:
			ups += 1
	print("%-12s n=%4d vin=%5.0f vout=%5.0f 速度比=%.2f 法向比=%.2f 可彈高=%5.1f 實際彈起=%5.1f 往上彈的=%2d%%" % [name, a.size(),
		_avg(a, "vin"), _avg(a, "vout"), rr / a.size(), rn / maxf(1, nn), _avg(a, "up"), _avg(a, "rise"), 100 * ups / a.size()])


func _report() -> void:
	print("SPEED=%.2f 重力=%.3f 發數=%d" % [G.BALL_SPEED, G.BALL_GRAVITY, shots.size()])
	for k in ["peg", "base", "hi", "wall", "hazard"]:
		_line(k, hits.filter(func(h): return h["kind"] == k))
	_line("第1-3撞", hits.filter(func(h): return h["k"] <= 3))
	_line("第4-8撞", hits.filter(func(h): return h["k"] > 3 and h["k"] <= 8))
	_line("第9撞後", hits.filter(func(h): return h["k"] > 8))
	_line("上段y<600", hits.filter(func(h): return h["y"] < 600.0))
	_line("下段y>=600", hits.filter(func(h): return h["y"] >= 600.0))
	_line("全部", hits)
	var nd := 0
	var out := 0
	var rate := 0.0
	for c in shots:
		nd += int(c["nudge"])
		# 判停那一步小豬已經移除，讀不到最後那次：改看「推滿 MAX_NUDGE 次而且沒到底」
		out += 1 if int(c["nudge"]) >= game.balls.MAX_NUDGE and float(c["y"]) < G.LAND_Y - 80.0 else 0
		rate += float(c["vsum"]) / maxf(0.01, float(c["t"]))
	print("每發：離軌=%.0f 平均速=%.0f 最高速=%.0f 零件撞=%.1f(中位%.0f) 撞牆=%.1f 飛行=%.2fs(中位%.2f) 路程=%.0f 救援=%d 沒收=%d" % [_avg(shots, "entry"),
		rate / maxf(1, shots.size()), _avg(shots, "vmax"), _avg(shots, "n"), _med(shots, "n"), _avg(shots, "wall"),
		_avg(shots, "t"), _med(shots, "t"), _avg(shots, "vsum"), nd, out])
	print("RESULT OK")
