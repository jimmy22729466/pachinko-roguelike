extends Node

# v4.65 抗爭道具回歸測試（headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/relic_test.tscn"
# 涵蓋：每件道具的效果數值、抗議大聲公只放寬到 ×3.0、道具架 4 格／買架子到 6 格／滿格／賣出拿 1/3／不重複、
#       兩段式賣出、補給站道具貨架與魔王三選一可重現、貨架永不出現魔王專屬、戰利品全是魔王專屬、稀有度出現率、買賣不套利、
#       第 3／6 關打完進三選一、第 9 關直接破關、園長辦公室鑰匙在一般關與宵禁關的小豬數、ACT_MUL 突破線

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")
const SC = preload("res://scripts/v4/score_mgr.gd")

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


func _set_relics(ids: Array) -> void:
	game.relics.clear()
	game.relic_slots = RDB.SLOTS_MAX
	for id in ids:
		game.relics.append(String(id))
	game._sync_relics()


func _ball(pos: Vector2, splits: int = 0) -> RigidBody2D:
	var b: RigidBody2D = bm.spawn(pos, Vector2.ZERO, BDB.tint("basic"), splits, {}, "basic")
	b.freeze = true
	return b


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
	board = game.board

	_test_data()
	_test_region_pts()
	_test_ribbon()
	_test_piggy()
	_test_gloves()
	_test_ball_start()
	_test_incubator()
	_test_paint()
	_test_horn()
	_test_key()
	_test_slots()
	_test_shop_roll()
	_test_loot()
	_test_loot_flow()
	_test_sell_confirm()
	_test_targets()
	_test_v467()
	_test_shop_stats()
	await _test_boss_relics()
	_test_cage_return()

	print("RESULT %s (%d checks)" % ["OK (0 fail)" if fails == 0 else "FAIL (%d fail)" % fails, total])
	get_tree().quit()


# ---------------------------------------------------------------- 資料
func _test_data() -> void:
	var want := ["feed_bucket", "sunshade", "fish_net", "opening_ribbon", "piggy_bank", "rubber_gloves",
		"whistle", "incubator", "paper_crown", "paint_bucket", "protest_horn", "office_key"]
	var ok := RDB.ids().size() == 40   # 補給站 30 件＋魔王專屬 10 件
	for id in want:
		ok = ok and RDB.RELICS.has(id)
	for id in RDB.ids():
		var d: Dictionary = RDB.def(String(id))
		ok = ok and not d.is_empty() and String(d.get("name", "")) != "" and String(d.get("desc", "")) != "" \
			and String(d.get("line", "")) != "" and RDB.RAR_NAME.has(String(d.get("rar", "")))
	_check("data_12", ok, str(RDB.ids()))
	var price_ok := true
	for id in RDB.ids():
		var p := RDB.price(String(id))
		match RDB.rar(String(id)):
			"common":
				price_ok = price_ok and p >= 45 and p <= 60
			"uncommon":
				price_ok = price_ok and p >= 100 and p <= 130
			"rare":
				price_ok = price_ok and p >= 220 and p <= 250
			"boss":
				price_ok = price_ok and p == 270
			"legend":
				price_ok = price_ok and p == 330
			_:
				price_ok = false
		price_ok = price_ok and RDB.sell_price(String(id)) == p / 3
	_check("data_prices", price_ok)
	_check("data_legend_key", RDB.rar("office_key") == "legend")


# ---------------------------------------------------------------- 區域加成：飼料桶／遮陽棚／撈網
func _gain(id: String, seed_peg: bool = false) -> float:
	game.score.begin_shot()
	var p := {"id": id, "boost": 1.0}
	if seed_peg:
		p["seed"] = true
	return game.score.hit(p, DB.def(id))


func _test_region_pts() -> void:
	_set_relics([])
	var land0 := _gain("hedgehog")
	var sky0 := _gain("sparrow")
	var sea0 := _gain("urchin")
	var peg0 := _gain("stone", true)
	_set_relics(["feed_bucket", "sunshade", "fish_net"])
	var land1 := _gain("hedgehog")
	var sky1 := _gain("sparrow")
	var sea1 := _gain("urchin")
	var peg1 := _gain("stone", true)
	var hs := SC.HIT_SCALE
	_check("feed_bucket_land", land1 == roundf((4.0 + 2.0) * hs) and land0 == roundf(4.0 * hs), "%.0f→%.0f" % [land0, land1])
	_check("sunshade_sky", sky1 == roundf((4.0 + 3.0) * hs), "%.0f→%.0f" % [sky0, sky1])
	_check("fish_net_sea", sea1 == roundf((float(DB.def("urchin")["pts"]) + 3.0) * hs), "%.0f→%.0f" % [sea0, sea1])
	_check("region_no_peg", peg1 == peg0, "peg %.0f→%.0f" % [peg0, peg1])
	_set_relics(["feed_bucket"])
	_check("feed_bucket_only_land", _gain("sparrow") == sky0 and _gain("urchin") == sea0)
	_set_relics([])


# ---------------------------------------------------------------- 開幕彩帶：每關第 1 隻小豬第一次進站 +30
func _settle_total(ball_index: int) -> float:
	game.ball_index = ball_index
	game.score.begin_shot()
	board.slot_muls = []
	board.slot_seals = {}
	var b := _ball(Vector2(300, G.LAND_Y + 5.0))
	b.set_meta("raw", 0.0)
	bm._settle(b, bm.SETTLE_LANDED)
	return float(game.score.hype_pool)


func _test_ribbon() -> void:
	_goto(1)
	board.reset()
	_set_relics([])
	var base := _settle_total(0)
	_set_relics(["opening_ribbon"])
	game.relic_used.clear()
	var first := _settle_total(0)
	var again := _settle_total(0)
	game.relic_used.clear()
	var second_ball := _settle_total(1)
	_check("ribbon_first", is_equal_approx(first - base, 30.0), "base=%.0f first=%.0f" % [base, first])
	_check("ribbon_once", is_equal_approx(again, base), "again=%.0f" % again)
	_check("ribbon_only_ball1", is_equal_approx(second_ball, base), "ball2=%.0f" % second_ball)
	_set_relics([])
	game.ball_index = 0


# ---------------------------------------------------------------- 園區撲滿：每 20 代幣 +1，最多 +5
func _test_piggy() -> void:
	_set_relics(["piggy_bank"])
	_goto(1)
	game.coin_total = 95
	game.level_score = game.target
	game._finish_level()
	_check("piggy_95", game.coin_total == 99 and game.state == "levelclear", "coins=%d" % game.coin_total)
	_goto(1)
	game.coin_total = 300
	game.level_score = game.target
	game._finish_level()
	_check("piggy_cap5", game.coin_total == 305, "coins=%d" % game.coin_total)
	_set_relics([])
	_goto(1)
	game.coin_total = 300
	game.level_score = game.target
	game._finish_level()
	_check("piggy_none", game.coin_total == 300)
	# 沒過關不給
	_set_relics(["piggy_bank"])
	_goto(1)
	game.coin_total = 100
	game.level_score = 0.0
	game._finish_level()
	_check("piggy_fail_none", game.coin_total == 100 and game.state == "over")
	_set_relics([])


# ---------------------------------------------------------------- 絕緣手套：柵欄不扣聲勢，接力照扣
func _test_gloves() -> void:
	_goto(1)
	board.reset()
	var fi: int = board.place_hazard("fence", 4, 14, 0)
	var fp: Dictionary = board.parts[fi]
	_set_relics(["rubber_gloves"])
	var b := _ball(Vector2(300, 400))
	b.set_meta("raw", 100.0)
	game.score.combo = 5
	bm._hazard_effect(b, fp, DB.def("fence"))
	_check("gloves_no_drain", is_equal_approx(float(b.get_meta("raw")), 100.0)
		and game.score.combo == 5 - int(DB.def("fence")["drain_combo"]),
		"raw=%.0f combo=%d" % [float(b.get_meta("raw")), game.score.combo])
	_kill(b)
	_set_relics([])
	var b2 := _ball(Vector2(300, 400))
	b2.set_meta("raw", 100.0)
	game.score.combo = 5
	bm._hazard_effect(b2, fp, DB.def("fence"))
	_check("gloves_off_drain", is_equal_approx(float(b2.get_meta("raw")), 100.0 - float(DB.def("fence")["drain_pts"])))
	_kill(b2)


# ---------------------------------------------------------------- 哨子（起始接力 5）、紙糊皇冠（起始倍率 +0.2）
func _test_ball_start() -> void:
	_set_relics([])
	_goto(1)
	_check("start_plain", game.score.combo == 0 and is_equal_approx(game.score.ball_mult, 1.0))
	_set_relics(["whistle", "paper_crown"])
	_goto(1)
	_check("whistle_combo5", game.score.combo == 5, "combo=%d" % game.score.combo)
	_check("crown_mult", is_equal_approx(game.score.ball_mult, 1.2), "mult=%.3f" % game.score.ball_mult)
	# 下一隻小豬也一樣
	game.ball_index = 1
	game._begin_ball()
	_check("start_every_ball", game.score.combo == 5 and is_equal_approx(game.score.ball_mult, 1.2))
	_set_relics([])


# ---------------------------------------------------------------- 育嬰室保溫燈：援軍每層 0.45 → 0.60
func _test_incubator() -> void:
	_set_relics([])
	game.score.begin_shot()
	var b0 := _ball(Vector2(300, 400), 0)
	var b1 := _ball(Vector2(300, 400), 1)
	var b2 := _ball(Vector2(300, 400), 2)
	var v0: float = bm.ball_value(b0)
	var r1: float = bm.ball_value(b1) / v0
	_set_relics(["incubator"])
	var s1: float = bm.ball_value(b1) / v0
	var s2: float = bm.ball_value(b2) / v0
	_check("incubator_off", is_equal_approx(r1, 0.45), "r1=%.3f" % r1)
	_check("incubator_on", is_equal_approx(s1, 0.60) and is_equal_approx(s2, 0.60 * 0.60), "s1=%.3f s2=%.4f" % [s1, s2])
	_kill(b0)
	_kill(b1)
	_kill(b2)
	_set_relics([])


# ---------------------------------------------------------------- 油漆桶：最低倍率的 2 格漆成 ×1
func _test_paint() -> void:
	_set_relics([])
	_goto(4)
	var before: Array = board.slot_muls.duplicate()
	_set_relics(["paint_bucket"])
	_goto(4)
	var after: Array = board.slot_muls
	var diff := 0
	var lo := 0
	for k in before.size():
		if float(before[k]) < float(before[lo]) - 0.001:
			lo = k
		if not is_equal_approx(float(before[k]), float(after[k])):
			diff += 1
	_check("paint_two_slots", diff == 2 and is_equal_approx(float(after[lo]), 1.0) and after.count(0.5) == before.count(0.5) - 2,
		"before=%s after=%s" % [str(before), str(after)])
	# 同一關重開一樣
	_goto(4)
	_check("paint_repro", board.slot_muls == after)
	_set_relics([])


# ---------------------------------------------------------------- 抗議大聲公：落地時每 1 接力 +1（最多 +150）；接力沒有上限
func _test_horn() -> void:
	_set_relics([])
	game.score.combo = 200
	_check("horn_off_nocap", game.score.relay() == 200, "relay=%d" % game.score.relay())
	_check("horn_off_land", is_equal_approx(game.relic_land_bonus(null), 0.0))
	_set_relics(["protest_horn"])
	_check("horn_on_nocap", game.score.relay() == 200, "relay=%d" % game.score.relay())
	game.score.combo = 0
	var a: float = game.relic_land_bonus(null)
	game.score.combo = 10
	var b: float = game.relic_land_bonus(null)
	game.score.combo = 200
	var c: float = game.relic_land_bonus(null)
	_check("horn_per_combo", is_equal_approx(a, 0.0) and is_equal_approx(b, 10.0) and is_equal_approx(c, 150.0), "%.0f %.0f %.0f" % [a, b, c])
	game.relic_slots = RDB.SLOTS_MAX
	_check("horn_no_dup", not game.add_relic("protest_horn") and game.relics.count("protest_horn") == 1)
	_set_relics([])


# ---------------------------------------------------------------- 園長辦公室鑰匙：5 → 6 隻、宵禁 3 → 4 隻
func _test_key() -> void:
	_set_relics([])
	_goto(1)
	var t1: float = game.target
	_check("key_off_l1", game.balls_max == 5)
	_goto(6)
	var t6: float = game.target
	_check("key_off_curfew", game.balls_max == 3)
	_set_relics(["office_key"])
	_goto(1)
	_check("key_l1_6", game.balls_max == 6 and game.loadout.size() >= 6 and game.target == t1,
		"balls=%d loadout=%d" % [game.balls_max, game.loadout.size()])
	_goto(6)
	_check("key_curfew_4", game.balls_max == 4 and game.target == t6, "balls=%d target=%d/%d" % [game.balls_max, game.target, t6])
	var fb := ""
	for m in game.boss_mods:
		if String(m["id"]) == "fewballs":
			fb = String(m["desc"])
	_check("key_curfew_desc", fb.contains("4 隻"), fb)
	# 第 6 隻小豬真的能打：打到第 5 隻還不會結束
	_goto(1)
	game.level_score = 0.0
	game.ball_index = 4
	game.score.begin_shot()
	game._after_shot()
	_check("key_ball6_plays", game.state == "build" and game.ball_index == 5, "state=%s idx=%d" % [game.state, game.ball_index])
	_set_relics([])


# ---------------------------------------------------------------- 道具架：4 格、買架子到 6、滿格、賣出拿 1/3、不重複
func _test_slots() -> void:
	game.start_run("nail")
	_check("slots_start4", game.relic_slots == 4 and game.relics.is_empty())
	_check("slots_add", game.add_relic("feed_bucket") and game.add_relic("sunshade") and game.add_relic("fish_net")
		and game.add_relic("whistle"))
	_check("slots_full4", game.relic_full() and not game.add_relic("incubator") and game.relics.size() == 4)
	_check("slots_no_dup", not game.add_relic("feed_bucket"))
	# 架子只能在補給站買
	game.coin_total = 1000
	_check("shelf_only_shop", not game.buy_shelf() and game.relic_slots == 4)
	game.level = 1
	game._open_shop()
	_check("shelf_5", game.buy_shelf() and game.relic_slots == 5 and game.coin_total == 1000 - 120, "coins=%d" % game.coin_total)
	_check("shelf_6", game.buy_shelf() and game.relic_slots == 6 and game.coin_total == 1000 - 320, "coins=%d" % game.coin_total)
	var c0: int = game.coin_total
	_check("shelf_max", not game.buy_shelf() and game.relic_slots == 6 and game.coin_total == c0 and game.shelf_price() < 0)
	_check("slots_6", game.add_relic("incubator") and game.add_relic("paper_crown") and game.relic_full()
		and not game.add_relic("paint_bucket"))
	# 滿格買不到貨架上的道具
	game.relic_shop = [{"id": "paint_bucket", "price": 85, "sold": false}]
	var c1: int = game.coin_total
	_check("shop_full_block", not game.buy_relic(0) and game.coin_total == c1 and not bool(game.relic_shop[0]["sold"]))
	# 兩段式賣出：點一次只選取，第二次才賣；拿回 1/3
	var id0 := String(game.relics[0])
	game._relic_sell_click(0)
	_check("sell_pick", game.relics.size() == 6 and game.relic_sell_pick == 0)
	game._relic_sell_click(0)
	_check("sell_third", game.relics.size() == 5 and game.coin_total == c1 + RDB.price(id0) / 3 and not game.relics.has(id0),
		"coins=%d" % game.coin_total)
	# 賣掉後能再買
	_check("shop_buy_after_sell", game.buy_relic(0) and game.relics.has("paint_bucket") and game.coin_total == c1 + RDB.price(id0) / 3 - 85)
	# 買不起
	game.relic_shop = [{"id": "protest_horn", "price": 220, "sold": false}]
	game.sell_relic(0)
	game.coin_total = 10
	_check("shop_broke", not game.buy_relic(0) and game.coin_total == 10)
	# 新的一局重置
	game.start_run("nail")
	_check("run_reset", game.relics.is_empty() and game.relic_slots == 4)


# ---------------------------------------------------------------- 補給站道具貨架：可重現、不賣持有的、不賣魔王專屬
func _test_shop_roll() -> void:
	game.start_run("nail")
	game.level = 2
	game._open_shop()
	var a: Array = []
	for it in game.relic_shop:
		a.append(String(it["id"]))
	game._open_shop()
	var b: Array = []
	for it in game.relic_shop:
		b.append(String(it["id"]))
	_check("shop_repro", a == b and a.size() == RDB.SHOP_SLOTS, "%s vs %s" % [str(a), str(b)])
	# 翻垃圾桶一起換，而且同樣的翻法可重現
	game.coin_total = 100
	game._reroll_shop()
	var c: Array = []
	for it in game.relic_shop:
		c.append(String(it["id"]))
	game._open_shop()
	game.coin_total = 100
	game._reroll_shop()
	var d: Array = []
	for it in game.relic_shop:
		d.append(String(it["id"]))
	_check("shop_reroll_repro", c == d, "%s vs %s" % [str(c), str(d)])
	# 夥伴貨架不受影響（跟沒有道具貨架時一樣：同一個 shop_rng 種子）
	game._open_shop()
	var parts1: Array = []
	for it in game.shop_items:
		parts1.append(String(it["id"]))
	game.relics.append(String(a[0]))
	game._open_shop()
	var parts2: Array = []
	var rel2: Array = []
	for it in game.shop_items:
		parts2.append(String(it["id"]))
	for it in game.relic_shop:
		rel2.append(String(it["id"]))
	_check("shop_parts_unchanged", parts1 == parts2)
	_check("shop_no_owned", not rel2.has(String(a[0])), str(rel2))
	game.relics.clear()


# 大量抽貨架：每關 × 很多種子 × 隨機持有（含持有全部一般道具、逼出備援路徑）
func _test_shop_stats() -> void:
	var n := {}
	var slots := 0
	var bad := 0
	var dup := 0
	var owned_hit := 0
	var normal: Array = []
	for id in RDB.ids():
		if not RDB.is_loot(String(id)):
			normal.append(String(id))
	for sd in 2500:
		var rng := RandomNumberGenerator.new()
		rng.seed = RDB.SHOP_SEED_BASE + sd * RDB.SHOP_SEED_STEP
		for k in 8:
			var owned: Array = []
			if k >= 4:   # 後半：隨機持有，最後一輪幾乎買光
				for id in normal:
					if rng.randf() < (0.95 if k == 7 else 0.3):
						owned.append(id)
			var ids := RDB.roll_shop(rng, owned)
			if ids.size() == 2 and ids[0] == ids[1]:
				dup += 1
			for id in ids:
				if RDB.is_loot(String(id)) or not RDB.SHOP_WEIGHT.has(RDB.rar(String(id))):
					bad += 1
				if owned.has(id):
					owned_hit += 1
				if k < 4:
					n[RDB.rar(String(id))] = int(n.get(RDB.rar(String(id)), 0)) + 1
					slots += 1
	_check("shop_never_boss", bad == 0 and dup == 0 and owned_hit == 0, "20000 rolls bad=%d dup=%d owned=%d" % [bad, dup, owned_hit])
	var info: Array = []
	var ok := true
	for r in RDB.SHOP_WEIGHT:
		var pct := 100.0 * float(n.get(r, 0)) / float(slots)
		ok = ok and absf(pct - float(RDB.SHOP_WEIGHT[r])) < 1.5
		info.append("%s=%.2f%%" % [r, pct])
	_check("shop_rarity_rate", ok, "slots=%d %s" % [slots, str(info)])
	_check("shop_all_owned_empty", RDB.roll_shop(RandomNumberGenerator.new(), normal).is_empty())
	# 遊戲裡真的開店＋翻垃圾桶：同樣不會出現；印出各關固定種子抽到的稀有度
	game.start_run("nail")
	var live_bad := 0
	var first := {}
	var rares := 0
	for lv in range(1, 9):
		game.level = lv
		game._open_shop()
		first[lv] = []
		for k in 6:
			for it in game.relic_shop:
				if RDB.is_loot(String(it["id"])):
					live_bad += 1
				first[lv].append(RDB.rar(String(it["id"])).left(1))
				rares += 1 if RDB.rar(String(it["id"])) == "rare" else 0
			game.coin_total = 1000
			game._reroll_shop()
	_check("shop_live_never_boss", live_bad == 0, "rares=%d/96 %s" % [rares, str(first)])
	# 買賣不套利：買進再賣出一定虧；持有任何道具時也一樣
	var arb := true
	for id in normal:
		game.start_run("nail")
		game.level = 2
		game._open_shop()
		game.coin_total = 1000
		game.relic_shop = [{"id": id, "price": RDB.price(id), "sold": false}]
		arb = arb and game.buy_relic(0)
		game.sell_relic(0)
		arb = arb and game.coin_total == 1000 - RDB.price(id) + RDB.price(id) / 3 and game.coin_total < 1000
	_check("no_arbitrage", arb)
	_set_relics(RDB.ids())
	_check("reroll_not_free", game.reroll_cost() > 0, "cost=%d" % game.reroll_cost())
	_set_relics([])
	game.start_run("nail")


# ---------------------------------------------------------------- 魔王三選一：全是魔王專屬、可重現、傳說只在第 6 關起
func _test_loot() -> void:
	var bosses: Array = []
	var legends: Array = []
	var normal: Array = []
	for id in RDB.ids():
		match RDB.rar(String(id)):
			"boss":
				bosses.append(String(id))
			"legend":
				legends.append(String(id))
			_:
				normal.append(String(id))
	_check("loot_pool", bosses.size() == 6 and legends.size() == 4, "boss=%d legend=%d" % [bosses.size(), legends.size()])
	_check("loot_groups_disjoint", RDB.SHOP_WEIGHT.keys().all(func(r) -> bool: return not RDB.LOOT_WEIGHT.has(r)))
	_check("loot_repro", RDB.roll_loot(3, ["whistle"], 3, "nail") == RDB.roll_loot(3, ["whistle"], 3, "nail")
		and RDB.roll_loot(6, ["a", "b"], 3, "nail") == RDB.roll_loot(6, ["b", "a"], 3, "nail"))
	# 隨機持有一般道具；第 6 關前最多已拿過 1 件專屬：每次都要剛好 3 件
	var bad := 0
	var short := 0
	var seen := {3: {}, 6: {}}
	var leg := 0
	var slots6 := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 500
	for k in 3000:
		var owned: Array = []
		for id in normal:
			if rng.randf() < 0.12 and owned.size() < RDB.SLOTS_MAX - 1:
				owned.append(id)
		var sch: String = ["nail", "split", "mult"][k % 3]
		var l3 := RDB.roll_loot(3, owned, 3, sch)
		bad += _loot_bad(l3, owned, 3)
		short += 0 if l3.size() == 3 else 1
		for id in l3:
			seen[3][id] = int(seen[3].get(id, 0)) + 1
		owned.append(l3[k % 3])
		var l6 := RDB.roll_loot(6, owned, 3, sch)
		bad += _loot_bad(l6, owned, 6)
		short += 0 if l6.size() == 3 else 1
		for id in l6:
			seen[6][id] = int(seen[6].get(id, 0)) + 1
			slots6 += 1
			leg += 1 if RDB.rar(String(id)) == "legend" else 0
	_check("loot_all_boss_only", bad == 0 and short == 0, "6000 rolls bad=%d short=%d" % [bad, short])
	_check("loot_all_reachable", seen[3].size() == 6 and seen[6].size() == 10, "L3=%s L6=%s" % [str(seen[3]), str(seen[6])])
	_check("loot_l6_legend_rate", leg >= slots6 / 3, "legend %.1f%% of L6 slots" % (100.0 * float(leg) / float(slots6)))
	# 專屬拿到快光／拿光：少給或不給，也不拿一般道具湊數
	var ok := true
	for have in range(0, 11):
		var owned2: Array = (bosses + legends).slice(0, have)
		var got := RDB.roll_loot(6, owned2, 3, "nail")
		ok = ok and got.size() == mini(3, 10 - have) and _loot_bad(got, owned2, 6, false) == 0
	ok = ok and RDB.roll_loot(3, bosses, 3, "nail").is_empty()
	_check("loot_exhaust", ok)
	# 三派空手時看到的選項（固定種子）
	for sch in ["nail", "split", "mult"]:
		print("  LOOT %s L3=%s L6=%s" % [sch, str(RDB.roll_loot(3, [], 3, sch)), str(RDB.roll_loot(6, [], 3, sch))])


func _loot_bad(got: Array, owned: Array, lv: int, need_legend: bool = true) -> int:
	var bad := 0
	var uniq := {}
	var leg := false
	for id in got:
		uniq[id] = true
		leg = leg or RDB.rar(String(id)) == "legend"
		if not RDB.is_loot(String(id)) or owned.has(id):
			bad += 1
	if uniq.size() != got.size() or (lv < 6 and leg) or (lv >= 6 and need_legend and not leg):
		bad += 1
	return bad


# 第 3、6 關魔王過關 → 三選一；第 9 關 → 直接補給站（之後收工）；放棄、拿取、滿格
func _test_loot_flow() -> void:
	game.start_run("nail")
	_goto(3)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l3_loot", game.state == "loot" and game.loot_items == RDB.roll_loot(3, [], 3, "nail"), str(game.loot_items))
	var pick := String(game.loot_items[0])
	_check("flow_take", game.take_loot(0) and game.state == "shop" and game.relics.has(pick))
	game._leave_shop()
	_goto(6)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l6_loot", game.state == "loot" and not game.loot_items.has(pick))
	game.skip_loot()
	_check("flow_skip", game.state == "shop" and game.relics.size() == 1)
	# 滿格時拿不到，賣一件就能拿
	_goto(6)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	game.relics = ["feed_bucket", "sunshade", "fish_net", "whistle"]
	game.relic_slots = 4
	game._sync_relics()
	var want := String(game.loot_items[0])
	_check("flow_full_block", not game.take_loot(0) and game.state == "loot")
	game._relic_sell_click(3)
	game._relic_sell_click(3)
	_check("flow_full_sell_take", game.relics.size() == 3 and game.take_loot(0) and game.relics.has(want) and game.state == "shop")
	# 第 9 關打完不用三選一
	_goto(9)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l9_no_loot", game.state == "shop")
	# 一般關卡也不會進三選一
	_goto(4)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l4_no_loot", game.state == "shop")
	# 專屬道具全部拿光：打完魔王直接進補給站，不會卡住
	_goto(6)
	game.relics = RDB.ids().filter(func(id) -> bool: return RDB.is_loot(String(id)))
	game._sync_relics()
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_pool_empty", game.state == "shop" and game.loot_items.is_empty())
	# 整場 9 關只有 2 次戰利品
	var loots := 0
	for lv in range(1, 10):
		game.start_run("nail")
		_goto(lv)
		game.level_score = game.target
		game._finish_level()
		game._after_clear()
		loots += 1 if game.state == "loot" else 0
	_check("flow_loot_twice", loots == 2, "loots=%d" % loots)
	game.start_run("nail")


# ---------------------------------------------------------------- 賣出確認：選取跟「再點一次」提示同時失效（補給站與戰利品畫面都一樣）
func _press_at(pos: Vector2) -> void:
	game._on_press(pos)


func _test_sell_confirm() -> void:
	for scr in ["shop", "loot"]:
		game.start_run("nail")
		_goto(3)
		if scr == "loot":
			game._open_loot()
		else:
			game._open_shop()
		_set_relics(["feed_bucket", "whistle", "office_key", "sunshade"])
		var y: float = game._held_y()
		var at := func(i: int) -> Vector2: return game._held_rect(i, y).get_center()
		var c0: int = game.coin_total
		# 逾時：提示與選取一起消失；再點只重新詢問，不會賣
		_press_at(at.call(0))
		var asked: bool = game.relic_sell_pick == 0 and String(game.shop_note).begins_with("再點一次賣出")
		game._process(1.0)
		var still: bool = game.relic_sell_pick == 0 and game.shop_note_t > 0.0
		game._process(1.5)
		var gone: bool = game.relic_sell_pick == -1 and game.shop_note_t <= 0.0 and game.racc_line != game.RACC_RELIC_SELL_ASK
		_press_at(at.call(0))
		_check("sell_timeout_" + scr, asked and still and gone and game.relics.size() == 4 and game.coin_total == c0 and game.relic_sell_pick == 0,
			"asked=%s still=%s gone=%s" % [asked, still, gone])
		# 時間剛好歸零、還沒跑到下一幀也不能賣
		game.shop_note_t = 0.0
		_press_at(at.call(0))
		_check("sell_expired_same_frame_" + scr, game.relics.size() == 4 and game.relic_sell_pick == 0)
		# 換選另一件：重新詢問，不賣
		_press_at(at.call(1))
		_check("sell_switch_" + scr, game.relics.size() == 4 and game.relic_sell_pick == 1 and String(game.shop_note).contains("哨子"))
		# 點別處取消，提示也收掉
		_press_at(Vector2(3, 3))
		_check("sell_elsewhere_" + scr, game.relic_sell_pick == -1 and game.shop_note == "")
		_press_at(at.call(1))
		_check("sell_after_cancel_" + scr, game.relics.size() == 4 and game.relic_sell_pick == 1)
		# 被別的訊息蓋掉也取消
		game._shop_say("別的訊息", "")
		game._process(0.01)
		_check("sell_note_replaced_" + scr, game.relic_sell_pick == -1 and game.shop_note == "別的訊息")
		# 專屬提示保留；時限內確認才賣
		_press_at(at.call(2))
		var warn: bool = String(game.shop_note).contains("買不回來")
		game._process(1.0)
		_press_at(at.call(2))
		_check("sell_confirm_" + scr, warn and game.relics == ["feed_bucket", "whistle", "sunshade"] and game.coin_total == c0 + 330 / 3 and game.relic_sell_pick == -1,
			"coins %d→%d" % [c0, game.coin_total])
		# 換畫面取消
		_press_at(at.call(0))
		if scr == "loot":
			game.skip_loot()
		else:
			game.coin_total = 100
			_press_at(game.SHOP_REROLL.get_center())
			_check("sell_reroll_cancel", game.relic_sell_pick == -1 and not String(game.shop_note).begins_with("再點"))
			_press_at(at.call(0))
			game._leave_shop()
		_check("sell_leave_" + scr, game.relic_sell_pick == -1 and game.relics.size() == 3)
	game.start_run("nail")


# ---------------------------------------------------------------- ACT_MUL：每過一個魔王，之後所有關卡基礎 ×1.2
func _test_targets() -> void:
	_set_relics([])
	var ts: Array = []
	var ok := true
	for lv in range(1, 10):
		_goto(lv)
		var base: float = game.TARGET_BASE * pow(game.TARGET_GROW, float(lv - 1)) * pow(1.2, float((lv - 1) / 3))
		var want: float
		if game.boss:
			want = roundf(base * game.BOSS_TARGET_MUL * (game.CURFEW_TARGET_MUL if game._has_boss_mod("fewballs") else 1.0))
		else:
			want = roundf(base)
		ok = ok and is_equal_approx(game.target, want)
		ts.append("L%d=%d" % [lv, int(game.target)])
	_check("act_targets", ok, "ACT_MUL=%.2f %s" % [game.ACT_MUL, str(ts)])
	_check("act_mul", is_equal_approx(game.act_mul(2), 1.0) and is_equal_approx(game.act_mul(4), 1.2)
		and is_equal_approx(game.act_mul(8), 1.44))


# ================================================================ v4.67 第二批 20 件
func _test_v467() -> void:
	var hs := SC.HIT_SCALE
	# --- 失物招領箱：撞碎鐵樁 +2 代幣
	_goto(1)
	_set_relics(["lost_found"])
	var bl := _ball(Vector2(300, 400))
	var c0: int = game.coin_total
	game.on_peg_hit(bl, Vector2(300, 400), 0, true)
	_check("lost_found_coins", game.coin_total == c0 + 2, "%d→%d" % [c0, game.coin_total])
	_set_relics([])
	c0 = game.coin_total
	game.on_peg_hit(bl, Vector2(300, 400), 0, true)
	_check("lost_found_off", game.coin_total == c0)
	_kill(bl)

	# --- 止滑襪：吸震墊 0.45 → 0.725
	board.reset()
	var pi: int = board.place_hazard("pad", 4, 14, 30)
	var pp: Dictionary = board.parts[pi]
	_set_relics(["nonslip_sock"])
	var bs := _ball(Vector2(300, 400))
	bs.freeze = false
	bs.linear_velocity = Vector2(400, 0)
	bm._hazard_effect(bs, pp, DB.def("pad"))
	_check("sock_damp", is_equal_approx(bs.linear_velocity.x, 400.0 * lerpf(float(DB.def("pad").get("damp_mul", 0.45)), 1.0, 0.5)),
		"v=%.1f" % bs.linear_velocity.x)
	_kill(bs)
	_set_relics([])

	# --- 小籠子：牌組 ≤ 8 張 +2；傷疤徽章：每次沒進站 +1（最多 4）
	_goto(1)
	_set_relics(["small_cage"])
	game.score.flat_pts = game._relic_flat_pts()
	_check("cage_thin", game._deck_size() <= 8 and is_equal_approx(game.score.flat_pts, 2.0), "deck=%d flat=%.0f" % [game._deck_size(), game.score.flat_pts])
	_check("cage_hit", _gain("hedgehog") == roundf((4.0 + 2.0) * hs))
	game.deck.add(["sparrow", "sparrow"])
	_check("cage_fat", is_equal_approx(game._relic_flat_pts(), 0.0), "deck=%d" % game._deck_size())
	_set_relics(["scar_badge"])
	game.miss_total = 0
	game.on_ball_missed(Vector2(300, 600), "出界")
	game.on_ball_missed(Vector2(300, 600), "出界")
	_check("scar_2", is_equal_approx(game._relic_flat_pts(), 2.0), "miss=%d" % game.miss_total)
	game.miss_total = 30
	_check("scar_cap4", is_equal_approx(game._relic_flat_pts(), 4.0))
	game.miss_total = 0
	game.score.flat_pts = 0.0
	_set_relics([])

	# --- 末班車票：最後 1 隻起始倍率 ×1.15；員工名牌：第 1 隻派遣點 +1；多一個飯碗：上限 +1
	_set_relics(["last_ticket"])
	_goto(1)
	_check("ticket_first_plain", is_equal_approx(game.score.ball_mult, 1.0))
	game.ball_index = game.balls_max - 1
	game._begin_ball()
	_check("ticket_last", is_equal_approx(game.score.ball_mult, 1.15), "mult=%.3f" % game.score.ball_mult)
	_set_relics([])
	_goto(1)
	var left0: int = game.place_left
	var cap0: int = game.place_cap()
	_set_relics(["name_tag", "extra_bowl"])
	_goto(1)
	_check("name_tag_start", game.place_left == left0 + 1, "%d→%d" % [left0, game.place_left])
	_check("bowl_cap", game.place_cap() == cap0 + 1)
	_set_relics([])

	# --- 接力棒：接力 12 → 倍率 ×1.3，每投一次
	_goto(1)
	_set_relics(["relay_baton"])
	var bb := _ball(Vector2(300, 400))
	game.relic_shot.clear()
	game.score.ball_mult = 1.0
	game.score.combo = 11
	game._relic_hit_event(bb)
	var m11: float = game.score.ball_mult
	game.score.combo = 12
	game._relic_hit_event(bb)
	var m12: float = game.score.ball_mult
	game._relic_hit_event(bb)
	_check("baton_x13", is_equal_approx(m11, 1.0) and is_equal_approx(m12, 1.3) and is_equal_approx(game.score.ball_mult, 1.3),
		"%.2f %.2f %.2f" % [m11, m12, game.score.ball_mult])
	_kill(bb)
	_set_relics([])

	# --- 草原旗幟：陸地夥伴 ≥ 5 隻，陸地夥伴 +4；鐵樁、園方設施、別區的夥伴不算隻數
	_goto(1)
	board.reset()
	var land: Vector2i = DB.region_rows_of("land")
	_set_relics(["herd_flag"])
	for k in 4:
		board.place("hedgehog", 2 + k * 5, land.x + 2, 0)
	board.place_seed("stone", 2, land.x + 12)
	board.place_hazard("fence", 10, land.x + 12, 0)
	board.place("sparrow", 4, 4, 0)
	var g4 := _gain("hedgehog")
	var n4 := int(board.region_counts().get("land", 0))
	var fifth: int = board.place("hedgehog", 2, land.x + 8, 0)
	var g5 := _gain("hedgehog")
	var gsky := _gain("sparrow")
	var gpeg := _gain("stone", true)
	_check("flag_5", fifth >= 0 and n4 == 4 and g4 == roundf(4.0 * hs) and g5 == roundf((4.0 + 4.0) * hs)
		and gsky == roundf(4.0 * hs) and gpeg == roundf(float(DB.def("stone")["pts"]) * hs),
		"n=%d 4=%.0f 5=%.0f sky=%.0f peg=%.0f" % [n4, g4, g5, gsky, gpeg])
	board.remove_idx(fifth)
	_check("flag_drop_4", _gain("hedgehog") == g4)
	_set_relics([])

	# --- 三區聯票：天空、陸地、海洋都有夥伴時，所有夥伴 +3；缺一區就沒有；鐵樁、設施不算
	var sea_y: int = DB.region_rows_of("sea").x + 2
	var spots := {"sparrow": Vector2i(4, 4), "hedgehog": Vector2i(4, land.x + 2), "urchin": Vector2i(4, sea_y)}
	_set_relics(["tri_ticket"])
	var miss_ok := true
	var miss_info: Array = []
	for skip in spots:
		board.reset()
		for id in spots:
			if id != skip:
				miss_ok = miss_ok and board.place(id, spots[id].x, spots[id].y, 0) >= 0
		# 缺的那一區放鐵樁和園方設施，不能拿來湊
		board.place_seed("stone", 16, spots[skip].y)
		board.place_hazard("pad", 20, spots[skip].y, 0)
		for id in spots:
			miss_ok = miss_ok and _gain(id) == roundf(float(DB.def(id)["pts"]) * hs)
		game.relic_fx.clear()
		game._relic_pulse_flat(DB.def("hedgehog"))
		miss_ok = miss_ok and game.relic_fx.is_empty()
		miss_info.append("no_%s=%s" % [skip, str(board.region_counts())])
	_check("tri_missing_one", miss_ok, str(miss_info))
	board.reset()
	for id in spots:
		board.place(id, spots[id].x, spots[id].y, 0)
	var tri_ok := true
	for id in spots:
		tri_ok = tri_ok and _gain(id) == roundf((float(DB.def(id)["pts"]) + 3.0) * hs)
	game.relic_fx.clear()
	game._relic_pulse_flat(DB.def("sparrow"))
	_check("tri_all", tri_ok and _gain("stone", true) == roundf(float(DB.def("stone")["pts"]) * hs) and game.relic_fx.has("tri_ticket"))
	# 終點站動物算海洋
	board.reset()
	board.place("sparrow", 4, 4, 0)
	board.place("hedgehog", 4, land.x + 2, 0)
	var zone_y: int = G.ROWS - int(DB.def("clam")["h"])
	var ci: int = board.place("clam", 4, zone_y, 0)
	_check("tri_pocket_is_sea", ci >= 0 and _gain("hedgehog") == roundf((4.0 + 3.0) * hs), "clam=%d" % ci)
	# 兩件一起：陸地夥伴吃 +4 +3，天空只吃 +3；只有條件成立的那件會彈
	_set_relics(["herd_flag", "tri_ticket"])
	game.relic_fx.clear()
	game._relic_pulse_flat(DB.def("hedgehog"))
	var only_tri: bool = game.relic_fx.has("tri_ticket") and not game.relic_fx.has("herd_flag")
	for k in 4:
		board.place("hedgehog", 2 + k * 5, land.x + 8, 0)
	_check("tri_plus_flag", only_tri and _gain("hedgehog") == roundf((4.0 + 7.0) * hs) and _gain("sparrow") == roundf((4.0 + 3.0) * hs))
	_set_relics([])
	_check("tri_off", _gain("hedgehog") == roundf(4.0 * hs) and _gain("sparrow") == roundf(4.0 * hs))

	# --- 象腳印章：衝撞甩出速度 ×1.15、接力 +3（大象接住再噴，看 hold；犀牛直接撞出去）
	board.reset()
	_set_relics(["hoof_stamp"])
	var ei: int = board.place("elephant", 10, land.x + 6, 0)
	var be := _ball(board.raw_center_of(board.parts[ei]) + Vector2(-60, 0))
	be.freeze = false
	bm._catch_late(be, ei, DB.def("elephant"))
	var hold: Dictionary = be.get_meta("hold", {})
	var want_v: float = float(DB.def("elephant")["throw"]) * float(bm.IMPULSE_SCALE) * 0.85 * 1.15   # 0.85＝第 0 聲勢級
	_check("hoof_speed", absf((hold.get("vel", Vector2.ZERO) as Vector2).length() - want_v) < 1.0
		and int(hold.get("combo", 0)) == int(DB.def("elephant").get("throw_combo", 0)) + 3, "want=%.0f hold=%s" % [want_v, str(hold)])
	_kill(be)
	board.reset()
	var ri: int = board.place("rhino", 10, land.x + 6, 0)
	var br := _ball(board.raw_center_of(board.parts[ri]) + Vector2(-60, 0))
	br.freeze = false
	game.score.combo = 0
	bm._part_effect(br, board.parts[ri], DB.def("rhino"), ri)
	_check("hoof_rhino", game.score.combo == 3 and absf(br.linear_velocity.length() - float(DB.def("rhino")["kick"]) * float(bm.IMPULSE_SCALE) * 0.85 * 1.15) < 1.0,
		"v=%.0f combo=%d" % [br.linear_velocity.length(), game.score.combo])
	_kill(br)
	_set_relics([])

	# --- 美工刀：封條少 2 張（第 6 關 1→0、第 9 關 2→0）
	_set_relics(["box_cutter"])
	_goto(6)
	var s6: int = game.seal_count
	_goto(9)
	var s9: int = game.seal_count
	_check("cutter_seals", s6 == 0 and s9 == 0 and board.slot_seals.is_empty(), "l6=%d l9=%d" % [s6, s9])
	_set_relics([])

	# --- 鐵剪：電擊柵欄（耐久 3）一下削 2
	_goto(1)
	board.reset()
	_set_relics(["bolt_cutter"])
	var fi: int = board.place_hazard("fence", 4, 14, 0)
	var bf := _ball(Vector2(300, 400))
	bm._hazard_hit(bf, board.parts[fi], DB.def("fence"), fi)
	_check("bolt_chip2", int(board.parts[fi].get("hp", 0)) == int(DB.def("fence")["hp"]) - 2, "hp=%d" % int(board.parts[fi].get("hp", 0)))
	_kill(bf)
	_set_relics([])

	# --- 阿撿的會員卡：翻垃圾桶 20 → 10、送走手續費減半
	game.sell_count = 0
	var fee0: int = game._sell_price()
	_set_relics(["member_card"])
	_check("card_reroll", game.reroll_cost() == 10)
	_check("card_sell_half", game._sell_price() == fee0 / 2, "%d→%d" % [fee0, game._sell_price()])
	_set_relics([])

	# --- 園長的旋轉椅：起始倍率 +0.3、不動倍率上限；金飼料盆：夥伴 ×1.5（鐵樁不吃）
	_set_relics(["swivel_chair", "golden_trough"])
	game._begin_ball()
	_check("chair_cap", is_equal_approx(game.score.mult_cap, SC.BALL_MULT_CAP) and is_equal_approx(game.relic_mod("mult_start"), 0.3)
		and is_equal_approx(game.score.ball_mult, 1.3), "cap=%.2f mult=%.3f" % [game.score.mult_cap, game.score.ball_mult])
	_check("trough_pts", _gain("hedgehog") == roundf(4.0 * 1.5 * hs) and _gain("stone", true) == roundf(float(DB.def("stone")["pts"]) * hs))
	_set_relics([])
	_check("chair_off", is_equal_approx(game.score.mult_cap, SC.BALL_MULT_CAP))

	# --- 全家福：同時 3 隻小豬 → 每隻 +60，每投一次
	_set_relics(["family_photo"])
	game.relic_shot.clear()
	var crowd: Array = []
	for k in 2:
		crowd.append(_ball(Vector2(200 + k * 40, 400)))
	for b in crowd:
		b.set_meta("raw", 0.0)
	game._relic_split_event()
	var r2 := float(crowd[0].get_meta("raw"))
	crowd.append(_ball(Vector2(400, 400)))
	crowd[2].set_meta("raw", 0.0)
	game._relic_split_event()
	game._relic_split_event()
	_check("photo_3", is_equal_approx(r2, 0.0) and is_equal_approx(float(crowd[0].get_meta("raw")), 60.0)
		and is_equal_approx(float(crowd[2].get_meta("raw")), 60.0), "r2=%.0f r=%.0f" % [r2, float(crowd[0].get_meta("raw"))])
	for b in crowd:
		_kill(b)
	_set_relics([])

	# --- 救生圈：每關 2 次，沒進站改算 ×1
	_goto(1)
	_set_relics(["life_ring"])
	game.relic_used.clear()
	var saves: Array = []
	for k in 3:
		game.score.begin_shot()
		var bk := _ball(Vector2(300, 700))
		bk.set_meta("raw", 100.0)
		bm._settle(bk, "出界")
		saves.append(roundf(game.score.hype_pool))
	_check("ring_twice", saves == [170.0, 170.0, 0.0], str(saves))
	_set_relics([])

	# --- 許願池硬幣：最高那格 +1.5
	_set_relics([])
	_goto(4)
	var hi0: float = 0.0
	for m in board.slot_muls:
		hi0 = maxf(hi0, float(m))
	_set_relics(["wishing_coin"])
	_goto(4)
	var hi1: float = 0.0
	for m in board.slot_muls:
		hi1 = maxf(hi1, float(m))
	_check("wish_high", is_equal_approx(hi1, hi0 + 1.5), "%.2f→%.2f" % [hi0, hi1])
	_set_relics([])

	# --- 連署書：每打倒一個魔王 +15%
	_set_relics(["petition"])
	game.level = 1
	var p1: float = game.relic_land_mul()
	game.level = 4
	var p4: float = game.relic_land_mul()
	game.level = 7
	var p7: float = game.relic_land_mul()
	_check("petition", is_equal_approx(p1, 1.0) and is_equal_approx(p4, 1.15) and is_equal_approx(p7, 1.30), "%.2f %.2f %.2f" % [p1, p4, p7])
	_set_relics([])

	# --- 園長的金庫：撿代幣 ×2
	_goto(1)
	_set_relics(["coin_vault"])
	var bc := _ball(Vector2(300, 500))
	game.coins.clear()
	game.coins.append({"p": Vector2(300, 500), "val": 8, "taken": false})
	var cv0: int = game.coin_total
	game._collect_coins()
	_check("vault_x2", game.coin_total == cv0 + 16, "%d→%d" % [cv0, game.coin_total])
	_kill(bc)
	_set_relics([])


# ---------------------------------------------------------------- 倍率上限：離上限遠時照乘，會超過時停在 99（旋轉椅不放寬）
func _test_mult_cap() -> void:
	_set_relics(["swivel_chair", "relay_baton"])
	var b := _ball(Vector2(300, 400))
	var got: Array = []
	for from in [50.0, 98.0]:
		game.relic_shot.clear()
		game.score.combo = 12
		game.score.ball_mult = from
		game._relic_hit_event(b)
		got.append(game.score.ball_mult)
	_check("mult_cap_holds", is_equal_approx(got[0], 65.0) and is_equal_approx(got[1], 99.0), str(got))
	_kill(b)
	_set_relics([])


# ================================================================ 魔王專屬道具
func _test_boss_relics() -> void:
	var hs := SC.HIT_SCALE
	# --- 夜班交接簿：接手上一隻一半接力（最多 15），換關歸零
	_set_relics(["handover_log"])
	_goto(1)
	var c1: int = game.score.combo
	game.score.combo = 9
	game._after_shot()
	var c2: int = game.score.combo
	game.score.combo = 80
	game._after_shot()
	var c3: int = game.score.combo
	_goto(1)
	_check("handover", c1 == 0 and c2 == 4 and c3 == 15 and game.score.combo == 0, "%d %d %d %d" % [c1, c2, c3, game.score.combo])
	_set_relics([])
	game.score.combo = 80
	game._after_shot()
	_check("handover_off", game.score.combo == 0)

	# --- 加班簽到表：第 n 隻起始倍率 1 + 0.15×(n-1)；上限照舊；跟末班車票的先後無關
	_set_relics(["overtime_sheet"])
	_goto(1)
	var ms: Array = []
	for k in 5:
		game.ball_index = k
		game._begin_ball()
		ms.append("%.2f" % game.score.ball_mult)
	_check("overtime", ms == ["1.00", "1.15", "1.30", "1.45", "1.60"], str(ms))
	_set_relics(["overtime_sheet", "last_ticket"])
	game._begin_ball()
	var o1: float = game.score.ball_mult
	_set_relics(["last_ticket", "overtime_sheet"])
	game._begin_ball()
	_check("overtime_order_free", is_equal_approx(o1, game.score.ball_mult) and is_equal_approx(o1, 1.6 * 1.15), "%.3f %.3f" % [o1, game.score.ball_mult])
	_set_relics(["overtime_sheet", "last_ticket", "paper_crown", "swivel_chair"])
	game._begin_ball()
	_check("mult_stack4", is_equal_approx(game.score.ball_mult, (1.0 + 0.2 + 0.3 + 0.15 * 4.0) * 1.15), "%.3f" % game.score.ball_mult)
	_set_relics([])
	_test_mult_cap()

	# --- 園區平面圖：最高格左右兩格同倍率；跟許願池硬幣一起時先擴散再加最高格，先後無關
	_goto(4)
	var m0: Array = board.slot_muls.duplicate()
	var hi: int = game._best_slot()
	_set_relics(["floor_plan"])
	_goto(4)
	var m1: Array = board.slot_muls.duplicate()
	var plan_ok := true
	for k in m0.size():
		var w: float = float(m0[hi]) if absi(k - hi) <= 1 else float(m0[k])
		plan_ok = plan_ok and is_equal_approx(float(m1[k]), w)
	_check("plan_spread", plan_ok and m1 != m0, "%s → %s" % [str(m0), str(m1)])
	_set_relics(["wishing_coin", "floor_plan", "paint_bucket"])
	_goto(4)
	var x1: Array = board.slot_muls.duplicate()
	_set_relics(["paint_bucket", "floor_plan", "wishing_coin"])
	_goto(4)
	var tops := 0
	for v in x1:
		tops += 1 if float(v) > 2.01 else 0
	_check("plan_order_free", x1 == board.slot_muls and tops == 1, str(x1))
	_set_relics([])

	# --- 動土典禮鐵鎚：拆掉園方設施再 +N（在 break_pts 之外）；還沒拆掉、鐵樁都不加；懲罰照舊
	_goto(1)
	board.reset()
	var hv: float = RDB.mod("ground_hammer", "haz_break_pts")
	_set_relics(["ground_hammer"])
	var ham_ok := hv > 0.0 and String(RDB.def("ground_hammer")["desc"]).contains("+%d 聲勢" % int(hv))
	var ham: Array = []
	for hid in ["fence", "pad", "camera"]:
		var hd: Dictionary = DB.def(String(hid))
		var hb := _ball(Vector2(300, 400))
		hb.set_meta("raw", 100.0)
		bm._hazard_damaged(hb, Vector2(300, 400), hd, 1)
		var chip_raw := float(hb.get_meta("raw"))
		bm._hazard_damaged(hb, Vector2(300, 400), hd, 0)
		ham.append("%s %.0f" % [hid, float(hb.get_meta("raw"))])
		ham_ok = ham_ok and is_equal_approx(chip_raw, 100.0) and is_equal_approx(float(hb.get_meta("raw")), 100.0 + float(hd["break_pts"]) + hv)
		_kill(hb)
	_check("hammer_break", ham_ok, str(ham))
	# 真的撞到拆掉：柵欄剩 1 點耐久時撞一下
	var hi2: int = board.place_hazard("fence", 4, 14, 0)
	board.parts[hi2]["hp"] = 1
	var hb2 := _ball(Vector2(300, 400))
	hb2.set_meta("raw", 100.0)
	bm._hazard_hit(hb2, board.parts[hi2], DB.def("fence"), hi2)
	var fd: Dictionary = DB.def("fence")
	_check("hammer_live", is_equal_approx(float(hb2.get_meta("raw")), 100.0 - float(fd["drain_pts"]) + float(fd["break_pts"]) + hv)
		and game.relic_fx.has("ground_hammer"), "raw=%.0f" % float(hb2.get_meta("raw")))
	hb2.set_meta("raw", 0.0)
	game.on_peg_hit(hb2, Vector2(300, 400), 0, true)
	_check("hammer_not_peg", is_equal_approx(float(hb2.get_meta("raw")), 45.0))
	_set_relics([])
	hb2.set_meta("raw", 0.0)
	bm._hazard_damaged(hb2, Vector2(300, 400), fd, 0)
	_check("hammer_off", is_equal_approx(float(hb2.get_meta("raw")), float(fd["break_pts"])))
	_kill(hb2)

	# --- 人事調動令：第 2 隻起補充 +1、上限 +1；第 1 隻開局不變
	_goto(1)
	var s0: int = game.place_left
	var cap0: int = game.place_cap()
	game.place_left = 0
	game.ball_index = 1
	game._begin_ball()
	var g0: int = game.place_left
	_set_relics(["transfer_order"])
	_goto(1)
	var s1: int = game.place_left
	game.place_left = 0
	game.ball_index = 1
	game._begin_ball()
	_check("transfer", s1 == s0 and game.place_left == g0 + 1 and game.place_cap() == cap0 + 1, "%d→%d cap %d→%d" % [g0, game.place_left, cap0, game.place_cap()])
	_set_relics([])

	# --- 全園廣播台：撞夥伴接力再 +1，鐵樁不算
	_set_relics(["broadcast_desk"])
	_gain("hedgehog")
	var ch: int = game.score.combo
	_gain("stone", true)
	var cs: int = game.score.combo
	_check("broadcast", ch == int(DB.def("hedgehog")["combo"]) + 1 and cs == int(DB.def("stone")["combo"]), "%d %d" % [ch, cs])
	_set_relics([])

	# --- 園長的影印機：每投第一次撞到夥伴印 1 隻；鐵樁不觸發；球數、層數上限照舊
	_goto(1)
	_set_relics(["photocopier"])
	game.relic_shot.clear()
	var pb := _ball(Vector2(300, 400))
	var before: int = bm.balls.size()
	game._relic_hit_event(pb, {"id": "stone", "seed": true})
	var on_peg: bool = game.relic_shot.has("photocopier")
	game._relic_hit_event(pb, {"id": "hedgehog"})
	game._relic_hit_event(pb, {"id": "hedgehog"})
	await get_tree().process_frame
	_check("copier_once", not on_peg and bm.balls.size() == before + 1 and int(bm.balls[-1].get_meta("splits")) == 1, "%d→%d" % [before, bm.balls.size()])
	while bm.balls.size() < bm.MAX_BALLS:
		_ball(Vector2(300, 400))
	game.relic_shot.clear()
	game._relic_hit_event(pb, {"id": "hedgehog"})
	await get_tree().process_frame
	_check("copier_ball_cap", bm.balls.size() == bm.MAX_BALLS and not game.relic_shot.has("photocopier"))
	for b in bm.balls.duplicate():
		_kill(b)
	_set_relics([])

	# --- 沒有道具時所有欄位都是原本的值
	_check("defaults_clean", game.score.combo_hit == 0 and is_equal_approx(game.score.pts_mul, 1.0)
		and is_equal_approx(game.score.mult_cap, SC.BALL_MULT_CAP)
		and _gain("hedgehog") == roundf(4.0 * hs))


# 把手牌第 0 張擺上機台再收回手牌（走正式的擺放／退點流程），成功回傳 true
func _place_and_return() -> bool:
	var id := String(game.hand[0]["id"])
	var fp: Vector2i = game.board.foot(id, 0)
	for cy in range(0, 41 - fp.y + 1):
		for cx in range(0, 28 - fp.x + 1):
			if not game.board.can_place(id, cx, cy, fp.x, fp.y, -1, 0):
				continue
			var idx: int = game.board.place(id, cx, cy, 0)
			if idx < 0:
				continue
			game._mark_placed(0, idx)
			return game.return_to_hand(idx)
	return false


# ================================================================ 小籠子：收回手牌的夥伴不能重複算進牌組張數
func _test_cage_return() -> void:
	game.start_run("nail")   # 8 張，剛好在門檻上
	_set_relics(["small_cage"])
	var moved: bool = _place_and_return() and _place_and_return()
	_check("cage_return_size", moved and game._deck_size() == 8, "deck=%d" % game._deck_size())
	_check("cage_return_flat", is_equal_approx(game._relic_flat_pts(), 2.0), "flat=%.0f" % game._relic_flat_pts())
	# 下一隻小豬開始時（正式流程重算 flat_pts）仍然有加成
	game._recycle_hand()
	game.ball_index = 1
	game._begin_ball()
	_check("cage_return_next_ball", is_equal_approx(game.score.flat_pts, 2.0),
		"deck=%d flat=%.0f" % [game._deck_size(), game.score.flat_pts])
	_set_relics([])
