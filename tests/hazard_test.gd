extends Node

# v4.59 園方設施回歸測試（headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/hazard_test.tscn"
# 涵蓋：數量表與解鎖、封條只在魔王關、關卡種子可重現、撒放規則（區域／鐵樁／發射口／間隔）、
#       每種效果的數值、每隻小豬只觸發一次（電擊柵欄例外：每撞到一次就電一次）、扣分下限、倍率下限 ×0.5、拆除獎勵（聲勢＋代幣）、
#       啄木鳥叩設施、封條 0 分與終點站動物蓋掉後恢復、夥伴不能蓋、玩家不能搬、
#       開場卡「園方新設施」、困住偵測不誤判（直接餵軌跡＋真的物理）

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

var game: Node2D = null
var bm = null
var board = null
var fails := 0
var total := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	total += 1
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _goto(lv: int) -> void:
	game.level = lv
	game._start_level()


func _ball(pos: Vector2, btype: String = "basic") -> RigidBody2D:
	var b: RigidBody2D = bm.spawn(pos, Vector2.ZERO, BDB.tint(btype), 0, {}, btype)
	b.freeze = true
	return b


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


# 清空盤面（保留終點站倍率），只放測試要的設施
func _clean_board() -> void:
	board.reset()
	game.coins.clear()
	board.slot_muls = []


func _hz(id: String, cx: int, cy: int, rot: int = 0) -> int:
	return board.place_hazard(id, cx, cy, rot)


func _layout(lv: int) -> Array:
	_goto(lv)
	var out: Array = []
	for p in board.parts:
		if board.alive(p) and bool(p.get("hazard", false)):
			out.append("%s@%d,%d/%d" % [p["id"], p["cx"], p["cy"], p["rot"]])
	var seals: Array = board.slot_seals.keys()
	seals.sort()
	out.append("seals=%s" % str(seals))
	return out


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	board = game.board

	_test_seeding()
	_test_effects()
	_test_fan_wet()
	await _test_fence_contact()
	_test_break()
	_test_seal()
	_test_targets()
	_test_cover_and_lock()
	await _test_stuck()

	print("RESULT %s (%d checks)" % ["OK (0 fail)" if fails == 0 else "FAIL (%d fail)" % fails, total])
	get_tree().quit()


# ---------------------------------------------------------------- 撒放
func _test_seeding() -> void:
	var launch := Rect2i(G.COLS - G.ARC_BLOCK_COLS - 3 * G.GS, 0, G.ARC_BLOCK_COLS + 3 * G.GS, G.ARC_BLOCK_ROWS + 6 * G.GS)
	var expect_new := {3: ["fence"], 5: ["pad"], 6: ["seal"], 7: ["camera", "fan"], 8: ["glue"]}
	for lv in range(1, 10):
		_goto(lv)
		var ids: Array = game.hazard_ids()
		var want: int = int(game.HAZARD_COUNT[lv - 1]) + game.hazard_extra
		_check("count_L%d" % lv, ids.size() == want, "got=%d want=%d extra=%d ids=%s" % [ids.size(), want, game.hazard_extra, str(ids)])
		var unlocked := true
		for id in ids:
			if int(DB.def(String(id))["unlock"]) > lv:
				unlocked = false
		_check("unlock_L%d" % lv, unlocked, str(ids))
		var is_boss: bool = lv % game.BOSS_EVERY == 0
		var seals: int = board.slot_seals.size()
		if is_boss and lv >= 6:
			_check("seal_boss_L%d" % lv, seals == (1 if lv < 9 else 2) and seals == game.seal_count, "seals=%d" % seals)
		else:
			_check("seal_none_L%d" % lv, seals == 0 and game.seal_count == 0, "seals=%d boss=%s" % [seals, str(is_boss)])
		# 封條貼在 ×1 以上的格子
		var good_slots := true
		for k in board.slot_seals.keys():
			if float(board.slot_muls[int(k)]) < 0.99:
				good_slots = false
		_check("seal_slot_L%d" % lv, good_slots)
		# 撒放規則
		var rule_ok := true
		var why := ""
		var cells: Array = []
		for p in board.parts:
			if not board.alive(p) or not bool(p.get("hazard", false)):
				continue
			var id := String(p["id"])
			var cell := Rect2i(int(p["cx"]), int(p["cy"]), int(p["cw"]), int(p["ch"]))
			if not DB.region_fits(id, cell.position.y, cell.size.y):
				rule_ok = false
				why = "region %s" % id
			if cell.intersects(launch):
				rule_ok = false
				why = "launch %s" % id
			for q in board.parts:
				if board.alive(q) and bool(q.get("seed", false)) and not bool(q.get("hazard", false)) \
						and board.raw_rect_of(q).intersects(board.raw_rect_of(p)):
					rule_ok = false
					why = "stone %s" % id
			for c in cells:
				if (c as Rect2i).grow(game.HAZARD_GAP * G.GS).intersects(cell):
					rule_ok = false
					why = "gap %s" % id
			cells.append(cell)
		_check("rules_L%d" % lv, rule_ok, why)
		var got_new: Array = game.hazard_new.duplicate()
		var exp: Array = expect_new.get(lv, [])
		_check("intro_new_L%d" % lv, got_new == exp, "got=%s want=%s" % [str(got_new), str(exp)])
	# 可重現：同一關跑兩次一模一樣
	for lv in [3, 6, 8, 9]:
		var a := _layout(lv)
		_layout(2)
		var b := _layout(lv)
		_check("repro_L%d" % lv, a == b and a.size() > 1, str(a))
	# 不是卡片：不進商店、名冊、牌組
	var not_card := true
	for id in DB.HAZARD_FIELD_IDS + ["seal"]:
		if DB.card_ids().has(id) or not bool(DB.def(String(id)).get("wild", false)):
			not_card = false
		for s in DB.SCHOOLS:
			if (s["deck"] as Array).has(id):
				not_card = false
	_check("not_card", not_card)
	# 目標分數
	_goto(1)
	_check("target_L1", int(game.target) == 6000, "target=%d" % int(game.target))
	_check("target_grow", is_equal_approx(game.TARGET_GROW, 1.15) and is_equal_approx(game.BOSS_TARGET_MUL, 1.065))
	# 魔王限制顯示
	_goto(9)
	var mod_ids: Array = []
	for m in game.boss_mods:
		mod_ids.append(String(m["id"]))
	_check("boss_seal_mod", mod_ids.has("seal") and game._boss_chip_text({"id": "seal"}).find("封") >= 0, str(mod_ids))
	var hz_txt: String = game._boss_chip_text({"id": "hazards"})
	_check("boss_hazard_text", hz_txt.begins_with("加裝設施"), hz_txt)
	# 第 3 關魔王限制不受新手段影響（只有 ban／fewballs／tax 三選一）
	_goto(3)
	_check("boss_L3_pool", game.boss_mods.size() == 1 and ["ban", "fewballs", "tax"].has(String(game.boss_mods[0]["id"])),
		str(game.boss_mods))


# ---------------------------------------------------------------- 效果
func _test_effects() -> void:
	_goto(1)
	_clean_board()
	# 電擊柵欄：聲勢 -drain_pts、接力 -drain_combo，每撞一次都扣；下限 0
	var land_rows: Vector2i = DB.region_rows_of("land")
	var fy := land_rows.x + 4
	var fi := _hz("fence", 4, fy, 0)
	var fp: Dictionary = board.parts[fi]
	var fd: Dictionary = DB.def("fence")
	var fpts := float(fd["drain_pts"])
	var fcmb := int(fd["drain_combo"])
	_check("fence_desc", String(fd["desc"]).contains("聲勢 -%d（" % int(fpts)) and String(fd["desc"]).contains("接力 -%d，" % fcmb)
		and String(fd["desc"]).contains("撞 %d 下" % int(fd["hp"])), String(fd["desc"]))
	var b := _ball(board.raw_center_of(fp) + Vector2(0, -30))
	b.set_meta("raw", 100.0)
	game.score.combo = 5
	bm._hazard_hit(b, fp, fd, fi)
	_check("fence_drain", is_equal_approx(float(b.get_meta("raw")), 100.0 - fpts) and game.score.combo == 5 - fcmb,
		"raw=%.0f combo=%d" % [float(b.get_meta("raw")), game.score.combo])
	bm._hazard_hit(b, fp, fd, fi)
	_check("fence_twice", is_equal_approx(float(b.get_meta("raw")), 100.0 - fpts * 2.0) and game.score.combo == maxi(0, 5 - fcmb * 2),
		"raw=%.0f combo=%d" % [float(b.get_meta("raw")), game.score.combo])
	_check("fence_chip", int(fp.get("hp", -1)) == 1, "hp=%d" % int(fp.get("hp", -1)))
	_kill(b)
	var b2 := _ball(Vector2(300, 400))
	b2.set_meta("raw", 10.0)
	game.score.combo = 1
	bm._hazard_effect(b2, fp, fd)
	_check("fence_floor", float(b2.get_meta("raw")) == 0.0 and game.score.combo == 0,
		"raw=%.1f combo=%d" % [float(b2.get_meta("raw")), game.score.combo])
	_kill(b2)
	# 吸震墊：速度 ×0.45，只一次；反彈係數很低
	var pi := _hz("pad", 4, 20, 30)
	var pp: Dictionary = board.parts[pi]
	var b3 := _ball(Vector2(300, 400))
	b3.linear_velocity = Vector2(400, 0)
	bm._hazard_hit(b3, pp, DB.def("pad"), pi)
	var v1: float = b3.linear_velocity.x
	bm._hazard_hit(b3, pp, DB.def("pad"), pi)
	_check("pad_damp", is_equal_approx(v1, 180.0) and is_equal_approx(b3.linear_velocity.x, 180.0), "v=%.1f→%.1f" % [v1, b3.linear_velocity.x])
	var body = board.bodies.get(pi)
	_check("pad_bounce", body != null and body.physics_material_override.bounce < 0.2)
	_kill(b3)
	# 監視器：進入光環倍率 ×0.85，只一次；最低 ×0.5
	var ci := _hz("camera", 8, 4)
	var cp: Dictionary = board.parts[ci]
	game.score.ball_mult = 1.0
	var b4 := _ball(board.raw_center_of(cp) + Vector2(board.aura_px(DB.def("camera")) - 6.0, 0))
	bm._apply_auras(b4)
	var m1: float = game.score.ball_mult
	bm._apply_auras(b4)
	_check("camera_watch", is_equal_approx(m1, 0.85) and is_equal_approx(game.score.ball_mult, 0.85), "mult=%.3f" % game.score.ball_mult)
	_kill(b4)
	var b5 := _ball(board.raw_center_of(cp) + Vector2(board.aura_px(DB.def("camera")) + 8.0, 0))
	bm._apply_auras(b5)
	_check("camera_outside", is_equal_approx(game.score.ball_mult, 0.85))
	_kill(b5)
	game.score.ball_mult = 0.55
	var b6 := _ball(board.raw_center_of(cp))
	bm._apply_auras(b6)
	_check("camera_floor", is_equal_approx(game.score.ball_mult, 0.5), "mult=%.3f" % game.score.ball_mult)
	# 撞到機身不會再扣一次倍率（倍率只看光環）
	bm._hazard_hit(b6, cp, DB.def("camera"), ci)
	_check("camera_body_no_double", is_equal_approx(game.score.ball_mult, 0.5))
	_kill(b6)
	game.score.ball_mult = 1.0
	# 黏鼠板：速度 ×0.5、接力減半（無條件捨去），同一隻小豬只一次
	var gi := _hz("glue", 2, 24)
	var gp: Dictionary = board.parts[gi]
	var b7 := _ball(board.raw_center_of(gp))
	b7.linear_velocity = Vector2(0, 300)
	game.score.combo = 9
	bm._apply_fields(b7, board.fields())
	var gv: float = b7.linear_velocity.y
	game.score.combo = 4
	bm._apply_fields(b7, board.fields())
	_check("glue_effect", is_equal_approx(gv, 150.0) and is_equal_approx(b7.linear_velocity.y, 150.0) and game.score.combo == 4,
		"v=%.1f combo=%d" % [b7.linear_velocity.y, game.score.combo])
	_kill(b7)
	for pair in [[20, 10], [9, 4], [1, 0], [0, 0]]:
		game.score.combo = int(pair[0])
		var b7b := _ball(board.raw_center_of(gp))
		# 停在板子上很多幀，也只減一次
		for k in 30:
			bm._apply_fields(b7b, board.fields())
		_check("glue_combo_%d" % int(pair[0]), game.score.combo == int(pair[1]), "combo=%d" % game.score.combo)
		# 離開再回來：同一塊板對同一隻小豬不再觸發
		b7b.position += Vector2(0, -300)
		bm._apply_fields(b7b, board.fields())
		b7b.position += Vector2(0, 300)
		bm._apply_fields(b7b, board.fields())
		_check("glue_reenter_%d" % int(pair[0]), game.score.combo == int(pair[1]), "combo=%d" % game.score.combo)
		_kill(b7b)
	# 逆風扇：往上吹 0.6 秒（重力反向），時間到恢復；只一次
	var ni := _hz("fan", 16, 22)
	var np: Dictionary = board.parts[ni]
	var b8 := _ball(board.raw_center_of(np))
	b8.linear_velocity = Vector2(50, 400)
	bm._apply_fields(b8, board.fields())
	var lifted: bool = b8.gravity_scale < 0.0 and b8.linear_velocity.y <= -150.0 and is_equal_approx(float(b8.get_meta("fan_left")), 0.6)
	b8.linear_velocity = Vector2(50, 400)
	bm._apply_fields(b8, board.fields())
	var once: bool = b8.linear_velocity.y > 0.0
	bm._fan_step(b8, 0.3)
	var mid: bool = b8.gravity_scale < 0.0
	bm._fan_step(b8, 0.35)
	_check("fan_lift", lifted and once and mid and is_equal_approx(b8.gravity_scale, G.BALL_GRAVITY) and not b8.has_meta("fan_left"),
		"g=%.2f" % b8.gravity_scale)
	_kill(b8)
	# 設施不算接力、不給碰撞分（碰撞計數不變）
	var b9 := _ball(Vector2(300, 400))
	var hits0: int = int(b9.get_meta("hits"))
	var fi2 := _hz("fence", 4, 30 - 12, 0)
	bm._hazard_hit(b9, board.parts[fi2], fd, fi2)
	_check("no_relay", int(b9.get_meta("hits")) == hits0)
	_kill(b9)


# 逆風扇＋濕透：吹起期間以風扇的重力為準（掛上、到期都不改），結束時依當下是否濕透恢復
func _test_fan_wet() -> void:
	_goto(1)
	_clean_board()
	var wet_g: float = G.BALL_GRAVITY * 1.12
	var fan_g: float = G.BALL_GRAVITY * (1.0 - float(DB.def("fan")["fan_lift"]))
	var np: Dictionary = board.parts[_hz("fan", 16, 22)]
	# 風扇先結束、濕透還在
	var b := _ball(board.raw_center_of(np))
	bm.STATES.add(b, "wet")
	bm._apply_fields(b, board.fields())
	var up: float = b.gravity_scale
	bm._fan_step(b, 0.65)
	var after: float = b.gravity_scale
	bm.STATES.tick(b, 6.1)
	_check("fan_wet_restore", is_equal_approx(up, fan_g) and is_equal_approx(after, wet_g)
		and is_equal_approx(b.gravity_scale, G.BALL_GRAVITY), "吹起=%.3f 結束=%.3f 到期=%.3f" % [up, after, b.gravity_scale])
	_kill(b)
	# 吹起期間濕透到期：重力不變，風扇結束才回到正常值
	var b2 := _ball(board.raw_center_of(np))
	bm.STATES.add(b2, "wet", 0.2)
	bm._apply_fields(b2, board.fields())
	bm._fan_step(b2, 0.3)
	bm.STATES.tick(b2, 0.3)
	var mid: float = b2.gravity_scale
	bm._fan_step(b2, 0.35)
	_check("fan_wet_expire_mid", not bm.STATES.has(b2, "wet") and is_equal_approx(mid, fan_g)
		and is_equal_approx(b2.gravity_scale, G.BALL_GRAVITY), "吹起=%.3f 結束=%.3f" % [mid, b2.gravity_scale])
	_kill(b2)
	# 吹起期間才沾濕：重力不變，風扇結束變成濕透的重力
	var b3 := _ball(board.raw_center_of(np))
	bm._apply_fields(b3, board.fields())
	bm.STATES.add(b3, "wet")
	var mid3: float = b3.gravity_scale
	bm._fan_step(b3, 0.65)
	_check("fan_wet_add_mid", is_equal_approx(mid3, fan_g) and is_equal_approx(b3.gravity_scale, wet_g),
		"吹起=%.3f 結束=%.3f" % [mid3, b3.gravity_scale])
	_kill(b3)


# 真的碰撞：離開再碰才算下一次、貼著（含抖動）只電一次、分裂的小豬也會被電、手套每次都擋聲勢
# 每幀清掉 last_hit：冷卻看真實時間，headless 跑得快會把第二次撞擊吃掉，也會蓋住「貼著」的問題
func _test_fence_contact() -> void:
	_goto(1)
	_clean_board()
	var fi := _hz("fence", 12, 18, 0)
	var fp: Dictionary = board.parts[fi]
	var fd: Dictionary = DB.def("fence")
	var pts := float(fd["drain_pts"])
	var cmb := int(fd["drain_combo"])
	fp["hp"] = 999
	await get_tree().physics_frame
	await get_tree().physics_frame
	var at: Vector2 = board.raw_center_of(fp) + Vector2(0.0, -45.0)
	var b: RigidBody2D = bm.spawn(at, Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
	b.gravity_scale = 0.0
	b.set_meta("raw", 1000.0)
	game.score.combo = 20
	# 往下壓 60 幀：每次被彈開就立刻壓回去，算同一次
	for f in 60:
		b.set_meta("last_hit", {})
		b.linear_velocity = Vector2(0.0, 300.0)
		await get_tree().physics_frame
	var r1 := float(b.get_meta("raw"))
	_check("fence_pressed_once", is_equal_approx(r1, 1000.0 - pts) and game.score.combo == 20 - cmb, "raw=%.0f combo=%d 剩耐久=%d" % [r1, game.score.combo, int(fp["hp"])])
	# 真的離開再碰回來：再電一次
	await _fence_touch(b)
	_check("fence_back_again", is_equal_approx(float(b.get_meta("raw")), r1 - pts) and game.score.combo == 20 - cmb * 2,
		"raw=%.0f combo=%d" % [float(b.get_meta("raw")), game.score.combo])
	# 分裂出來的小豬繼承了「碰過」，照樣會被電
	bm._split(b)
	var kid: RigidBody2D = bm.balls[bm.balls.size() - 1]
	var inherit: bool = kid != b and (kid.get_meta("used") as Dictionary).has(fi)
	_kill(b)
	kid.gravity_scale = 0.0
	kid.set_meta("raw", 200.0)
	await _fence_touch(kid)
	_check("fence_split_zapped", inherit and is_equal_approx(float(kid.get_meta("raw")), 200.0 - pts), "raw=%.0f" % float(kid.get_meta("raw")))
	# 絕緣手套：每次都不扣聲勢，接力照扣
	bm.no_drain_pts = true
	kid.set_meta("raw", 200.0)
	game.score.combo = 20
	await _fence_touch(kid)
	await _fence_touch(kid)
	_check("fence_gloves_every", is_equal_approx(float(kid.get_meta("raw")), 200.0) and game.score.combo == 20 - cmb * 2,
		"raw=%.0f combo=%d" % [float(kid.get_meta("raw")), game.score.combo])
	bm.no_drain_pts = false
	_kill(kid)


# 先往上離開柵欄 15 幀，再往下碰一次
func _fence_touch(b: RigidBody2D) -> void:
	b.linear_velocity = Vector2(0.0, -300.0)
	for f in 15:
		await get_tree().physics_frame
	b.set_meta("last_hit", {})
	b.linear_velocity = Vector2(0.0, 300.0)
	for f in 40:
		await get_tree().physics_frame
		if b.linear_velocity.y < 0.0:
			break
	await get_tree().physics_frame


# ---------------------------------------------------------------- 拆除
func _test_break() -> void:
	_goto(1)
	_clean_board()
	var coins0: int = game.coin_total
	# 一般小豬撞電擊柵欄 3 下拆掉：每下（含撞壞的那下）先觸電，再 +40 聲勢（這隻小豬 raw）＋8 代幣
	var land_rows: Vector2i = DB.region_rows_of("land")
	var fy := land_rows.x + 4
	var fi := _hz("fence", 4, fy, 0)
	var b := _ball(Vector2(200, 400))
	b.set_meta("raw", 200.0)
	for k in 3:
		bm._hazard_hit(b, board.parts[fi], DB.def("fence"), fi)
	_check("fence_break", not board.alive(board.parts[fi]) and is_equal_approx(float(b.get_meta("raw")), 200.0 - 3.0 * float(DB.def("fence")["drain_pts"]) + 40.0)
		and game.coin_total == coins0 + 8, "raw=%.0f coins=%d" % [float(b.get_meta("raw")), game.coin_total - coins0])
	_check("fence_break_free", board.can_place("hedgehog", 4, fy, 2, 2), "格子還給動物")
	_kill(b)
	# 鉗子小豬一下削 2：監視器（耐久 2）一下拆掉，+60＋12 代幣，光環跟著消失
	coins0 = game.coin_total
	var ci := _hz("camera", 8, 4)
	var bk := _ball(Vector2(200, 300), "blade")
	bk.set_meta("raw", 0.0)
	game.score.ball_mult = 1.0
	bm._hazard_hit(bk, board.parts[ci], DB.def("camera"), ci)
	_check("camera_blade_break", not board.alive(board.parts[ci]) and is_equal_approx(float(bk.get_meta("raw")), 60.0)
		and game.coin_total == coins0 + 12 and board.auras().is_empty(), "raw=%.0f" % float(bk.get_meta("raw")))
	_kill(bk)
	# 帶刺多削 1：吸震墊耐久 4，帶刺一般小豬一下削 2
	var pi := _hz("pad", 4, 20, 30)
	var bt := _ball(Vector2(200, 400))
	bt.set_meta("thorns", 2)
	bm._hazard_hit(bt, board.parts[pi], DB.def("pad"), pi)
	_check("pad_thorn_chip", int(board.parts[pi]["hp"]) == 2 and int(bt.get_meta("thorns")) == 1, "hp=%d" % int(board.parts[pi]["hp"]))
	# 再兩下帶刺／一般撞到拆掉：+30 聲勢＋6 代幣，帶刺拆掉另加 thorn_bonus
	coins0 = game.coin_total
	bt.set_meta("thorn_bonus", 30.0)
	bt.set_meta("raw", 0.0)
	bm._hazard_hit(bt, board.parts[pi], DB.def("pad"), pi)
	_check("pad_break", not board.alive(board.parts[pi]) and is_equal_approx(float(bt.get_meta("raw")), 60.0)
		and game.coin_total == coins0 + 6, "raw=%.0f" % float(bt.get_meta("raw")))
	_kill(bt)
	# 啄木鳥叩最近的可拆設施 1 點；拆掉一樣給獎勵
	var fi3 := _hz("fence", 10, 14, 0)
	board.parts[fi3]["hp"] = 1
	coins0 = game.coin_total
	var bw := _ball(Vector2(200, 400))
	bw.set_meta("raw", 0.0)
	var wp := {"id": "woodpecker", "rot": 0, "cx": 10, "cy": 18, "cw": 2, "ch": 2}
	bm._peck(bw, wp, DB.def("woodpecker"))
	_check("peck_hazard", not board.alive(board.parts[fi3]) and is_equal_approx(float(bw.get_meta("raw")), 40.0)
		and game.coin_total == coins0 + 8)
	_kill(bw)
	# 拆不掉的設施（黏鼠板、逆風扇）沒有耐久
	_check("glue_fan_no_hp", not DB.def("glue").has("hp") and not DB.def("fan").has("hp") and not DB.def("seal").has("hp"))


# ---------------------------------------------------------------- 封條
func _test_seal() -> void:
	_goto(1)
	_clean_board()
	var slot := 3
	board.slot_seals = {slot: true}
	var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	var x := G.FX0 + (float(slot) + 0.5) * w
	_check("seal_mul_zero", board.slot_mul_at(x) == 0.0 and board.slot_sealed(x))
	_check("seal_other_slot", board.slot_mul_at(x + w) == 1.0 and not board.slot_sealed(x + w))
	game.score.hype_pool = 0.0
	var b := _ball(Vector2(x, G.LAND_Y))
	b.set_meta("raw", 200.0)
	bm._settle(b, bm.SETTLE_LANDED)
	_check("seal_zero", game.score.hype_pool == 0.0 and bool(b.get_meta("settled")), "total=%.0f" % game.score.hype_pool)
	await_free(b)
	# 終點站動物（蛤蜊 2 格寬）蓋住封條那格 → 恢復，走蛤蜊自己的效果
	var fp: Vector2i = board.foot("clam", 0)
	var cx := int(floor((x - G.FX0) / G.CELL)) - 1
	var ki: int = board.place("clam", cx, G.ROWS - fp.y, 0)
	_check("clam_cover", not board.pocket_at(x).is_empty() and not board.slot_sealed(x), "ki=%d" % ki)
	var b2 := _ball(Vector2(x, G.LAND_Y))
	b2.set_meta("raw", 200.0)
	bm._settle(b2, bm.SETTLE_LANDED)
	# v5.0：蛤蜊有「珍珠吐回」（每球第 1 次進站不結算），所以再落一次才會真的收下分數
	var spat: bool = not bool(b2.get_meta("settled")) and game.score.hype_pool == 0.0
	b2.global_position = Vector2(x, G.LAND_Y)
	bm._settle(b2, bm.SETTLE_LANDED)
	_check("seal_restored", spat and game.score.hype_pool > 200.0, "total=%.0f spat=%s" % [game.score.hype_pool, spat])
	await_free(b2)


func await_free(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)


# ---------------------------------------------------------------- 夥伴不能蓋、玩家不能搬
func _test_cover_and_lock() -> void:
	_goto(1)
	_clean_board()
	game.state = "build"
	game.intro_t = 0.0
	var fi := _hz("fence", 6, 14, 0)
	var fp: Dictionary = board.parts[fi]
	var gi := _hz("glue", 6, 22)
	var ci := _hz("camera", 8, 4)
	# 實體夥伴不能蓋在實體設施上
	_check("cover_mid_fence", not board.can_place("hedgehog", 6, 14, 2, 2))
	_check("cover_mid_camera", not board.can_place("sparrow", 8, 4, 2, 2))
	# seed_in 涵蓋實體設施，不涵蓋穿過型
	_check("seed_in_mid", board.seed_in(6, 14, 1, 1) and not board.seed_in(6, 22, 1, 1))
	# 穿過型設施只擋同一層：蝸牛（穿過）不能蓋黏鼠板，刺蝟（實體）可以疊在上面
	_check("cover_bottom_glue", not board.can_place("snail", 6, 22, 6, 2))
	_check("stack_mid_on_glue", board.can_place("hedgehog", 6, 22, 2, 2))
	# 光環夥伴（老鷹，上層）可以疊在監視器上
	var ef: Vector2i = board.foot("eagle", 0)
	_check("stack_top_on_camera", board.can_place("eagle", 6, 2, ef.x, ef.y))
	# 直接呼叫 place() 放實體夥伴也不會把設施清掉（只清鐵樁）
	board._clear_seeds_at(6, 14, 4, 2)
	_check("clear_keeps_hazard", board.alive(fp))
	# 玩家按設施：不會開始搬、位置不變、給回饋
	var before := Vector2i(int(fp["cx"]), int(fp["cy"]))
	game._on_press(board.raw_center_of(fp))
	_check("lock_press", game.move_idx == -1 and Vector2i(int(fp["cx"]), int(fp["cy"])) == before and game.message.find("拔不動") >= 0,
		game.message)
	game._on_release(board.raw_center_of(fp))
	game._begin_move(fi, board.raw_center_of(fp))
	_check("lock_begin_move", game.move_idx == -1 and int(fp["cx"]) == before.x)
	game._on_press(board.raw_center_of(board.parts[gi]))
	_check("lock_glue", game.move_idx == -1 and game.message.find("拆不掉") >= 0, game.message)
	game._on_release(board.raw_center_of(board.parts[gi]))
	_check("hover_forbidden", game._is_seed(ci) and game._is_hazard(ci))
	# 換關時設施不會回到牌庫
	var n0: int = game._deck_size()
	game.level = 2
	game._start_level()
	_check("not_into_deck", game._deck_size() == n0, "deck %d→%d" % [n0, game._deck_size()])


# ---------------------------------------------------------------- 困住偵測
func _test_stuck() -> void:
	_goto(1)
	_clean_board()
	# 剛被黏住：0.5 秒內就算軌跡很小也不判困住
	var b := _ball(Vector2(300, 400))
	b.set_meta("life", 3.5)
	var trk: Array = []
	for k in 32:
		trk.append(Vector3(300 + k * 0.5, 400, 0.4 + k * 0.1))
	b.set_meta("trk", trk)
	bm._stuck_grace(b)
	_check("grace_skip", not bm._stuck_check(b, 3.6))
	_check("grace_end", bm._stuck_check(b, 4.1))
	_kill(b)
	# 真的物理：小豬掉在斜吸震墊、穿過黏鼠板、被逆風扇吹，最後都要正常落進終點站（不能被判停止）
	game.state = "flying"
	for case in [["pad", 6, 18, 30], ["glue", 4, 18, 0], ["fan", 6, 18, 0]]:
		_clean_board()
		var id := String(case[0])
		var hi := _hz(id, int(case[1]), int(case[2]), int(case[3]))
		var c: Vector2 = board.raw_center_of(board.parts[hi])
		game.score.hype_pool = 0.0
		var pb: RigidBody2D = bm.spawn(c + Vector2(0, -120), Vector2(0, 60), BDB.tint("basic"), 0, {}, "basic")
		var max_nudge := 0
		var frames := 0
		var touched := false
		while is_instance_valid(pb) and not bool(pb.get_meta("settled")) and frames < 120 * 12:
			await get_tree().physics_frame
			frames += 1
			if is_instance_valid(pb):
				max_nudge = maxi(max_nudge, int(pb.get_meta("nudge")))
				if (pb.get_meta("used") as Dictionary).has(hi) or (pb.get_meta("field_used") as Dictionary).has(hi):
					touched = true
		_check("physics_%s" % id, touched and game.score.hype_pool > 0.0 and frames < 120 * 12,
			"touched=%s frames=%d total=%.0f nudge=%d" % [str(touched), frames, game.score.hype_pool, max_nudge])
	game.state = "build"


# 成長率 1.15；每過一個魔王基礎 ×1.2；宵禁（3 隻小豬）的關卡突破線再 ×0.7
func _test_targets() -> void:
	var ts: Array = []
	var ok := true
	for lv in range(1, 10):
		_goto(lv)
		var exp: float = game.TARGET_BASE * pow(game.TARGET_GROW, float(lv - 1)) * pow(1.2, float((lv - 1) / 3))   # 每章基礎 ×1.2
		if game.boss:
			exp *= game.BOSS_TARGET_MUL
		if game.balls_max < game.BALLS_PER_LEVEL:
			exp *= game.CURFEW_TARGET_MUL
		ok = ok and is_equal_approx(game.target, roundf(exp))
		ts.append("L%d=%d%s" % [lv, int(game.target), "(3)" if game.balls_max < game.BALLS_PER_LEVEL else ""])
	_check("targets", ok, str(ts))
	_goto(6)
	_check("curfew_l6", game.balls_max == 3 and game.target < roundf(game.TARGET_BASE * pow(game.TARGET_GROW, 5.0) * game.act_mul(6) * game.BOSS_TARGET_MUL))
