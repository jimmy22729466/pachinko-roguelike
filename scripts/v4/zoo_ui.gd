extends Node2D

# =====================================================================
# ZooUI：活體動物園背包（v6.8）
#
# 純展示層：只讀 deck / hand 裡的動物清單，畫成三層棲地（鳥園／草原／水族館），
# 不生成任何碰撞體、不改 part_geom 的尺寸，也不影響戰鬥物理。
#
# 版面（720×1430 直式）：
#   頂部狀態列 0～114　｜　鳥園 114～429　｜　草原 429～973　｜　水族館 973～1317
#   ｜　底部提示 1317～1430　（資訊卡從底部滑出，高 448 ≈ 31%）
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const COMIC = preload("res://scripts/v4/comic.gd")
const ZART = preload("res://scripts/v4/zoo_art.gd")
const ZooAnimal = preload("res://scripts/v4/zoo_animal.gd")

var host: Node2D = null
var open := false
var mode := "park"          # park｜list
var filter := "all"         # all｜sky｜land｜sea
var list_scroll := 0.0
var card_t := 0.0           # 資訊卡滑出進度 0～1
var card_open := false
var peek := false           # 這張卡是「看資訊」用：不凍結、不壓暗、不畫選取圈
var card_hi := false        # 卡片靠上半邊（動物在下半部時，卡片才不會蓋住牠）
var dwell := 0.0            # 游標停在同隻動物上的時間
var dwell_id := ""
var mouse := Vector2(-500, -500)
var pending_node = null      # 壓著但還沒放手的那隻（放手＝抓、按住＝看詳情、按住拖＝抓）
var pending_t := 0.0
var pending_look := false    # 按住已經彈過資訊卡：這次放手就不抓
var peek_pin := 0.0          # 長按／觸控彈出的卡片先釘住，手指離開也留一會兒
const HOVER_DELAY := 0.35   # 懸停多久才彈卡（避免掃過去一直閃）
const LONG_PRESS := 0.35    # 按住多久不動算「看詳情」

const BIRD := Rect2(14, 114, 692, 315)
const LAND := Rect2(14, 429, 692, 544)
const SEA := Rect2(14, 973, 692, 344)
const CARD_W := 700.0
const CARD_H_MAX := 430.0
const CARD_H_MIN := 318.0

const BTN_CLOSE := Rect2(646, 20, 56, 56)
const TOG := Rect2(392, 26, 236, 46)     # 左半＝園區、右半＝清單
const CHIP_Y := 124.0
const LIST_TOP := 186.0
const LIST_BOTTOM := 1300.0
const PARK := Rect2(20, 118, 680, 1196)   # 整個園區（跑回家的路上只夾這裡）
const CARD_W_GRID := 336.0
const CARD_H_GRID := 124.0
const GRID_GAP := 20.0

const C_SKY := Color("#8fd0ff")
const C_LAND := Color("#4ecb9a")
const C_LAND_DEEP := Color("#2f9d74")
const C_SEA := Color("#2f74b8")
const C_WOOD := Color("#b07a45")
const C_WOOD_D := Color("#7d5330")
const C_ICE := Color("#d7ecff")
const C_INK := Color("#17142b")

var font: Font = null
var animals: Array = []
var counts: Dictionary = {}
var sel_id := ""
var sel_node = null
var hover_id := ""
var region_label := {"sky": "鳥園", "land": "草原", "sea": "水族館"}
var region_col := {"sky": Color("#8fd0ff"), "land": Color("#4ecb9a"), "sea": Color("#5fb0ff")}

var bg_box: Node2D = null
var ring_box: Node2D = null
var list_box: Node2D = null
var card_box: Node2D = null
var c_sky: Node2D = null
var c_land: Node2D = null
var c_sea: Node2D = null
var c_drag: Node2D = null          # 抓在手上的動物：畫在所有人上面（卡片仍在它之上）
var c_hold: Node2D = null          # 抓取提示膠囊（在動物之上、卡片之下）

var press_pos := Vector2.ZERO
var press_node = null              # 舊拖曳流程保留（清單／卡片仍會用到）
var held_node = null               # 正在手上的那隻
var hold_off := Vector2.ZERO       # 抓起來時的位置偏移（點邊緣不會被吸到正中央）
const DRAG_THRESH := 12.0          # 保留給舊行為判定的門檻
var drag_card := false
var drag_list := false
var drag_from := 0.0

var rng := RandomNumberGenerator.new()
var sky_bands: Array = []     # 棲架：排場時算好就固定，動畫不會把木頭抖來抖去
var sea_bands: Array = []     # 冰塊浮台：同上


func _ready() -> void:
	rng.seed = 6801
	_build_nodes()
	visible = false
	set_process(false)


func _build_nodes() -> void:
	bg_box = _mk_box("bg")
	ring_box = _mk_box("ring")
	c_sky = _mk_sort()
	c_land = _mk_sort()
	c_sea = _mk_sort()
	c_drag = SortBox.new()
	add_child(c_drag)
	c_hold = _mk_box("hold")     # 抓在手上的提示膠囊：畫在所有動物之上，不會被鄰居蓋住
	list_box = _mk_box("list")
	card_box = _mk_box("card")


func _mk_box(kind: String) -> Node2D:
	var b := DrawBox.new()
	b.zb = self
	b.kind = kind
	add_child(b)
	return b


func _mk_sort() -> Node2D:
	var n := SortBox.new()
	n.y_sort_enabled = true
	add_child(n)
	return n


# 動物容器：自己的 _draw 在所有子節點之前，用來先鋪完整群動物的影子
class SortBox extends Node2D:
	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		for n in get_children():
			if n.visible:
				n.paint_shadow(self)


class DrawBox extends Node2D:
	var zb = null
	var kind := ""

	func _draw() -> void:
		if zb != null:
			zb.paint_box(kind, self)


# ---------------------------------------------------------------- 開關
func is_open() -> bool:
	return open


func open_zoo() -> void:
	if font == null:
		font = host._get_ui_font()
	open = true
	visible = true
	mode = "park"
	filter = "all"
	list_scroll = 0.0
	card_open = false
	card_t = 0.0
	peek = false
	card_hi = false
	dwell = 0.0
	dwell_id = ""
	mouse = Vector2(-500, -500)
	pending_node = null
	pending_look = false
	pending_t = 0.0
	sel_id = ""
	sel_node = null
	rebuild()
	set_process(true)
	_apply_visibility()
	queue_redraw()


func close() -> void:
	# 手上還抓著東西就順手放回牠自己的棲地，不要留一隻懸在半空
	if held_node != null and is_instance_valid(held_node):
		var n = held_node
		held_node = null
		var rg := String(DB.def(String(n.id)).get("region", ""))
		(n as Node2D).drop((n as Node2D).home, true)
		(n as Node2D).get_parent().remove_child(n)
		_habitat_node(rg).add_child(n)
	pending_node = null
	pending_look = false
	open = false
	visible = false
	card_open = false
	peek = false
	dwell = 0.0
	dwell_id = ""
	sel_id = ""
	sel_node = null
	set_process(false)


func _process(delta: float) -> void:
	if not open:
		return
	_tick_peek(delta)
	var goal := 1.0 if card_open else 0.0
	card_t = move_toward(card_t, goal, delta * 6.5)
	queue_redraw()
	for b in [bg_box, ring_box, c_hold, list_box, card_box]:
		if b != null and (b as Node2D).visible:
			(b as Node2D).queue_redraw()


# 懸停／抓在手上都會彈資訊卡（peek）：卡片自動躲到動物的另一側，不會蓋住牠
func _tick_peek(delta: float) -> void:
	peek_pin = maxf(0.0, peek_pin - delta)
	if mode != "park":
		return
	# 壓著動物不動：撐到長按就彈卡（觸控沒有游標懸停，靠這條看詳情）
	if pending_node != null and is_instance_valid(pending_node) and not pending_look:
		pending_t += delta
		if pending_t >= LONG_PRESS:
			pending_look = true
			peek_pin = 1.2
			_peek(pending_node)
	if held_node != null and is_instance_valid(held_node):
		var hi := (held_node as Node2D).position.y >= 730.0
		if not card_open or not peek or sel_id != String(held_node.id) or card_hi != hi:
			sel_id = String(held_node.id)
			sel_node = null
			peek = true
			card_open = true
			card_hi = hi
			queue_redraw()
		return
	var hov = _hit_animal(mouse)
	if hov == null:
		if card_open and peek and peek_pin <= 0.0 and pending_node == null:
			close_card()
		dwell = 0.0
		dwell_id = ""
		return
	var id := String(hov.id)
	if id != dwell_id:
		dwell_id = id
		dwell = 0.0
		if card_open and peek:
			# 卡片已經開著就無縫換成新的一隻，不用再等延遲
			_peek(hov)
			dwell = HOVER_DELAY
		return
	dwell += delta
	if dwell >= HOVER_DELAY and not card_open:
		_peek(hov)


func _peek(node) -> void:
	sel_id = String(node.id)
	sel_node = null
	peek = true
	card_open = true
	card_hi = (node as Node2D).position.y >= 730.0
	queue_redraw()


# ---------------------------------------------------------------- 持有清單
func rebuild() -> void:
	counts = _owned_counts()
	for c in [c_sky, c_land, c_sea, c_drag]:
		for ch in (c as Node2D).get_children():
			ch.queue_free()
	animals.clear()
	sel_node = null
	press_node = null
	held_node = null
	pending_node = null
	pending_look = false
	sky_bands.clear()
	sea_bands.clear()
	var idx := 0
	# 先算每一區要幾隻，才知道怎麼排
	for rg in ["sky", "land", "sea"]:
		var ids := _ids_in(rg)
		var items: Array = []
		for id in ids:
			var d: Dictionary = DB.def(String(id))
			var shown := mini(int(counts.get(id, 0)), 3)
			for k in shown:
				var bsz := ZART.zoo_size(d) * _over_pad(d)
				items.append({"id": String(id), "sz": bsz * _k_of(rg), "big": bsz.y})
		items.sort_custom(func(a, b): return float(a["big"]) > float(b["big"]))
		var box: Rect2 = _habitat(rg)
		var area := _usable(rg, box)
		var packed := _pack(items, area)
		var nodes: Array = []
		var slots: Array = packed["slots"]
		var cells: Array = packed["cells"]
		var s: float = packed["s"]
		for i in items.size():
			var it: Dictionary = items[i]
			var d2: Dictionary = DB.def(String(it["id"]))
			var node = ZooAnimal.new()
			var at: Vector2 = slots[i] + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-3.0, 3.0))
			node.setup(String(it["id"]), d2, at, _k_of(rg) * s, area.grow(-6.0),
				_tempo_of(String(it["id"]), d2), 900 + idx * 37)
			node.set_territory((cells[i] as Rect2).grow(2.0))
			node.set_park(PARK)
			(c_sky if rg == "sky" else c_land if rg == "land" else c_sea).add_child(node)
			nodes.append(node)
			animals.append(node)
			idx += 1
			if rg == "sky":
				_merge_band(sky_bands, node.home_span(22.0), 24.0)
			elif rg == "sea":
				_merge_band(sea_bands, node.home_span(26.0), 20.0)
		for node in nodes:
			var same: Array = []
			for other in nodes:
				if other != node and String(other.id) == String(node.id):
					same.append(other)
			node.set_peers(same)


# 排場時把「同一排」的動物合成一條棲架／冰台（span＝[x0, x1, 腳底 y]）
func _merge_band(bands: Array, span: Array, bucket: float) -> void:
	var key := roundf(float(span[2]) / bucket)
	for b in bands:
		if absf(float(b["key"]) - key) <= 1.0:
			b["x0"] = minf(float(b["x0"]), float(span[0]))
			b["x1"] = maxf(float(b["x1"]), float(span[1]))
			b["y"] = lerpf(float(b["y"]), float(span[2]), 0.35)
			return
	bands.append({"key": key, "y": float(span[2]), "x0": float(span[0]), "x1": float(span[1])})


# 可擺放的範圍：扣掉上緣的標籤帶、草原的籬笆、水族館的冰面與底部的草／氣泡
func _usable(rg: String, box: Rect2) -> Rect2:
	match rg:
		"sky":
			return Rect2(box.position + Vector2(20, 70), Vector2(box.size.x - 40.0, box.size.y - 96.0))
		"sea":
			return Rect2(box.position + Vector2(20, 70), Vector2(box.size.x - 40.0, box.size.y - 92.0))
	return Rect2(box.position + Vector2(20, 118), Vector2(box.size.x - 40.0, box.size.y - 156.0))


# 排場：一排一排往右塞（大的先排），塞不下就換排；找出「塞得進去而且最大」的尺寸，
# 再把各排平均鋪滿整個棲地（上下留一樣的白、左右也一樣），不會全部黏在最上面。
func _pack(items: Array, area: Rect2) -> Dictionary:
	var lo := 0.42
	var hi := 2.6
	var best := _try_pack(items, area, lo)
	if bool(best["ok"]):
		for i in 16:
			var mid := (lo + hi) * 0.5
			var r := _try_pack(items, area, mid)
			if bool(r["ok"]):
				best = r
				lo = mid
			else:
				hi = mid
	return _justify(best, area)


func _try_pack(items: Array, area: Rect2, s: float) -> Dictionary:
	var pad := 22.0
	var rows: Array = []
	var cur := {"x": 0.0, "h": 0.0, "items": []}
	for it in items:
		var w: float = float((it["sz"] as Vector2).x) * s
		var h: float = float((it["sz"] as Vector2).y) * s
		if not (cur["items"] as Array).is_empty() and float(cur["x"]) + w > area.size.x:
			rows.append(cur)
			cur = {"x": 0.0, "h": 0.0, "items": []}
		(cur["items"] as Array).append({"w": w, "h": h, "x": float(cur["x"])})
		cur["x"] = float(cur["x"]) + w + pad
		cur["h"] = maxf(float(cur["h"]), h)
	rows.append(cur)
	var need := 0.0
	for r in rows:
		need += float(r["h"])
	need += pad * float(maxi(0, rows.size() - 1))
	return {"ok": need <= area.size.y, "s": s, "rows": rows, "need": need}


func _justify(packed: Dictionary, area: Rect2) -> Dictionary:
	var rows: Array = packed["rows"]
	var s: float = packed["s"]
	var pad := 22.0
	var need: float = packed["need"]
	var n := maxi(1, rows.size())
	var gap := maxf(4.0, (area.size.y - need) / float(n + 1))
	var slots: Array = []
	var cells: Array = []
	var y := area.position.y + gap
	for r in rows:
		var its: Array = r["items"]
		var used := 0.0
		for it in its:
			used += float(it["w"])
		used += pad * float(maxi(0, its.size() - 1))
		var xgap := (area.size.x - used) / float(its.size() + 1) if its.size() > 0 else 0.0
		xgap = clampf(xgap, 0.0, 54.0)
		var x := area.position.x + (area.size.x - used - xgap * float(maxi(0, its.size() - 1))) * 0.5
		for it in its:
			var w: float = it["w"]
			var h: float = it["h"]
			slots.append(Vector2(x + w * 0.5, y + (float(r["h"]) - h) * 0.5 + h * 0.5))
			cells.append(Rect2(x, y + (float(r["h"]) - h) * 0.5, w, h))
			x += w + xgap
		y += float(r["h"]) + gap
	return {"s": s, "slots": slots, "cells": cells}


func _owned_counts() -> Dictionary:
	var c := {}
	for id in host.deck.draw_pile:
		_bump(c, String(id))
	for id in host.deck.discard_pile:
		_bump(c, String(id))
	for h in host.hand:
		_bump(c, String(h["id"]))
	return c


func _bump(c: Dictionary, id: String) -> void:
	if id == "":
		return
	var d: Dictionary = DB.def(id)
	if d.is_empty() or bool(d.get("hazard", false)):
		return
	var rg := String(d.get("region", ""))
	if not region_label.has(rg):
		return
	c[id] = int(c.get(id, 0)) + 1


func total_owned() -> int:
	var n := 0
	for id in counts:
		n += int(counts[id])
	return n


func _ids_in(rg: String) -> Array:
	var out: Array = []
	for id in counts.keys():
		var d: Dictionary = DB.def(String(id))
		if String(d.get("region", "")) == rg:
			out.append(String(id))
	var me := self
	out.sort_custom(func(a, b): return me._sort_key(a) < me._sort_key(b))
	return out


func _sort_key(id: String) -> String:
	var d: Dictionary = DB.def(id)
	var area := int(d.get("w", 1)) * int(d.get("h", 1))
	return "%d_%02d_%s" % [_rar_rank(String(d.get("rarity", "common"))), 99 - area, id]


func _rar_rank(r: String) -> int:
	match r:
		"legend":
			return 0
		"epic":
			return 1
		"rare":
			return 2
	return 3


func _habitat(rg: String) -> Rect2:
	match rg:
		"sky":
			return BIRD
		"sea":
			return SEA
	return LAND


func _k_of(rg: String) -> float:
	return 1.18 if rg == "sky" else 1.30


# 各種零件的畫法會超出「佔格框」（洞口台、場地牌、多邊形…），排場時先放大外框，
# 才不會兩隻疊在一起
func _over_pad(d: Dictionary) -> float:
	if String(d.get("sprite", "")) != "":
		return 1.18
	match String(d.get("shape", "circle")):
		"zone":
			return 1.55
		"field":
			return 1.32
		"poly":
			return 1.34
		"arc", "rotor":
			return 1.22
		"badge":
			return 1.30
		"rect":
			return 1.10
	return 1.18


# 展示節奏：v6.9 起改用 ZooArt.tempo_of（園區與擺放中的候選動物共用同一套來源）
func _tempo_of(id: String, d: Dictionary) -> Dictionary:
	return ZART.tempo_of(id, d)


# ---------------------------------------------------------------- 輸入
func input_event(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ESCAPE or ev.keycode == KEY_Z:
			if card_open:
				close_card()
			else:
				close()
		return
	if ev is InputEventMouseButton:
		var p := _pos(ev)
		mouse = p
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				press_pos = p
				_press(p)
			else:
				_release(p)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			list_scroll = clampf(list_scroll - 96.0, 0.0, _scroll_max())
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			list_scroll = clampf(list_scroll + 96.0, 0.0, _scroll_max())
		return
	if ev is InputEventMouseMotion:
		var q := _pos(ev)
		mouse = q
		if held_node != null or pending_node != null:
			_drag_update(q)
			return
		if drag_card:
			if q.y - press_pos.y > 40.0:
				close_card()
				drag_card = false
		elif drag_list and mode == "list":
			list_scroll = clampf(drag_from - (q.y - press_pos.y), 0.0, _scroll_max())
		else:
			_pointer(q)


func _pos(ev: InputEventMouse) -> Vector2:
	if host == null:
		return ev.position
	return host.get_canvas_transform().affine_inverse() * ev.position


func _press(p: Vector2) -> void:
	if BTN_CLOSE.has_point(p):
		close()
		return
	if TOG.has_point(p):
		# 手上還抓著就先原地放下，切到清單不會把牠留在半空中
		if held_node != null and is_instance_valid(held_node):
			_drop((held_node as Node2D).position)
		mode = "list" if p.x > TOG.get_center().x else "park"
		if mode == "list":
			list_scroll = 0.0
		close_card()
		_apply_visibility()
		return
	if mode == "list":
		for key in _chip_rects():
			if (key["rect"] as Rect2).has_point(p):
				filter = String(key["key"])
				list_scroll = 0.0
				return
	# 手上還抓著一隻：這一點就是「放下」（卡片開著也照放，不讓卡片吃掉手勢）
	if held_node != null and is_instance_valid(held_node):
		_drop(p)
		return
	if card_open:
		if _card_close_rect().has_point(p):
			close_card()
			return
		if _card_rect().has_point(p):
			drag_card = true
			return
		# 卡片外：園區這一指直接點抓動物（資訊卡會自己換成新的一隻），清單則收起
		if mode != "park":
			close_card()
	if mode == "park":
		# 壓在動物上先「待命」：放手＝抓起來（點一下抓），按住 0.35 秒不動＝看詳情，按住就拖＝抓
		var n := _hit_animal(p)
		if n != null:
			pending_node = n
			pending_t = 0.0
			pending_look = false
			press_pos = p
			mouse = p
		elif card_open:
			close_card()
		return
	drag_list = true
	drag_from = list_scroll
	var id := _hit_list_card(p)
	if id != "":
		_select_by_id(id)


func _release(p: Vector2) -> void:
	# 抓在手上的動物「放開手指」不會落地：要再點一下才會放下（點一下抓、再點一下放）
	# 壓著動物沒拖就放手＝抓起來；按住看過資訊卡（pending_look）就不抓
	if pending_node != null:
		var n = pending_node
		var look := pending_look
		pending_node = null
		pending_look = false
		pending_t = 0.0
		if look:
			peek_pin = 1.6
		elif is_instance_valid(n) and mode == "park":
			_grab(n, p)
	drag_card = false
	drag_list = false
	press_node = null


# ---------------------------------------------------------------- 抓起／放下
func _grab(node, p: Vector2) -> void:
	press_node = null
	if card_open and not peek:
		close_card()
	held_node = node
	# 抓的位置保留一點偏移，點在動物邊緣時不會突然被吸到正中央
	hold_off = ((node as Node2D).position - p).limit_length(18.0)
	(node as Node2D).grab((node as Node2D).position)
	(node as Node2D).get_parent().remove_child(node)
	c_drag.add_child(node)
	queue_redraw()


func _drop(p: Vector2) -> void:
	var node = held_node
	held_node = null
	press_node = null
	pending_node = null
	pending_look = false
	if node == null or not is_instance_valid(node):
		hold_off = Vector2.ZERO
		return
	var q := p + hold_off
	hold_off = Vector2.ZERO
	var rg := String(DB.def(String(node.id)).get("region", ""))
	var inside := _habitat(rg).has_point(q)
	(node as Node2D).drop(q, inside)
	# 回到自己的棲地容器，跑回家時才會照 Y-Sort 跟同伴排前後
	var dst: Node2D = _habitat_node(rg)
	(node as Node2D).get_parent().remove_child(node)
	dst.add_child(node)
	queue_redraw()


# 抓著的時候：跟著指標／手指走
func _drag_update(p: Vector2) -> void:
	# 壓著動物一移動超過門檻＝立刻抓起來（長按看卡片的途中想抓也抓得動）
	if pending_node != null and is_instance_valid(pending_node):
		if p.distance_to(press_pos) > DRAG_THRESH:
			var n = pending_node
			pending_node = null
			pending_look = false
			pending_t = 0.0
			_grab(n, p)
	if held_node != null and is_instance_valid(held_node):
		(held_node as Node2D).drag_to(p + hold_off)


func held_habitat() -> Rect2:
	if held_node == null or not is_instance_valid(held_node):
		return Rect2()
	return _habitat(String(DB.def(String(held_node.id)).get("region", "land")))


func held_outside() -> bool:
	if held_node == null or not is_instance_valid(held_node):
		return false
	return not held_habitat().has_point((held_node as Node2D).position)


func _habitat_node(rg: String) -> Node2D:
	if rg == "sky":
		return c_sky
	if rg == "sea":
		return c_sea
	return c_land


func _pointer(p: Vector2) -> void:
	hover_id = ""
	if mode == "park":
		var node = _hit_animal(p)
		if node != null:
			hover_id = String(node.id)
	elif mode == "list":
		hover_id = _hit_list_card(p)


func _hit_animal(p: Vector2) -> Node2D:
	var best = null
	var bd := 1e9
	for node in animals:
		if not is_instance_valid(node):
			continue
		var r: float = node.hit_radius()
		var dd: float = p.distance_to((node as Node2D).position)
		if dd <= r and dd < bd:
			bd = dd
			best = node
	return best


func _select(node) -> void:
	sel_id = String(node.id)
	sel_node = node
	peek = false
	card_hi = false
	card_open = true
	for a in animals:
		(a as Node2D).set_selected(a == node)
		(a as Node2D).set_frozen(a == node)
		(a as Node2D).modulate = Color(1, 1, 1, 1) if a == node else Color(0.7, 0.7, 0.7, 1)
	queue_redraw()


func _select_by_id(id: String) -> void:
	sel_id = id
	sel_node = null
	peek = false
	card_hi = false
	card_open = true
	for a in animals:
		(a as Node2D).set_selected(String((a as Node2D).id) == id)
		(a as Node2D).set_frozen(false)
		(a as Node2D).modulate = Color(0.7, 0.7, 0.7, 1)
	queue_redraw()


func close_card() -> void:
	card_open = false
	peek = false
	peek_pin = 0.0
	sel_id = ""
	sel_node = null
	dwell = 0.0
	dwell_id = ""
	for a in animals:
		(a as Node2D).set_selected(false)
		(a as Node2D).set_frozen(false)
		(a as Node2D).modulate = Color(1, 1, 1, 1)
	queue_redraw()


func _apply_visibility() -> void:
	var park := mode == "park"
	for c in [c_sky, c_land, c_sea, c_drag, c_hold]:
		(c as Node2D).visible = park
	ring_box.visible = park
	list_box.visible = not park


# ---------------------------------------------------------------- 繪製
func _draw() -> void:
	if not open:
		return
	_paint_bg(self)
	if mode == "park":
		_paint_park(self)


func paint_box(which: String, ci: CanvasItem) -> void:
	match which:
		"ring":
			_paint_ring(ci)
		"hold":
			_paint_hold(ci)
		"list":
			_paint_list(ci)
		"card":
			_paint_card(ci)


func _paint_bg(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 720, 1430), Color("#120f24"))
	var top := Rect2(12, 10, 696, 94)
	COMIC.rrect(ci, Rect2(top.position + Vector2(0, 5), top.size), 22.0, Color(0.03, 0.02, 0.06, 0.55))
	COMIC.rrect(ci, top, 22.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, top, 22.0, C_INK, 5.0)
	COMIC.text(ci, font, Vector2(36, 62), "動物園", 32, C_INK, 0.0)
	var n := total_owned()
	COMIC.text(ci, font, Vector2(152, 60), "共 %d 隻・%d 種" % [n, counts.size()], 15, Color("#6b5f8e"), 0.0)
	# 園區／清單 兩段式切換
	var left := Rect2(TOG.position, Vector2(TOG.size.x * 0.5, TOG.size.y))
	var right := Rect2(TOG.position + Vector2(TOG.size.x * 0.5, 0), Vector2(TOG.size.x * 0.5, TOG.size.y))
	var park_on := mode == "park"
	COMIC.rrect(ci, TOG, 23.0, Color("#dcd6ea"))
	COMIC.rrect(ci, left if park_on else right, 23.0, COMIC.RED)
	COMIC.rrect_outline(ci, TOG, 23.0, C_INK, 4.0)
	COMIC.ctext(ci, font, left.get_center().x, left.get_center().y + 7, "園區", 18,
		COMIC.CREAM if park_on else C_INK, 0.0)
	COMIC.ctext(ci, font, right.get_center().x, right.get_center().y + 7, "清單", 18,
		C_INK if park_on else COMIC.CREAM, 0.0)
	# 關閉 X
	ci.draw_circle(BTN_CLOSE.get_center() + Vector2(4, 5), 30.0, Color(0.03, 0.02, 0.06, 0.45))
	COMIC.disc(ci, BTN_CLOSE.get_center(), 26.0, COMIC.CREAM, 4.5)
	ci.draw_line(BTN_CLOSE.position + Vector2(18, 18), BTN_CLOSE.end - Vector2(18, 18), C_INK, 5.0)
	ci.draw_line(Vector2(BTN_CLOSE.end.x - 18, BTN_CLOSE.position.y + 18),
		Vector2(BTN_CLOSE.position.x + 18, BTN_CLOSE.end.y - 18), C_INK, 5.0)


func _paint_park(ci: CanvasItem) -> void:
	_habitat_sky(ci, BIRD)
	_habitat_land(ci, LAND)
	_habitat_sea(ci, SEA)
	COMIC.ctext(ci, font, 360, 1372, "點一下抓起　·　再點一下放下　·　按住看詳情　·　Z 或 X 關閉", 15,
		Color(0.86, 0.85, 0.94, 0.72), 0.0)


func _habitat_frame(ci: CanvasItem, r: Rect2, bg: Color) -> void:
	COMIC.rrect(ci, r, 24.0, bg)
	COMIC.rrect_outline(ci, r, 24.0, C_INK, 5.0)


func _tag(ci: CanvasItem, at: Vector2, label: String, sub: String, col: Color) -> void:
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var box := Rect2(at, Vector2(w + 104.0, 34.0))
	COMIC.rrect(ci, box, 12.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, box, 12.0, C_INK, 3.0)
	ci.draw_circle(at + Vector2(18, 17), 7.5, col)
	ci.draw_circle(at + Vector2(18, 17), 7.5, col)
	COMIC.text(ci, font, at + Vector2(32, 25), label, 20, C_INK, 0.0)
	COMIC.text(ci, font, at + Vector2(w + 44, 24), sub, 13, Color("#7b6f9c"), 0.0)


func _habitat_sky(ci: CanvasItem, r: Rect2) -> void:
	_habitat_frame(ci, r, C_SKY)
	for c in [Vector2(r.position.x + 120, r.position.y + 52), Vector2(r.end.x - 170, r.position.y + 38),
			Vector2(r.position.x + 420, r.position.y + 70)]:
		ci.draw_circle(c, 24.0, Color(1, 1, 1, 0.50))
		ci.draw_circle(c + Vector2(24, 6), 17.0, Color(1, 1, 1, 0.50))
		ci.draw_circle(c + Vector2(-24, 8), 15.0, Color(1, 1, 1, 0.50))
	# 橫向木頭棲架：直接畫在「鳥的腳底那一排」，鳥才是站在棲架上
	var bands := sky_bands
	if bands.is_empty():
		bands.append({"y": r.position.y + 132.0, "x0": r.position.x + 60.0, "x1": r.end.x - 90.0})
	for b in bands:
		var bar := Rect2(float(b["x0"]), float(b["y"]) - 5.0, maxf(80.0, float(b["x1"]) - float(b["x0"])), 16.0)
		bar.position.x = clampf(bar.position.x, r.position.x + 26.0, r.end.x - 26.0 - bar.size.x)
		COMIC.rrect(ci, Rect2(bar.position + Vector2(3, 4), bar.size), 8.0, Color(0.05, 0.04, 0.08, 0.20))
		COMIC.rrect(ci, bar, 8.0, C_WOOD)
		COMIC.rrect_outline(ci, bar, 8.0, C_INK, 3.0)
		ci.draw_line(bar.position + Vector2(8, 14), bar.position + Vector2(8, 26), C_WOOD_D, 5.0)
		ci.draw_line(Vector2(bar.end.x - 8, bar.position.y + 14),
			Vector2(bar.end.x - 8, bar.position.y + 26), C_WOOD_D, 5.0)
	_tag(ci, r.position + Vector2(18, 14), "鳥園", "天空區", Color("#ffd23f"))


func _habitat_land(ci: CanvasItem, r: Rect2) -> void:
	_habitat_frame(ci, r, C_LAND)
	ci.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4.0, 92.0)), C_LAND_DEEP)
	var fy := r.position.y + 96.0
	var x := r.position.x + 40.0
	while x < r.end.x - 30.0:
		var post := Rect2(x, fy - 36.0, 13.0, 42.0)
		COMIC.rrect(ci, post, 4.0, C_WOOD)
		COMIC.rrect_outline(ci, post, 4.0, C_INK, 2.5)
		x += 78.0
	for k in 2:
		var ry := fy - 27.0 + float(k) * 15.0
		ci.draw_line(Vector2(r.position.x + 34.0, ry), Vector2(r.end.x - 30.0, ry), C_INK, 9.0)
		ci.draw_line(Vector2(r.position.x + 34.0, ry), Vector2(r.end.x - 30.0, ry), C_WOOD, 5.0)
	for k in 14:
		var gx := r.position.x + 30.0 + float(k) * (r.size.x - 60.0) / 13.0
		var gy := r.end.y - 18.0 - float(k % 2) * 9.0
		COMIC.poly(ci, PackedVector2Array([Vector2(gx, gy), Vector2(gx + 5.0, gy - 14.0),
			Vector2(gx + 10.0, gy)]), Color("#2f9d74"), 2.0)
	_tag(ci, r.position + Vector2(18, 14), "草原", "陸地區", Color("#ff8a3d"))


func _habitat_sea(ci: CanvasItem, r: Rect2) -> void:
	_habitat_frame(ci, r, C_SEA)
	ci.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4.0, 52.0)), Color(0.55, 0.85, 1.0, 0.20))
	for k in 16:
		var bx := r.position.x + 26.0 + float((k * 97) % int(r.size.x - 52.0))
		var by := r.position.y + 70.0 + float((k * 137) % int(r.size.y - 110.0))
		ci.draw_circle(Vector2(bx, by), 3.0 + float(k % 3), Color(1, 1, 1, 0.16))
	for q in [Rect2(r.position.x + 60.0, r.end.y - 92.0, 190.0, 32.0),
			Rect2(r.end.x - 300.0, r.end.y - 138.0, 210.0, 30.0)]:
		COMIC.rrect(ci, Rect2(q.position + Vector2(3, 5), q.size), 12.0, Color(0.05, 0.10, 0.18, 0.32))
		COMIC.rrect(ci, q, 12.0, C_ICE)
		COMIC.rrect_outline(ci, q, 12.0, C_INK, 3.0)
	# 冰塊浮台：畫在每隻海洋動物的腳底那一帶，動物看起來是站／趴在冰上
	for b in sea_bands:
		var w := maxf(96.0, float(b["x1"]) - float(b["x0"]))
		var slab := Rect2(float(b["x0"]) - 8.0, float(b["y"]) - 11.0, w, 27.0)
		slab.position.x = clampf(slab.position.x, r.position.x + 22.0, r.end.x - 22.0 - slab.size.x)
		slab.position.y = clampf(slab.position.y, r.position.y + 64.0, r.end.y - 40.0)
		COMIC.rrect(ci, Rect2(slab.position + Vector2(3, 5), slab.size), 12.0, Color(0.05, 0.10, 0.18, 0.34))
		COMIC.rrect(ci, slab, 12.0, C_ICE)
		COMIC.rrect_outline(ci, slab, 12.0, C_INK, 3.0)
		ci.draw_line(slab.position + Vector2(14, 8), slab.position + Vector2(slab.size.x * 0.45, 8),
			Color(0.42, 0.62, 0.85, 0.55), 2.5)
	_tag(ci, r.position + Vector2(18, 14), "水族館", "海洋區", Color("#8fd0ff"))


func _paint_ring(ci: CanvasItem) -> void:
	# 抓著動物時：牠自己的棲地整區亮起來；放到別人家的話轉紅
	if held_node != null and is_instance_valid(held_node):
		var hb := held_habitat()
		if hb.size.x > 0.0:
			var outside := not hb.has_point((held_node as Node2D).position)
			var pulse2 := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 180.0)
			var col := Color(1.0, 0.42, 0.35, 0.55 + 0.35 * pulse2) if outside \
				else Color(0.55, 1.0, 0.62, 0.35 + 0.30 * pulse2)
			ci.draw_rect(hb, Color(col.r, col.g, col.b, 0.10), true)
			ci.draw_rect(hb, col, false, 4.0)
	if sel_node == null or not is_instance_valid(sel_node):
		return
	var node = sel_node
	var f: Vector2 = ZART.foot_px(DB.def(String(node.id)))
	var at: Vector2 = (node as Node2D).position + Vector2(0, f.y * 0.5 * float(node.base_k) * 1.04)
	var rw: float = maxf(26.0, f.x * 0.60 * float(node.base_k))
	var pulse := 1.0 + 0.06 * sin(Time.get_ticks_msec() / 170.0)
	ci.draw_set_transform(at, 0.0, Vector2(1.0, 0.34))
	ci.draw_arc(Vector2.ZERO, rw * pulse, 0.0, TAU, 40, Color(1.0, 0.82, 0.25, 0.95), 6.0)
	ci.draw_arc(Vector2.ZERO, rw * pulse + 7.0, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.80), 3.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 抓取提示膠囊：畫在動物之上（c_hold），不會被隔壁的動物壓住
func _paint_hold(ci: CanvasItem) -> void:
	if held_node == null or not is_instance_valid(held_node):
		return
	var rg := String(DB.def(String(held_node.id)).get("region", "land"))
	var outside := not held_habitat().has_point((held_node as Node2D).position)
	var msg := "再點一下放下"
	if outside:
		msg = "再點一下放下，牠會自己走回" + String(region_label.get(rg, ""))
	var hp: Vector2 = (held_node as Node2D).position
	var lift := maxf(104.0, float((held_node as Node2D).hit_radius()) + 62.0)
	var ty := clampf(hp.y - lift, 150.0, 1230.0)
	var tw := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var pill := Rect2(hp.x - tw * 0.5 - 14.0, ty - 23.0, tw + 28.0, 34.0)
	pill.position.x = clampf(pill.position.x, 16.0, 704.0 - pill.size.x)
	COMIC.rrect(ci, pill, 12.0, Color(0.08, 0.05, 0.14, 0.82))
	var edge := Color(1.0, 0.72, 0.45, 0.92) if outside else Color(0.62, 1.0, 0.70, 0.72)
	COMIC.rrect_outline(ci, pill, 12.0, edge, 2.5)
	COMIC.ctext(ci, font, pill.get_center().x, pill.get_center().y + 6.0, msg, 17,
		Color(1.0, 0.95, 0.82, 0.98), 0.0)


# ---------------------------------------------------------------- 清單
func _chip_rects() -> Array:
	var out: Array = []
	var keys := [["all", "全部"], ["sky", "鳥園"], ["land", "草原"], ["sea", "水族館"]]
	var x := 16.0
	for k in keys:
		var w := font.get_string_size(String(k[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 42.0
		out.append({"key": k[0], "rect": Rect2(x, CHIP_Y, w, 44.0), "label": k[1]})
		x += w + 12.0
	return out


func _list_ids() -> Array:
	var out: Array = []
	for id in counts.keys():
		var rg := String(DB.def(String(id)).get("region", ""))
		if filter != "all" and rg != filter:
			continue
		out.append(String(id))
	var me := self
	out.sort_custom(func(a, b): return me._sort_key(a) < me._sort_key(b))
	return out


func _cell_rect(i: int) -> Rect2:
	var col := i % 2
	var row := i / 2
	return Rect2(16.0 + float(col) * (CARD_W_GRID + GRID_GAP),
		LIST_TOP + float(row) * (CARD_H_GRID + 14.0) - list_scroll, CARD_W_GRID, CARD_H_GRID)


func _scroll_max() -> float:
	var rows := int(ceil(float(_list_ids().size()) / 2.0))
	var h := float(rows) * (CARD_H_GRID + 14.0)
	return maxf(0.0, h - (LIST_BOTTOM - LIST_TOP) + 12.0)


func _hit_list_card(p: Vector2) -> String:
	if p.y < LIST_TOP or p.y > LIST_BOTTOM:
		return ""
	var ids := _list_ids()
	for i in ids.size():
		if _cell_rect(i).has_point(p):
			return String(ids[i])
	return ""


func _paint_list(ci: CanvasItem) -> void:
	for k in _chip_rects():
		var on := String(k["key"]) == filter
		var r: Rect2 = k["rect"]
		COMIC.rrect(ci, r, 14.0, COMIC.RED if on else Color("#2a2344"))
		COMIC.rrect_outline(ci, r, 14.0, C_INK, 3.5)
		COMIC.ctext(ci, font, r.get_center().x, r.get_center().y + 6, String(k["label"]), 17,
			COMIC.CREAM if on else Color(0.82, 0.80, 0.9, 0.9), 0.0)
	var ids := _list_ids()
	for i in ids.size():
		var r := _cell_rect(i)
		if r.end.y < LIST_TOP or r.position.y > LIST_BOTTOM:
			continue
		_card_row(ci, r, String(ids[i]))
	if ids.is_empty():
		COMIC.ctext(ci, font, 360, LIST_TOP + 160, "這一區還沒有動物", 20, Color(0.8, 0.78, 0.9, 0.7), 0.0)
	var sm := _scroll_max()
	if sm > 0.0:
		var track := Rect2(706.0, LIST_TOP, 8.0, LIST_BOTTOM - LIST_TOP)
		ci.draw_rect(track, Color(1, 1, 1, 0.10))
		var frac := (LIST_BOTTOM - LIST_TOP) / (LIST_BOTTOM - LIST_TOP + sm)
		var kh := maxf(40.0, track.size.y * frac)
		var ky := track.position.y + (track.size.y - kh) * clampf(list_scroll / sm, 0.0, 1.0)
		ci.draw_rect(Rect2(track.position.x, ky, 8.0, kh), Color(1, 1, 1, 0.45))


func _card_row(ci: CanvasItem, r: Rect2, id: String) -> void:
	var d: Dictionary = DB.def(id)
	var rg := String(d.get("region", "land"))
	var name := String(d.get("name", id))
	COMIC.rrect(ci, Rect2(r.position + Vector2(0, 5), r.size), 18.0, Color(0.03, 0.02, 0.06, 0.45))
	COMIC.rrect(ci, r, 18.0, Color("#241d44"))
	COMIC.rrect_outline(ci, r, 18.0, region_col.get(rg, COMIC.SILVER), 4.0)
	var box := Rect2(r.position + Vector2(12, 12), Vector2(100, 100))
	COMIC.rrect(ci, box, 14.0, region_col.get(rg, COMIC.SILVER).darkened(0.42))
	_draw_thumb(ci, d, box.get_center(), box.size)
	COMIC.text(ci, font, r.position + Vector2(124, 44), name, 22, COMIC.CREAM, 0.0)
	var n := int(counts.get(id, 0))
	if n > 1:
		var nw := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		COMIC.text(ci, font, r.position + Vector2(124 + nw + 10, 44), "×%d" % n, 18, COMIC.YEL, 0.0)
	COMIC.text(ci, font, r.position + Vector2(124, 72), "%s・%d×%d" % [String(region_label.get(rg, "")),
		int(d.get("w", 1)), int(d.get("h", 1))], 14, Color(0.78, 0.76, 0.9, 0.85), 0.0)
	var tag := String(d.get("eff", ""))
	var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 22.0
	var tb := Rect2(r.position + Vector2(124, 84), Vector2(tw, 26.0))
	COMIC.rrect(ci, tb, 9.0, Color("#3a3160"))
	COMIC.rrect_outline(ci, tb, 9.0, C_INK, 2.0)
	COMIC.ctext(ci, font, tb.get_center().x, tb.get_center().y + 5, tag, 13, Color(0.9, 0.88, 1.0), 0.0)


# 頭像：把展示肖像（含長條型的壓扁比例）等比縮進指定方框（不可超出）
func _draw_thumb(ci: CanvasItem, d: Dictionary, at: Vector2, box: Vector2) -> void:
	var sz := ZART.zoo_size(d)
	var k := minf(box.x * 0.72 / maxf(sz.x, 1.0), box.y * 0.66 / maxf(sz.y, 1.0))
	k = clampf(k, 0.30, 3.4)
	var now := Time.get_ticks_msec() / 1000.0
	ci.draw_set_transform(at + Vector2(4, 5) * minf(k, 1.0), 0.0, Vector2(k, k) * ZART.squash_of(d))
	ZART.draw_shadow(ci, d, now)
	ci.draw_set_transform(at, 0.0, Vector2(k, k) * ZART.squash_of(d))
	ZART.draw_portrait(ci, d, now)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- 資訊卡
func _card_rect() -> Rect2:
	var h := 340.0
	if sel_id != "":
		var d: Dictionary = DB.def(sel_id)
		if not d.is_empty():
			var lines := _wrap(String(d.get("desc", "")), 476.0, 16)
			h = clampf(150.0 + 23.0 * float(lines.size()) + 118.0, CARD_H_MIN, CARD_H_MAX)
	if card_hi:
		return Rect2(10.0, 118.0, CARD_W, h)
	return Rect2(10.0, 1430.0 - h - 10.0, CARD_W, h)


func _card_close_rect() -> Rect2:
	var cr := _card_rect()
	return Rect2(cr.end.x - 72.0, cr.position.y + 18.0, 54.0, 54.0)


func _paint_card(ci: CanvasItem) -> void:
	if card_t <= 0.001 or sel_id == "":
		return
	var d: Dictionary = DB.def(sel_id)
	if d.is_empty():
		return
	var ease := 1.0 - pow(1.0 - card_t, 3.0)
	var r := _card_rect()
	var slide := (1.0 - ease) * (r.size.y + 26.0)
	var dy := slide if not card_hi else -slide
	ci.draw_set_transform(Vector2(0, dy), 0.0, Vector2.ONE)
	COMIC.rrect(ci, Rect2(r.position + Vector2(0, 8), r.size), 28.0, Color(0.02, 0.01, 0.05, 0.55))
	COMIC.rrect(ci, r, 28.0, COMIC.CREAM)
	COMIC.rrect_outline(ci, r, 28.0, C_INK, 6.0)
	var rg := String(d.get("region", "land"))
	var pbox := Rect2(r.position + Vector2(22, 22), Vector2(150, 150))
	COMIC.rrect(ci, pbox, 20.0, region_col.get(rg, COMIC.SILVER))
	COMIC.rrect_outline(ci, pbox, 20.0, C_INK, 4.0)
	_draw_thumb(ci, d, pbox.get_center(), pbox.size)
	COMIC.text(ci, font, r.position + Vector2(192, 60), String(d.get("name", sel_id)), 32, C_INK, 0.0)
	var chip := Rect2(r.position + Vector2(192, 76), Vector2(112, 30))
	COMIC.rrect(ci, chip, 10.0, region_col.get(rg, COMIC.SILVER))
	COMIC.rrect_outline(ci, chip, 10.0, C_INK, 3.0)
	COMIC.ctext(ci, font, chip.get_center().x, chip.get_center().y + 6,
		String(region_label.get(rg, "")), 15, C_INK, 0.0)
	COMIC.text(ci, font, r.position + Vector2(316, 98), "佔格 %d×%d" % [int(d.get("w", 1)), int(d.get("h", 1))],
		17, Color("#6b5f8e"), 0.0)
	COMIC.text(ci, font, r.position + Vector2(448, 98), "持有 ×%d" % int(counts.get(sel_id, 0)),
		17, Color("#6b5f8e"), 0.0)
	var tag := String(d.get("eff", ""))
	var tb := Rect2(r.position + Vector2(560, 74), Vector2(92, 30))
	COMIC.rrect(ci, tb, 10.0, Color("#2a2344"))
	COMIC.ctext(ci, font, tb.get_center().x, tb.get_center().y + 6, tag, 14, COMIC.CREAM, 0.0)
	# 說明
	var lines := _wrap(String(d.get("desc", "")), 476.0, 16)
	var y := r.position.y + 150.0
	for ln in lines:
		if y > r.end.y - 118.0:
			break
		COMIC.text(ci, font, Vector2(r.position.x + 192.0, y), String(ln), 16, Color("#3a3160"), 0.0)
		y += 23.0
	# 三個小數據：稀有度／派遣點／售價（全部讀 part_db 既有欄位）
	var rr := String(d.get("rarity", "common"))
	var stats := [[_rar_name(rr), _rar_col(rr)], ["派遣 %d 點" % int(d.get("dp", 1)), Color("#2f6fb0")],
		["售價 %d 金" % int(d.get("cost", 0)), Color("#8a5a2b")]]
	var sx := r.position.x + 192.0
	for st in stats:
		var label := String(st[0])
		var ww := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 26.0
		var box := Rect2(Vector2(sx, r.end.y - 104.0), Vector2(ww, 30.0))
		COMIC.rrect(ci, box, 10.0, (st[1] as Color).lightened(0.55))
		COMIC.rrect_outline(ci, box, 10.0, st[1] as Color, 2.5)
		COMIC.ctext(ci, font, box.get_center().x, box.get_center().y + 5, label, 14, (st[1] as Color).darkened(0.35), 0.0)
		sx += ww + 10.0
	COMIC.text(ci, font, Vector2(r.position.x + 24.0, r.end.y - 24.0), "點空白處或下滑收起", 14,
		Color("#8d84ad"), 0.0)
	var cr := _card_close_rect()
	ci.draw_circle(cr.get_center() + Vector2(4, 5), 26.0, Color(0.03, 0.02, 0.06, 0.40))
	COMIC.disc(ci, cr.get_center(), 22.0, COMIC.CREAM, 4.0)
	ci.draw_line(cr.position + Vector2(15, 15), cr.end - Vector2(15, 15), C_INK, 4.5)
	ci.draw_line(Vector2(cr.end.x - 15, cr.position.y + 15), Vector2(cr.position.x + 15, cr.end.y - 15), C_INK, 4.5)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _rar_name(r: String) -> String:
	match r:
		"legend":
			return "傳說"
		"epic":
			return "史詩"
		"rare":
			return "稀有"
	return "普通"


func _rar_col(r: String) -> Color:
	match r:
		"legend":
			return Color("#c8791f")
		"epic":
			return Color("#8b46c9")
		"rare":
			return Color("#2f7fc4")
	return Color("#6b6b78")


func _wrap(text: String, width: float, size: int) -> Array:
	if host != null and host.has_method("_tidy_lines"):
		var out = host._tidy_lines(font, text, width, size)
		if out != null:
			return Array(out)
	var lines: Array = []
	var cur := ""
	for i in text.length():
		var ch := text.substr(i, 1)
		if ch == "\n":
			lines.append(cur)
			cur = ""
			continue
		if font.get_string_size(cur + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and cur != "":
			lines.append(cur)
			cur = ""
		cur += ch
	if cur != "":
		lines.append(cur)
	return lines
