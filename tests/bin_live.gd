extends Node2D

# 診斷用（不改遊戲）：跑真實的一投，印出進槽時的路徑長度、回放佇列與浮字數量變化

const G = preload("res://scripts/v4/geom.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	for i in 6:
		await get_tree().process_frame
	game.start_run("nail")
	game.intro_t = 0.0
	game.message_t = 0.0
	for i in 4:
		await get_tree().process_frame
	game.board.reset()
	game.board.place("lion", 6, 30, 0)
	game.board.place("frog", 7, 32, 0)
	game.board.place("crab", 8, 34, 0)
	game.board.place("turtle", 9, 36, 0)
	game.board.place("monkey", 10, 38, 0)
	game.board.place("whale", 5, 41, 0)
	game.state = "aim"

	var b = game.balls.spawn(Vector2(170.0, 760.0), Vector2(60.0, 200.0))
	var t := 0
	var seen_catch := false
	var last_fl := -1
	var q_len := -1
	while t < 60 * 14:
		await get_tree().process_frame
		t += 1
		var fl: int = game.floaters.size()
		if fl != last_fl:
			print("[f%03d] floaters=%d" % [t, fl])
			last_fl = fl
		if game.tally_on and not seen_catch:
			seen_catch = true
			print("[f%03d] TALLY ON queue=%d" % [t, game.tally_queue.size()])
		if game.tally_queue.size() != q_len:
			q_len = game.tally_queue.size()
			print("[f%03d] queue=%d skip=%s state=%s" % [t, q_len, str(game.tally_skip), game.state])
		if not is_instance_valid(b):
			break
		if bool(b.get_meta("settled")) and t > 3:
			break
	if is_instance_valid(b):
		print("settle: tally_n=%d bin_total=%d" % [(b.get_meta("tally", []) as Array).size(),
			int(b.get_meta("bin_total", -1))])
	else:
		print("ball freed")
	for i in 70:
		await get_tree().process_frame
		if i % 5 == 0:
			var txt := ""
			if game.floaters.size() > 0:
				txt = String(game.floaters[game.floaters.size() - 1]["text"])
			print("[post %02d] floaters=%d last=%s" % [i, game.floaters.size(), txt])
	print("DIAG DONE bin=%d" % game.catch_bin.total())
	get_tree().quit()
