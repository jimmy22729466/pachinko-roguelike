extends Node2D

# v4.74：兩種擺放方式的檢查
#   1) 點一下手牌 → 抓著（drag_hold）→ 移動 → 再點一下才放下
#   2) 按住拖曳（移動超過門檻）→ 放開就放下（原本的方式不受影響）
#   3) 抓著時滾輪↑＝順時針（+5°）、滾輪↓＝逆時針（-5°）
#   godot --headless --fixed-fps 120 --path . "res://tests/hold_place_test.tscn"

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var game: Node2D
var fails := 0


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

	_check_tap_grab()
	await _frames(2)
	_check_drag_still_works()
	await _frames(2)
	_check_board_regrab()
	await _frames(2)
	if fails == 0:
		print("HOLD_PLACE ALL OK")
	else:
		print("HOLD_PLACE FAILS ", fails)
	get_tree().quit()


# 找一個「這張卡放得下」的格子，回傳該格中心的螢幕座標
func _find_valid_spot(hi: int) -> Vector2:
	var id := String(game.hand[hi]["id"])
	var rot := int(game.hand[hi].get("rot", 0))
	var fp: Vector2i = game.board.foot(id, rot)
	for cy in range(0, G.ROWS - fp.y + 1):
		for cx in range(0, G.COLS - fp.x + 1):
			if game.board.can_place(id, cx, cy, fp.x, fp.y, -1) and DB.region_fits(id, cy, fp.y):
				return Vector2(G.FX0 + (float(cx) + float(fp.x) * 0.5) * G.CELL,
					G.FY0 + (float(cy) + float(fp.y) * 0.5) * G.CELL)
	return Vector2(-9999, -9999)


func _check_tap_grab() -> void:
	var hi := 0
	var card: Rect2 = game._hand_rect(hi)
	var cpos := card.get_center()
	var before: int = game.board.parts.size()

	game._on_press(cpos)
	game._on_release(cpos)
	_check("tap_grab_holds", game.drag_hold and game.drag_idx == hi)
	_check("tap_grab_not_placed", game.board.parts.size() == before)

	# 抓著時滾輪往上 → 角度 +5（順時針）
	var r0: int = game.drag_rot
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	game._unhandled_input(ev)
	var r1: int = game.drag_rot
	_check("wheel_up_cw", r1 == posmod(r0 + 5, 360))

	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	game._unhandled_input(ev)
	_check("wheel_down_ccw", game.drag_rot == r0)

	# 移到一個合法格子：預覽要合法，但還沒放下
	var spot := _find_valid_spot(hi)
	_check("found_spot", spot.x > -9000)
	game._pointer_move(spot)
	_check("hold_preview_valid", game.drag_valid)
	_check("hold_not_placed_yet", game.board.parts.size() == before)

	# 再點一下 → 放下
	game._on_press(spot)
	game._on_release(spot)
	_check("hold_placed", game.board.parts.size() == before + 1)
	_check("hold_released", not game.drag_hold and game.drag_idx < 0)


func _check_drag_still_works() -> void:
	# 找一張還沒擺的手牌
	var hi := -1
	for i in game.hand.size():
		if not bool(game.hand[i]["placed"]):
			hi = i
			break
	if hi < 0:
		print("CHECK drag_skip (no card)")
		return
	var before: int = game.board.parts.size()
	var cpos: Vector2 = game._hand_stand(hi)   # 擺掉一隻之後其他隻留在原地，不在新的格子中心
	game._on_press(cpos)
	# 拖動超過門檻 → 不算點擊
	game._pointer_move(cpos + Vector2(0, -60))
	_check("drag_not_hold", not game.drag_hold)
	var spot := _find_valid_spot(hi)
	game._pointer_move(spot)
	var ok: bool = game.drag_valid
	game._on_release(spot)
	_check("drag_preview_valid", ok)
	_check("drag_placed", game.board.parts.size() == before + 1)


# v4.75：盤面上「已經放好的夥伴」也要能點一下抓起、再點一下放下
func _check_board_regrab() -> void:
	var pi := -1
	for i in game.board.parts.size():
		var p: Dictionary = game.board.parts[i]
		if game.board.alive(p) and not game._is_seed(i) and not game._is_hazard(i):
			pi = i
			break
	if pi < 0:
		print("CHECK regrab_skip (no placeable part)")
		return
	var p: Dictionary = game.board.parts[pi]
	var org := Vector2i(int(p["cx"]), int(p["cy"]))
	var org_rot := int(p["rot"])
	var ctr: Vector2 = game.board.center_of(p)

	# 點一下 → 抓起（不是原地轉 45°）
	game._on_press(ctr)
	game._on_release(ctr)
	_check("regrab_holds", game.move_hold and game.move_idx == pi)
	_check("regrab_no_rotate", int(game.board.parts[pi]["rot"]) == org_rot)
	_check("regrab_origin_kept", game.move_origin == org)
	_check("regrab_not_dropped", game.board.parts.size() > 0)

	# 抓著時滾輪往上 → +5
	var r0: int = game.move_rot
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	game._unhandled_input(ev)
	_check("regrab_wheel_cw", game.move_rot == posmod(r0 + 5, 360))

	# 拖到新的合法位置 → 點一下才放下
	var target := _find_valid_spot_for(pi)
	_check("regrab_found_spot", target.x > -9000)
	game._pointer_move(target)
	_check("regrab_preview_valid", game.drag_valid)
	_check("regrab_still_held", game.move_hold)
	game._on_press(target)
	_check("regrab_dropped", not game.move_hold and game.move_idx < 0)
	var np: Dictionary = game.board.parts[pi]
	_check("regrab_moved", Vector2i(int(np["cx"]), int(np["cy"])) != org
		or int(np["rot"]) != org_rot)

	# Esc 取消：抓起來再 Esc → 放回原位、角度回到原值
	var ctr2: Vector2 = game.board.center_of(game.board.parts[pi])
	var before_pos := Vector2i(int(game.board.parts[pi]["cx"]), int(game.board.parts[pi]["cy"]))
	var before_rot := int(game.board.parts[pi]["rot"])
	game.move_rot = before_rot
	game._on_press(ctr2)
	game._on_release(ctr2)
	_check("regrab_hold_again", game.move_hold)
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	game._unhandled_input(key)
	_check("regrab_esc_cancel", not game.move_hold and game.move_idx < 0)
	var after_pos := Vector2i(int(game.board.parts[pi]["cx"]), int(game.board.parts[pi]["cy"]))
	_check("regrab_esc_restored", after_pos == before_pos
		and int(game.board.parts[pi]["rot"]) == before_rot)


# 找一個「這隻盤面夥伴（目前角度）」放得下的格子中心（跳過牠現在這一格）
func _find_valid_spot_for(pi: int) -> Vector2:
	var id := String(game.board.parts[pi]["id"])
	var org := Vector2i(int(game.board.parts[pi]["cx"]), int(game.board.parts[pi]["cy"]))
	var rot: int = game.board.parts[pi]["rot"]
	var fp: Vector2i = game.board.foot(id, rot)
	for cy in range(0, G.ROWS - fp.y + 1):
		for cx in range(0, G.COLS - fp.x + 1):
			if Vector2i(cx, cy) == org:
				continue
			if game.board.can_place(id, cx, cy, fp.x, fp.y, pi) and DB.region_fits(id, cy, fp.y):
				return Vector2(G.FX0 + (float(cx) + float(fp.x) * 0.5) * G.CELL,
					G.FY0 + (float(cy) + float(fp.y) * 0.5) * G.CELL)
	return Vector2(-9999, -9999)


func _check(name: String, ok: bool) -> void:
	if ok:
		print("CHECK ", name, " OK")
	else:
		fails += 1
		print("CHECK ", name, " FAIL")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame