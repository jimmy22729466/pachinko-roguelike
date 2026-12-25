extends Node2D

# 測試工具面板的截圖（要有顯示器，不能加 --headless）：
#   godot --path . res://tests/test_tools_shot.tscn
# 另外拍補給站小豬卡與名冊小豬頁：每個球種的名稱都要完整放得下

const BDB = preload("res://scripts/v4/ball_db.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")

var vp: SubViewport
var game: Node2D
var t: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(3)
	game.start_run("nail")
	game._toggle_test()
	t = game.tools
	game.intro_t = 0.0
	game.message_t = 0.0
	for row in [["elephant", 6, 20, 0], ["parrot", 4, 4, 0], ["rhino", 16, 24, 30], ["clam", 6, 37, 0], ["snake", 18, 6, 0]]:
		game.board.place(row[0], row[1], row[2], row[3])
	await _frames(60)
	await _save("test_tools_closed")
	t.open = true
	t.give = ["wet", "volt"]
	t.thorn = true
	t.ball_type = "mult"
	t.act("drop")
	t.act("dir:down")
	t.mouse = Vector2(320, 380)
	await _save("test_tools_shot")
	t.page = "board"
	t.act("haz:fan")
	t.act("save:0")
	t.mouse = Vector2(300, 640)
	await _save("test_tools_board")
	t.tap_mode = ""
	t.act("lv:9")
	t.page = "level"
	game.intro_t = 0.0
	await _save("test_tools_level")
	t.page = "relic"
	for i in [0, 3, 7, 12, 20, 33]:
		t.toggle_relic(String(RDB.ids()[i]))
	await _save("test_tools_relic")
	# 疊加資訊：碰撞框、小豬數據、事件紀錄（面板開著與收合）
	t.act("norelic")
	t.act("load:0")
	t.page = "info"
	t.show_body = true
	t.show_data = true
	t.show_log = true
	t.seeded = true
	t.drop(Vector2(250, 420), Vector2.ZERO)
	for i in 1500:
		await get_tree().physics_frame
		if t.log_lines.size() >= 8:
			break
	t.set_paused(true)
	await _frames(20)
	await _save("test_tools_info")
	t.open = false
	await _save("test_tools_overlay")
	t.set_paused(false)
	t.act("recall")
	for i in RDB.ids().size():
		t.toggle_relic(String(RDB.ids()[i]))
	await _save("test_tools_relics_hud")
	t.act("coin:1000")
	t.act("shop")
	t.open = true
	t.page = "level"
	await _save("test_tools_shop")
	# 關掉測試關，拍兩個名稱修正
	game._toggle_test()
	game.level = 3
	game.coin_total = 500
	game._open_shop()
	game.message_t = 0.0
	var kinds: Array = BDB.SPECIALS
	for i in game.shop_items.size():
		game.shop_items[i] = {"kind": "ball", "id": kinds[(i + 6) % kinds.size()], "price": 160, "sold": false}
	await _save("shop_ball_names")
	game._codex_open()
	game.codex_tab = 1
	await _save("codex_ball_names")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/%s.png" % name)
	print("saved " + name)
