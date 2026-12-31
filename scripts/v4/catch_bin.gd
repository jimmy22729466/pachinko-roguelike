extends Node2D

# =====================================================================
# v7.0 集球槽（Catch Bin）— 純展示層
#   小豬落進底部終點洞口後不再 queue_free，而是凍結剛體、關掉碰撞、
#   縮小排進那一格的槽位裡，看得到本關累積的球（木頭彈珠台的樣子）。
#   這裡不生成任何碰撞體，也不改任何幾何定義，只搬自己的顯示節點。
# =====================================================================
const G = preload("res://scripts/v4/geom.gd")
const COMIC = preload("res://scripts/v4/comic.gd")
const DB = preload("res://scripts/v4/part_db.gd")

const WOOD := Color("#e0bb8c")
const WOOD_LIGHT := Color("#f7e6ca")
const WOOD_DARK := Color("#9d6c34")
const PER_ROW := 4          # 每排最多幾顆
const ROW_A_R := 8.0        # 前排半徑（整顆看得到）
const ROW_B_R := 6.4        # 後排（被擋板蓋住一半）半徑
const LIP_H := 14.0         # 前緣擋板高度
var LIP_TOP: float = float(G.LAND_Y) + float(G.LAND_H) - LIP_H

var board = null
var host = null
var stacks: Array = []      # 每格一個 Array，存已進槽的球節點
var flash: Dictionary = {}  # slot -> 剩餘秒數（進槽時閃一下）
var drawn_x: Array = []     # 目前畫面上的小木條位置（跟 divider_xs() 不同就要重畫）


func _ready() -> void:
	stacks.clear()
	for i in G.LAND_CELLS:
		stacks.append([])
	set_process(true)


func slot_w() -> float:
	return (G.FX1 - G.FX0) / float(G.LAND_CELLS)


func total() -> int:
	var n := 0
	for s in stacks:
		n += s.size()
	return n


func slot_of(x: float) -> int:
	var w := slot_w()
	return clampi(int(floor((x - G.FX0) / w)), 0, G.LAND_CELLS - 1)


func slot_center(slot: int) -> Vector2:
	var w := slot_w()
	return Vector2(G.FX0 + (float(slot) + 0.5) * w, G.LAND_Y + 17.0)


# 收球：凍結、關碰撞、縮小排進槽位（碰撞用 set_deferred，避免在物理回呼裡直接改）
func catch_ball(ball: Node2D, slot: int, _total: float = 0.0) -> Vector2:
	if ball == null or not is_instance_valid(ball):
		return slot_center(slot)
	slot = clampi(slot, 0, G.LAND_CELLS - 1)
	if ball is RigidBody2D:
		ball.freeze = true
		ball.linear_velocity = Vector2.ZERO
		ball.angular_velocity = 0.0
	ball.set_deferred("collision_layer", 0)
	ball.set_deferred("collision_mask", 0)
	ball.set_deferred("contact_monitor", false)
	var i: int = stacks[slot].size()
	stacks[slot].append(ball)
	ball.set_meta("bin_slot", slot)
	ball.set_meta("bin_i", i)
	_relayout(slot)
	flash[slot] = 0.45
	queue_redraw()
	return slot_ball_pos(slot, i)


# 槽裡的球重新排一次（新球進來時整排往中間靠攏，看起來像真的在排隊）
func _relayout(slot: int) -> void:
	var arr: Array = stacks[slot]
	for j in arr.size():
		var b = arr[j]
		if not is_instance_valid(b):
			continue
		var to := slot_ball_pos(slot, j)
		var sc := ball_scale(j)
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position", to, 0.16)
		tw.parallel().tween_property(b, "scale", Vector2(sc, sc), 0.16)


# 槽位裡的擺法：前排放 5 顆，第 6 顆起換到後排（被擋板蓋住一半，看得出有堆疊）
func slot_ball_pos(slot: int, i: int) -> Vector2:
	var w := slot_w()
	var x0 := G.FX0 + float(slot) * w
	var row := 0 if i < PER_ROW else 1
	var k := i if row == 0 else (i - PER_ROW) % PER_ROW
	var n_row := mini(PER_ROW, maxi(1, stacks[slot].size() - row * PER_ROW))
	var rr := ROW_A_R if row == 0 else ROW_B_R
	var span := minf(w - 4.0, float(n_row) * rr * 2.0)
	var step := span / float(maxi(1, n_row))
	var x := x0 + w * 0.5 + (float(k) - float(n_row - 1) * 0.5) * step
	var y := LIP_TOP - ROW_A_R if row == 0 else LIP_TOP + 2.5
	return Vector2(x, y)


func ball_scale(i: int) -> float:
	var rr := ROW_A_R if i < PER_ROW else ROW_B_R
	return rr / 25.0


# 清槽（換關／開新局／本關結算完畢）：連球一起收掉
func clear_bin() -> void:
	for s in stacks:
		for b in s:
			if is_instance_valid(b):
				b.queue_free()
		s.clear()
	flash.clear()
	queue_redraw()


# 小木條要畫在哪些 x：洞口動物身上的不畫，不然會切過牠的身體。
# 正被拿起來的那一隻不算（原位已經空出來）
func divider_xs() -> Array:
	var zones: Array = []
	if board != null:
		for i in board.parts.size():
			var p: Dictionary = board.parts[i]
			if not board.alive(p) or int(p["layer"]) != DB.L_BOTTOM:
				continue
			if String(DB.def(String(p["id"]))["shape"]) != "zone":
				continue
			if host != null and host._part_lifted(i):
				continue
			zones.append(board.raw_rect_of(p))
	var xs: Array = []
	for i in range(1, G.LAND_CELLS):
		var sx := G.FX0 + float(i) * slot_w()
		var cut := false
		for z in zones:
			if sx > (z as Rect2).position.x + 3.0 and sx < (z as Rect2).end.x - 3.0:
				cut = true
				break
		if not cut:
			xs.append(sx)
	return xs


func _process(delta: float) -> void:
	# 洞口動物擺上、拿起、搬走、放回之後，小木條要跟著補上或讓開
	if divider_xs() != drawn_x:
		queue_redraw()
	if flash.is_empty():
		return
	var alive := {}
	for k in flash.keys():
		var t := float(flash[k]) - delta
		if t > 0.0:
			alive[k] = t
	flash = alive
	queue_redraw()


func _draw() -> void:
	var x0 := G.FX0
	var x1 := G.FX1
	var lip_y := LIP_TOP
	var bot := G.LAND_Y + G.LAND_H
	# 每格之間的小木條（只畫在擋板上方；跨好幾格的洞口動物不切開）
	drawn_x = divider_xs()
	for sx in drawn_x:
		draw_line(Vector2(sx, G.LAND_Y + 2.0), Vector2(sx, lip_y - 1.0), COMIC.INK, 4.0)
		draw_line(Vector2(sx, G.LAND_Y + 2.0), Vector2(sx, lip_y - 1.0), WOOD_DARK, 2.0)
	# 前緣擋板（木頭橫條）：球的下半被蓋住，看起來就是坐在槽裡
	draw_rect(Rect2(x0 - 11.0, lip_y - 3.0, (x1 - x0) + 22.0, 3.0), Color(0.04, 0.03, 0.06, 0.28), true)
	draw_rect(Rect2(x0 - 11.0, lip_y, (x1 - x0) + 22.0, bot - lip_y), WOOD, true)
	draw_line(Vector2(x0 - 11.0, lip_y + 3.0), Vector2(x1 + 11.0, lip_y + 3.0), WOOD_LIGHT, 2.0)
	draw_line(Vector2(x0 - 11.0, lip_y + 8.0), Vector2(x1 + 11.0, lip_y + 8.0), WOOD_DARK, 1.0)
	draw_line(Vector2(x0 - 11.0, lip_y), Vector2(x1 + 11.0, lip_y), COMIC.INK, 2.5)
	draw_line(Vector2(x0 - 11.0, bot - 1.0), Vector2(x1 + 11.0, bot - 1.0), COMIC.INK, 2.5)
	draw_line(Vector2(x0 - 11.0, lip_y), Vector2(x0 - 11.0, bot), COMIC.INK, 2.0)
	draw_line(Vector2(x1 + 11.0, lip_y), Vector2(x1 + 11.0, bot), COMIC.INK, 2.0)
	# 進槽閃光
	for k in flash.keys():
		var f := clampf(float(flash[k]) / 0.45, 0.0, 1.0)
		var c := slot_center(int(k))
		draw_circle(c, 16.0 * (1.0 - f) + 6.0, Color(1.0, 0.98, 0.86, 0.28 * f))
