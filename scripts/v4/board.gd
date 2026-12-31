extends Node2D

# =====================================================================
# BoardManager：盤面狀態、格線佔位、零件生成、物理碰撞體、上層強化計算
#
# 只負責「盤面」本身。遊戲流程在 game.gd，彈珠在 ball_mgr.gd。
# 所有零件都放在 parts 陣列，索引一旦給定就不再改變（移除只標 dead），
# 這樣手牌、彈珠的「已觸發」紀錄都可以安全地指向同一個索引。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

const ROTOR_OMEGA := 2.0

var parts: Array = []
# v4.57：動物本體的反彈係數全域放大（小豬撞動物彈得更高）；牆壁與底盤不變
# v4.82：彈回高度（落下高度的幾成，落差 500 px 實測）只分兩級：資料 bounce ≥ BOUNCE_HIGH_AT 是「很彈」，其餘一律 BOUNCE_BASE；
# 低於 BOUNCE_SOFT_AT 的是專門吸力道的（吸震墊），照資料值不彈
const BOUNCE_BASE := 0.80        # v4.84：0.75 → 0.80
const BOUNCE_HIGH := 0.95
const BOUNCE_HIGH_AT := 0.85
const BOUNCE_SOFT_AT := 0.30
const SIDE_WALL_BOUNCE := G.SIDE_WALL_BOUNCE
const BOUNCE_FULL := 0.985     # 材質彈性 1.0 時實測的彈回高度（少掉的是空氣阻力）
# v4.85 固定推力：小豬碰到會碰撞的零件，沿碰撞法線離開的速度至少有這麼快（不夠才補，本來就彈得快的不加）。
# 分級跟彈回高度同一條線：很彈的推得大力，吸震墊（低於 BOUNCE_SOFT_AT）不推。實際套用在 ball_mgr._push_late
const PUSH_BASE := 300.0 * G.BALL_SPEED   # 約可彈起 42 px
const PUSH_HIGH := 420.0 * G.BALL_SPEED   # 約可彈起 82 px
# 底部終點站每格的基本倍率（v4.56，每關由 game 以關卡種子排列；空陣列＝全部 ×1）
var slot_muls: Array = []
# 被園方封條封住的終點站格子（v4.59，只在魔王關；slot 索引 → true）
var slot_seals: Dictionary = {}
var occ: Array = [{}, {}, {}]
var bodies: Dictionary = {}
var rotors: Array = []
var test_ms := -1.0   # 測試關的擺動時鐘（test_tools 每步寫入）；負數＝正常遊戲，用系統時鐘
# 起始圓釘的耐久：一般球 -1、刀珠 -2，破掉就消失（舊的木箱路障已合併進來）
const PEG_HP := 4


func _ready() -> void:
	_build_frame()


func reset() -> void:
	for b in bodies.values():
		if is_instance_valid(b):
			b.queue_free()
	bodies.clear()
	rotors.clear()
	parts.clear()
	occ = [{}, {}, {}]
	slot_seals.clear()


func alive(p: Dictionary) -> bool:
	return int(p["layer"]) >= 0


func part_count() -> int:
	var n := 0
	for p in parts:
		if alive(p):
			n += 1
	return n


func blocked_cell(cx: int, cy: int) -> bool:
	return G.blocked_cell(cx, cy)


# =====================================================================
# v6.6：無縫連續座標放置
#
# 零件不再吸附格線：中心直接是像素座標（p["px"]／p["py"]），拖曳時跟著指標跑。
# 合法條件只剩「不重疊、不出界、在自己的區域內」，所以貼著擺、零間距、V 型凹槽都放得下。
# 擠到別人身上時不是變紅退回，而是先做 8 次「推離＋夾回邊界」解算，讓它沿著鄰居滑到最近的空位；
# 解算完還是重疊（被三隻以上擠死、牆角夾住）才標紅不合法。
# 格子（cx／cy／occ）只留給舊系統當粗略索引：鐵樁、洞口、獅吼換位、測試都還讀它。
# =====================================================================
const PUSH_EPS := 0.5        # 外推時多留 0.5px，避免物理引擎下一個物理步就穿模抖動
const VALID_TOL := 0.1       # 合法檢查容許 0.1px 浮點誤差（剛貼齊不算重疊）
const SOLVE_ITERS := 8       # 拖曳解算的迭代次數
const FREE_NEAR := 320.0     # 距離這麼遠的零件不必算（省開銷）


# 可放置區域（零件中心要落在這個範圍內，實際還要減掉形狀自己的外框）
func play_rect() -> Rect2:
	return Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.FY0)


# 形狀相對中心的範圍（像素，已含旋轉）
func extent_of(d: Dictionary, rot: int) -> Rect2:
	var polys := PG.collider_polys(d, int(d.get("w", 1)), int(d.get("h", 1)), rot)
	if polys.is_empty():
		var b := PG.box(d, rot)
		return Rect2(-(b["pivot"] as Vector2) * G.CELL, Vector2(b["size"]) * G.CELL)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in polys:
		for v in q:
			lo = lo.min(v)
			hi = hi.max(v)
	return Rect2(lo, hi - lo)


# 圓形零件的半徑（不是圓形回傳 0）；圓對圓用矩形的公式先解，比 SAT 快也穩
func circle_of(d: Dictionary) -> float:
	if String(d.get("shape", "")) in ["circle", "badge"]:
		return PG.radius_of(d)
	return 0.0


# 這隻動物可以放的中心 y 範圍（多區域動物回傳多段）
func region_bands(id: String) -> Array:
	var out: Array = []
	for rg in DB.regions_of(id):
		var rr := DB.region_rows_of(String(rg))
		out.append(Vector2(G.FY0 + float(rr.x) * G.CELL, G.FY0 + float(rr.y) * G.CELL))
	return out


func _in_region(id: String, pos: Vector2) -> bool:
	for b in region_bands(id):
		var v := b as Vector2
		if pos.y >= v.x - 0.2 and pos.y <= v.y + 0.2:
			return true
	return false


# v6.6：卡球穿透保護用——暫時關掉場上零件的碰撞（外框牆是另一組 body，不受影響）
func set_parts_collision(on: bool) -> void:
	for k in bodies:
		var b = bodies[k]
		if is_instance_valid(b) and b is PhysicsBody2D:
			(b as PhysicsBody2D).collision_layer = 2 if on else 0


# 禁放區（格線座標）→ 像素矩形
func ban_rect(cells: Rect2) -> Rect2:
	return Rect2(G.FX0 + cells.position.x * G.CELL, G.FY0 + cells.position.y * G.CELL,
		cells.size.x * G.CELL, cells.size.y * G.CELL)


# 把中心夾回可放置區域（形狀外框不能越過外牆／發射道／底盤）。
# 區域（空／陸／海）不夾：跨區是硬性不合法，免得拖到天空卻被硬吸回陸地邊界
func _clamp_free(pos: Vector2, d: Dictionary, rot: int, _id: String) -> Vector2:
	var ex := extent_of(d, rot)
	var pr := play_rect()
	pos.x = clampf(pos.x, pr.position.x - ex.position.x, pr.end.x - ex.end.x)
	pos.y = clampf(pos.y, pr.position.y - ex.position.y, pr.end.y - ex.end.y)
	return pos


# 推離同一層的其他零件：圓對圓用規格公式，其他形狀用「外框最小平移」（凹形輪廓才不會亂跳）
func _push_free(pos: Vector2, d: Dictionary, rot: int, layer: int, ignore: int, _bans: Array = []) -> Vector2:
	var mine := PG.collider_polys(d, int(d.get("w", 1)), int(d.get("h", 1)), rot)
	if mine.is_empty():
		return pos
	var ex := extent_of(d, rot)
	var mr := circle_of(d)
	for p in parts:
		if not alive(p) or int(p["idx"]) == ignore or int(p["layer"]) != layer:
			continue
		var oc := center_of(p)
		if oc.distance_to(pos) > FREE_NEAR:
			continue
		var pd: Dictionary = DB.def(String(p["id"]))
		var orr := circle_of(pd)
		if mr > 0.0 and orr > 0.0:
			var dx := pos.x - oc.x
			var dy := pos.y - oc.y
			var dist := sqrt(dx * dx + dy * dy)
			var min_dist := mr + orr + PUSH_EPS
			if dist < min_dist:
				var nx := 0.0
				var ny := -1.0
				if dist > 0.0001:
					nx = dx / dist
					ny = dy / dist
				pos = oc + Vector2(nx, ny) * min_dist
			continue
		# 外框最小平移：取重疊較少的那一軸推開（方向看兩邊中心誰在哪）
		var oex := extent_of(pd, int(p["rot"]))
		var my := Rect2(pos + ex.position, ex.size)
		var ot := Rect2(oc + oex.position, oex.size)
		var pad := 0.0 if mr > 0.0 else PUSH_EPS
		var ox := minf(my.end.x, ot.end.x) - maxf(my.position.x, ot.position.x) + pad
		var oy := minf(my.end.y, ot.end.y) - maxf(my.position.y, ot.position.y) + pad
		if ox <= 0.0 or oy <= 0.0:
			continue
		if ox < oy:
			pos.x += ox if pos.x >= oc.x else -ox
		else:
			pos.y += oy if pos.y >= oc.y else -oy
	return pos


# 放置合法性（連續座標）：出界／不在區域／禁放區／跟同層零件重疊
# 回傳 {"ok", "reason"(bounds/region/ban/hazard/peg/animal/"")，"idx", "blockers"}
func free_check(id: String, rot: int, pos: Vector2, ignore := -1, bans: Array = []) -> Dictionary:
	var res := {"ok": false, "reason": "", "idx": -1, "blockers": []}
	var d: Dictionary = DB.def(id)
	var layer := int(d["layer"])
	var ex := extent_of(d, rot)
	var box := Rect2(pos + ex.position, ex.size)
	var pr := play_rect()
	if box.position.x < pr.position.x - 0.2 or box.end.x > pr.end.x + 0.2 \
			or box.position.y < pr.position.y - 0.2 or box.end.y > pr.end.y + 0.2:
		res["reason"] = "bounds"
		return res
	if not _in_region(id, pos):
		res["reason"] = "region"
		return res
	if not bans.is_empty():
		for b in bans:
			var br := ban_rect(b as Rect2)
			if br.grow(-0.5).intersects(box):
				res["reason"] = "ban"
				return res
	var mine := PG.collider_polys(d, int(d.get("w", 1)), int(d.get("h", 1)), rot)
	var mr := circle_of(d)
	var first := -1
	for p in parts:
		if not alive(p) or int(p["idx"]) == ignore or int(p["layer"]) != layer:
			continue
		var oc := center_of(p)
		if oc.distance_to(pos) > FREE_NEAR:
			continue
		var pd: Dictionary = DB.def(String(p["id"]))
		var orr := circle_of(pd)
		var deep := 0.0
		if mr > 0.0 and orr > 0.0:
			deep = mr + orr - pos.distance_to(oc)
		else:
			var other := PG.collider_polys(pd, int(p.get("cw", 1)), int(p.get("ch", 1)), int(p["rot"]))
			if other.is_empty() or mine.is_empty():
				continue
			deep = PG.overlap_depth(mine, other, oc - pos)
		if deep > VALID_TOL:
			(res["blockers"] as Array).append(int(p["idx"]))
			if first < 0:
				first = int(p["idx"])
	if first >= 0:
		res["idx"] = first
		var bp: Dictionary = parts[first]
		res["reason"] = "hazard" if bool(bp.get("hazard", false)) \
			else ("peg" if bool(bp.get("seed", false)) else "animal")
		return res
	res["ok"] = true
	return res


# 拖曳解算：從指標位置開始，8 次「推離鄰居 → 夾回邊界」，回傳 {"pos", "ok", "reason", "idx", "blockers"}
func solve_free(id: String, rot: int, target: Vector2, ignore := -1, bans: Array = []) -> Dictionary:
	var d: Dictionary = DB.def(id)
	var layer := int(d["layer"])
	var pos := target
	if String(d.get("shape", "")) == "zone":
		var ex0 := extent_of(d, rot)
		pos.y = G.FIELD_BOTTOM - ex0.end.y   # 洞口一律貼在結算列
	# 禁放區是硬性禁區：拖進封鎖線不滑移，直接不合法（才說得出原因）
	if not bans.is_empty():
		var ban_chk := free_check(id, rot, pos, ignore, bans)
		if String(ban_chk["reason"]) == "ban":
			ban_chk["pos"] = pos
			return ban_chk
	for i in SOLVE_ITERS:
		pos = _push_free(pos, d, rot, layer, ignore, bans)
		pos = _clamp_free(pos, d, rot, id)
	var chk := free_check(id, rot, pos, ignore, bans)
	chk["pos"] = pos
	return chk


# 依連續座標回填格子索引（給 occ／鐵樁／獅吼／測試這些舊系統用）
func sync_cells(p: Dictionary) -> void:
	var b := PG.box(DB.def(String(p["id"])), int(p["rot"]))
	var pv := b["pivot"] as Vector2
	p["cx"] = int(round((float(p["px"]) - G.FX0) / G.CELL - pv.x))
	p["cy"] = int(round((float(p["py"]) - G.FY0) / G.CELL - pv.y))


# 連續座標放一隻新零件（手牌拖進來用）
func place_free(id: String, pos: Vector2, rot: int, card := -1) -> int:
	var d: Dictionary = DB.def(id)
	var fp := foot(id, rot)
	var idx := parts.size()
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": 0, "cy": 0,
		"cw": fp.x, "ch": fp.y, "rot": rot, "card": card, "seed": false,
		"px": pos.x, "py": pos.y, "boost": 1.0, "spin": float(d.get("spin", 1.0)),
	}
	sync_cells(p)
	p["spin"] = float(d.get("spin", 1.0)) * (1.0 if (int(p["cx"]) + int(p["cy"])) % 2 == 0 else -1.0)
	parts.append(p)
	_occupy(idx, p)
	if int(d["layer"]) == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return idx


# 連續座標搬動既有零件（盤面上抓起來移動用）
func move_free(idx: int, pos: Vector2, rot: int, bans: Array = []) -> bool:
	if idx < 0 or idx >= parts.size():
		return false
	var p: Dictionary = parts[idx]
	if not alive(p):
		return false
	var layer := int(p["layer"])
	if not bool(free_check(String(p["id"]), rot, pos, idx, bans)["ok"]):
		return false
	var fp := foot(String(p["id"]), rot)
	_release(idx, p)
	_free_body(idx)
	p["px"] = pos.x
	p["py"] = pos.y
	p["rot"] = rot
	p["cw"] = fp.x
	p["ch"] = fp.y
	sync_cells(p)
	_occupy(idx, p)
	if layer == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return true


func foot(id: String, rot: int) -> Vector2i:
	# 自由角度：交給 PartGeom 依實際形狀算外框
	return PG.foot(DB.def(id), rot)


# 這隻動物放在外框左上角 (cx, cy) 時，形狀中心在哪（像素）。形狀中心不一定在外框正中間
func center_at(id: String, cx: int, cy: int, rot: int) -> Vector2:
	var pv := PG.pivot(DB.def(id), rot)
	return G.cell_center(float(cx) + pv.x, float(cy) + pv.y, 0.0, 0.0)


# 這隻動物能不能放在 (cx, cy)：同一本體 layer 的格子要空，佔格的列也要完全落在牠的區域（空／陸／海）裡。
# v4.54：實體（L_MID）動物不能蓋在園方鐵樁上（鐵樁不能被取代）；光環與穿過型不碰撞，仍可疊在鐵樁上下。
# v4.77：rot 要一起傳進來，斜擺時佔格改用 PG.cell_mask（實際輪廓），w／h 仍用來算邊界框與區域列。
# 規則只寫在 place_check 一處；這裡只問「行不行」。
func can_place(id: String, cx: int, cy: int, w: int, h: int, ignore: int = -1, rot: int = 0) -> bool:
	return bool(place_check(id, cx, cy, w, h, ignore, rot, [], false)["ok"])


# 放置判定的完整結果（給介面說明「為什麼放不下」）。回傳 Dictionary：
#   ok        能不能放
#   reason    "" ／ "bounds" 超出盤面 ／ "region" 不在自己的區域 ／ "ban" 禁放區 ／
#             "hazard" 園方設施 ／ "peg" 園方鐵樁 ／ "animal" 別的夥伴
#   idx       擋路的零件索引（parts 的索引；不是被零件擋住時是 -1）。擋住多個時取蓋到最多格的那個
#   blockers  所有擋路零件的索引（只有 hazard／peg／animal 有內容）
#   cells     出問題的格子（Array[Vector2i]，盤面座標；bounds 時會有盤面外的格子）
# bans 傳 game.ban_rects 才會檢查禁放區（禁放區是關卡規則，盤面自己不知道）。派遣點也由 game 判斷。
# 原因依上面的順序只回報第一個。full = false 時找到第一個擋路物件就停，cells 不完整（can_place 用）。
func place_check(id: String, cx: int, cy: int, w: int, h: int, ignore: int = -1, rot: int = 0,
		bans: Array = [], full: bool = true) -> Dictionary:
	var res := {"ok": false, "reason": "", "idx": -1, "blockers": [], "cells": []}
	var in_board := cx >= 0 and cy >= 0 and cx + w <= G.COLS and cy + h <= G.ROWS
	var in_region := DB.region_fits(id, cy, h)
	if not full and not (in_board and in_region):
		res["reason"] = "region" if in_board else "bounds"
		return res
	var cells := cells_at(cx, cy, w, h, PG.cell_mask(DB.def(id), rot))
	if not in_board:
		# 邊界看的是整個邊界框，所以格子也列邊界框的
		res["reason"] = "bounds"
		res["cells"] = cells_at(cx, cy, w, h).filter(func(c): return blocked_cell(c.x, c.y))
		return res
	# v6.4：屋頂弧線吃掉的角落格子（弧內壁以外）不能擺——球被弧擋住，根本碰不到
	var roofed := cells.filter(func(c): return blocked_cell(c.x, c.y))
	if not roofed.is_empty():
		res["reason"] = "roof"
		res["cells"] = roofed
		return res
	if not in_region:
		res["reason"] = "region"
		res["cells"] = _out_of_region(id, cells_at(cx, cy, w, h))
		return res
	# 禁放區只看真正佔用的格子：斜放時邊界框的空角碰到沒關係
	var banned := cells.filter(func(c): return ban_hit(bans, c.x, c.y, 1, 1)) if not bans.is_empty() else []
	if not banned.is_empty():
		res["reason"] = "ban"
		res["cells"] = banned
		return res
	var hits := _blockers(DB.layer_of(id), cells, ignore, not full)
	if DB.layer_of(id) == DB.L_MID and (full or hits.is_empty()):
		_shape_blockers(hits, id, cx, cy, w, h, rot, ignore, not full)
	if hits.is_empty():
		res["ok"] = true
		return res
	var best := -1
	for i in hits:
		res["blockers"].append(i)
		for c in hits[i]:
			if not res["cells"].has(c):
				res["cells"].append(c)
		if best < 0 or (hits[i] as Array).size() > (hits[best] as Array).size():
			best = i
	res["idx"] = best
	var bp: Dictionary = parts[best]
	res["reason"] = "hazard" if bool(bp.get("hazard", false)) else ("peg" if bool(bp.get("seed", false)) else "animal")
	return res


# 佔格清單：有 mask 就是輪廓蓋到的格子，沒有就是整個邊界框
func cells_at(cx: int, cy: int, w: int, h: int, mask: Array = []) -> Array:
	var out: Array = []
	if not mask.is_empty():
		for o in mask:
			out.append(Vector2i(cx, cy) + (o as Vector2i))
		return out
	for y in h:
		for x in w:
			out.append(Vector2i(cx + x, cy + y))
	return out


# 盤面上的零件實際佔用的格子
func cells_of(p: Dictionary) -> Array:
	return cells_at(int(p["cx"]), int(p["cy"]), int(p["cw"]), int(p["ch"]),
		PG.cell_mask(DB.def(String(p["id"])), int(p["rot"])))


# 這個像素位置是不是落在零件實際佔用的格子上（斜擺時邊界框的空角不算）
func covers_point(p: Dictionary, pos: Vector2) -> bool:
	var c := ((pos - Vector2(G.FX0, G.FY0)) / G.CELL).floor()
	return cells_of(p).has(Vector2i(c))


# 禁放區（格子座標的 Rect2 陣列）有沒有碰到這塊矩形
static func ban_hit(bans: Array, cx: int, cy: int, w: int, h: int) -> bool:
	var area := Rect2(float(cx), float(cy), float(w), float(h))
	for b in bans:
		if area.intersects(b as Rect2):
			return true
	return false


# 落在區域外的格子；多區域動物（鴨子）跨界時，以包住最多格的那一區為準
func _out_of_region(id: String, cells: Array) -> Array:
	var best: Array = cells
	for rg in DB.regions_of(id):
		var rr := DB.region_rows_of(String(rg))
		var out := cells.filter(func(c): return c.y < rr.x or c.y >= rr.y)
		if out.size() < best.size():
			best = out
	return best


# 這些格子被誰擋住：{零件索引: [格子…]}。
# 佔格的零件（動物、園方設施）直接查 occ；鐵樁不登記在 occ，另外逐顆比對格子，而且只擋實體層。
# 全部用整數格子比，不比像素矩形：剛好相鄰的邊界會因為浮點誤差被當成重疊。
func _blockers(layer: int, cells: Array, ignore: int = -1, first_only: bool = false) -> Dictionary:
	var out: Dictionary = {}
	var grid: Dictionary = occ[layer]
	for c in cells:
		if grid.has(c) and int(grid[c]) != ignore:
			_add_hit(out, int(grid[c]), c)
			if first_only:
				return out
	if layer != DB.L_MID:
		return out
	for p in parts:
		if not _is_peg(p):
			continue
		var pr := Rect2i(int(p["cx"]), int(p["cy"]), int(p["cw"]), int(p["ch"]))
		for c in cells:
			if pr.has_point(c):
				_add_hit(out, int(p["idx"]), c)
				if first_only:
					return out
	return out


# 斜放的長條與多邊形再比一次真正的碰撞體（理由見 PG.OVERLAP_TOL）：這次要放的、或盤面上的有一方是才比。
# 結果併進 hits；沒有共用格子但碰撞體插在一起時，格子列兩者重疊處碰到的格子。
func _shape_blockers(hits: Dictionary, id: String, cx: int, cy: int, w: int, h: int, rot: int,
		ignore: int, first_only: bool) -> void:
	var d: Dictionary = DB.def(id)
	var mine := PG.tilted_bar(d, rot)
	var ctr := center_at(id, cx, cy, rot)
	var polys: Array = []
	# 碰撞體可能比佔格框多伸出一點，粗篩時往外放一格
	var near := G.cell_rect(cx, cy, w, h).grow(G.CELL)
	for p in parts:
		var i := int(p["idx"])
		if not alive(p) or int(p["layer"]) != DB.L_MID or i == ignore or hits.has(i):
			continue
		var pd: Dictionary = DB.def(String(p["id"]))
		if not (mine or PG.tilted_bar(pd, int(p["rot"]))) or not near.intersects(raw_rect_of(p)):
			continue
		if polys.is_empty():
			polys = PG.collider_polys(d, w, h, rot)
		var other := PG.collider_polys(pd, int(p["cw"]), int(p["ch"]), int(p["rot"]))
		if PG.overlap_depth(polys, other, _base_center(p) - ctr) <= PG.OVERLAP_TOL:
			continue
		hits[i] = [] if first_only else _overlap_cells(polys, ctr, other, _base_center(p))
		if first_only:
			return


# 兩組碰撞體重疊的區域碰到哪些格子
func _overlap_cells(a: Array, ca: Vector2, b: Array, cb: Vector2) -> Array:
	var out: Array = []
	for pa in a:
		for pb in b:
			for q in Geometry2D.intersect_polygons(Transform2D(0.0, ca) * (pa as PackedVector2Array),
					Transform2D(0.0, cb) * (pb as PackedVector2Array)):
				var box := Rect2(q[0], Vector2.ZERO)
				for v in q:
					box = box.expand(v)
				var c0 := Vector2i(((box.position - Vector2(G.FX0, G.FY0)) / G.CELL).floor())
				var c1 := Vector2i(((box.end - Vector2(G.FX0, G.FY0)) / G.CELL).floor())
				for y in range(c0.y, c1.y + 1):
					for x in range(c0.x, c1.x + 1):
						var c := Vector2i(x, y)
						if not blocked_cell(x, y) and not out.has(c):
							out.append(c)
	return out


func _add_hit(hits: Dictionary, idx: int, c: Vector2i) -> void:
	if not hits.has(idx):
		hits[idx] = []
	hits[idx].append(c)


# 活著的園方鐵樁（不含園方設施）
func _is_peg(p: Dictionary) -> bool:
	return alive(p) and bool(p.get("seed", false)) and not bool(p.get("hazard", false))


# 這塊格子範圍裡有沒有還沒被撞碎的園方實體物件（鐵樁、v4.59 起也包含電擊柵欄、吸震墊、監視器機身）。
# 只看實體層：穿過型設施（黏鼠板、逆風扇）只擋同一層。
func seed_in(cx: int, cy: int, w: int, h: int, mask: Array = []) -> bool:
	for i in _blockers(DB.L_MID, cells_at(cx, cy, w, h, mask)):
		if bool(parts[i].get("seed", false)):
			return true
	return false


func rect_of(p: Dictionary) -> Rect2:
	var r := raw_rect_of(p)
	r.position += p.get("off", Vector2.ZERO)
	return r


func center_of(p: Dictionary) -> Vector2:
	return raw_center_of(p) + p.get("off", Vector2.ZERO)


# 不受「被擊退位移」影響的真實範圍（物理、佔格、洞口判定用這個）
# v6.6：連續座標的零件直接由 px／py 算外框；舊的格子零件才用格子矩形
func raw_rect_of(p: Dictionary) -> Rect2:
	if not p.has("px"):
		return G.cell_rect(int(p["cx"]), int(p["cy"]), int(p["cw"]), int(p["ch"]))
	var ex := extent_of(DB.def(String(p["id"])), int(p["rot"]))
	return Rect2(Vector2(float(p["px"]), float(p["py"])) + ex.position, ex.size)


# 形狀中心（碰撞體與繪圖的原點）；三角形、弧形的中心不在外框正中間，見 PG.pivot。
# 加長過的桿子靠牆時中心會往盤面內側移，見 _bar_shift
func raw_center_of(p: Dictionary) -> Vector2:
	var c := Vector2(float(p["px"]), float(p["py"])) if p.has("px") else _base_center(p)
	return c + _bar_shift(p, c) if p.has("len_mul") else c


# 沒加長時的形狀中心（佔格與放置判定用：加長的部分不佔格）
func _base_center(p: Dictionary) -> Vector2:
	return center_at(String(p["id"]), int(p["cx"]), int(p["cy"]), int(p["rot"]))


func place(id: String, cx: int, cy: int, rot: int, card: int = -1) -> int:
	var d: Dictionary = DB.def(id)
	var fp := foot(id, rot)
	var idx := parts.size()
	var c0 := center_at(id, cx, cy, rot)
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": rot, "card": card, "seed": false,
		"px": c0.x, "py": c0.y,
		# 旋轉方向＝資料 spin × 位置奇偶（相鄰的機械零件互相反轉）
		"boost": 1.0, "spin": float(d.get("spin", 1.0)) * (1.0 if (cx + cy) % 2 == 0 else -1.0),
	}
	parts.append(p)
	if int(d["layer"]) == DB.L_MID:
		_clear_seeds_at(cx, cy, fp.x, fp.y, PG.cell_mask(DB.def(id), rot))
	_occupy(idx, p)
	if int(d["layer"]) == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return idx


func place_seed(id: String, cx: int, cy: int) -> int:
	# 起始釘子（園方鐵樁）：不佔格線，但 v4.54 起實體動物不能蓋上去（見 can_place），只能撞碎它。
	# 它是「可破壞的釘子」，一般球削 1 點、刀珠削 2 點，耐久歸零就碎掉。
	var d: Dictionary = DB.def(id)
	var idx := parts.size()
	var fp := foot(id, 0)
	var c0 := center_at(id, cx, cy, 0)
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": 0, "card": -1, "seed": true,
		"px": c0.x, "py": c0.y,
		"boost": 1.0, "spin": 1.0, "hp": PEG_HP, "hp_max": PEG_HP, "hit_t": 0,
	}
	parts.append(p)
	_spawn_body(idx)
	return idx


# 園方設施（v4.59）：跟一般零件一樣佔同一層的格子（夥伴不能蓋），但標成 seed＋hazard：
# 玩家拔不動、轉不動、收不回，換關不回牌庫，群居不算牠。有 hp 的設施可以被撞壞（走 damage_peg）。
func place_hazard(id: String, cx: int, cy: int, rot: int) -> int:
	var d: Dictionary = DB.def(id)
	var fp := foot(id, rot)
	var idx := parts.size()
	var c0 := center_at(id, cx, cy, rot)
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": rot, "card": -1, "seed": true, "hazard": true,
		"px": c0.x, "py": c0.y,
		"boost": 1.0, "spin": 1.0, "hit_t": 0,
	}
	if d.has("hp"):
		p["hp"] = int(d["hp"])
		p["hp_max"] = int(d["hp"])
	parts.append(p)
	_occupy(idx, p)
	if int(d["layer"]) == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return idx


# 光環型設施（監視器）：資料有 aura_r 的活著零件；機身被撞壞，光環跟著消失
func auras() -> Array:
	var out: Array = []
	for p in parts:
		if alive(p) and float(DB.def(String(p["id"])).get("aura_r", 0.0)) > 0.0:
			out.append(p)
	return out


# 光環半徑（像素）：aura_r 是設計格
static func aura_px(d: Dictionary) -> float:
	return float(d.get("aura_r", 0.0)) * float(G.GS) * G.CELL


# 回傳剩餘耐久（0 表示釘子被打碎了）
func damage_peg(idx: int, amount: int) -> int:
	if idx < 0 or idx >= parts.size():
		return 0
	var p: Dictionary = parts[idx]
	if not alive(p) or not p.has("hp"):
		return 0
	p["hp"] = maxi(0, int(p["hp"]) - maxi(1, amount))
	p["hit_t"] = Time.get_ticks_msec()
	if int(p["hp"]) <= 0:
		remove_idx(idx)
		return 0
	return int(p["hp"])


# 清掉這些格子上的鐵樁；園方設施佔格，can_place 會先擋下，這裡不能把它清掉
func _clear_seeds_at(cx: int, cy: int, w: int, h: int, mask: Array = []) -> void:
	var hits := _blockers(DB.L_MID, cells_at(cx, cy, w, h, mask))
	for i in hits:
		if _is_peg(parts[i]):
			remove_idx(i)


func remove_idx(idx: int) -> void:
	if idx < 0 or idx >= parts.size():
		return
	var p: Dictionary = parts[idx]
	if not alive(p):
		return
	_release(idx, p)
	_free_body(idx)
	p["layer"] = -1
	recalc_boost()


# 玩家搬動或轉向時要傳 bans（game.ban_rects），禁放區才會擋；用原角度放回原位時不用傳
func move_to(idx: int, cx: int, cy: int, rot: int, bans: Array = []) -> bool:
	if idx < 0 or idx >= parts.size():
		return false
	var p: Dictionary = parts[idx]
	if not alive(p):
		return false
	var layer := int(p["layer"])
	var fp := foot(String(p["id"]), rot)
	if not bool(place_check(String(p["id"]), cx, cy, fp.x, fp.y, idx, rot, bans, false)["ok"]):
		return false
	_release(idx, p)
	_free_body(idx)
	if layer == DB.L_MID:
		_clear_seeds_at(cx, cy, fp.x, fp.y, PG.cell_mask(DB.def(String(p["id"])), rot))
	p["cx"] = cx
	p["cy"] = cy
	p["rot"] = rot
	p["cw"] = fp.x
	p["ch"] = fp.y
	var c1 := center_at(String(p["id"]), cx, cy, rot)
	p["px"] = c1.x
	p["py"] = c1.y
	_occupy(idx, p)
	if layer == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return true


# v5.0 獅吼「全盤亂跑」：把所有實體動物（中層、非園方設施、非鐵樁、非洞口）搬到同區的隨機空格。
# 每隻第一次被搬時記下原位 p["home"]，球結算時由 restore_homes() 全部放回去。
# 種子由呼叫端給（game.roar_seed：關卡、第幾投、第幾次吼叫），同樣的盤面與種子會搬到同樣的位置。
# 回傳 [{idx, id, from, to}] 給畫面做特效。
func scramble_animals(skip_idx := -1, seed_value := 0) -> Array:
	var moved: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for idx in parts.size():
		if idx == skip_idx:
			continue
		var p: Dictionary = parts[idx]
		if not alive(p) or int(p["layer"]) != DB.L_MID:
			continue
		if bool(p.get("hazard", false)) or bool(p.get("seed", false)) or _is_peg(p):
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		if String(d.get("shape", "")) == "zone" or String(d.get("eff", "")) == "pocket":
			continue
		var from: Vector2 = center_of(p)
		var o_cx := int(p["cx"])
		var o_cy := int(p["cy"])
		var o_rot := int(p["rot"])
		var fp := foot(String(p["id"]), int(p["rot"]))
		var rows: Vector2i = DB.region_rows_of(String(DB.def(String(p["id"])).get("region", "land")))
		var ok := false
		for k in 80:
			var cx := rng.randi_range(0, maxi(0, G.COLS - fp.x))
			var cy := rng.randi_range(rows.x, maxi(rows.x, rows.y - fp.y + 1))
			if cx == o_cx and cy == o_cy:
				continue
			if move_to(idx, cx, cy, int(p["rot"])):
				ok = true
				break
		if ok:
			if not p.has("home"):
				p["home"] = {"cx": o_cx, "cy": o_cy, "rot": o_rot}
			moved.append({"idx": idx, "id": String(p["id"]), "from": from, "to": center_of(p)})
	return moved


func has_homes() -> bool:
	for p in parts:
		if alive(p) and p.has("home"):
			return true
	return false


# 結算還原：先把所有被搬動的動物移出格子，再逐一放回原位（避免互相卡位）
func restore_homes() -> int:
	var list: Array = []
	for idx in parts.size():
		var p: Dictionary = parts[idx]
		if alive(p) and p.has("home"):
			list.append(idx)
	if list.is_empty():
		return 0
	for idx in list:
		_release(idx, parts[idx])
		_free_body(idx)
	for idx in list:
		var p: Dictionary = parts[idx]
		var h: Dictionary = p["home"]
		var fp := foot(String(p["id"]), int(h["rot"]))
		p["cx"] = int(h["cx"])
		p["cy"] = int(h["cy"])
		p["rot"] = int(h["rot"])
		p["cw"] = fp.x
		p["ch"] = fp.y
		var c2 := center_at(String(p["id"]), int(h["cx"]), int(h["cy"]), int(h["rot"]))
		p["px"] = c2.x
		p["py"] = c2.y
		_occupy(idx, p)
		_spawn_body(idx)
		p.erase("home")
	recalc_boost()
	return list.size()


func place_unoccupy(idx: int) -> void:
	# 拖曳移動時先放開原本的格子，才不會被自己卡住
	if idx < 0 or idx >= parts.size():
		return
	var p: Dictionary = parts[idx]
	if not alive(p):
		return
	_release(idx, p)
	_free_body(idx)
	p["cx"] = -99


func _occupy(idx: int, p: Dictionary) -> void:
	var grid: Dictionary = occ[int(p["layer"])]
	for c in cells_of(p):
		grid[c] = idx


func _release(idx: int, p: Dictionary) -> void:
	var grid: Dictionary = occ[int(p["layer"])]
	for c in cells_of(p):
		if grid.has(c) and int(grid[c]) == idx:
			grid.erase(c)


func _free_body(idx: int) -> void:
	if bodies.has(idx):
		var b = bodies[idx]
		if is_instance_valid(b):
			b.queue_free()
		bodies.erase(idx)
	var i := rotors.find(idx)
	if i >= 0:
		rotors.remove_at(i)


# 資料 bounce 對應的彈回高度比例（見 BOUNCE_BASE／BOUNCE_HIGH）
static func bounce_height(b: float) -> float:
	if b < BOUNCE_SOFT_AT:
		return b * b
	return BOUNCE_HIGH if b >= BOUNCE_HIGH_AT else BOUNCE_BASE


# 資料 bounce 對應的固定推力（最低離開速度，px/s；0＝不推）
static func push_speed(b: float) -> float:
	if b < BOUNCE_SOFT_AT:
		return 0.0
	return PUSH_HIGH if b >= BOUNCE_HIGH_AT else PUSH_BASE


# 物理材質要填的彈性：彈回高度跟反彈速度的平方成正比
static func bounce_coef(b: float) -> float:
	return clampf(sqrt(bounce_height(b) / BOUNCE_FULL), 0.0, 1.0)


func _spawn_body(idx: int) -> void:
	var p: Dictionary = parts[idx]
	var d: Dictionary = DB.def(String(p["id"]))
	var ctr := raw_center_of(p)
	var shape := String(d["shape"])
	var fw := int(p["cw"])
	var fh := int(p["ch"])
	var rot := int(p["rot"])
	if not PG.has_collider(d):
		return
	if shape == "rotor":
		# 機械裝置：會動的實體（旋轉靶／擺動槓桿／轉盤）
		var rb := AnimatableBody2D.new()
		rb.position = ctr
		rb.sync_to_physics = true
		var mat := PhysicsMaterial.new()
		mat.bounce = bounce_coef(float(d["bounce"]))
		mat.friction = 0.06
		rb.physics_material_override = mat
		rb.collision_layer = 2
		rb.collision_mask = 0
		# 葉片長度用資料尺寸的長邊（不隨旋轉後的佔格框變長），
		# 膠囊預設沿 Y 軸，一律轉 90 度改沿本體 X 軸，跟 _draw_rotor_part 畫的葉片同方向
		var blades := int(d.get("blades", 1))
		for k in blades:
			var csr := CollisionShape2D.new()
			var capr := CapsuleShape2D.new()
			capr.radius = PG.rotor_radius(d)
			capr.height = PG.rotor_height(d)
			csr.rotation = PI * 0.5 + PI * float(k) / float(blades)
			csr.shape = capr
			rb.add_child(csr)
		rb.set_meta("pi", idx)
		rb.rotation = PG.rot_rad(rot)
		add_child(rb)
		bodies[idx] = rb
		rotors.append(idx)
		return
	var sb := StaticBody2D.new()
	sb.position = ctr
	var mat2 := PhysicsMaterial.new()
	mat2.bounce = bounce_coef(float(d["bounce"]))
	mat2.friction = 0.04
	sb.physics_material_override = mat2
	if shape == "arc":
		# 弧形板：切成 4 段近似凸的弧形碰撞體，凹面才不會被當成凸包
		for seg in PG.arc_slices(d, rot, 4):
			var pts := seg as PackedVector2Array
			if pts.size() < 3:
				continue  # 退化切片（凸包至少 3 點）
			var acs := CollisionShape2D.new()
			var aps := ConvexPolygonShape2D.new()
			aps.points = pts
			acs.shape = aps
			sb.add_child(acs)
	else:
		var cs2 := CollisionShape2D.new()
		var lenmul := float(p.get("len_mul", 1.0))
		if shape == "rect" and not is_equal_approx(lenmul, 1.0):
			# v5.0 烏龜吃鐵長大：桿子按 len_mul 加長的膠囊輪廓
			var pc2 := ConvexPolygonShape2D.new()
			pc2.points = PG.bar_points(d, Vector2.ZERO, rot, lenmul)
			cs2.shape = pc2
		else:
			var sh: Shape2D = PG.collider(d, fw, fh, rot)
			if sh != null:
				cs2.shape = sh
		sb.add_child(cs2)
	sb.collision_layer = 2
	sb.collision_mask = 0
	sb.set_meta("pi", idx)
	add_child(sb)
	bodies[idx] = sb



# v5.0 烏龜「吃鐵變長」：把桿狀零件沿桿子方向加長 add_cells 級，每級 +1／資料長邊格數，
# 跟旋轉角度無關，最多 BAR_GROW_MAX 級。
# 級數只記在 len_mul：畫面直接讀它，_spawn_body 也讀它，所以搬動、換位後長度都還在。
# 靠牆時超出盤面左右界的那一端改往內側長（_bar_shift），長度不變。
# 多出來的長度不佔格：cw／ch 是佔格框（raw_rect_of、cells_of 都看它），不可以改。
const BAR_GROW_MAX := 2


# 加長的桿子某一端超出盤面左右界時，整根沿桿子方向往內側移多少（等於那一端不長、另一端多長）。
# 最多只移「單邊加長的量」：原本就貼著或略超出邊界的那一端留在原處，不會比加長前更往內。
# 只看現在的位置、角度、len_mul，所以搬動、旋轉、獅吼換位與歸位後都成立
func _bar_shift(p: Dictionary, c: Vector2) -> Vector2:
	var d: Dictionary = DB.def(String(p["id"]))
	var axis := Vector2.RIGHT.rotated(PG.rot_rad(int(p["rot"])))
	if axis.x < 0.0:
		axis = -axis
	if axis.x < 0.001:
		return Vector2.ZERO   # 直擺：長度不影響左右範圍
	var half := PG.bar_half(d) * float(p["len_mul"])
	var reach := axis.x * half + PG.bar_radius(d)
	var over := maxf(0.0, G.FX0 - (c.x - reach)) - maxf(0.0, c.x + reach - G.FX1)
	var grown := half - PG.bar_half(d)
	return axis * clampf(over / axis.x, -grown, grown)


func grow_bar(idx: int, add_cells: int) -> bool:
	if idx < 0 or idx >= parts.size():
		return false
	var p: Dictionary = parts[idx]
	var pid := String(p["id"])
	var d: Dictionary = DB.def(pid)
	if String(d["shape"]) != "bar" and String(d["shape"]) != "rect":
		return false
	var base := maxi(int(d["w"]), int(d["h"]))
	var lv := roundi((float(p.get("len_mul", 1.0)) - 1.0) * float(base))
	if lv >= BAR_GROW_MAX:
		return false
	p["len_mul"] = float(base + mini(lv + add_cells, BAR_GROW_MAX)) / float(base)
	# 通常是在碰撞回呼裡叫的，不能當場改碰撞體
	call_deferred("_refit_bar", idx)
	return true


# 把碰撞體換成目前 len_mul 的長度。延後期間零件可能已被移除、搬走或清盤：
# 沒有碰撞體就不用做（之後 _spawn_body 會用新長度），搬走的就照現在的角度算
func _refit_bar(idx: int) -> void:
	if idx >= parts.size() or not bodies.has(idx) or not is_instance_valid(bodies[idx]):
		return
	var p: Dictionary = parts[idx]
	if not alive(p) or not p.has("len_mul"):
		return
	var sh := (bodies[idx].get_child(0) as CollisionShape2D).shape as ConvexPolygonShape2D
	if sh != null:
		sh.points = PG.bar_points(DB.def(String(p["id"])), Vector2.ZERO, int(p["rot"]), float(p["len_mul"]))
		(bodies[idx] as Node2D).position = raw_center_of(p)


# 半徑 r 的小豬放在 at，會不會插進左右牆或 skip 以外的實體零件（給接住再丟找起手位置）
func spot_free(at: Vector2, r: float, skip: int) -> bool:
	if at.x < G.FX0 + r or at.x > G.FX1 - r:
		return false
	var ring := PackedVector2Array()
	for k in 24:
		ring.append(Vector2.from_angle(TAU * float(k) / 24.0) * r)
	for p in parts:
		if not alive(p) or int(p["layer"]) != DB.L_MID or int(p["idx"]) == skip:
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		var off := raw_center_of(p) - at
		if String(d["shape"]) == "rotor":
			# 一直在轉：整個掃過的圓都不能放
			if off.length() < r + PG.rotor_height(d) * 0.5:
				return false
			continue
		var polys := PG.collider_polys(d, int(p["cw"]), int(p["ch"]), int(p["rot"]))
		if p.has("len_mul"):
			polys = [PG.bar_points(d, Vector2.ZERO, int(p["rot"]), float(p["len_mul"]))]
		if PG.overlap_depth([ring], polys, off) > PG.OVERLAP_TOL:
			return false
	return true


func _physics_process(delta: float) -> void:
	var t := (float(Time.get_ticks_msec()) if test_ms < 0.0 else test_ms) * 0.001
	for idx in rotors:
		if not bodies.has(idx):
			continue
		var b = bodies[idx]
		if is_instance_valid(b) and idx < parts.size():
			var p: Dictionary = parts[idx]
			var d: Dictionary = DB.def(String(p["id"]))
			if d.has("swing_amp"):
				# 擺動槓桿：以正弦來回掃動
				var amp := deg_to_rad(float(d["swing_amp"]))
				var spd := float(d.get("swing_speed", 2.4))
				b.rotation = PG.rot_rad(int(p["rot"])) + amp * sin(t * spd)
			else:
				b.rotation += ROTOR_OMEGA * float(p["spin"]) * delta



# =====================================================================
# 上層強化（跨層互動）：聚光燈照到誰，誰的分數就變高
# =====================================================================
func recalc_boost() -> void:
	for p in parts:
		p["boost"] = 1.0
	_recalc_flock()
	for t in parts:
		if not alive(t) or int(t["layer"]) != DB.L_TOP:
			continue
		var td: Dictionary = DB.def(String(t["id"]))
		if String(td["eff"]) != "focus":
			continue
		for p in parts:
			if not alive(p) or int(p["layer"]) != DB.L_MID:
				continue
			if _overlap(raw_rect_of(p), raw_rect_of(t)):
				p["boost"] = float(p["boost"]) * float(td["p"])


# 群居（flock）：盤面上同一種動物越多，每隻的點數越高。
# 放置／移除／移動時（recalc_boost）算一次快取在 flock_add，碰撞時不必重新掃描。
const FLOCK_MAX := 8   # 最多算 8 隻
var region_cache: Dictionary = {}   # v4.67：區域 → 機台上夥伴數（不含鐵樁、園方設施），_recalc_flock 更新


func region_counts() -> Dictionary:
	return region_cache


func _recalc_flock() -> void:
	var count: Dictionary = {}
	var region_n: Dictionary = {}
	region_cache = region_n
	for p in parts:
		if not alive(p) or bool(p.get("seed", false)):
			continue
		var id := String(p["id"])
		count[id] = int(count.get(id, 0)) + 1
		var rd: Dictionary = DB.def(id)
		if not bool(rd.get("wild", false)):
			var rg := String(rd.get("region", ""))
			region_n[rg] = int(region_n.get(rg, 0)) + 1
	for p in parts:
		if not alive(p):
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		# v4.63 地盤（herd_*）：盤面上同區域的夥伴（含自己）達 herd_min 隻，接力改成 herd_combo，差額快取在 combo_add
		if d.has("herd_min"):
			var hn := int(region_n.get(String(d.get("herd_region", d.get("region", ""))), 0))
			if hn >= int(d["herd_min"]):
				p["combo_add"] = int(d.get("herd_combo", d["combo"])) - int(d["combo"])
			else:
				p.erase("combo_add")
		if String(d["eff"]) != "flock":
			p.erase("flock_add")
			continue
		var n := mini(FLOCK_MAX, int(count.get(String(p["id"]), 1)))
		p["flock_add"] = float(d.get("flock_step", 2.0)) * float(n - 1)


# 兩個格線矩形有沒有真的重疊。往內縮半個像素再比：只是邊貼邊的兩塊，
# 換算成像素會差 0.00006 左右，直接 intersects 會時準時不準
func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.grow(-0.5).intersects(b)


# =====================================================================
# 查詢：場、洞口
# =====================================================================
# 場：上層（磁鐵／聚光燈）與下層（加速道／減速帶／倍率帶）都算，
# 彈珠穿過就生效；中層是實體碰撞，不放進這裡。
func fields() -> Array:
	var out: Array = []
	for p in parts:
		if not alive(p) or int(p["layer"]) == DB.L_MID:
			continue
		if String(DB.def(String(p["id"]))["shape"]) == "field":
			out.append(p)
	return out


# 洞口：只有「下層的 zone」才是洞口，效果帶（field）不算
# 底部終點站第幾格（0..LAND_CELLS-1）
func slot_index(x: float) -> int:
	var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	return clampi(int(floor((x - G.FX0) / w)), 0, G.LAND_CELLS - 1)


# 這個 x 落點的終點站基本倍率（沒被終點站動物蓋住時用）；被封條封住的格子是 0
func slot_mul_at(x: float) -> float:
	var i := slot_index(x)
	if slot_seals.has(i):
		return 0.0
	if i < slot_muls.size():
		return float(slot_muls[i])
	return 1.0


# 這個落點是不是被封條封住、而且沒有終點站動物蓋掉封條（v4.59）
func slot_sealed(x: float) -> bool:
	return slot_seals.has(slot_index(x)) and pocket_at(x).is_empty()


func pocket_at(x: float) -> Dictionary:
	for p in parts:
		if not alive(p) or int(p["layer"]) != DB.L_BOTTOM:
			continue
		if String(DB.def(String(p["id"]))["shape"]) != "zone":
			continue
		var r := raw_rect_of(p)
		if x >= r.position.x and x <= r.end.x:
			return p
	return {}


func rotor_angle(idx: int) -> float:
	if bodies.has(idx):
		var b = bodies[idx]
		if is_instance_valid(b):
			return b.rotation
	return 0.0


# =====================================================================
# 機台外框＋發射軌道＋100° 圓弧
# 上半部左／上／右都有牆，右側通道另外用 672/706 兩道牆，
# 弧線從 θ=0 接到通道口，θ=100° 轉向左下，讓球從右上角進入釘子林。
# =====================================================================
func _build_frame() -> void:
	# v4.72：盤面頂端不封頂，圓弧整個搬到盤面上方的「軌道頭部」；
	# 球從洞口（盤面上方約 130px）以拋物線掉進天空區，任何格子都不必禁放。
	_wall(Vector2((G.FX0 - 2.0 + G.RAIL_CH_X + 20.0) * 0.5, G.HEAD_CEIL),
		Vector2(G.RAIL_CH_X + 20.0, G.HEAD_CEIL), 4.0, 0.30)                        # 天花板（v4.72e 拉到 12）
	_wall(Vector2(G.FX0 - 2.0, (G.HEAD_CEIL + G.LAND_Y) * 0.5),
		Vector2(G.FX0 - 2.0, G.LAND_Y), 4.0, SIDE_WALL_BOUNCE)                      # 左牆（補到天花板）
	var top_r := G.FY0        # v5.4：右牆只守盤面高度；盤面上方的軌道頭部不能擋住發射口
	_wall(Vector2(G.FX1 + 2.0, (top_r + G.LAND_Y) * 0.5),
		Vector2(G.FX1 + 2.0, G.LAND_Y), 4.0, SIDE_WALL_BOUNCE)                      # 右牆（補到盤面頂端）
	_wall(Vector2(G.RAIL_CH_X - G.RAIL_W, (G.LANE_WALL_TOP + G.RAIL_BOT) * 0.5),
		Vector2(G.RAIL_CH_X - G.RAIL_W, G.RAIL_BOT), 3.5, 0.0)                     # 通道內牆（v6.5：反彈 0；頂端留出飛出的空間）
	_wall(Vector2(G.RAIL_CH_X + G.RAIL_W, (G.CORNER_Y + G.RAIL_BOT) * 0.5),
		Vector2(G.RAIL_CH_X + G.RAIL_W, G.RAIL_BOT), 3.5, 0.0)                      # 通道外牆（＝外框內壁右，往上直接接右上圓角）
	# 發射中的球由軌道帶著走（ball_mgr._advance_lrail），離手後屋頂由 ball_mgr._roof_clamp 擋，上方只需要一道保險天花板。
	_wall(Vector2((G.FX0 + G.RAIL_CH_X + 24.0) * 0.5, G.LAND_Y + G.LAND_H + 6.0),
		Vector2(G.RAIL_CH_X + 24.0, G.LAND_Y + G.LAND_H + 6.0), 4.0, 0.30)          # 底盤


func _wall(center: Vector2, end: Vector2, radius: float, bounce: float) -> void:
	var w := StaticBody2D.new()
	w.position = center
	var mat := PhysicsMaterial.new()
	mat.bounce = bounce
	mat.friction = 0.02
	w.physics_material_override = mat
	var cs := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = radius
	cap.height = maxf(2.0 * radius + 1.0, 2.0 * center.distance_to(end) + 2.0 * radius)
	cs.shape = cap
	cs.rotation = (end - center).angle() + PI * 0.5
	w.add_child(cs)
	w.collision_layer = 2
	w.collision_mask = 0
	add_child(w)
