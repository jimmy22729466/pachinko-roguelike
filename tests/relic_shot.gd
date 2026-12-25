extends Node2D

# v4.65 抗爭道具截圖：HUD 道具架（一般關／魔王關／發射中）、說明視窗、補給站（道具貨架＋道具架＋架子＋賣出）、魔王三選一
#   godot --path <proj> res://tests/relic_shot.tscn

const RDB = preload("res://scripts/v4/relic_db.gd")
var OUT := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	await _frames(4)
	# 1. 一般關卡：6 件道具＋1 件正在彈＋說明視窗
	_give(["feed_bucket", "whistle", "paper_crown", "protest_horn", "incubator", "office_key"])
	game.level = 4
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.auto_build()
	game.relic_pulse("feed_bucket", "約 +5")
	game.relic_fx["feed_bucket"]["t"] = 0.15
	game.relic_fx["feed_bucket"]["at"] = -9.0
	game.relic_pulse("whistle", "接力 3")
	game.relic_fx["whistle"]["t"] = 0.35
	game.hover_relic = "hud:3"
	game.overlay.queue_redraw()
	await _frames(1)
	game.relic_fx["feed_bucket"]["t"] = 0.15
	game.relic_fx["whistle"]["t"] = 0.35
	await _save("v4_65_hud")
	# 2. 開場卡：第 4 關（園方加強戒備）
	game.hover_relic = ""
	game.level = 4
	game._start_level()
	await _frames(30)
	await _save("v4_65_intro_l4")
	# 3. 魔王關：道具架改到盤面下方；說明視窗往上開
	game.level = 6
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.hover_relic = "hud:5"
	await _frames(4)
	await _save("v4_65_hud_boss")
	# 4. 補給站：5 格架子、4 件道具、選起來準備賣一件、滑過道具貨架
	game.hover_relic = ""
	game.start_run("nail")
	_give(["feed_bucket", "sunshade", "piggy_bank", "rubber_gloves"])
	game.relic_slots = 5
	game.level = 2
	game.coin_total = 260
	game._open_shop()
	game._relic_sell_click(1)
	await _frames(4)
	await _save("v4_65_shop")
	game.relic_sell_pick = -1
	game.shop_note_t = 0.0
	game._update_hover(game._relic_shop_rect(0).get_center())
	await _frames(3)
	await _save("v4_65_shop_tip")
	game._update_hover(game._held_rect(2, game.SHOP_HELD_Y).get_center())
	await _frames(3)
	await _save("v4_65_shop_held_tip")
	# 5. 魔王三選一：第 3 關（扣扣）、第 6 關（哨子，滿格）
	game._update_hover(Vector2(5, 5))
	game.start_run("nail")
	_give(["whistle", "fish_net"])
	game.level = 3
	game._start_level()
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	await _frames(3)
	game._update_hover(game._loot_rect(1).get_center())
	await _frames(3)
	await _save("v4_65_loot_l3")
	game.skip_loot()
	game._leave_shop()
	game.level = 6
	game._start_level()
	_give(["whistle", "fish_net", "feed_bucket", "rubber_gloves"])
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	game._update_hover(Vector2(5, 5))
	await _frames(3)
	await _save("v4_65_loot_l6_full")
	# 6. 發射中：鏡頭放大，道具架貼在分數牌下面
	game.skip_loot()
	game._leave_shop()
	_give(["feed_bucket", "whistle", "paper_crown", "protest_horn"])
	game.intro_t = 0.0
	game.auto_build()
	game.fire()
	for k in 120:
		await get_tree().physics_frame
		if game.state == "flying" and game.cam_zoom > 1.25:
			break
	game.relic_pulse("feed_bucket", "約 +5")
	await _frames(2)
	await _save("v4_65_flight")
	get_tree().quit()


func _give(ids: Array) -> void:
	game.relics.clear()
	for id in ids:
		game.relics.append(String(id))
	game.relic_slots = maxi(game.relic_slots, ids.size())
	game._sync_relics()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved " + name)
