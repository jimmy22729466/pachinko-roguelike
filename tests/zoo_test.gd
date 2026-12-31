extends Node

# v6.8 活體動物園背包（純展示層）回歸測試
#   godot --headless --fixed-fps 120 --quit-after 3000 --path . "res://tests/zoo_test.tscn"
# 驗：開關、只讀牌庫、三區分類、沒有碰撞體、點擊選取／卡片、清單篩選、走動不越界、同種合併角標

const DB = preload("res://scripts/v4/part_db.gd")

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	game.prologue_seen = true
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	await get_tree().process_frame

	var zoo = game.zoo
	_check("zoo_exists", zoo != null)

	# ① 開得起來，而且只讀牌庫
	game._zoo_open()
	await get_tree().process_frame
	_check("zoo_opens", zoo.is_open())
	var expect := 0
	for id in game.deck.draw_pile:
		expect += 1
	for id in game.deck.discard_pile:
		expect += 1
	for h in game.hand:
		expect += 1
	_check("zoo_counts", zoo.total_owned() == expect, "zoo=%d deck+hand=%d" % [zoo.total_owned(), expect])
	_check("zoo_species", zoo.counts.size() > 0, "種數=%d" % zoo.counts.size())

	# ② 三個棲地都有動物，且各自只放對應區域的動物
	var per := {"sky": 0, "land": 0, "sea": 0}
	var wrong := 0
	for node in zoo.animals:
		var rg := String(DB.def(String(node.id)).get("region", ""))
		per[rg] = int(per.get(rg, 0)) + 1
		var parent_name := ""
		if node.get_parent() == zoo.c_sky:
			parent_name = "sky"
		elif node.get_parent() == zoo.c_land:
			parent_name = "land"
		elif node.get_parent() == zoo.c_sea:
			parent_name = "sea"
		if parent_name != rg:
			wrong += 1
	_check("zoo_regions", wrong == 0, "sky=%d land=%d sea=%d 錯置=%d" % [per["sky"], per["land"], per["sea"], wrong])

	# ③ 純展示：整棵子樹都沒有任何碰撞體
	var phys := _count_physics(zoo)
	_check("zoo_no_physics", phys == 0, "collision 節點=%d" % phys)
	var parts_before: int = game.board.parts.size()
	_check("zoo_board_untouched", game.board.parts.size() == parts_before)

	# ④ 點一下動物 → 直接抓起來（不必拖），而且畫在最上層；放開手指不會落地
	var a = zoo.animals[0]
	var at: Vector2 = (a as Node2D).position
	zoo._press(at)
	zoo._release(at)
	_check("zoo_tap_grabs", zoo.held_node == a, "held=%s" % str(zoo.held_node != null))
	_check("zoo_grab_on_top", (a as Node2D).get_parent() == zoo.c_drag, "parent=%s" % (a as Node2D).get_parent().name)
	_check("zoo_tap_keeps_hold", String(a.state) == "held", "state=%s" % a.state)
	# ⑤ 再點一下 → 放下；落在同一點（自己的棲地）就不會跑走
	var hb0: Rect2 = zoo._habitat(String(DB.def(String(a.id)).get("region", "land")))
	var to0: Vector2 = (a as Node2D).position.move_toward(hb0.get_center(), 40.0)
	zoo._press(to0)
	zoo._release(to0)
	_check("zoo_tap_again_drops", zoo.held_node == null and (a as Node2D).get_parent() != zoo.c_drag)
	_check("zoo_tap_drop_lands", (a as Node2D).position.distance_to(to0) < 14.0,
		"dist=%.1f" % (a as Node2D).position.distance_to(to0))
	_check("zoo_tap_drop_stays", not bool(a.is_homing()), "state=%s" % a.state)

	# ⑥ 游標懸停 0.35 秒 → 彈資訊卡（不凍結、不壓暗，卡片自動躲到動物另一側）
	zoo.close_card()
	var hv = zoo.animals[0]
	zoo.mouse = (hv as Node2D).position
	for i in 26:
		zoo._process(1.0 / 60.0)
	_check("zoo_hover_card", zoo.card_open and zoo.sel_id == String(hv.id), "sel=%s" % zoo.sel_id)
	_check("zoo_hover_no_freeze", not bool(hv.frozen) and float(hv.modulate.r) > 0.95,
		"frozen=%s mod=%.2f" % [str(hv.frozen), float(hv.modulate.r)])
	_check("zoo_hover_card_side", zoo.card_hi == ((hv as Node2D).position.y >= 730.0), "hi=%s" % str(zoo.card_hi))
	_check("zoo_hover_card_avoids", not zoo._card_rect().grow(6.0).has_point((hv as Node2D).position),
		str(zoo._card_rect()))
	zoo.mouse = Vector2(360, 1396)
	zoo._process(1.0 / 60.0)
	_check("zoo_hover_card_closes", not zoo.card_open, "card=%s" % str(zoo.card_open))

	# ⑦ 切清單、篩選、點卡片
	zoo._press(Vector2(zoo.TOG.get_center().x + 40.0, zoo.TOG.get_center().y))
	_check("zoo_list_mode", zoo.mode == "list")
	_check("zoo_list_hides_park", not zoo.c_sky.visible and zoo.list_box.visible)
	var chips: Array = zoo._chip_rects()
	zoo._press((chips[1]["rect"] as Rect2).get_center())
	_check("zoo_filter_sky", zoo.filter == "sky")
	var ids: Array = zoo._list_ids()
	var sky_ok := true
	for id in ids:
		if String(DB.def(String(id)).get("region", "")) != "sky":
			sky_ok = false
	_check("zoo_filter_only_sky", sky_ok and ids.size() > 0, "n=%d" % ids.size())
	var first := String(ids[0])
	zoo._press(zoo._cell_rect(0).get_center())
	_check("zoo_list_click_card", zoo.card_open and zoo.sel_id == first, "sel=%s want=%s" % [zoo.sel_id, first])

	# ⑦ 走動：跑 10 秒模擬（節奏放慢、停頓拉長後，4 秒內大多還站著），位置必須留在他自己的棲地裡、且真的有動
	zoo.close_card()
	zoo._press(Vector2(zoo.TOG.get_center().x - 40.0, zoo.TOG.get_center().y))
	var start: Array = []
	for node in zoo.animals:
		start.append((node as Node2D).position)
	for i in 600:
		for node in zoo.animals:
			node._process(1.0 / 60.0)
	var moved := 0
	var outside := 0
	for k in zoo.animals.size():
		var node = zoo.animals[k]
		var pos: Vector2 = (node as Node2D).position
		if pos.distance_to(start[k]) > 6.0:
			moved += 1
		var b: Rect2 = node.bounds
		if not b.grow(2.0).has_point(pos):
			outside += 1
	_check("zoo_walks", moved >= int(zoo.animals.size() * 0.6), "有動=%d/%d" % [moved, zoo.animals.size()])
	_check("zoo_stays_in_habitat", outside == 0, "越界=%d" % outside)

	# ⑧ 抓起動物：跟著指標、會抖、放到別人家會慢慢跑回去
	var land_node = null
	for node in zoo.animals:
		if String(DB.def(String(node.id)).get("region", "")) == "land":
			land_node = node
			break
	var lp: Vector2 = (land_node as Node2D).position
	zoo._press(lp)
	zoo._release(lp)
	_check("zoo_grabbed", zoo.held_node == land_node, "點一下抓起來（不用拖）")
	_check("zoo_grab_on_top", (land_node as Node2D).get_parent() == zoo.c_drag)
	# 抓在手上就直接彈資訊卡，而且卡片躲到牠的另一側
	zoo._process(1.0 / 60.0)
	_check("zoo_grab_card", zoo.card_open and zoo.sel_id == String(land_node.id) and zoo.peek, "sel=%s" % zoo.sel_id)
	_check("zoo_grab_card_avoids", not zoo._card_rect().grow(6.0).has_point((land_node as Node2D).position),
		str(zoo._card_rect()))
	var drag_to := lp + Vector2(120, -60)
	zoo._drag_update(drag_to)
	for i in 40:
		(land_node as Node2D)._process(1.0 / 60.0)
	var moved_to: Vector2 = (land_node as Node2D).position
	_check("zoo_held_follows", moved_to.distance_to(drag_to) < 24.0, "離指標 %.1f px" % moved_to.distance_to(drag_to))
	_check("zoo_held_wiggles", absf((land_node as Node2D).rotation) > 0.02,
		"rotation=%.3f" % (land_node as Node2D).rotation)
	# 拖到水族館（別人家），再點一下 = 放下 → 慢慢跑回草原
	zoo._drag_update(Vector2(360, 1000))
	zoo._press(Vector2(360, 1000))
	zoo._release(Vector2(360, 1000))
	var back_home := bool(land_node.is_homing())
	_check("zoo_foreign_drop_homing", back_home, "state=%s" % land_node.state)
	_check("zoo_foreign_drop_reparent", (land_node as Node2D).get_parent() == zoo.c_land)
	var frames := 0
	while bool(land_node.is_homing()) and frames < 2000:
		(land_node as Node2D)._process(1.0 / 60.0)
		frames += 1
	var home_pos: Vector2 = (land_node as Node2D).position
	_check("zoo_homing_finishes", not bool(land_node.is_homing()), "%d 幀（%.1f 秒）" % [frames, frames / 60.0])
	_check("zoo_homing_in_habitat", zoo.LAND.grow(6.0).has_point(home_pos), str(home_pos))
	_check("zoo_homing_near_home", home_pos.distance_to((land_node as Node2D).home) <= 6.0)
	_check("zoo_rotation_reset", absf((land_node as Node2D).rotation) < 0.02)

	# 放到自己家 → 留在原地，不跑走（點一下抓、點一下放）
	var again: Vector2 = (land_node as Node2D).position
	zoo._press(again)
	zoo._release(again)
	zoo._drag_update(again + Vector2(40, 0))
	var spot := Vector2(again.x + 60.0, again.y + 30.0)
	zoo._drag_update(spot)
	zoo._press(spot)
	_check("zoo_local_drop_stays", not bool(land_node.is_homing()), "state=%s" % land_node.state)
	_check("zoo_local_drop_moved", (land_node as Node2D).position.distance_to(spot) < 12.0,
		"dist=%.1f" % (land_node as Node2D).position.distance_to(spot))

	# 按住 0.4 秒不動 → 彈資訊卡但不抓（觸控看詳情）；按住一拖 → 立刻抓
	zoo.close_card()
	var lp3: Vector2 = (land_node as Node2D).position
	zoo._press(lp3)
	zoo.mouse = Vector2(-500, -500)   # 模擬觸控：沒有游標懸停，只能靠按住彈卡
	for i in 26:
		zoo._process(1.0 / 60.0)
	_check("zoo_longpress_card", zoo.card_open and zoo.sel_id == String(land_node.id) and zoo.peek,
		"sel=%s" % zoo.sel_id)
	_check("zoo_longpress_no_grab", zoo.held_node == null, "held=%s" % str(zoo.held_node != null))
	zoo._release(lp3)
	_check("zoo_longpress_release_keeps", zoo.held_node == null, "held=%s" % str(zoo.held_node != null))
	for i in 30:
		zoo._process(1.0 / 60.0)
	_check("zoo_longpress_card_pinned", zoo.card_open, "手指離開後卡片要留著")
	for i in 110:
		zoo._process(1.0 / 60.0)
	_check("zoo_longpress_card_fades", not zoo.card_open, "釘住時間過了要自動收")
	zoo._press(lp3)
	for i in 3:
		zoo._process(1.0 / 60.0)
	zoo._drag_update(lp3 + Vector2(46, -18))
	_check("zoo_longpress_drag_grabs", zoo.held_node == land_node, "held=%s" % str(zoo.held_node != null))
	zoo._press(lp3 + Vector2(46, -18))

	# 園區點一下是「抓起來」，不會彈出資訊卡（要看詳情切清單）
	zoo.close_card()
	var tp: Vector2 = (land_node as Node2D).position
	zoo._press(tp)
	zoo._release(tp)
	_check("zoo_park_tap_no_card", not zoo.card_open and zoo.held_node == land_node, "held=%s" % str(zoo.held_node != null))
	zoo._press(tp)
	zoo._release(tp)
	zoo.close_card()

	# ⑨ 同種 >3 隻只畫 3 隻（角標合併）
	game.deck.discard_pile.clear()
	game.hand.clear()
	game.deck.draw_pile = ["armadillo", "armadillo", "armadillo", "armadillo", "armadillo", "armadillo",
		"sparrow", "sparrow", "urchin", "urchin", "urchin", "urchin", "urchin"]
	zoo.rebuild()
	var shown := 0
	for node in zoo.animals:
		if String(node.id) == "armadillo":
			shown += 1
	_check("zoo_cap_same_species", shown == 3, "犰狳顯示=%d（持有 6）" % shown)
	_check("zoo_cap_others", zoo.total_owned() == 13, "總數=%d" % zoo.total_owned())

	# ⑨ 關閉：回到盤面，且盤面零件沒有被動物園動到
	game._zoo_open()
	await get_tree().process_frame
	zoo._press(zoo.BTN_CLOSE.get_center())
	_check("zoo_closes", not zoo.is_open())
	_check("zoo_board_intact", game.board.parts.size() == parts_before)

	# ⑩ 對局中不該開（發射中）
	game.state = "flying"
	game._zoo_open()
	_check("zoo_blocked_in_flight", not zoo.is_open())
	game.state = "build"

	print("ZOO RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()


func _count_physics(n: Node) -> int:
	var c := 0
	if n is CollisionShape2D or n is CollisionObject2D or n is RigidBody2D or n is StaticBody2D:
		c += 1
	for ch in n.get_children():
		c += _count_physics(ch)
	return c
