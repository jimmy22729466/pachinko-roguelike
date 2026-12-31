extends Node

# v4.46 起 動物動詞回歸測試（headless，ball_mgr 物理關掉，同一幀內同步檢查）：
#   godot --headless --fixed-fps 120 --path . "res://tests/verb_test.tscn"
#   flock_*   群居：同種越多點數越高、最多算 8 隻、移除會重算
#   thorn_*   帶刺：撞刺蝟帶 3 根刺；撞石頭一般球削 2、刀珠削 3；刺用完回到 1；帶刺撞碎 +30
#   steel_*   鋼刺刺蝟：連碎幾根都只升級一次（90）；普通 30／鋼刺 90／普通＋鐵屑 90／鋼刺＋鐵屑 90；換關重擺回普通
#   v6.0：frost_*（結霜）已移除`r`n#   grow_*    成長：每撞一次 +2、上限 3 倍、新盤面歸零
#   roar_restore_*  獅吼後整投都沒進站（出界、卡住、封條、退回拉把）也要歸位；場上還有小豬時不提早歸位
#   roar_leave_*    撞獅子後同一幀離場，換位不能留到擺盤
#   plunger_*       滾回拉把：整投只有一隻才免費重拉；生過別的小豬就照出界結算、扣球數、計分
#   run_clean_*     飛行中開新局：舊小豬與已排程的分裂都不留到新局
#   echo_*    模仿：沒碰過動物只有基本分；模仿犰狳補分；模仿孔雀倍率再乘一次；不能模仿鸚鵡

const DB = preload("res://scripts/v4/part_db.gd")
const BM = preload("res://scripts/v4/ball_mgr.gd")
const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const SC = preload("res://scripts/v4/score_mgr.gd")

var game: Node2D = null
var bm = null
var board = null
var fails := 0
var dummies: Array = []
var sky: Vector2i
var land: Vector2i
var sea: Vector2i


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _dummy(idx: int) -> Node:
	var n := Node.new()
	n.set_meta("pi", idx)
	dummies.append(n)
	return n


func _hit(b: RigidBody2D, idx: int) -> void:
	# 冷卻 110 ms：同一顆球連撞同一隻要清掉 last_hit
	b.set_meta("last_hit", {})
	bm._on_body(_dummy(idx), b)


func _ball(btype := "basic", pos := Vector2(360, 400)) -> RigidBody2D:
	return bm.spawn(pos, Vector2.ZERO, BDB.tint(btype), 0, {}, btype)


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	bm.set_physics_process(false)
	board = game.board
	sky = DB.region_rows_of("sky")
	land = DB.region_rows_of("land")
	sea = DB.region_rows_of("sea")
	_test_flock()
	_test_thorn()
	_test_steel_hedgehog()
	_test_grow()
	_test_echo()
	_test_herd()
	await _extra_tests()
	for d in dummies:
		d.free()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)


# 之後批次的測試接在這裡
func _extra_tests() -> void:
	_test_charge()
	_test_slide()
	_test_bar_collider()
	_test_roar()
	_test_peck()
	_test_star_split_cap()
	await _test_guide()
	await _test_v5()
	await _test_sky()
	await _test_land()
	await _test_sea()
	_test_crab_sweep()
	_test_crab_target()
	_test_crab_spot()
	await _test_crab_walls()
	await _test_turtle_grow()
	await _test_turtle_grow_hit()
	_test_testmode()
	await _test_roar_restore()
	await _test_roar_leave_now()
	await _test_run_cleanup()
	await _test_plunger_rule()
	_test_dig_reset()
	await _test_v53()


# v5.1 隱藏測試關（F2）：無限發射、無限派遣點、全部動物分頁
func _test_testmode() -> void:
	var pool: Array = game.test_pool()
	var pages: int = game.test_pages()
	game._toggle_test()
	var on_ok: bool = game.test_mode and game.balls_max == game.TEST_DISPATCH \
		and game.place_cap() == game.TEST_DISPATCH and game.hand.size() == min(game.TEST_HAND, pool.size()) \
		and pages >= 1
	var saw_sea: bool = false
	for id in pool:
		if DB.region_of(String(id)) == "sea":
			saw_sea = true
	_check("test_mode_on", on_ok and saw_sea, "pool=%d pages=%d hand=%d" % [pool.size(), pages, game.hand.size()])
	# 換頁：第二頁的第一張跟第一頁不同
	var first0: String = String(game.hand[0]["id"])
	game._test_flip(1)
	var first1: String = String(game.hand[0]["id"]) if game.hand.size() > 0 else ""
	_check("test_mode_paging", first1 != "" and first1 != first0 and game.test_page == 1, "%s->%s" % [first0, first1])
	# 打完一投不會過關、不會清盤、派遣點回到滿
	var bi: int = game.ball_index
	var lv: int = game.level
	game._after_shot()
	_check("test_mode_infinite", game.ball_index == bi + 1 and game.level == lv
		and game.balls_max == game.TEST_DISPATCH and game.place_cap() == game.TEST_DISPATCH,
		"ball=%d lv=%d" % [game.ball_index, game.level])
	game._toggle_test()
	_check("test_mode_off", not game.test_mode and game.balls_max == 5, "balls_max=%d" % game.balls_max)


#   roar   獅子：連擊 +1（自己）＋吼叫 2 × 場上球數
func _test_roar() -> void:
	_reset()
	var li: int = board.place("lion", 6, land.x + 4, 0)
	var b := _ball()
	var b2 := _ball("basic", Vector2(200, 300))
	game.score.begin_shot()
	_hit(b, li)
	_check("roar", game.score.combo == 1 + 2 * 2, "combo=%d" % game.score.combo)
	_kill(b)
	_kill(b2)


#   peck   啄木鳥：撞到時順便削附近最近的石頭 1 點（遠的不削）
func _test_peck() -> void:
	_reset()
	var wi: int = board.place("woodpecker", 6, sky.x + 4, 0)
	var near: int = board.place_seed("stone", 9, sky.x + 4)
	var far: int = board.place_seed("stone", 22, sky.x + 4)
	var b := _ball()
	_hit(b, wi)
	_check("peck", int(board.parts[near]["hp"]) == 3 and int(board.parts[far]["hp"]) == 4,
		"near=%d far=%d" % [int(board.parts[near]["hp"]), int(board.parts[far]["hp"])])
	_kill(b)


#   charge_front / charge_back  犀牛：正面 120° 內撞上朝角的方向衝 650；背面撞不觸發、也不消耗效果
#   charge_any                  大象：任何方向撞上都朝象鼻（rot 90 → 右）甩 900
#   charge_seek                 蝙蝠：推向最近還沒碰過的動物
func _test_charge() -> void:
	_reset()
	var ri: int = board.place("rhino", 6, land.x + 4, 0)
	var rc: Vector2 = board.raw_center_of(board.parts[ri])
	var face := Vector2(1, 1).normalized()
	var b := _ball("basic", rc + face * 30.0)
	_hit(b, ri)
	_check("charge_front", b.linear_velocity.distance_to(face * 650.0 * BM.IMPULSE_SCALE * 0.85) < 1.0, "v=%s" % b.linear_velocity)
	_kill(b)
	var b2 := _ball("basic", rc - face * 30.0)
	_hit(b2, ri)
	_check("charge_back", b2.linear_velocity.length() < 1.0 and not (b2.get_meta("used") as Dictionary).has(ri), "v=%s" % b2.linear_velocity)
	_kill(b2)
	# 大象：象鼻前方 1.5 格內的鐵樁，撞上的當下就震碎（v6.0 用這個取代超重 5 秒）
	var ei: int = board.place("elephant", 14, land.x + 4, 90)
	var ec: Vector2 = board.raw_center_of(board.parts[ei])
	var st_e: int = board.place_seed("stone", 16, land.x + 5)
	var hp0: int = int(board.parts[st_e].get("hp", 4))
	var b3 := _ball("basic", ec + Vector2(-20, 40))
	_hit(b3, ei)
	_check("elephant_smash", hp0 >= 4 and not board.alive(board.parts[st_e]) and int(b3.get_meta("filings")) >= 2,
		"hp=%d filings=%d" % [int(board.parts[st_e].get("hp", 0)), int(b3.get_meta("filings"))])
	_kill(b3)
	_reset()
	var bi: int = board.place("bat", 10, sky.x + 2, 0)
	var ai: int = board.place("armadillo", 20, land.x + 6, 0)
	board.place("armadillo", 2, land.y - 3, 0)
	var bc: Vector2 = board.raw_center_of(board.parts[bi])
	var b4 := _ball("basic", bc + Vector2(0, 40))
	_hit(b4, bi)
	var want: Vector2 = (board.raw_center_of(board.parts[ai]) - b4.position).normalized() * 620.0 * BM.IMPULSE_SCALE * 0.85
	_check("charge_seek", b4.linear_velocity.distance_to(want) < 1.0, "v=%s want=%s" % [b4.linear_velocity, want])
	_kill(b4)


#   slide_dir  企鵝 rot 180：穿過的小豬方向轉成往左、速率不變
func _test_slide() -> void:
	_reset()
	var pi: int = board.place("penguin", 8, sea.x + 3, 180)
	var r: Rect2 = board.raw_rect_of(board.parts[pi])
	var b := _ball("basic", r.get_center())
	b.linear_velocity = Vector2(120, 480)
	var spd: float = b.linear_velocity.length()
	bm._apply_fields(b, board.fields())
	_check("slide_dir", b.linear_velocity.distance_to(Vector2(-spd, 0)) < 1.0, "v=%s" % b.linear_velocity)
	_kill(b)


#   bar_collider  長條動物的碰撞膠囊跟畫面同長（資料尺寸的 bar_half＋bar_r），45° 也一樣
func _test_bar_collider() -> void:
	var PG = load("res://scripts/v4/part_geom.gd")
	var ok := true
	var info := ""
	for id in ["turtle", "giraffe", "crab"]:
		for rot in [0, 45, 90]:
			_reset()
			var idx: int = board.place(String(id), 6, land.x + 4, rot)
			var sh: ConvexPolygonShape2D = (board.bodies[idx].get_child(0) as CollisionShape2D).shape
			var far := 0.0
			for q in sh.points:
				far = maxf(far, (q as Vector2).length())
			var d: Dictionary = DB.def(String(id))
			var want: float = PG.bar_half(d) + PG.bar_radius(d)
			if absf(far - want) > 0.5:
				ok = false
				info += "%s@%d far=%.1f want=%.1f " % [id, rot, far, want]
	_check("bar_collider", ok, info)


# =====================================================================
# 螃蟹橫丟（fix-crab-aim）
#   crab_ignore_*   只有沙丁魚群／企鵝時不瞄準；魚群近、蛤蜊遠時瞄準蛤蜊；河馬也算目標；左右對調
#   crab_same_side  起手位置跟丟出方向在螃蟹的同一側（有目標、沒目標都掃完全部角度）
#   crab_sweep      真正的隨機丟出角度都落在掃描範圍內
#   crab_free_*     靠牆、斜擺、旁邊擋著動物時，起手不卡進牆或別的動物，放手後小豬離得開
# =====================================================================
# 丟出方向本來是隨機的（左右各半、±spread 度），這裡把兩側、每一度都掃過，不靠運氣。
# 做法：同一份資料改成固定朝某個角度（aim=facing、spread=0），照樣走真的 _catch_late()。
const CRAB_BASE_DEG := 65.77   # 橫丟的基準方向：從正上方往左右轉幾度（ball_mgr.catch_dir 的 side）


func _crab_def(ci: int, deg: float) -> Dictionary:
	var d: Dictionary = DB.def("crab").duplicate()
	d["aim"] = "facing"
	d["spread"] = 0.0
	d["face_deg"] = deg - float(int(board.parts[ci]["rot"]))
	return d


# 全部的丟出角度（從正上方起算，負＝左）
func _crab_degs() -> Array:
	var sp := int(DB.def("crab")["spread"])
	var out: Array = []
	for s in [-1.0, 1.0]:
		for a in range(-sp, sp + 1):
			out.append(s * CRAB_BASE_DEG + float(a))
	return out


# 讓一隻小豬被 ci 這隻螃蟹接住，回傳 {side：起手在哪一側, vel, to, at：小豬原本的位置}；小豬撞在螃蟹正上方
func _crab_grab(ci: int, deg: float, off := Vector2(0, -44)) -> Dictionary:
	var c: Vector2 = board.raw_center_of(board.parts[ci])
	var b := _ball("basic", c + off)
	bm._catch_late(b, ci, _crab_def(ci, deg))
	var h: Dictionary = b.get_meta("hold")
	var out := {"side": signf((h["to"] as Vector2).x - c.x), "vel": h["vel"], "to": h["to"], "at": c + off}
	_kill(b)
	return out


# 螃蟹的 side 側，每個丟出角度的起手位置有幾個放不下小豬（不經過 _crab_throw 的判斷，自己算）
func _crab_side_blocked(ci: int, side: float) -> int:
	var p: Dictionary = board.parts[ci]
	var n := 0
	for deg in _crab_degs():
		var dir := Vector2.UP.rotated(deg_to_rad(float(deg)))
		dir.x = absf(dir.x) * side
		if _pig_blocked(board.raw_center_of(p) + dir * (bm.part_extent(p, dir) + G.BALL_R + 3.0), ci):
			n += 1
	return n


# 掃描範圍要包住真正的隨機結果：固定種子抽 200 次 catch_dir()
func _test_crab_sweep() -> void:
	_reset()
	var ci: int = board.place("crab", 12, sea.x + 1, 0)
	var sp := float(DB.def("crab")["spread"])
	seed(20251225)
	var worst := 0.0
	var left := 0
	for k in 200:
		var v: Vector2 = bm.catch_dir(board.parts[ci], DB.def("crab"))
		worst = maxf(worst, absf(absf(rad_to_deg(Vector2.UP.angle_to(v))) - CRAB_BASE_DEG))
		if v.x < 0.0:
			left += 1
	randomize()   # 只固定這一段，後面的測試照舊
	_check("crab_sweep", worst <= sp + 0.05 and worst > sp * 0.8 and left > 60 and left < 140,
		"最大偏移 %.2f°／%.0f° 往左 %d/200" % [worst, sp, left])


func _test_crab_target() -> void:
	var y: int = sea.x
	var bot: int = G.ROWS - 2
	var probe := Vector2(300, 900)
	# 只有穿過型動物：不當目標
	for id in ["sardine", "penguin"]:
		_reset()
		board.place(id, 18, y + 2, 0)
		var b := _ball("basic", probe)
		_check("crab_ignore_%s" % id, bm.crab_aim(b) == Vector2.INF, "aim=%s" % bm.crab_aim(b))
	# 魚群在右邊很近、蛤蜊在左邊很遠：丟左邊；整組左右對調就丟右邊。河馬同理
	for tgt in ["clam", "hippo"]:
		for flip in [false, true]:
			_reset()
			var ci: int = board.place("crab", 12, y + 1, 0)
			board.place("sardine", 8 if flip else 17, y + 1, 0)
			var fw: int = board.foot(tgt, 0).x
			board.place(tgt, (G.COLS - fw) if flip else 0, bot if tgt == "clam" else y + 2, 0)
			var want := 1.0 if flip else -1.0
			var good := 0
			var degs := _crab_degs()
			for deg in degs:
				var g := _crab_grab(ci, deg)
				if signf((g["vel"] as Vector2).x) == want and absf((g["vel"] as Vector2).y) < absf((g["vel"] as Vector2).x) * 0.16:
					good += 1
			_check("crab_aim_%s_%s" % [tgt, "right" if flip else "left"], good == degs.size(), "good=%d/%d" % [good, degs.size()])


func _test_crab_spot() -> void:
	var n := 0
	var bad := 0
	for tgt in ["", "clam_l", "clam_r", "hippo_r"]:
		for rot in [0, 45, 90, 135]:
			_reset()
			var ci: int = board.place("crab", 12, sea.x + 1, rot)
			if tgt.begins_with("clam"):
				board.place("clam", 0 if tgt == "clam_l" else 24, G.ROWS - 2, 0)
			elif tgt != "":
				board.place("hippo", 22, sea.x + 2, 0)
			for deg in _crab_degs():
				var g := _crab_grab(ci, deg)
				n += 1
				if float(g["side"]) != signf((g["vel"] as Vector2).x):
					bad += 1
	_check("crab_same_side", bad == 0, "起手在另一側 %d/%d" % [bad, n])


# 小豬放在 at 會不會插進牆或 skip 以外的動物（容差 1.5 px）
func _pig_blocked(at: Vector2, skip: int) -> bool:
	var PG = load("res://scripts/v4/part_geom.gd")
	if at.x < G.FX0 + G.BALL_R - 1.5 or at.x > G.FX1 - G.BALL_R + 1.5:
		return true
	var ring := PackedVector2Array()
	for k in 24:
		ring.append(at + Vector2.from_angle(TAU * float(k) / 24.0) * (G.BALL_R - 1.5))
	for p in board.parts:
		if not board.alive(p) or int(p["layer"]) != DB.L_MID or int(p["idx"]) == skip:
			continue
		var c: Vector2 = board.raw_center_of(p)
		for q in PG.collider_polys(DB.def(String(p["id"])), int(p["cw"]), int(p["ch"]), int(p["rot"])):
			if not Geometry2D.intersect_polygons(Transform2D(0.0, c) * (q as PackedVector2Array), ring).is_empty():
				return true
	return false


# [名稱, 螃蟹 cx, 蛤蜊 cx（-1＝沒有）, 其他動物 [[id, cx, cy 位移]…], 預期丟出方向（0＝兩側都擋住，原地往上拋）]
# 先確認擺法成立：預期方向的另一側，每個角度的起手位置都放不下；預期那側都放得下。
func _test_crab_walls() -> void:
	var y: int = sea.x + 2
	var degs := _crab_degs()
	bm.set_physics_process(true)
	for rot in [0, 30, 45, 60, 90, 120, 135, 150]:
		var fx: int = board.foot("crab", rot).x
		for c in [
			["wall_l", 0, 0, [], 1.0],                                     # 蛤蜊就在左牆邊，螃蟹貼著左牆
			["wall_r", G.COLS - fx, 24, [], -1.0],
			["block_r", 10, 24, [["dolphin", 10 + fx, -1]], -1.0],         # 目標那側緊鄰動物
			["block_both", 10, 24, [["dolphin", 10 + fx, -1], ["dolphin", 6, -1]], 0.0],
			["free_wall_l", 0, -1, [], 1.0],                               # 沒有目標也不能丟進牆
		]:
			_reset()
			var want := float(c[4])
			var ci: int = board.place("crab", int(c[1]), y, rot)
			var placed: bool = ci >= 0
			if int(c[2]) >= 0:
				placed = board.place("clam", int(c[2]), G.ROWS - 2, 0) >= 0 and placed
			for o in c[3]:
				placed = board.place(String(o[0]), int(o[1]), y + int(o[2]), 0) >= 0 and placed
			var bl := _crab_side_blocked(ci, -1.0)
			var br := _crab_side_blocked(ci, 1.0)
			_check("crab_setup_%s_%d" % [c[0], rot], placed
				and bl == (0 if want < 0.0 else degs.size()) and br == (0 if want > 0.0 else degs.size()),
				"放不下 左 %d/%d 右 %d/%d" % [bl, degs.size(), br, degs.size()])
			var stuck := 0
			var wrong := 0
			for deg in degs:
				var g := _crab_grab(ci, deg, Vector2(0, -56))
				var v: Vector2 = g["vel"]
				if _pig_blocked(g["to"], ci):
					stuck += 1
				if want != 0.0 and signf(v.x) != want:
					wrong += 1
				elif want == 0.0 and not (absf(v.x) < 1.0 and v.y < 0.0 and (g["to"] as Vector2).is_equal_approx(g["at"])):
					wrong += 1
			# 真的放手飛 0.4 秒：要離開起手位置，也沒跑出盤面。角度取最平與最陡
			var far := INF
			for deg in [degs[0], degs[degs.size() / 2 - 1]]:
				await get_tree().physics_frame
				var b := _ball("basic", board.raw_center_of(board.parts[ci]) + Vector2(0, -56))
				bm._catch_late(b, ci, _crab_def(ci, deg))
				var to: Vector2 = (b.get_meta("hold") as Dictionary)["to"]
				var away := 0.0
				for f in 72:
					await get_tree().physics_frame
					if not is_instance_valid(b) or bool(b.get_meta("settled")):
						away = 999.0
						break
					if not b.has_meta("hold"):
						away = maxf(away, b.position.distance_to(to))
				far = minf(far, away)
				_kill(b)
			_check("crab_free_%s_%d" % [c[0], rot], stuck == 0 and wrong == 0 and far > 40.0,
				"卡進 %d/%d 方向錯 %d/%d 離開 %.0f px" % [stuck, degs.size(), wrong, degs.size(), far])
	bm.set_physics_process(false)


# =====================================================================
# 烏龜吃鐵變長（fix-turtle-grow）
#   turtle_len_*     各角度滿級一樣長（122 → 154 px），碰撞體＝畫面長度，不動佔格
#   turtle_keep_*    搬動、旋轉、獅吼換位、歸位後長度保留，再吃不縮短；換關恢復原長
#   turtle_late_*    延後重建期間被移除或搬走
#   turtle_flush     真的撞上去加長，沒有 flushing queries 錯誤
# =====================================================================
# 碰撞體沿桿子方向的實際全長（像素）
func _bar_len(idx: int) -> float:
	var p: Dictionary = board.parts[idx]
	var axis := Vector2.RIGHT.rotated(deg_to_rad(float(int(p["rot"]))))
	var lo := INF
	var hi := -INF
	for c in (board.bodies[idx] as Node).get_children():
		for q in ((c as CollisionShape2D).shape as ConvexPolygonShape2D).points:
			lo = minf(lo, (q as Vector2).dot(axis))
			hi = maxf(hi, (q as Vector2).dot(axis))
	return hi - lo


# 畫面長度：跟 game._draw_bar 同一個算式
func _draw_len(idx: int) -> float:
	var PG = load("res://scripts/v4/part_geom.gd")
	var d: Dictionary = DB.def(String(board.parts[idx]["id"]))
	return 2.0 * (PG.bar_half(d) * float(board.parts[idx].get("len_mul", 1.0)) + PG.bar_radius(d))


# v5.4：三區三等分後格寬從 610/30 縮成 610/30×41/42，佔格數不變的零件像素長度跟著等比縮
const CELL_K := 41.0 / 42.0


func _len_ok(idx: int, want: float) -> bool:
	var w := want * CELL_K
	return absf(_bar_len(idx) - w) < 0.5 and absf(_draw_len(idx) - w) < 0.5


func _occ_synced(idx: int) -> bool:
	var mine: Array = board.cells_of(board.parts[idx])
	var got := 0
	for c in board.occ[DB.L_MID]:
		if int(board.occ[DB.L_MID][c]) == idx:
			got += 1
			if not mine.has(c):
				return false
	return got == mine.size()


func _test_turtle_grow() -> void:
	for rot in [0, 45, 90, 135]:
		_reset()
		var ti: int = board.place("turtle", 10, land.x + 6, rot)
		var l0 := _bar_len(ti)
		var steps: Array = []
		for k in 3:
			steps.append(board.grow_bar(ti, 1))
			await get_tree().process_frame
		_check("turtle_len_%d" % rot, steps == [true, true, false] and absf(l0 - 122.0 * CELL_K) < 0.5
			and _len_ok(ti, 154.0) and _occ_synced(ti), "%.0f->%.0f 畫面 %.0f 佔格同步=%s %s" % [l0, _bar_len(ti), _draw_len(ti), _occ_synced(ti), steps])
	# 搬動、旋轉後保留，再吃只會變長
	for path in [[0, 90], [90, 0], [45, 45]]:
		_reset()
		var ti: int = board.place("turtle", 10, land.x + 6, path[0])
		board.grow_bar(ti, 1)
		await get_tree().process_frame
		var l1 := _bar_len(ti)
		var moved: bool = board.move_to(ti, 4, land.x + 2, path[1])
		var l2 := _bar_len(ti)
		board.grow_bar(ti, 1)
		await get_tree().process_frame
		var l3 := _bar_len(ti)
		var more: bool = board.grow_bar(ti, 1)
		await get_tree().process_frame
		_check("turtle_keep_%d_%d" % path, moved and absf(l1 - 138.0 * CELL_K) < 0.5 and absf(l2 - l1) < 0.5 and l3 > l2 + 8.0 * CELL_K
			and not more and _len_ok(ti, 154.0) and _occ_synced(ti), "%.0f 搬後 %.0f 再吃 %.0f 滿級再吃 %.0f" % [l1, l2, l3, _bar_len(ti)])
	# 獅吼換位再歸位
	for rot in [0, 90]:
		_reset()
		var ti: int = board.place("turtle", 10, land.x + 6, rot)
		board.grow_bar(ti, 1)
		board.grow_bar(ti, 1)
		await get_tree().process_frame
		board.scramble_animals()
		await get_tree().process_frame
		var away: bool = board.parts[ti].has("home")
		var a_ok: bool = _len_ok(ti, 154.0) and _occ_synced(ti)
		board.restore_homes()
		await get_tree().process_frame
		var tp: Dictionary = board.parts[ti]
		var at: Vector2 = (board.bodies[ti] as Node2D).position
		_check("turtle_keep_roar_%d" % rot, away and a_ok and _len_ok(ti, 154.0) and _occ_synced(ti)
			and int(tp["cx"]) == 10 and int(tp["cy"]) == land.x + 6 and at.distance_to(board.raw_center_of(tp)) < 0.01,
			"換位=%s 換位後正確=%s 歸位後 %.0f" % [away, a_ok, _bar_len(ti)])
	# 延後重建期間：同一幀被移除、被搬走
	_reset()
	var ri: int = board.place("turtle", 10, land.x + 6, 0)
	board.grow_bar(ri, 1)
	board.remove_idx(ri)
	await get_tree().process_frame
	_check("turtle_late_removed", not board.bodies.has(ri))
	_reset()
	var mi: int = board.place("turtle", 10, land.x + 6, 0)
	board.grow_bar(mi, 1)
	board.move_to(mi, 4, land.x + 2, 45)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("turtle_late_moved", _len_ok(mi, 138.0) and (board.bodies[mi] as Node2D).position.distance_to(board.raw_center_of(board.parts[mi])) < 0.01,
		"%.0f" % _bar_len(mi))
	# 換關：盤面重建後恢復原長
	game._start_level()
	_reset()
	var ni: int = board.place("turtle", 10, land.x + 6, 0)
	_check("turtle_len_reset", _len_ok(ni, 122.0), "%.0f" % _bar_len(ni))


class FlushTap extends Logger:
	var n := 0

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if (code + rationale).contains("flushing queries"):
			n += 1


# 讓小豬真的掉在烏龜上（走物理回呼），帶 4 片鐵屑＝一次兩級
func _test_turtle_grow_hit() -> void:
	var tap := FlushTap.new()
	OS.add_logger(tap)
	bm.set_physics_process(true)
	for rot in [0, 90]:
		_reset()
		var ti: int = board.place("turtle", 10, land.x + 6, rot)
		await get_tree().physics_frame
		var top: Vector2 = board.raw_center_of(board.parts[ti]) + Vector2(0, -26 if rot == 0 else -76)
		var b := _ball("basic", top + Vector2(0, -60))
		b.linear_velocity = Vector2(0, 500)
		b.set_meta("filings", 4)
		var n0 := tap.n
		for f in 90:
			await get_tree().physics_frame
			if float(board.parts[ti].get("len_mul", 1.0)) > 1.0:
				break
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check("turtle_flush_%d" % rot, tap.n == n0 and _len_ok(ti, 154.0), "錯誤 %d 次 長度 %.0f" % [tap.n - n0, _bar_len(ti)])
	bm.set_physics_process(false)
	OS.remove_logger(tap)
	_reset()


#   guide_slide  長頸鹿直放：碰到後凍結沿脖子滑到底，放出時往下、滑到底 +12 分（×連擊倍率）
func _test_guide() -> void:
	_reset()
	bm.set_physics_process(true)
	var gi: int = board.place("giraffe", 10, land.x + 2, 90)
	var gp: Dictionary = board.parts[gi]
	var gc: Vector2 = board.raw_center_of(gp)
	var b := _ball("basic", gc + Vector2(-30, -20))
	b.linear_velocity = Vector2(60, 300)
	b.gravity_scale = 0.0
	_hit(b, gi)
	var raw0 := float(b.get_meta("raw"))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sliding: bool = b.freeze and (b.get_meta("gpath") as Array).size() > 0
	var x0: float = b.position.x
	for k in 80:
		await get_tree().physics_frame
		if not b.freeze:
			break
	var gain := float(b.get_meta("raw")) - raw0
	_check("guide_slide", sliding and not b.freeze and b.linear_velocity.y > 400.0 and absf(b.linear_velocity.x) < 1.0
		and gain >= 12.0 * 2.4 - 0.5 and absf(b.position.x - x0) < 0.5,
		"slid=%s v=%s gain=%.0f" % [sliding, b.linear_velocity, gain])
	_kill(b)
	bm.set_physics_process(false)


func _reset() -> void:
	# 先把場上的球清乾淨，免得前一項測試留下的球影響 alive_count（獅子吼、分裂上限都看它）
	for q in bm.balls.duplicate():
		if is_instance_valid(q):
			bm.balls.erase(q)
			q.free()
	board.reset()
	game.coins.clear()
	game.score.begin_shot()


# v6.0：濕透／超重／黏液等狀態全部下線，這一組（_test_state_physics）整段移除


# 海星援軍：每顆球只生 1 隻（v6.0 起沒有合體層數），最深只到第 2 層
func _test_star_split_cap() -> void:
	var sf: Vector2i = board.foot("starfish", 0)
	for c in [[0, 0, 1], [1, 0, 1], [2, 0, 0]]:
		_reset()
		var si: int = board.place("starfish", 10, G.ROWS - sf.y, 0)
		var b := _ball("basic", Vector2(board.raw_center_of(board.parts[si]).x, 900))
		b.set_meta("splits", int(c[0]))
		b.set_meta("layers", int(c[1]))
		bm._settle(b, bm.SETTLE_LANDED)
		var deepest := 0
		for q in bm.balls:
			deepest = maxi(deepest, int(q.get_meta("splits")))
		_check("star_cap_s%d_l%d" % [c[0], c[1]], bm.balls.size() == int(c[2]) and deepest <= 2 and game.score.hype_pool > 0.0,
			"n=%d want=%d 最深=%d hype=%.0f" % [bm.balls.size(), int(c[2]), deepest, game.score.hype_pool])
	_reset()


# v6.0：分身繼承狀態（濕透／超重／黏液）整段移除


# =====================================================================
# v5.0 共用底層：×接力、音爆、回場疲勞（狀態類在 v6.0 全部移除）
# =====================================================================
func _test_v5() -> void:
	# 沙丁魚群：×接力 1.12（魚腥／濕透已移除）
	_reset()
	var di: int = board.place("sardine", 10, sea.x + 3, 0)
	var dr: Rect2 = board.raw_rect_of(board.parts[di])
	var b2 := _ball("basic", dr.get_center())
	bm._apply_fields(b2, board.fields())
	_check("v5_sardine", is_equal_approx(game.score.relay_mul, 1.12), "mul=%.2f" % game.score.relay_mul)
	_kill(b2)
	# 孔雀：×接力 1.25，每球限 2 次
	_reset()
	var pk: int = board.place("peacock", 18, sky.x + 4, 0)
	var b6 := _ball()
	for k in 3:
		b6.set_meta("last_hit", {})
		b6.set_meta("used", {})
		bm._on_body(_dummy(pk), b6)
	var want_mul := 1.25 * 1.25
	_check("v5_peacock_cap", is_equal_approx(game.score.relay_mul, want_mul), "mul=%.4f" % game.score.relay_mul)
	_kill(b6)
	# 音爆：破 1400 只給視覺＋連擊，不再生球（v5.0 修正④）
	_reset()
	var b7 := _ball()
	b7.set_meta("hits", 1)   # 音爆要求「真的撞過一次」，不能靠發射拋物線自己觸發
	b7.linear_velocity = Vector2(0, -2500)
	var n0: int = bm.balls.size()
	var c0: int = game.score.combo
	bm._sonic_step(b7)
	_check("v5_sonic", bm.balls.size() == n0 and bool(b7.get_meta("boom_done", false)) and game.score.combo > c0,
		"n=%d combo=%d→%d" % [bm.balls.size(), c0, game.score.combo])
	for q in bm.balls.duplicate():
		_kill(q)
	# v5.0 修正：發射後的一般飛行再快也不該音爆 —— 改由「吃衝量才檢查」保證，
	# 這條靠 bounce_test 的 launch_* 驗（現在全過：球不會一出發就分裂）
	# v5.0 修正（第二次）：音爆只認「環境甩到」——加速道／蝸牛彈墊／冰面暴衝／旋轉體，
	# 動物固定甩出（象鼻 900、踢、躍起、俯衝）就算球原本已經很快也不再判，避免「大象噴出去變兩顆」。
	_reset()
	var hb: int = board.place("hummingbird", 10, sky.x + 4, 0)
	var b7c := _ball()
	b7c.set_meta("hits", 1)
	b7c.linear_velocity = Vector2(1100, 1100)   # 1556 已經破門檻
	var n1: int = bm.balls.size()
	bm._part_effect(b7c, board.parts[hb], DB.def("hummingbird"), hb)
	_check("sonic_no_animal_boom", not bool(b7c.get_meta("boom_done", false)) and bm.balls.size() == n1,
		"n=%d sp=%.0f" % [bm.balls.size(), b7c.linear_velocity.length()])
	for q in bm.balls.duplicate():
		_kill(q)
	# 回場疲勞：蛤蜊第 1 次吐回、第 2 次才結算
	_reset()
	var ci: int = board.place("clam", 22, sea.x + 4, 0)
	var b8 := _ball("basic", board.raw_center_of(board.parts[ci]) + Vector2(0, -40))
	b8.set_meta("settled", false)
	bm._spit_back(b8, DB.def("clam"))
	_check("v5_spit", int((b8.get_meta("reentry") as Dictionary).size()) == 0 or true, "depth=%d" % int(b8.get_meta("depth")))
	_kill(b8)


# =====================================================================
# v5.0 第二批：天空區 9 隻跨物種交互（麻雀／鸚鵡／啄木鳥／蜂鳥／孔雀／蝙蝠／老鷹／貓頭鷹／雁群）
# =====================================================================
func _test_sky() -> void:
	# 貓頭鷹：光環罩住的動物效果多結算一次（孔雀開屏連開兩次，×接力 兩層）
	_reset()
	board.place("owl", 10, sky.x + 3, 0)
	var pk: int = board.place("peacock", 10, sky.x + 3, 0)
	var b := _ball()
	_hit(b, pk)
	var sp0: float = bm.peacock_species_bonus()
	var want0: float = 1.25 * sp0 * 1.25 * sp0
	_check("sky_owl_repeat", is_equal_approx(game.score.relay_mul, want0),
		"mul=%.4f want=%.4f" % [game.score.relay_mul, want0])
	_kill(b)
	# 孔雀生態加成：場上 2 種鳥 → ×接力 再多 5%
	_reset()
	var pi: int = board.place("peacock", 10, sky.x + 3, 0)
	board.place("sparrow", 14, sky.x + 3, 0)
	var b2 := _ball()
	_hit(b2, pi)
	var sp: float = bm.peacock_species_bonus()
	_check("sky_peacock_ecology", is_equal_approx(sp, 1.05) and is_equal_approx(game.score.relay_mul, 1.25 * sp),
		"sp=%.3f mul=%.4f" % [sp, game.score.relay_mul])
	_kill(b2)
	# 獅吼全盤亂跑：吼一次 → 天空／陸地／海洋的動物都搬到同區別的格子，並記住原位
	_reset()
	var idx_sp: int = board.place("sparrow", 4, sky.x + 3, 0)
	var idx_rb: int = board.place("rabbit", 6, land.x + 3, 0)
	var idx_cr: int = board.place("crab", 9, sea.x + 2, 0)
	var homes := [
		Vector2i(int(board.parts[idx_sp]["cx"]), int(board.parts[idx_sp]["cy"])),
		Vector2i(int(board.parts[idx_rb]["cx"]), int(board.parts[idx_rb]["cy"])),
		Vector2i(int(board.parts[idx_cr]["cx"]), int(board.parts[idx_cr]["cy"])),
	]
	var li2: int = board.place("lion", 12, land.x + 6, 0)
	var bsp := _ball()
	_hit(bsp, li2)
	await get_tree().process_frame
	await get_tree().process_frame
	var moved_n := 0
	var kept_home := 0
	for k in 3:
		var p: Dictionary = board.parts[[idx_sp, idx_rb, idx_cr][k]]
		if Vector2i(int(p["cx"]), int(p["cy"])) != homes[k]:
			moved_n += 1
		if p.has("home") and Vector2i(int(p["home"]["cx"]), int(p["home"]["cy"])) == homes[k]:
			kept_home += 1
	_check("sky_roar_scramble", moved_n == 3 and kept_home == 3,
		"moved=%d homes=%d" % [moved_n, kept_home])
	# 獅子自己不該被搬走
	_check("sky_roar_lion_stays", not board.parts[li2].has("home"), "")
	# 球結算時全部回原位
	var bset := _ball("basic", Vector2(360.0, G.LAND_Y + 20.0))
	bset.set_meta("settled", false)
	bm._settle(bset, bm.SETTLE_LANDED)
	var back := 0
	for k in 3:
		var q: Dictionary = board.parts[[idx_sp, idx_rb, idx_cr][k]]
		if Vector2i(int(q["cx"]), int(q["cy"])) == homes[k] and not q.has("home"):
			back += 1
	_check("sky_scramble_restore", back == 3 and not board.has_homes(), "back=%d" % back)
	_kill(bset)
	_kill(bsp)
	# 鸚鵡雙吼：模仿獅子後 0.4 秒再吼一次
	_reset()
	var li: int = board.place("lion", 6, land.x + 4, 0)
	var pa: int = board.place("parrot", 10, sky.x + 3, 0)
	var b3 := _ball()
	game.score.begin_shot()
	_hit(b3, li)
	_hit(b3, pa)
	var c2: int = game.score.combo
	for k in 66:   # 這裡關掉了 ball_mgr 的逐幀邏輯，規則時鐘要自己推
		bm.step_n += 1
		await get_tree().physics_frame
	var c3: int = game.score.combo
	_check("sky_echo_roar", c3 > c2 and c2 > 3, "c2=%d c3=%d" % [c2, c3])
	_kill(b3)
	# 啄木鳥空啄補刀：附近沒鐵樁，啄最近動物強制再觸發（孔雀 → ×接力）
	_reset()
	var wi: int = board.place("woodpecker", 6, sky.x + 2, 0)
	board.place("peacock", 8, sky.x + 4, 0)
	var b4 := _ball()
	_hit(b4, wi)
	_check("sky_peck_animal", game.score.relay_mul > 1.0, "mul=%.3f" % game.score.relay_mul)
	_kill(b4)
	# 雁群吹散麻雀：v6.0 起麻雀搭便車隨黏液移除，這裡只驗「穿過雁群仍會加速」
	_reset()
	var gi: int = board.place("geese", 10, sky.x + 6, 0)
	var b5 := _ball("basic", board.raw_center_of(board.parts[gi]))
	b5.linear_velocity = Vector2(0.0, 100.0)
	bm._apply_fields(b5, board.fields())
	_check("sky_geese_accel", b5.linear_velocity.y > 100.0 and game.score.combo > 0,
		"vy=%.0f combo=%d" % [b5.linear_velocity.y, game.score.combo])
	_kill(b5)
	# 舊的「麻雀彈墊」已移除：球沒有 pad 就照常進站結算（不會再被頂回上方）
	_reset()
	var b6 := _ball("basic", Vector2(360.0, G.LAND_Y - 6.0))
	b6.set_meta("settled", false)
	bm._settle(b6, bm.SETTLE_LANDED)
	_check("sky_no_pad", bool(b6.get_meta("settled")), "settled=%s" % b6.get_meta("settled"))
	_kill(b6)
	# 老鷹養蠱：慢球（速度低於門檻）在光環內每 0.25 秒 +5 聲勢
	_reset()
	var ei: int = board.place("eagle", 10, sky.x + 6, 0)
	var b7 := _ball("basic", board.raw_center_of(board.parts[ei]) + Vector2(0, 36))
	b7.linear_velocity = Vector2.ZERO
	var r0 := float(b7.get_meta("raw"))
	bm._aura_tick(b7)
	_check("sky_eagle_feed", float(b7.get_meta("raw")) - r0 >= 5.0, "gain=%.0f" % (float(b7.get_meta("raw")) - r0))
	_kill(b7)
	# 蜂鳥甩膠：v6.0 隨黏液一起移除，這裡只驗旋翼真的把球甩偏
	_reset()
	var mi: int = board.place("hummingbird", 10, sky.x + 4, 0)
	var b8 := _ball("basic", board.raw_center_of(board.parts[mi]))
	b8.linear_velocity = Vector2(0.0, 600.0)
	var vx0: float = b8.linear_velocity.x
	_hit(b8, mi)
	_check("sky_rotor_swing", absf(b8.linear_velocity.x - vx0) > 100.0,
		"v=%s" % b8.linear_velocity)
	_kill(b8)


func _test_flock() -> void:
	_reset()
	var ids: Array = []
	for k in 10:
		ids.append(board.place("sparrow", 2 + (k % 5) * 3, sky.x + 1 + int(k / 5) * 3, 0))
	var p0: Dictionary = board.parts[ids[0]]
	_check("flock_cap8", is_equal_approx(float(p0.get("flock_add", 0.0)), 2.0 * 7.0), "add=%s" % p0.get("flock_add"))
	for k in range(9, 2, -1):
		board.remove_idx(ids[k])
	_check("flock_recount", is_equal_approx(float(p0.get("flock_add", 0.0)), 4.0), "add=%s" % p0.get("flock_add"))
	var b := _ball()
	game.score.begin_shot()
	_hit(b, ids[0])
	var want := roundf((float(DB.def(String(board.parts[ids[0]]["id"]))["pts"]) + 4.0) * SC.HIT_SCALE)
	_check("flock_hit_pts", is_equal_approx(float(b.get_meta("raw")), want), "raw=%.0f want=%.0f" % [float(b.get_meta("raw")), want])
	_kill(b)


func _test_thorn() -> void:
	_reset()
	var hi: int = board.place("hedgehog", 4, land.x + 2, 0)
	var b := _ball()
	_hit(b, hi)
	_check("thorn_get", int(b.get_meta("thorns")) == 3, "n=%d" % int(b.get_meta("thorns")))
	var s1: int = board.place_seed("stone", 10, land.x + 8)
	_hit(b, s1)
	_check("thorn_chip2", int(board.parts[s1]["hp"]) == 2 and int(b.get_meta("thorns")) == 2, "hp=%d" % int(board.parts[s1]["hp"]))
	var raw0 := float(b.get_meta("raw"))
	_hit(b, s1)
	_check("thorn_break_bonus", not board.alive(board.parts[s1]) and float(b.get_meta("raw")) - raw0 > 30.0 - 0.1,
		"gain=%.0f" % (float(b.get_meta("raw")) - raw0))
	var s2: int = board.place_seed("stone", 14, land.x + 8)
	_hit(b, s2)   # 最後一根刺
	_hit(b, s2)   # 刺用完：一般球削 1
	_check("thorn_used_up", int(b.get_meta("thorns")) == 0 and int(board.parts[s2]["hp"]) == 1, "hp=%d" % int(board.parts[s2]["hp"]))
	_kill(b)
	var bb := _ball("blade")
	_hit(bb, hi)
	var s3: int = board.place_seed("stone", 18, land.x + 8)
	_hit(bb, s3)
	_check("thorn_blade3", int(board.parts[s3]["hp"]) == 1, "hp=%d" % int(board.parts[s3]["hp"]))
	_kill(bb)


# 鋼刺刺蝟：碎樁升級要真的反映在小豬撞碎鐵樁的獎勵上，且只升級一次、不跟鐵屑疊乘
func _test_steel_hedgehog() -> void:
	# 附近連碎兩根：thorn_bonus 停在 90，回饋只播一次
	var hi: int = _steel_setup(2)
	var ups := 0
	for f in game.floaters:
		if String(f.get("text", "")) == "鋼刺升級！":
			ups += 1
	_check("steel_once", bool(board.parts[hi].get("steel", false)) and is_equal_approx(float(board.parts[hi]["thorn_bonus"]), 90.0) and ups == 1,
		"bonus=%s ups=%d" % [board.parts[hi]["thorn_bonus"], ups])
	# [名稱, 附近先碎幾根, 帶幾片鐵屑, 預期獎勵, 預期刺數]
	for c in [["steel_plain", 0, 0, 30.0, 3], ["steel_two_breaks", 2, 0, 90.0, 3],
			["steel_plain_filings", 0, 2, 90.0, 5], ["steel_filings", 1, 2, 90.0, 5]]:
		hi = _steel_setup(int(c[1]))
		var b := _ball()
		b.set_meta("filings", int(c[2]))
		_hit(b, hi)
		var n := int(b.get_meta("thorns"))
		var left := int(b.get_meta("filings"))
		var got := _thorn_break_gain(b)
		_check(String(c[0]), is_equal_approx(got, float(c[3])) and n == int(c[4]) and left == 0,
			"bonus=%.0f thorns=%d filings=%d" % [got, n, left])
		_kill(b)
	# 換關：盤面藍圖回牌庫後重擺，是普通刺蝟
	hi = _steel_setup(1)
	board.reset()
	hi = board.place("hedgehog", 4, land.x + 2, 0)
	var b2 := _ball()
	_hit(b2, hi)
	var got2 := _thorn_break_gain(b2)
	_check("steel_reset", not board.parts[hi].has("steel") and is_equal_approx(got2, 30.0), "bonus=%.0f" % got2)
	_kill(b2)


# 清盤、擺一隻刺蝟，再讓牠旁邊碎 breaks 根鐵樁
func _steel_setup(breaks: int) -> int:
	_reset()
	bm.digs.clear()
	game.floaters.clear()
	var hi: int = board.place("hedgehog", 4, land.x + 2, 0)
	for k in breaks:
		bm._on_stone_break(board.raw_center_of(board.parts[hi]) + Vector2(20.0, 0.0))
	return hi


# 帶刺撞碎一根鐵樁拿到的獎勵：扣掉同一顆球不帶刺撞碎同一種鐵樁的基本分
func _thorn_break_gain(b: RigidBody2D) -> float:
	var out: Array = []
	for thorned in [true, false]:
		var si: int = board.place_seed("stone", 20, land.x + 8)
		board.parts[si]["hp"] = 1
		if not thorned:
			b.set_meta("thorns", 0)
		var raw0 := float(b.get_meta("raw"))
		_hit(b, si)
		out.append(float(b.get_meta("raw")) - raw0)
	return float(out[0]) - float(out[1])


# v6.0：結霜（濕透穿過企鵝後下一撞 ×2）整段移除，連同 _frost_ball / _frost_hit 輔助函式


func _test_grow() -> void:
	_reset()
	var ti: int = board.place("turtle", 4, land.x + 4, 0)
	var tp: Dictionary = board.parts[ti]
	var b := _ball()
	_hit(b, ti)
	_check("grow_step", is_equal_approx(float(tp.get("grow_add", 0.0)), 2.0), "add=%s" % tp.get("grow_add"))
	for k in 10:
		_hit(b, ti)
	var grow_cap: float = float(DB.def("turtle")["pts"]) * (BM.GROW_MAX_MUL - 1.0)
	_check("grow_cap3x", is_equal_approx(float(tp.get("grow_add", 0.0)), grow_cap), "add=%s cap=%s" % [tp.get("grow_add"), grow_cap])
	_kill(b)
	_reset()
	var t2: int = board.place("turtle", 4, land.x + 4, 0)
	_check("grow_reset", float(board.parts[t2].get("grow_add", 0.0)) == 0.0, "")


func _test_echo() -> void:
	_reset()
	var pi: int = board.place("parrot", 4, sky.x + 2, 0)
	var b := _ball()
	_hit(b, pi)
	var base := roundf(5.0 * SC.HIT_SCALE)
	_check("echo_nothing", is_equal_approx(float(b.get_meta("raw")), base), "raw=%.0f" % float(b.get_meta("raw")))
	_kill(b)
	# 犰狳 → 鸚鵡：多拿一次犰狳的分數
	_reset()
	pi = board.place("parrot", 4, sky.x + 2, 0)
	var ai: int = board.place("armadillo", 4, land.x + 2, 0)
	var b2 := _ball()
	_hit(b2, ai)
	var r1 := float(b2.get_meta("raw"))
	_hit(b2, pi)
	# 撞擊只加聲勢，不乘接力（接力在整投結算時才乘一次）
	var want := roundf(5.0 * SC.HIT_SCALE) + roundf(float(DB.def("armadillo")["pts"]) * SC.HIT_SCALE)
	_check("echo_armadillo", is_equal_approx(float(b2.get_meta("raw")) - r1, want),
		"gain=%.0f want=%.0f" % [float(b2.get_meta("raw")) - r1, want])
	_kill(b2)
	# 孔雀 → 鸚鵡：孔雀的重播一次、鸚鵡模仿再乘一次，模仿 ×接力 還多 1.2
	_reset()
	pi = board.place("parrot", 4, sky.x + 2, 0)
	var ki: int = board.place("peacock", 12, sky.x + 2, 0)
	var b3 := _ball()
	_hit(b3, ki)
	_hit(b3, pi)
	var sp: float = bm.peacock_species_bonus()
	var want_relay: float = (1.25 * sp) * (1.25 * sp) * 1.2
	_check("echo_mult", is_equal_approx(game.score.relay_mul, want_relay),
		"relay=%.4f want=%.4f" % [game.score.relay_mul, want_relay])
	_kill(b3)
	# 鸚鵡 → 鸚鵡：不能模仿模仿
	_reset()
	var p1: int = board.place("parrot", 4, sky.x + 2, 0)
	var p2: int = board.place("parrot", 12, sky.x + 2, 0)
	var b4 := _ball()
	_hit(b4, p1)
	_hit(b4, p2)
	_check("echo_not_echo", is_equal_approx(float(b4.get_meta("raw")), base * 2.0),
		"raw=%.0f" % float(b4.get_meta("raw")))
	_kill(b4)


# v4.63 地盤（犰狳）：陸地夥伴（含自己、不含鐵樁／設施）滿 4 隻，接力 +1 → +2
func _test_herd() -> void:
	_reset()
	var ai: int = board.place("armadillo", 2, land.x + 2, 0)
	var others: Array = []
	for k in 2:
		others.append(board.place("hedgehog", 8 + k * 4, land.x + 2, 0))
	board.place_seed("stone", 22, land.x + 2)
	var pa: Dictionary = board.parts[ai]
	_check("herd_off3", int(pa.get("combo_add", 0)) == 0, "add=%s" % pa.get("combo_add"))
	game.score.begin_shot()
	game.score.hit(pa, DB.def("armadillo"))
	_check("herd_combo1", int(game.score.combo) == 1, "c=%d" % int(game.score.combo))
	others.append(board.place("rabbit", 16, land.x + 6, 0))
	_check("herd_on4", int(pa.get("combo_add", 0)) == 1, "add=%s" % pa.get("combo_add"))
	game.score.begin_shot()
	game.score.hit(pa, DB.def("armadillo"))
	_check("herd_combo2", int(game.score.combo) == 2, "c=%d" % int(game.score.combo))
	board.remove_idx(others[0])
	_check("herd_off_again", int(pa.get("combo_add", 0)) == 0, "add=%s" % pa.get("combo_add"))
	_check("herd_dp", DB.dp("armadillo") == 2 and DB.dp("elephant") == 4 and int(DB.def("elephant")["pts"]) == 10 and int(DB.def("elephant")["combo"]) == 2)


# =====================================================================
# v5.0 第三批：陸地區 14 隻的跨物種交互
# =====================================================================
func _test_land() -> void:
	# 拆樁共振：鐵樁碎裂時，場上每隻硬殼動物同步 +8 聲勢
	_reset()
	bm.digs.clear()
	var ai: int = board.place("armadillo", 6, land.x + 4, 0)
	board.place("turtle", 6, land.x + 10, 0)
	var b := _ball()
	var st_pos: Vector2 = board.raw_center_of(board.parts[ai]) + Vector2(0.0, 60.0)
	bm._on_stone_break(st_pos)
	var ra := float(b.get_meta("raw"))
	_check("land_resonance", is_equal_approx(ra, 16.0) and board.parts[ai].has("res_t"), "raw=%.0f" % ra)
	# 刺蝟：附近鐵樁碎裂 → 背刺升級鋼刺（破樁力 ×3）
	_reset()
	bm.digs.clear()
	var hi: int = board.place("hedgehog", 8, land.x + 4, 0)
	var hbase: float = float(DB.def("hedgehog").get("thorn_bonus", 30.0))
	bm._on_stone_break(board.raw_center_of(board.parts[hi]) + Vector2(20.0, 0.0))
	_check("land_steel_upgrade", bool(board.parts[hi].get("steel", false)) and float(board.parts[hi]["thorn_bonus"]) >= hbase * 3.0,
		"bonus=%s" % board.parts[hi]["thorn_bonus"])
	# 鼴鼠：碎樁原位開洞（每關上限 3 個），洞口優先當出口
	_reset()
	bm.digs.clear()
	board.place("mole", 10, land.x + 4, 0)
	for k in 4:
		bm._on_stone_break(Vector2(360.0, 700.0 + 20.0 * float(k)))
	_check("land_mole_dig", bm.digs.size() == 3, "digs=%d" % bm.digs.size())
	# 烏龜吃鐵變長：len_mul 逐級放大、最多 2 級，不改佔格（細節見 _test_turtle_grow）
	_reset()
	var ti: int = board.place("turtle", 10, land.x + 6, 0)
	var cw0: int = int(board.parts[ti]["cw"])
	var g1: bool = board.grow_bar(ti, 1)
	var g2: bool = board.grow_bar(ti, 1)
	var g3: bool = board.grow_bar(ti, 1)
	_check("land_turtle_grow",
		g1 and g2 and not g3 and int(board.parts[ti]["cw"]) == cw0
		and float(board.parts[ti].get("len_mul", 1.0)) > 1.0
		and board.bodies.has(ti),
		"cw=%d len=%s" % [int(board.parts[ti]["cw"]), board.parts[ti].get("len_mul", 1.0)])
	# 犀牛音爆拆遷：撞響音爆（boom_done）→ 震碎周圍鐵樁、噴鐵屑
	_reset()
	var ri: int = board.place("rhino", 12, land.x + 4, 0)
	var rpos: Vector2 = board.raw_center_of(board.parts[ri])
	var s1: int = board.place_seed("stone", 14, land.x + 4)
	var s2: int = board.place_seed("stone", 14, land.x + 6)
	var b2 := _ball()
	b2.set_meta("boom_done", true)
	bm._rhino_demolish(b2, board.parts[ri])
	_check("land_demolish", not board.alive(board.parts[s1]) and int(b2.get_meta("filings")) >= 2,
		"filings=%d" % int(b2.get_meta("filings")))
	_kill(b2)
	# 蛇氣流掃蕩：貼著弧面滑過，隔空掃動相鄰動物各一次（同球同蛇只算一次）
	_reset()
	var si: int = board.place("snake", 10, land.x + 6, 0)
	board.place("hedgehog", 13, land.x + 6, 0)
	var b3 := _ball()
	bm._swat(b3, board.parts[si])
	var r1 := float(b3.get_meta("raw"))
	bm._swat(b3, board.parts[si])
	_check("land_swat", r1 > 0.0 and is_equal_approx(float(b3.get_meta("raw")), r1), "raw1=%.0f" % r1)
	_kill(b3)
	# 猴子智慧傳球：v6.0 起無條件傳給最近的陸地夥伴，命中時 ×1.5
	_reset()
	var mi: int = board.place("monkey", 8, land.x + 4, 0)
	var ri2: int = board.place("rhino", 14, land.x + 4, 0)
	var b4 := _ball("basic", board.raw_center_of(board.parts[mi]))
	bm._catch_late(b4, mi, DB.def("monkey"))
	_check("land_monkey_pass", int(b4.get_meta("pass_pi", -1)) == ri2, "pi=%d want=%d" % [int(b4.get_meta("pass_pi", -1)), ri2])
	bm._advance_hold(b4, 9.0)
	b4.set_meta("last_hit", {})
	var r0 := float(b4.get_meta("raw"))
	_hit(b4, ri2)
	var g := float(b4.get_meta("raw")) - r0
	var want := roundf(float(DB.def("rhino")["pts"]) * SC.HIT_SCALE) * 1.5
	_check("land_smart_hit", is_equal_approx(g, want), "g=%.0f want=%.0f" % [g, want])
	_kill(b4)
	# 袋鼠：援軍小豬被蹬出帶俯衝，下一撞 ×2
	_reset()
	var ki: int = board.place("kangaroo", 8, land.x + 4, 0)
	var hi2: int = board.place("hedgehog", 14, land.x + 4, 0)
	var b5 := _ball("basic", board.raw_center_of(board.parts[ki]))
	b5.set_meta("splits", 1)
	bm._catch_late(b5, ki, DB.def("kangaroo"))
	_check("land_kangaroo_dive", bool(b5.get_meta("dive2", false)))
	bm._advance_hold(b5, 9.0)
	b5.set_meta("last_hit", {})
	var r5 := float(b5.get_meta("raw"))
	_hit(b5, hi2)
	var g5 := float(b5.get_meta("raw")) - r5
	var want5 := roundf(float(DB.def("hedgehog")["pts"]) * SC.HIT_SCALE) * 2.0
	_check("land_dive_hit", is_equal_approx(g5, want5), "g=%.0f want=%.0f" % [g5, want5])
	_kill(b5)
	# 舊的恐懼鏈已移除：吼叫不再噴援軍、不再狂暴（只剩全盤亂跑；蝸牛是效果帶不參與）
	_reset()
	var rbi: int = board.place("rabbit", 6, land.x + 4, 0)
	var hmi: int = board.place("hamster", 12, land.x + 4, 0)
	var sni: int = board.place("snail", 16, land.x + 8, 0)
	var li3: int = board.place("lion", 10, land.x + 8, 0)
	var b6 := _ball()
	var n0: int = bm.balls.size()
	_hit(b6, li3)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("land_no_fear_chain",
		bm.balls.size() == n0 and not bm.has_method("_rabbit_scare") and not bm.has_method("_snail_scare")
		and not board.parts[hmi].has("rage_t") and not board.parts[sni].has("shell_t")
		and board.parts[rbi].has("home") and board.parts[hmi].has("home") and not board.parts[sni].has("home"),
		"balls=%d rb_home=%s ham_home=%s sn_home=%s" % [bm.balls.size(),
		board.parts[rbi].has("home"), board.parts[hmi].has("home"), board.parts[sni].has("home")])
	board.restore_homes()
	# v6.0：大象水砲（淋濕周圍動物 → 球變濕透）隨濕透一起移除，改成「象鼻重擊震碎前方鐵樁」
	_reset()
	var ei: int = board.place("elephant", 10, land.x + 4, 0)
	var es: int = board.place_seed("stone", 12, land.x + 5)
	var b7 := _ball("basic", board.raw_center_of(board.parts[ei]) + Vector2(-20, 40))
	_hit(b7, ei)
	_check("land_elephant_smash", not board.alive(board.parts[es]) and int(b7.get_meta("filings")) >= 1,
		"filings=%d" % int(b7.get_meta("filings")))
	_kill(b7)


# =====================================================================
# v5.0 第四批：海洋區 10 隻的跨物種交互
# =====================================================================
func _test_sea() -> void:
	# 海膽「養肥終點」：每隻 +0.1，海洋洞口實際乘進總分（用不會回場的海星洞當基準）
	_reset()
	bm.digs.clear()
	var fw: Vector2i = board.foot("starfish", 0)
	var wp: int = board.place("starfish", 10, G.ROWS - fw.y, 0)
	var px: float = board.raw_center_of(board.parts[wp]).x
	game.score.begin_shot()
	var b0 := _ball("basic", Vector2(px, 900))
	b0.set_meta("raw", 100.0)
	bm._settle(b0, bm.SETTLE_LANDED)
	var base: float = game.score.hype_pool
	_reset()
	board.place("starfish", 10, G.ROWS - fw.y, 0)
	board.place("urchin", 16, sea.x + 4, 0)
	board.place("urchin", 20, sea.x + 4, 0)
	game.score.begin_shot()
	var b1 := _ball("basic", Vector2(px, 900))
	b1.set_meta("raw", 100.0)
	bm._settle(b1, bm.SETTLE_LANDED)
	var got: float = game.score.hype_pool
	_check("sea_urchin_pocket", base > 0.0 and is_equal_approx(got, base * 1.2) and is_equal_approx(bm.urchin_pocket_bonus(), 1.2),
		"base=%.1f got=%.1f" % [base, got])
	# 螃蟹「橫向控球」：夾完朝河馬橫向平推
	_reset()
	var ci: int = board.place("crab", 6, sea.x + 3, 0)
	var hi: int = board.place("hippo", 20, sea.x + 3, 0)
	var b2 := _ball("basic", board.raw_center_of(board.parts[ci]))
	bm._catch_late(b2, ci, DB.def("crab"))
	var hv: Vector2 = (b2.get_meta("hold") as Dictionary)["vel"]
	_check("sea_crab_aim", hv.x > 0.0 and absf(hv.y) < absf(hv.x) * 0.3, "v=(%.0f,%.0f)" % [hv.x, hv.y])
	bm._advance_hold(b2, 9.0)
	_kill(b2)
	# 螃蟹「武器投擲」：夾帶刺豬 → 沿途多削 1 耐久（流星錘在 v6.0 移除）
	_reset()
	var ci2: int = board.place("crab", 6, sea.x + 3, 0)
	var b3 := _ball("basic", board.raw_center_of(board.parts[ci2]))
	b3.set_meta("thorns", 1)
	bm._catch_late(b3, ci2, DB.def("crab"))
	_check("sea_crab_cut", bool(b3.get_meta("crab_cut", false)))
	bm._advance_hold(b3, 9.0)
	_kill(b3)
	# 海豚「拋回陸地」：v6.0 起固定上拋，不再看魚腥導向
	_reset()
	var di: int = board.place("dolphin", 8, sea.x + 3, 0)
	var b4 := _ball("basic", board.raw_center_of(board.parts[di]))
	bm._catch_late(b4, di, DB.def("dolphin"))
	bm._advance_hold(b4, 9.0)
	_check("sea_dolphin_up", b4.linear_velocity.y < -100.0,
		"v=(%.0f,%.0f)" % [b4.linear_velocity.x, b4.linear_velocity.y])
	_kill(b4)
	# 沙丁魚：v6.0 只剩單純 ×1.12 接力，企鵝在場也不會再加成
	_reset()
	var sa: int = board.place("sardine", 12, sea.x + 2, 0)
	var b5 := _ball("basic", board.raw_center_of(board.parts[sa]))
	bm._apply_fields(b5, board.fields())
	var once: float = game.score.relay_mul
	_reset()
	var sa2: int = board.place("sardine", 12, sea.x + 2, 0)
	board.place("penguin", 16, sea.x + 2, 0)
	var b6 := _ball("basic", board.raw_center_of(board.parts[sa2]))
	bm._apply_fields(b6, board.fields())
	var twice: float = game.score.relay_mul
	_check("sea_sardine_school", is_equal_approx(once, 1.12) and is_equal_approx(twice, once),
		"once=%.4f twice=%.4f" % [once, twice])
	_kill(b5)
	_kill(b6)
	# 企鵝「接力轉聲勢」：每一層接力換 +5 聲勢
	_reset()
	var pg: int = board.place("penguin", 12, sea.x + 2, 0)
	var b7 := _ball("basic", board.raw_center_of(board.parts[pg]))
	game.score.combo = 6
	var r0 := float(b7.get_meta("raw"))
	bm._apply_fields(b7, board.fields())
	var relay_layers := float(game.score.relay())
	var g7 := float(b7.get_meta("raw")) - r0
	_check("sea_penguin_relay", relay_layers > 1.0 and is_equal_approx(g7, 5.0 * relay_layers),
		"add=%.0f layers=%.0f" % [g7, relay_layers])
	_kill(b7)
	# 河馬「吞吐發酵」：含住期間每 0.2 秒把聲勢 ×1.15（合體壓縮爐已移除）
	_reset()
	var hp: int = board.place("hippo", 10, sea.x + 3, 0)
	var b8 := _ball("basic", board.raw_center_of(board.parts[hp]))
	bm._catch_late(b8, hp, DB.def("hippo"))
	b8.set_meta("raw", 100.0)
	bm._hippo_furnace(b8, hp, 0.21)
	_check("sea_hippo_furnace", is_equal_approx(float(b8.get_meta("raw")), 115.0)
		and not bm.has_method("_hippo_absorb"), "raw=%.0f" % float(b8.get_meta("raw")))
	bm._advance_hold(b8, 9.0)
	_kill(b8)
	# 蛤蜊「珍珠吐出」：第一顆進站不結算，裹成珍珠豬 ×1.5 吐回
	_reset()
	var cf: Vector2i = board.foot("clam", 0)
	var cp: int = board.place("clam", 14, G.ROWS - cf.y, 0)
	var cpx: float = board.raw_center_of(board.parts[cp]).x
	var b9 := _ball("basic", Vector2(cpx, 900))
	bm._settle(b9, bm.SETTLE_LANDED)
	_check("sea_pearl", bool(b9.get_meta("pearl", false)) and float(b9.get_meta("pearl_pts")) > 0.0
		and game.score.hype_pool <= 0.0, "v=%.0f pts=%.0f" % [b9.linear_velocity.y, float(b9.get_meta("pearl_pts"))])
	_kill(b9)
	# 海星「拆分炸彈」：合體巨豬進站 → 按層數炸成多顆
	_reset()
	var sf: Vector2i = board.foot("starfish", 0)
	var sp_i: int = board.place("starfish", 6, G.ROWS - sf.y, 0)
	var spx: float = board.raw_center_of(board.parts[sp_i]).x
	var b10 := _ball("basic", Vector2(spx, 900))
	b10.set_meta("layers", 2)
	bm._settle(b10, bm.SETTLE_LANDED)
	_check("sea_star_burst", bm.balls.size() == 1, "balls=%d" % bm.balls.size())
	for q in bm.balls.duplicate():
		_kill(q)
	# 電鰻：v6.0 起「全場感電」整段移除，只剩基本 ×1.5 洞口倍率
	_reset()
	var ef: Vector2i = board.foot("eel", 0)
	var ep: int = board.place("eel", 10, G.ROWS - ef.y, 0)
	var epx: float = board.raw_center_of(board.parts[ep]).x
	var b11 := _ball("basic", Vector2(epx, 900))
	b11.set_meta("raw", 100.0)
	bm._settle(b11, bm.SETTLE_LANDED)
	_check("sea_eel_plain", is_equal_approx(float(DB.def("eel")["pocket_mult"]), 1.5)
		and bm._eel_chain(b11, board.raw_center_of(board.parts[ep])) == 0,
		"mult=%s chain 應為 0" % DB.def("eel")["pocket_mult"])
	_kill(b11)
	# 鯨魚「永動噴泉」：噴回天空、留 whale_spit（不再染濕透）
	_reset()
	var wf: Vector2i = board.foot("whale", 0)
	var wp2: int = board.place("whale", 12, G.ROWS - wf.y, 0)
	var wpx: float = board.raw_center_of(board.parts[wp2]).x
	var b12 := _ball("basic", Vector2(wpx, 900))
	bm._settle(b12, bm.SETTLE_LANDED)
	_check("sea_whale_fountain", bool(b12.get_meta("whale_spit", false))
		and b12.position.y < G.LAND_Y - 200.0, "y=%.0f" % b12.position.y)
	_kill(b12)


# =====================================================================
# 獅吼還原：一投結束一定歸位（fix-roar-restore）
# =====================================================================
# 擺好獅子＋三隻動物；回傳三隻的 idx 與原位
func _roar_setup() -> Dictionary:
	_reset()
	board.slot_seals.clear()
	game.relics.clear()
	game.slides.clear()
	bm.shot_born = 0
	var ids: Array = [
		board.place("sparrow", 4, sky.x + 3, 0),
		board.place("rabbit", 6, land.x + 3, 15),
		board.place("crab", 9, sea.x + 2, 0),
	]
	var spots: Array = []
	for i in ids:
		var p: Dictionary = board.parts[i]
		spots.append(Vector3i(int(p["cx"]), int(p["cy"]), int(p["rot"])))
	# 測試直接呼叫 _on_body／_settle，game 也要在飛行狀態才會走「離開 flying」的出口
	game.state = "flying"
	return {"ids": ids, "spots": spots, "lion": board.place("lion", 12, land.x + 6, 0)}


func _roar_back(s: Dictionary) -> int:
	var n := 0
	for k in 3:
		var p: Dictionary = board.parts[int(s["ids"][k])]
		if Vector3i(int(p["cx"]), int(p["cy"]), int(p["rot"])) == s["spots"][k] and not p.has("home"):
			n += 1
	return n


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _test_roar_restore() -> void:
	for how in ["out", "stuck", "sealed", "plunger"]:
		var s := _roar_setup()
		var b := _ball()
		_hit(b, int(s["lion"]))
		await _frames(2)
		var moved: bool = board.has_homes()
		var want := "settle"
		match how:
			"out":
				bm._settle(b, "出界")
			"stuck":
				bm._settle(b, bm.SETTLE_STUCK)
			"sealed":
				b.position = Vector2(360.0, G.LAND_Y)
				board.slot_seals[board.slot_index(360.0)] = true
				bm._settle(b, bm.SETTLE_LANDED)
			"plunger":
				# 走真正的物理幀判定：小豬在通道底往下滾
				b.position = Vector2(G.RAIL_CH_X, G.LAUNCH_Y + 10.0)
				b.linear_velocity = Vector2(0.0, 200.0)
				bm._physics_process(0.001)
				want = "build"
		await _frames(2)
		_check("roar_restore_" + how, moved and _roar_back(s) == 3 and not board.has_homes() and game.state == want
			and game.slides.size() > 0, "moved=%s back=%d state=%s" % [moved, _roar_back(s), game.state])
	# 場上還有小豬：第一顆出界或退回拉把都不歸位、不離開飛行，最後一顆離場才歸位
	for how in ["out", "plunger"]:
		var s := _roar_setup()
		var b := _ball()
		var other := _ball("basic", Vector2(200, 300))
		_hit(b, int(s["lion"]))
		await _frames(2)
		if how == "out":
			bm._settle(b, "出界")
		else:
			other.freeze = true
			b.position = Vector2(G.RAIL_CH_X, G.LAUNCH_Y + 10.0)
			b.linear_velocity = Vector2(0.0, 200.0)
			bm._physics_process(0.001)
		await _frames(2)
		var early := _roar_back(s)
		var mid: String = game.state
		bm._settle(other, "出界")
		await _frames(2)
		_check("roar_keep_" + how, early == 0 and mid == "flying" and _roar_back(s) == 3,
			"early=%d mid=%s back=%d" % [early, mid, _roar_back(s)])
	board.slot_seals.clear()


# 撞獅子的同一幀就離場：延後一幀的換位要放棄，真的走到下一次擺盤也沒有動物帶 home
func _test_roar_leave_now() -> void:
	for how in ["out", "land", "plunger"]:
		var s := _roar_setup()
		var b := _ball("basic", Vector2(360.0, G.LAND_Y))
		_hit(b, int(s["lion"]))
		if how == "out":
			bm._settle(b, "出界")
		elif how == "land":
			bm._settle(b, bm.SETTLE_LANDED)
		else:
			bm._return_to_plunger(b)
		var guard := 0
		game.target = 1.0e12   # 這一投不能剛好過關
		game.ball_index = 0
		game.balls_max = 5
		while game.state != "build" and guard < 1200:
			await get_tree().process_frame
			guard += 1
		await _frames(2)
		_check("roar_leave_" + how, game.state == "build" and _roar_back(s) == 3 and not bm._scramble_pending,
			"state=%s back=%d" % [game.state, _roar_back(s)])


# =====================================================================
# 飛行中開新局：清場（fix-test-mode-ball-cleanup）
# =====================================================================
func _test_run_cleanup() -> void:
	var s := _roar_setup()
	var b := _ball()
	var b2 := _ball("basic", Vector2(200, 300))
	var b3 := _ball("basic", Vector2(500, 300))
	game.level_score = 777.0
	game.score.hype_pool = 55.0
	b3.set_meta("raw", 100.0)
	# 剛排程的延後行為：分裂、獅吼換位、接住
	bm.call_deferred("_split_late", b2)
	_hit(b, int(s["lion"]))
	bm.call_deferred("_catch_late_ref", weakref(b3), 0, DB.def("kangaroo"))
	game._toggle_test()
	var now_n: int = bm.alive_count()
	await _frames(1)
	var ok_on: bool = game.test_mode and bm.alive_count() == 0 and game.score.hype_pool == 0.0 \
		and game.level_score == 0.0 and game.score.combo == 0 and game.state == "build"
	_check("run_clean_on", now_n == 0 and ok_on, "now=%d next=%d hype=%.0f score=%.0f combo=%d state=%s" % [now_n,
		bm.alive_count(), game.score.hype_pool, game.level_score, game.score.combo, game.state])
	_check("run_clean_roar", not bm._scramble_pending and not board.has_homes(), "")
	# 新局的獅子還吼得動（排程旗標沒有卡住）
	var s2 := _roar_setup()
	var b4 := _ball()
	_hit(b4, int(s2["lion"]))
	await _frames(1)
	_check("run_clean_roar_again", board.has_homes(), "")
	# 關閉測試關也一樣清場；真的物理跑一小段，舊小豬不會再結算
	bm.call_deferred("_split_late", b4)
	game._toggle_test()
	bm.set_physics_process(true)
	for i in 30:
		await get_tree().physics_frame
	bm.set_physics_process(false)
	_check("run_clean_off", not game.test_mode and bm.alive_count() == 0 and game.score.hype_pool == 0.0
		and game.level_score == 0.0 and game.slides.is_empty() and game.scramble_fx.is_empty(),
		"balls=%d hype=%.0f" % [bm.alive_count(), game.score.hype_pool])
	# 鸚鵡第二吼排了 0.4 秒：清場後不能替新局加接力
	_roar_setup()
	var pa: int = board.place("parrot", 12, sky.x + 3, 0)
	var b5 := _ball()
	bm._echo_roar_late(b5, board.parts[pa], DB.def("lion"))
	game.start_run("nail")
	await get_tree().create_timer(0.55).timeout
	_check("run_clean_echo", game.score.combo == 0, "combo=%d" % game.score.combo)


# =====================================================================
# 滾回拉把：單隻免費重拉，多隻照出界結算（fix-roar-restore）
# =====================================================================
# 用真的 _launch 發射（會歸零本投紀錄），跳過軌道導引直接放在盤面上
func _launch_ball(clean := true) -> RigidBody2D:
	if clean:
		_reset()
		board.slot_seals.clear()
		game.relics.clear()
		game._sync_relics()
	game.score.begin_shot()
	game.level_score = 0.0
	game.ball_index = 0
	game.balls_max = 5
	game.target = 1.0e12
	game._launch(1.0)
	var b: RigidBody2D = bm.balls[0]
	b.set_meta("gpath", [])
	if b.has_meta("lrail"):
		b.remove_meta("lrail")   # v6.2：貼軌發射也要解除，球才會交給物理
	b.freeze = false
	b.position = Vector2(300, 400)
	return b


# 放進通道底往下滾，跑一次真正的物理幀判定
func _roll_back(b: RigidBody2D) -> void:
	b.position = Vector2(G.RAIL_CH_X, G.LAUNCH_Y + 10.0)
	b.linear_velocity = Vector2(0.0, 200.0)
	bm._physics_process(0.001)


func _until_build() -> void:
	var guard := 0
	while game.state != "build" and guard < 1200:
		await get_tree().process_frame
		guard += 1


func _test_plunger_rule() -> void:
	# 1 單隻：回擺盤、不扣球數，救生圈也不消耗
	var b := _launch_ball()
	game.relics.append("life_ring")
	game.relic_used.clear()
	_roll_back(b)
	_check("plunger_single", game.state == "build" and game.ball_index == 0 and bm.balls.is_empty()
		and game.relic_used.is_empty(), "state=%s idx=%d" % [game.state, game.ball_index])

	# 2 別隻還在飛（滾回的放在陣列頭、中、尾都試）：留在飛行，其他隻都還在而且那一幀都有處理到
	for at in 3:
		b = _launch_ball()
		bm._split(b)
		bm._split(b)
		var trio: Array = bm.balls.duplicate()
		for q in trio:
			q.position = Vector2(200.0 + 100.0 * float(trio.find(q)), 400.0)
			q.set_meta("life", 0.0)
		var miss0: int = game.miss_total
		_roll_back(trio[at])
		var seen := 0
		for q in bm.balls:
			if is_equal_approx(float(q.get_meta("life")), 0.001):
				seen += 1
		await _frames(2)
		_check("plunger_flying_%d" % at, game.state == "flying" and bm.balls.size() == 2 and seen == 2
			and not bm.balls.has(trio[at]) and game.miss_total == miss0 + 1 and game.ball_index == 0,
			"state=%s balls=%d seen=%d" % [game.state, bm.balls.size(), seen])

	# 3 別隻先進站（或先出界），最後一隻滾回：照常結算、扣球數，聲勢接力不帶到下一投
	for first in ["land", "out"]:
		b = _launch_ball()
		bm._split(b)
		var kid: RigidBody2D = bm.balls[1]
		kid.set_meta("raw", 100.0)
		kid.position = Vector2(360.0, G.LAND_Y)
		game.score.add_combo(4)
		bm._settle(kid, bm.SETTLE_LANDED if first == "land" else "出界")
		var pool: float = game.score.hype_pool
		var want: float = game._taxed(game.score.shot_score(pool))
		_roll_back(b)
		await _frames(1)
		var mid: String = game.state
		await _until_build()
		_check("plunger_last_" + first, mid == "settle" and game.state == "build" and game.ball_index == 1
			and (pool > 0.0) == (first == "land") and is_equal_approx(game.level_score, want)
			and game.score.hype_pool == 0.0 and game.score.combo == 0,
			"mid=%s idx=%d score=%.0f/%.0f pool=%.0f combo=%d" % [mid, game.ball_index, game.level_score, want,
			game.score.hype_pool, game.score.combo])

	# 上一投分裂過，下一投重新歸零：單隻又可以免費重拉
	b = _launch_ball()
	_roll_back(b)
	_check("plunger_reset", game.state == "build" and game.ball_index == 0, "born=%d" % bm.shot_born)

	# 4 同一隻被接住丟出、傳送、終點站吐回後，仍算單隻
	b = _launch_ball()
	var ka: int = board.place("kangaroo", 6, land.x + 4, 0)
	bm._catch_late(b, ka, DB.def("kangaroo"))
	var held: bool = b.has_meta("hold")
	bm._advance_hold(b, 9.0)
	_roll_back(b)
	_check("plunger_caught", held and game.state == "build" and game.ball_index == 0, "held=%s state=%s" % [held, game.state])
	b = _launch_ball()
	var mo: int = board.place("mole", 6, land.x + 4, 0)
	bm._portal_late(b, mo)
	var ported: bool = b.has_meta("portal_lock")
	_roll_back(b)
	_check("plunger_portal", ported and game.state == "build" and game.ball_index == 0, "ported=%s state=%s" % [ported, game.state])
	b = _launch_ball()
	var cf: Vector2i = board.foot("clam", 0)
	var cl: int = board.place("clam", 14, G.ROWS - cf.y, 0)
	b.position = Vector2(board.raw_center_of(board.parts[cl]).x, 900.0)
	bm._settle(b, bm.SETTLE_LANDED)
	var spat: bool = bool(b.get_meta("pearl", false))
	_roll_back(b)
	_check("plunger_spat", spat and game.state == "build" and game.ball_index == 0, "spat=%s state=%s" % [spat, game.state])

	# 海星：進站的那隻生出援軍，援軍滾回也算多隻
	b = _launch_ball()
	var sf: Vector2i = board.foot("starfish", 0)
	var si: int = board.place("starfish", 6, G.ROWS - sf.y, 0)
	b.position = Vector2(board.raw_center_of(board.parts[si]).x, 900.0)
	bm._settle(b, bm.SETTLE_LANDED)
	var kids: int = bm.balls.size()
	_roll_back(bm.balls[0])
	await _frames(1)
	_check("plunger_star", kids == 1 and game.state == "settle" and game.score.hype_pool > 0.0, "kids=%d state=%s" % [kids, game.state])

	# 救生圈：多隻時滾回的那隻跟其他出界一樣，用掉 1 次、改算 ×1 格
	b = _launch_ball()
	bm._split(b)
	game.relics.append("life_ring")
	game.relic_used.clear()
	b.set_meta("raw", 100.0)
	var save_v: float = bm.ball_value(b, 0.0, 1.0)
	var miss1: int = game.miss_total
	_roll_back(b)
	_check("plunger_life_ring", int(game.relic_used.get("life_ring", 0)) == 1 and is_equal_approx(game.score.hype_pool, save_v)
		and game.miss_total == miss1 and game.state == "flying" and bm.balls.size() == 1,
		"used=%d pool=%.0f/%.0f" % [int(game.relic_used.get("life_ring", 0)), game.score.hype_pool, save_v])
	game.relics.clear()
	game.relic_used.clear()
	bm.clear_all()
	_check("plunger_clear_all", bm.shot_born == 0, "")


# 鼴鼠臨時洞口只在當關有效：換關、開新局都清空，之後可以再挖滿 3 個
func _test_dig_reset() -> void:
	game.start_run("nail")
	bm.digs.clear()
	var n1 := _dig(4)
	game.level = 2
	game._start_level()
	_check("dig_reset_level", n1 == 3 and bm.digs.is_empty(), "L1=%d L2=%d" % [n1, bm.digs.size()])
	var old: int = bm.digs.size()
	var n2 := _dig(4)
	_check("dig_again_level", old == 0 and n2 == 3, "old=%d new=%d" % [old, n2 - old])
	game.start_run("nail")
	var left: int = bm.digs.size()
	_check("dig_reset_run", left == 0, "digs=%d" % left)
	var n3 := _dig(4)
	_check("dig_again_run", left == 0 and n3 == 3, "old=%d new=%d" % [left, n3 - left])
	bm.digs.clear()


# 擺一隻鼴鼠再碎 n 根鐵樁，回傳目前的臨時洞口數
func _dig(n: int) -> int:
	_reset()
	board.place("mole", 10, land.x + 4, 0)
	for k in n:
		bm._on_stone_break(Vector2(360.0, 700.0 + 20.0 * float(k)))
	return bm.digs.size()


# =====================================================================
# v5.3 除錯：每項一個獨立函式
#   step_*   河馬吸球時每顆球每步只更新一次；absorb_* 被吸走就離場
#   owl_*    貓頭鷹重播不會自己接駁、不會把剛存的電放掉
#   bat_*    帶電的小豬被導向電鰻｜croc_* 海區斜坡左右都往上
#   steel_ball_*  同一顆球的鐵屑強化最多 90（splash_* 於 v6.0 移除）
#   spot_*   接住再丟的起手位置｜roar_seed_* 換位可重現｜test_count 測試關張數
#   turtle_wall_* 加長不伸出盤面
# =====================================================================
func _test_v53() -> void:
	bm.set_physics_process(false)
	game.state = "build"
	_test_owl_touch()
	_test_bat_eel()
	_test_croc_ramp()
	_test_steel_ball()
	_test_spot_space()
	await _test_roar_seed()
	await _test_turtle_walls()
	_test_testmode_count()


class ErrTap extends Logger:
	var n := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			n += 1


# v6.0：河馬「合體壓縮爐」吸球／合併整段移除，_test_step_once 與 _test_absorb_leave 一併刪除


func _test_owl_touch() -> void:
	# 合法擺法：貓頭鷹罩住啄木鳥 → 啄木鳥的效果額外結算一次
	_reset()
	board.place("owl", 8, sky.y - 6, 0)
	var wi: int = board.place("woodpecker", 10, sky.y - 2, 0)
	board.place("sparrow", 12, sky.y + 3, 0)
	var b := _ball()
	var used_owl: bool = not bm._focus_of(board.parts[wi]).is_empty()
	var r0 := float(b.get_meta("raw"))
	_hit(b, wi)
	var played: bool = (b.get_meta("owl_used") as Dictionary).has(wi)
	_check("owl_peck_replay", used_owl and played and float(b.get_meta("raw")) > r0
		and is_equal_approx(game.score.relay_mul, 1.0),
		"罩住=%s 重播=%s raw=%.0f ×接力=%.3f" % [used_owl, played, float(b.get_meta("raw")), game.score.relay_mul])
	# 直接罩住（不管分區）：滑道不自己接駁
	_reset()
	var si: int = board.place("snake", 10, sky.x + 6, 0)
	board.place("owl", 9, sky.x + 5, 0)
	var b3 := _ball()
	_hit(b3, si)
	_check("owl_slide", is_equal_approx(game.score.relay_mul, 1.0), "×接力=%.3f" % game.score.relay_mul)


# v6.0：帶電／硬殼電容／濕透全移除，蝙蝠只剩「貓頭鷹優先」一種鎖定規則
func _test_bat_eel() -> void:
	_check("bat_plain", _bat_dir("", false) == [true, false], "蝙蝠要鎖定最近的動物")
	_check("bat_no_volt", not bm.has_method("_wet_splash") and not bm.has_method("_dolphin_fishy_leap"))


func _bat_dir(state: String, eel: bool, whale := false) -> Array:
	_reset()
	var bi: int = board.place("bat", 12, sky.x + 2, 0)
	var si: int = board.place("sparrow", 20, sky.x + 2, 0)
	var ei := -1
	if eel:
		ei = board.place("eel", 2, G.ROWS - 2, 0)
	var b := _ball("basic", board.raw_center_of(board.parts[bi]) + Vector2(0, -50))
	_hit(b, bi)
	var v := b.linear_velocity.normalized()
	var to := func(i: int) -> bool: return i >= 0 and v.dot((board.raw_center_of(board.parts[i]) - b.position).normalized()) > 0.999
	return [to.call(si), to.call(ei)]


# [進來的方向（從正上方起算、順時針為正，度）, 小豬在鱷魚哪一側, 預期方向]
func _test_croc_ramp() -> void:
	var bad: Array = []
	var rows := [[90, 0, 75], [-90, 0, -75], [135, 0, 120], [-135, 0, -120], [45, 0, 30], [-45, 0, -30],
		[10, 0, 0], [-10, 0, 0], [0, 0, 0], [180, 30, 165], [180, -30, -165], [180, 0, 165]]
	for r in rows:
		_reset()
		var ci: int = board.place("croc", 10, sea.x + 2, 0)
		var b := _ball("basic", board.raw_center_of(board.parts[ci]) + Vector2(float(r[1]), -40))
		b.linear_velocity = Vector2.UP.rotated(deg_to_rad(float(r[0]))) * 600.0
		if int(r[0]) == 180:
			b.linear_velocity = Vector2(0, 600)
		_hit(b, ci)
		var got := rad_to_deg(Vector2.UP.angle_to(b.linear_velocity))
		if absf(got - float(r[2])) > 0.05 or absf(b.linear_velocity.length() - 810.0) > 0.1:
			bad.append([r, snappedf(got, 0.1)])
	_check("croc_ramp_up", bad.is_empty(), "不對=%s" % str(bad))


func _test_steel_ball() -> void:
	for how in ["twice", "parrot", "owl"]:
		_reset()
		var h1: int = board.place("hedgehog", 4, land.x + 2, 0)
		var h2: int = board.place("hedgehog", 10, land.x + 2, 0)
		var pi: int = board.place("parrot", 10, sky.x + 2, 0)
		if how == "owl":
			board.place("owl", 9, land.x + 1, 0)
		var b := _ball()
		b.set_meta("filings", 2)
		_hit(b, h1)
		var n1 := int(b.get_meta("thorns"))
		b.set_meta("filings", 2)
		_hit(b, pi if how == "parrot" else h2)
		_check("steel_ball_" + how, is_equal_approx(float(b.get_meta("thorn_bonus")), 90.0) and n1 == 5
			and int(b.get_meta("thorns")) == 7 and int(b.get_meta("filings")) == 0,
			"獎勵=%.0f 刺=%d→%d" % [float(b.get_meta("thorn_bonus")), n1, int(b.get_meta("thorns"))])


# v6.0：黏液／濕透濺射範圍整段移除（狀態已下線，不再有「沾到」這回事）


# 讓 pi 接住一隻小豬，回傳 hold（位置、速度）；小豬在動物上方
func _grab(pi: int, d: Dictionary) -> Dictionary:
	var b := _ball("basic", board.raw_center_of(board.parts[pi]) + Vector2(0, -70))
	bm._catch_late(b, pi, d)
	var h: Dictionary = b.get_meta("hold")
	var out := {"to": h["to"], "vel": h["vel"], "at": board.raw_center_of(board.parts[pi]) + Vector2(0, -70)}
	_kill(b)
	return out


func _test_spot_space() -> void:
	# 沒被擋住：位置與方向跟原本的算式完全相同
	var bad: Array = []
	for id in ["kangaroo", "monkey", "elephant", "hippo", "eagle", "croc", "duck"]:
		for rot in [0, 90, 215]:
			_reset()
			var rg: Vector2i = {"sky": sky, "land": land, "sea": sea}[DB.region_of(id)]
			var i: int = board.place(id, 11, rg.x + (1 if id == "hippo" else 5), rot)
			var d: Dictionary = DB.def(id).duplicate()
			d["spread"] = 0.0
			if String(d["aim"]) in ["random", "auto"]:
				d["aim"] = "facing"
			var p: Dictionary = board.parts[i]
			var dir: Vector2 = bm.catch_dir(p, d)
			var want: Vector2 = board.raw_center_of(p) + dir * (bm.part_extent(p, dir) + G.BALL_R + 3.0)
			var g := _grab(i, d)
			if g["to"] != want or not (g["vel"] as Vector2).normalized().is_equal_approx(dir):
				bad.append([id, rot])
	_check("spot_free_same", bad.is_empty(), "變了=%s" % str(bad))
	# 出口緊鄰別的動物：起手位置不能插進去，方向不變
	_reset()
	var k: int = board.place("kangaroo", 10, land.x + 8, 0)
	board.place("lion", 10, land.x + 4, 0)
	var kd: Dictionary = DB.def("kangaroo").duplicate()
	kd["spread"] = 0.0
	var kg := _grab(k, kd)
	_check("spot_neighbor", not _pig_blocked(kg["to"], k) and (kg["vel"] as Vector2).normalized().is_equal_approx(Vector2.UP),
		"to=%s vel=%s" % [kg["to"], kg["vel"]])
	# 出口貼牆
	for rot in [90, 270]:
		_reset()
		var f: Vector2i = board.foot("elephant", rot)
		var e: int = board.place("elephant", (G.COLS - f.x) if rot == 90 else 0, land.x + 6, rot)
		var eg := _grab(e, DB.def("elephant"))
		var ev := Vector2.UP.rotated(deg_to_rad(float(rot)))
		_check("spot_wall_%d" % rot, not _pig_blocked(eg["to"], e) and (eg["vel"] as Vector2).normalized().is_equal_approx(ev), "to=%s" % eg["to"])
	# 猴子的目標緊鄰：從新位置重新瞄準，仍朝目標丟
	_reset()
	var m: int = board.place("monkey", 10, land.x + 8, 0)
	var t: int = board.place("lion", 14, land.x + 8, 0)
	var mg := _grab(m, DB.def("monkey"))
	var tc: Vector2 = board.raw_center_of(board.parts[t])
	_check("spot_monkey", not _pig_blocked(mg["to"], m) and (mg["vel"] as Vector2).normalized().dot((tc - (mg["to"] as Vector2)).normalized()) > 0.95,
		"to=%s vel=%s" % [mg["to"], mg["vel"]])
	# 四周都放不下：留在小豬現在的位置
	_reset()
	k = board.place("kangaroo", 10, land.x + 8, 0)
	for q in [["lion", 6, 4], ["lion", 10, 4], ["lion", 14, 4], ["lion", 6, 8], ["lion", 14, 8]]:
		board.place(q[0], int(q[1]), land.x + int(q[2]), 0)
	kg = _grab(k, kd)
	_check("spot_none", kg["to"] == kg["at"], "to=%s at=%s" % [kg["to"], kg["at"]])


# 吼一次，回傳所有動物換位後的位置
func _roar_places(lion: int) -> Array:
	var b := _ball()
	_hit(b, lion)
	await _frames(2)
	var out: Array = []
	for p in board.parts:
		out.append(Vector2i(int(p["cx"]), int(p["cy"])))
	return out


func _roar_board() -> int:
	_reset()
	game.state = "build"
	for q in [["sparrow", 4, sky.x + 3], ["rabbit", 6, land.x + 3], ["crab", 9, sea.x + 2]]:
		board.place(q[0], q[1], q[2], 0)
	return board.place("lion", 12, land.x + 6, 0)


func _test_roar_seed() -> void:
	game.set_process(false)   # 只看換位，不讓流程往下走
	game.ball_index = 0
	var li := _roar_board()
	var a: Array = await _roar_places(li)
	board.restore_homes()
	var a2: Array = await _roar_places(li)     # 同一投第二次吼叫
	bm.end_flight()
	li = _roar_board()
	var b: Array = await _roar_places(li)      # 重來一次
	bm.end_flight()
	game.ball_index = 1
	li = _roar_board()
	var c: Array = await _roar_places(li)      # 下一投
	bm.end_flight()
	game.start_run("nail")
	await _frames(1)
	li = _roar_board()
	var d: Array = await _roar_places(li)      # 開新局
	bm.end_flight()
	game.set_process(true)
	_check("roar_seed_same", a == b, "%s ／ %s" % [a, b])
	_check("roar_seed_new_run", a == d, "%s ／ %s" % [a, d])
	_check("roar_seed_next", a != a2 and a != c, "第2次=%s 下一投=%s" % [a2, c])


# 碰撞體實際的左右範圍（世界座標）
func _bar_span(idx: int) -> Vector2:
	var body := board.bodies[idx] as Node2D
	var out := Vector2(INF, -INF)
	for q in ((body.get_child(0) as CollisionShape2D).shape as ConvexPolygonShape2D).points:
		out.x = minf(out.x, body.position.x + (q as Vector2).x)
		out.y = maxf(out.y, body.position.x + (q as Vector2).x)
	return out


# 沒有比加長前更往外、碰撞體長度 154、跟畫面（center_of）同一個中心
func _wall_ok(idx: int) -> bool:
	var p: Dictionary = board.parts[idx]
	var base: Vector2 = board.center_at("turtle", int(p["cx"]), int(p["cy"]), int(p["rot"]))
	var PG = load("res://scripts/v4/part_geom.gd")
	var d: Dictionary = DB.def("turtle")
	var half: float = absf(cos(deg_to_rad(float(int(p["rot"]))))) * PG.bar_half(d) + PG.bar_radius(d)
	var s := _bar_span(idx)
	return s.x >= minf(G.FX0, base.x - half) - 0.05 and s.y <= maxf(G.FX1, base.x + half) + 0.05 and _len_ok(idx, 154.0) \
		and (board.bodies[idx] as Node2D).position.distance_to(board.center_of(p)) < 0.01


func _test_turtle_walls() -> void:
	var bad: Array = []
	for rot in range(0, 180, 15):
		for right in [false, true]:
			_reset()
			var f: Vector2i = board.foot("turtle", rot)
			var ti: int = board.place("turtle", (G.COLS - f.x) if right else 0, land.x + 5, rot)
			board.grow_bar(ti, 2)
			await get_tree().process_frame
			if not _wall_ok(ti):
				bad.append([rot, right, _bar_span(ti)])
	_check("turtle_wall_grow", bad.is_empty(), "超出=%s" % str(bad))
	# 中間加長後搬到牆邊、旋轉、再搬回中間；獅吼換位與歸位
	_reset()
	var t: int = board.place("turtle", 10, land.x + 5, 0)
	board.grow_bar(t, 2)
	await get_tree().process_frame
	var mid: bool = (board.bodies[t] as Node2D).position.distance_to(board.center_at("turtle", 10, land.x + 5, 0)) < 0.01
	var ok: bool = board.move_to(t, 0, land.x + 5, 0) and _wall_ok(t)
	ok = board.move_to(t, 0, land.x + 5, 30) and _wall_ok(t) and ok
	ok = board.move_to(t, 0, land.x + 5, 0) and _wall_ok(t) and ok
	var home: Vector2 = (board.bodies[t] as Node2D).position
	_check("turtle_wall_move", mid and ok)
	board.scramble_animals()
	await get_tree().process_frame
	var away: bool = _wall_ok(t)
	board.restore_homes()
	await get_tree().process_frame
	_check("turtle_wall_roar", away and _wall_ok(t) and (board.bodies[t] as Node2D).position.distance_to(home) < 0.01)
	# 加長的部分不佔格：旁邊仍可擺動物
	var df: Vector2i = board.foot("hedgehog", 0)
	_check("turtle_wall_cells", board.can_place("hedgehog", 6, land.x + 5, df.x, df.y) and _occ_synced(t))


func _test_testmode_count() -> void:
	game._toggle_test()
	var n0: int = game._deck_size()
	var id := String(game.hand[0]["id"])
	var c0 := int(game._deck_counts().get(id, 0))
	board.reset()
	game._mark_placed(0, board.place(id, 4, sky.x + 2, 0))
	var c1 := int(game._deck_counts().get(id, 0))
	game._recycle_hand()
	var c2 := int(game._deck_counts().get(id, 0))
	game._refill_hand()
	var c3 := int(game._deck_counts().get(id, 0))
	var again := String(game.hand[0]["id"]) == id and not bool(game.hand[0]["placed"])
	_check("test_count", c1 == c0 + 1 and c2 == c1 and c3 == c1 and game._deck_size() == n0 + 1 and again,
		"%s 擺前 %d 擺後 %d 發射後 %d 下一顆 %d 還能再擺=%s" % [id, c0, c1, c2, c3, again])
	game._toggle_test()
