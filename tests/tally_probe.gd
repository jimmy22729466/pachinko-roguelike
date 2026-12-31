extends Node2D

# 找一組「真實一投」：撞到 5+ 隻動物、落進鯨魚（×2.5）、又不會一擊破關

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	for i in 6:
		await get_tree().process_frame
	game.intro_t = 0.0

	var whales := [[0, 37], [2, 37], [4, 37], [6, 37], [8, 37], [10, 37], [12, 37], [14, 37], [16, 37], [18, 37], [20, 37], [22, 37], [24, 37]]
	var variants := [
		{"name": "X1", "power": 0.90, "whales": whales, "parts": [
			[1, 11, "turtle"], [3, 15, "crab"], [5, 19, "frog"], [2, 23, "crab"]]},
		{"name": "X2", "power": 0.90, "whales": whales, "parts": [
			[1, 11, "turtle"], [3, 15, "crab"], [5, 19, "frog"], [2, 23, "turtle"], [4, 27, "crab"]]},
		{"name": "X3", "power": 0.95, "whales": whales, "parts": [
			[1, 11, "turtle"], [3, 15, "crab"], [5, 19, "frog"], [2, 23, "turtle"], [4, 27, "crab"]]},
		{"name": "X4", "power": 0.82, "whales": whales, "parts": [
			[1, 11, "turtle"], [3, 15, "crab"], [5, 19, "frog"], [2, 23, "crab"]]},
	]

	for v in variants:
		await _try(v)
	get_tree().quit()


func _try(v: Dictionary) -> void:
	game.start_run("nail")
	game.intro_t = 0.0
	game.level = 1
	game._start_level()
	game.intro_t = 0.0
	for i in 4:
		await get_tree().process_frame
	game.board.reset()
	var put := 0
	for p in v["parts"]:
		if game.board.place(String(p[2]), int(p[0]), int(p[1]), 0):
			put += 1
	var wput := 0
	for w in v["whales"]:
		if game.board.place("eel", int(w[0]), int(w[1]), 0):
			wput += 1
	game.state = "aim"
	game._launch(float(v["power"]))
	var t := 0
	while t < 60 * 20:
		await get_tree().process_frame
		t += 1
		if game.state == "tally":
			print("V %s lv=%d target=%d parts=%d holes=%d LAND t=%d steps=%d shot=%.0f lscore=%d" % [
				v["name"], game.level, int(game.target), put, wput, t, game.tally_shot["steps"].size(),
				float(game.tally_shot["shot"]), int(game.level_score)])
			break
		if game.state == "levelclear" or game.state == "gameover":
			print("V %s END t=%d state=%s" % [v["name"], t, game.state])
			break
	for i in 900:
		await get_tree().process_frame
		if game.state != "tally":
			break
	print("V %s after-tally state=%s lscore=%d" % [v["name"], game.state, int(game.level_score)])
