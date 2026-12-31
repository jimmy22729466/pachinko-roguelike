extends "res://tests/sim5.gd"

# 衝勁（接力管速度、聲勢管彈力）前後對照用的量測：照 sim5 的貪婪 AI 打，每投輸出一行 CSV。
# 關卡盤面、牌序與第一投都是固定的，不加變化的話每個種子幾乎打一樣的盤：這裡讓力道（0.5～1.0）與牌序跟著 seed 變。
# 欄位：派系,種子,關卡,碰撞數,飛行遊戲秒,卡球救援次數,0 分沒收數,有效接力,聲勢,這投分數,最高單隻累積聲勢,第 4 級時間占比
# godot --headless --fixed-fps 120 --path . "res://tests/momentum_sim.tscn" -- school=0 levels=3 nofail=1 seed=1

var run_seed := 1
var clock := 0
var deck_level := 0
var vary := RandomNumberGenerator.new()
var rate_lock := 0.0
var was := ""
var secs := 0.0
var nudges := 0
var stuck := 0
var best_raw := 0.0
var ball_secs := 0.0
var top_secs := 0.0
var last_rescue := {}   # 小豬 → [nudge, esc, 穿透剩餘, 高度]
var relay := 0
var hype := 0.0


func _ready() -> void:
	process_physics_priority = 200
	vary.seed = 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="):
			run_seed = int(a.substr(5))
		elif a.begins_with("rate="):
			rate_lock = float(a.substr(5))   # 鎖定接力速率：同一個種子用不同速率跑，結果應該完全一樣
	await super()


func _physics_process(delta: float) -> void:
	if game == null or game.balls == null or game.score == null:
		return
	clock += 1
	# 只加快量測：不畫畫面、結算演出直接快轉（都不影響球路與計分）
	game.visible = false
	game.overlay.visible = false
	if game.state == "tally":
		game.tally_skip = true
	if game.level != deck_level and game.deck != null:
		deck_level = game.level
		game.deck.reseed(run_seed * 1009 + deck_level)
	if game.state == "aim" and game.pull_auto:
		game._launch(vary.randf_range(0.5, 1.0))
	if rate_lock > 0.0:
		load("res://scripts/v4/momentum.gd").set_ov("rate_lock", rate_lock)
	if clock == 1:
		vary.seed = run_seed * 31
		seed(run_seed * 7919)
	# 改版前撞擊冷卻看系統時鐘，無畫面加速跑時會失真：借測試關的物理步時鐘還原成正常遊戲的行為
	if "test_step" in game.balls:
		game.balls.test_step = clock
		game.board.test_ms = float(clock) * 1000.0 / 120.0
	if game.state == "flying":
		if was != "flying":
			secs = 0.0
			nudges = 0
			stuck = 0
			best_raw = 0.0
			ball_secs = 0.0
			top_secs = 0.0
			last_rescue.clear()
		if game.balls.alive_count() > 0:   # 落地後到換狀態前的那一幀不算
			secs += delta
		var live := {}
		for b in game.balls.balls:
			if is_instance_valid(b):
				_watch(b, delta)
				live[b.get_instance_id()] = true
		for id in last_rescue.keys():
			if not live.has(id):
				# 救援推滿了、不在盤面底部就離場＝判停沒收
				if int(last_rescue[id][0]) >= game.balls.MAX_NUDGE and float(last_rescue[id][3]) < G.LAND_Y - 80.0:
					stuck += 1
				last_rescue.erase(id)
		relay = game.score.relay()
		hype = game.score.hype_pool
	elif was == "flying":
		relay = game.score.relay()
		hype = game.score.hype_pool
		print("SHOT,%d,%d,%d,%d,%.2f,%d,%d,%d,%.0f,%.0f,%.0f,%.3f" % [school, run_seed, game.level,
			game.score.hits_total, secs, nudges, stuck, relay, hype, game.score.shot_score(hype), best_raw,
			top_secs / maxf(0.001, ball_secs)])
	was = game.state


func _watch(b, delta: float) -> void:
	var raw := float(b.get_meta("raw"))
	best_raw = maxf(best_raw, raw)
	ball_secs += delta
	if game.balls.ball_level(b) >= 4:
		top_secs += delta
	var now := [int(b.get_meta("nudge", 0)), int(b.get_meta("esc", 0)), float(game.balls.pass_t), b.position.y]
	var old: Array = last_rescue.get(b.get_instance_id(), [0, 0, 0.0, 0.0])
	if now[0] > old[0] or now[1] > old[1] or (now[1] == 0 and old[1] == 2 and now[2] > old[2]):
		nudges += 1
	last_rescue[b.get_instance_id()] = now
