extends Node2D

# =====================================================================
# 隱藏測試關的「測試工具」面板（只在 game.test_mode 開著時存在作用）
#
# game.gd 只留掛勾，面板的狀態、繪圖、按鍵、點擊都在這裡。
# 規則一律呼叫 game／board／ball_mgr 既有的函式，這裡不另外算一套。
#
#   面板貼在畫面底部（自己的 CanvasLayer，不跟鏡頭縮放），收合時只剩左緣一個小鈕。
#   疊加資訊（碰撞框、小豬數據、投放預覽）畫在盤面座標。
#   關掉測試關時 disable() 把所有設定還原；只有存下來的盤面留在記憶體。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const M = preload("res://scripts/v4/momentum.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")
const COMIC = preload("res://scripts/v4/comic.gd")
const STATES = preload("res://scripts/v4/states.gd")
const PIG = preload("res://scripts/v4/pig_art.gd")
const RART = preload("res://scripts/v4/relic_art.gd")

const TAB_BTN := Rect2(3, 640, 42, 92)              # 收合時的小鈕（盤面左邊的機台框上）
const PANEL := Rect2(0, 1128, 720, 302)
const HEAD_Y := 1135.0
const ROW_Y := 1184.0
const ROW_H := 42.0
const GAP := 6.0
const PAD := 8.0
const LOG_BOX := Rect2(48, 1132, 624, 164)          # 收合時，發射中的事件紀錄（算式條上面）
const LOG_KEEP := 400
const LOG_SHOW := 10
const PAGES := [["shot", "投放"], ["feel", "衝勁"], ["board", "盤面"], ["level", "關卡"], ["relic", "道具"], ["info", "資訊"]]
const PAGE_W := 82.0                                # 分頁鈕間距（六頁）
const INFO_BOX := Rect2(48, 1098, 300, 28)          # 小豬數據開著時，飛行中的速率與停頓（事件紀錄上面）
# 衝勁頁：可以鎖的速率，以及可以加減的項目 [覆寫鍵, 名稱, 每按一下, 最小, 最大]
const RATE_LOCKS := [0.85, 1.0, 1.15, 1.25, 1.4]
const TUNE := [["rate_min", "基礎速率", 0.05, 0.5, 2.0], ["rate_max", "最高速率", 0.05, 0.5, 2.0],
	["height0", "0 級彈回", 0.02, 0.30, 0.98], ["height4", "4 級彈回", 0.02, 0.30, 0.98]]
const LEVEL_MULS := [0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0]
const PUSH_MULS := [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
const DIRS := [["still", "靜止", Vector2.ZERO], ["down", "往下", Vector2.DOWN],
	["left", "往左", Vector2.LEFT], ["right", "往右", Vector2.RIGHT]]
const DROP_SPEED := 450.0 * G.BALL_SPEED            # 跟彈射器出口（350～540）同一個量級
const FILINGS := [0, 2, 4]                          # 一根鐵樁碎掉給 2 片
const SLOTS := 3
const KEEP_KEYS := ["hp", "hp_max", "grow_add", "len_mul", "thorn_bonus", "steel", "cap", "shelled"]
# 隱藏面板的畫面：這幾頁有自己的整頁操作
const HIDE_STATES := ["prologue", "select", "codex"]

var game: Node2D = null
var on := false
var open := false
var page := "shot"
# 投放
var ball_type := ""                 # 空字串＝照本關球組
var give: Array = []                # 出發時自帶的狀態
var thorn := false
var filings := 0
var tap_mode := ""                  # 點盤面要做什麼："" 照常、"drop" 投豬、"haz" 放設施
var drop_dir := "still"
var last := {}                      # 上一投（給「再投一次」）
# 時間
var speed := 1.0
var paused := false
var step_req := 0
var running := true                 # 物理目前有沒有在跑（只在切換時改，不蓋掉別人的設定）
var shot_step := 0                  # 這一投（固定種子時）或開啟測試關以來的物理步數，事件紀錄的秒數用
# 盤面
var no_pegs := false
var peg_salt := 0
var haz_id := ""
var haz_rot := 0
var saves := [{}, {}, {}]           # 存檔盤面：關掉測試關也留著
# 關卡
var real_field := true              # 切關時照關卡撒設施與代幣
var jumping := false
# 資訊
var show_body := false
var show_data := false
var show_log := false
var seeded := false
var seed_val := 1
var seed_used := false
var log_lines: Array = []
var base_relay := 0
var base_hype := 0.0
var skip_float := ""
var mouse := Vector2(-99, -99)

var layer: CanvasLayer = null
var ui: Painter = null


class Painter extends Node2D:
	var host: Node2D = null

	func _draw() -> void:
		if host != null:
			host.paint_panel(self)


func setup(g: Node2D) -> void:
	game = g
	name = "TestTools"
	z_index = 60
	# 比盤面與小豬先跑：暫停時由這裡決定這一步物理要不要動
	process_physics_priority = -100
	layer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	ui = Painter.new()
	ui.host = self
	layer.add_child(ui)
	set_on(false)


func set_on(v: bool) -> void:
	on = v
	visible = v
	layer.visible = v
	set_process(v)
	set_physics_process(v)


func enable() -> void:
	disable()
	shot_step = 0
	set_on(true)


# 關掉測試關：除了存下來的盤面，全部回到預設
func disable() -> void:
	if on:
		_set_running(true)
		game.time_base = 1.0
		game._reset_time()
		M.clear_ov()
		if seed_used:
			randomize()   # 正常遊戲不可以接著固定種子往下抽
	open = false
	page = "shot"
	ball_type = ""
	give = []
	thorn = false
	filings = 0
	tap_mode = ""
	drop_dir = "still"
	last = {}
	speed = 1.0
	paused = false
	step_req = 0
	no_pegs = false
	peg_salt = 0
	haz_id = ""
	haz_rot = 0
	real_field = true
	jumping = false
	show_body = false
	show_data = false
	show_log = false
	seeded = false
	seed_val = 1
	seed_used = false
	log_lines.clear()
	skip_float = ""
	set_on(false)


func _exit_tree() -> void:
	if on:
		disable()


# =====================================================================
# 時間：暫停、單步、倍速
#   倍速同時改 time_scale 與每秒物理步數，每一步的長度不變，路線跟 1× 完全一樣。
#   這裡只登記 game.time_base；接力速率、頓幀與微子彈時間由 game 的時間控制器相乘。
# =====================================================================
func _physics_process(_delta: float) -> void:
	if paused and step_req <= 0:
		_set_running(false)
		return
	step_req = maxi(0, step_req - 1)
	_log_rest()
	shot_step += 1


func _set_running(v: bool) -> void:
	if v == running:
		return
	running = v
	PhysicsServer2D.set_active(v)
	game.board.set_physics_process(v)
	game.balls.set_physics_process(v)
	game.balls.set_process(v)


func set_speed(v: float) -> void:
	speed = v
	game.time_base = v
	game._apply_time()


func set_paused(v: bool) -> void:
	paused = v
	step_req = 0
	if not v:
		_set_running(true)


func step_once() -> void:
	if not paused:
		set_paused(true)
	step_req += 1
	# 要在這一步開始前就恢復：物理步進行中才打開的節點，這一步輪不到它
	_set_running(true)


# =====================================================================
# 投放
# =====================================================================
# 每一投出發前（game._spawn_shot）
func before_shot() -> void:
	log_lines.clear()
	if not seeded:
		return
	seed(seed_val)
	seed_used = true
	shot_step = 0
	game.board.step_n = 0   # 擺動的零件從同一個相位開始
	_fresh_space()


# 換一個全新的物理空間，夥伴的碰撞體照索引順序重建（轉盤也回到擺放時的角度）。
# 物理引擎解接觸的先後看空間裡累積的內部編號與樹狀結構，次序不同反彈就差 1e-6，幾次碰撞後路線就走樣；
# 每一投都從同樣的空間開始，結果才會逐位元相同。只在小豬還沒出發時呼叫。
func _fresh_space() -> void:
	var b = game.board
	var ids: Array = b.bodies.keys()
	ids.sort()
	for idx in ids:
		if is_instance_valid(b.bodies[idx]):
			b.bodies[idx].free()
	b.bodies.clear()
	b.rotors.clear()
	for idx in ids:
		b._spawn_body(idx)
	get_viewport().world_2d = World2D.new()


# 小豬生出來之後：掛上選好的狀態、刺與鐵屑
func after_spawn(ball: RigidBody2D) -> void:
	for k in give:
		STATES.add(ball, String(k))
	if thorn:
		var hd: Dictionary = DB.def("hedgehog")
		ball.set_meta("thorns", int(hd.get("thorn_n", 3)))
		ball.set_meta("thorn_bonus", float(hd.get("thorn_bonus", 30.0)))
	ball.set_meta("filings", filings)
	_rebase()
	_log("出發：%s" % game._ball_short(String(ball.get_meta("btype"))))


func _loads() -> Dictionary:
	return {"type": game.cur_ball_type(), "give": give.duplicate(), "thorn": thorn, "filings": filings}


# 彈射器發射（game._launch 呼叫，記下力道）
func note_launch(power: float) -> void:
	last = _loads()
	last["kind"] = "rail"
	last["power"] = power


func drop(pos: Vector2, vel: Vector2) -> bool:
	var r := BDB.radius(game.cur_ball_type())
	var at := Vector2(clampf(pos.x, G.FX0 + r + 1.0, G.FX1 - r - 1.0), clampf(pos.y, G.FY0 + r, G.LAND_Y - r - 2.0))
	if not game.board.spot_free(at, r, -1):
		_say("這裡卡到夥伴或鐵樁，換個空位")
		return false
	if game.state == "flying":
		# 已經在飛：加投一隻，算在同一投
		var t: String = game.cur_ball_type()
		var b = game.balls.spawn(at, vel, BDB.tint(t), 0, {}, t)
		if b == null:
			_say("場上的小豬已經滿了")
			return false
		after_spawn(b)
		return true
	if game.state != "build":
		return false
	last = _loads()
	last["kind"] = "drop"
	last["pos"] = at
	last["vel"] = vel
	game.fire()   # 收手牌、放回抓著的夥伴，跟按發射一樣
	game._spawn_shot(at, vel)
	return true


# 用上一投的力道（或位置）、球種與狀態再來一次；還沒投過就拉到底
func repeat_last() -> bool:
	if game.state != "build":
		_say("等這一投結束，或先按「收回」")
		return false
	if last.is_empty():
		game.fire()
		game._launch(1.0)
		return true
	var keep := _loads()
	var keep_type := ball_type
	var l := last.duplicate(true)
	_apply_loads(l)
	if String(l["kind"]) == "drop":
		drop(l["pos"], l["vel"])
	else:
		game.fire()
		game._launch(float(l["power"]))
	_apply_loads(keep)
	ball_type = keep_type
	return true


func _apply_loads(l: Dictionary) -> void:
	ball_type = String(l["type"])
	give = (l["give"] as Array).duplicate()
	thorn = bool(l["thorn"])
	filings = int(l["filings"])


# 停掉手上的事，場上的小豬全部收走（不計分），回到擺盤
func calm() -> void:
	game._cancel_stale_drag()
	game.pend_move_idx = -1
	game.pull_drag = false
	game.pull = 0.0
	game.balls.clear_all()
	game.balls.end_flight()
	game.score.begin_shot()
	game.state = "build"
	game.state_t = 0.0
	game._reset_time()
	# 鏡頭馬上縮回原尺寸：接著可能直接切到補給站，不能還是放大的
	game.cam_zoom = 1.0
	game.cam_focus = Vector2(G.VIEW_W, G.VIEW_H) * 0.5
	game.cam.zoom = Vector2.ONE
	game.cam.position = game.cam_focus
	game.cam.force_update_scroll()


func new_ball() -> void:
	game._begin_ball()
	game.balls_max = game.TEST_DISPATCH
	game.place_left = game.TEST_DISPATCH


# =====================================================================
# 盤面
# =====================================================================
func _wipe(keep: Callable) -> void:
	calm()
	for i in game.board.parts.size():
		var p: Dictionary = game.board.parts[i]
		if game.board.alive(p) and not bool(keep.call(p)):
			game.board.remove_idx(i)
	new_ball()   # 手牌記著的盤面索引已經失效，重新發一頁


func clear_animals() -> void:
	_wipe(func(p): return bool(p.get("seed", false)))
	_say("動物清空")


func clear_hazards() -> void:
	_wipe(func(p): return not bool(p.get("hazard", false)))
	game.board.slot_seals.clear()
	_say("園方設施清空")


func _clear_pegs() -> void:
	_wipe(func(p): return not bool(p.get("seed", false)) or bool(p.get("hazard", false)))


func sow_pegs() -> void:
	_clear_pegs()
	var n0: int = game.board.parts.size()
	game._seed_base_pegs(peg_salt)
	# 已經擺了實體動物或設施的位置不放鐵樁（正式流程是先釘鐵樁才擺動物）
	for i in range(n0, game.board.parts.size()):
		var peg: Rect2 = game.board.raw_rect_of(game.board.parts[i])
		for j in n0:
			var q: Dictionary = game.board.parts[j]
			if game.board.alive(q) and int(q["layer"]) == DB.L_MID and game.board.raw_rect_of(q).intersects(peg):
				game.board.remove_idx(i)
				break


func set_pegs(v: bool) -> void:
	no_pegs = not v
	if v:
		sow_pegs()
	else:
		_clear_pegs()
	_say("鐵樁：%s" % ("開" if v else "關"))


func _haz_cell(pos: Vector2) -> Vector2i:
	var fp: Vector2i = game.board.foot(haz_id, haz_rot)
	return Vector2i(
		clampi(roundi((pos.x - G.FX0) / G.CELL - float(fp.x) * 0.5), 0, G.COLS - fp.x),
		clampi(roundi((pos.y - G.FY0) / G.CELL - float(fp.y) * 0.5), 0, G.ROWS - fp.y))


# 放一個園方設施；點在同一種設施上就拆掉。封條貼在那一欄的終點站格子
func put_hazard(pos: Vector2) -> bool:
	var b = game.board
	if haz_id == "seal":
		var si: int = b.slot_index(pos.x)
		if b.slot_seals.has(si):
			b.slot_seals.erase(si)
		else:
			b.slot_seals[si] = true
		return true
	var hit: int = game._part_at(pos)
	if game._is_hazard(hit) and String(b.parts[hit]["id"]) == haz_id:
		b.remove_idx(hit)
		return true
	var fp: Vector2i = b.foot(haz_id, haz_rot)
	var c := _haz_cell(pos)
	var chk: Dictionary = b.place_check(haz_id, c.x, c.y, fp.x, fp.y, -1, haz_rot, game.ban_rects)
	if not bool(chk["ok"]):
		_say("放不下：%s" % game._block_text(haz_id, chk))
		return false
	b.place_hazard(haz_id, c.x, c.y, haz_rot)
	return true


func pick_hazard(id: String) -> void:
	var rots: Array = DB.def(id).get("rots", [0])
	if tap_mode == "haz" and haz_id == id:
		# 再點一次換角度，轉完一輪就取消
		var k := rots.find(haz_rot) + 1
		if k >= rots.size():
			tap_mode = ""
			return
		haz_rot = int(rots[k])
	else:
		tap_mode = "haz"
		haz_id = id
		haz_rot = int(rots[0])
	_say("點盤面放%s（%d°），點同一種就拆掉" % [String(DB.def(id)["name"]), haz_rot] if id != "seal"
		else "點盤面任一欄，貼上或撕掉那格封條")


func save_board(i: int) -> void:
	game._cancel_stale_drag()
	var rows: Array = []
	for p in game.board.parts:
		if not game.board.alive(p):
			continue
		var at: Dictionary = p.get("home", p)   # 獅吼換位中：存原本的位置
		var row := {"id": String(p["id"]), "cx": int(at["cx"]), "cy": int(at["cy"]), "rot": int(at["rot"]),
			"seed": bool(p.get("seed", false)), "hazard": bool(p.get("hazard", false)), "keep": {}}
		for k in KEEP_KEYS:
			if p.has(k):
				row["keep"][k] = p[k]
		rows.append(row)
	saves[i] = {"rows": rows, "seals": game.board.slot_seals.duplicate(),
		"coins": game.coins.duplicate(true)}
	_say("盤面存到 %s：%d 個" % ["ABC"[i], rows.size()])


func load_board(i: int) -> bool:
	if (saves[i] as Dictionary).is_empty():
		_say("%s 還沒存過盤面" % "ABC"[i])
		return false
	calm()
	var b = game.board
	b.reset()
	game.balls.digs.clear()
	game.part_coin.clear()
	game.slides.clear()
	for row in saves[i]["rows"]:
		var idx := -1
		if bool(row["hazard"]):
			idx = b.place_hazard(String(row["id"]), int(row["cx"]), int(row["cy"]), int(row["rot"]))
		elif bool(row["seed"]):
			idx = b.place_seed(String(row["id"]), int(row["cx"]), int(row["cy"]))
		else:
			idx = b.place(String(row["id"]), int(row["cx"]), int(row["cy"]), int(row["rot"]))
		b.parts[idx].merge(row["keep"], true)
		b._refit_bar(idx)   # 吃過鐵屑的烏龜要用存檔的長度（沒長大的不受影響）
	b.recalc_boost()
	b.slot_seals = (saves[i]["seals"] as Dictionary).duplicate()
	game.coins = (saves[i]["coins"] as Array).duplicate(true)
	new_ball()
	_say("讀回盤面 %s" % "ABC"[i])
	return true


# =====================================================================
# 關卡、補給站、戰利品、代幣
# =====================================================================
func goto_level(n: int) -> void:
	calm()
	game.board.reset()   # 先清空，測試關擺的動物才不會被當成圖紙收進牌庫
	game.hand.clear()
	game.level = clampi(n, 1, game.LEVELS)
	jumping = true
	game._start_level()
	jumping = false
	game.balls_max = game.TEST_DISPATCH
	game.place_left = game.TEST_DISPATCH
	var tags: Array = []
	for m in game.boss_mods:
		tags.append(String(m["name"]))
	_say("切到第 %d 關%s" % [game.level, "｜" + String("・").join(tags) if game.boss else ""])


# game._start_level 問要不要撒設施與代幣：剛開測試關是乾淨盤面，從面板切關才照關卡撒
func wants_field() -> bool:
	return jumping and real_field


func open_shop() -> void:
	calm()
	game.hand.clear()
	game._open_shop()


func open_loot() -> void:
	calm()
	game.hand.clear()
	game._open_loot()


# 從補給站、戰利品回到同一關、同一個盤面
func back_to_board() -> void:
	game.sell_open = false
	game.sell_count = 0
	game.sell_board_skip.clear()
	game.relic_sell_pick = -1
	game.loot_items.clear()
	calm()
	new_ball()
	_say("回到測試關 第 %d 關" % game.level)


# =====================================================================
# 道具
# =====================================================================
func toggle_relic(id: String) -> void:
	if game.has_relic(id):
		game.relics.erase(id)
		game.relic_fx.erase(id)
		game._sync_relics()
	else:
		# 走正式的取得流程；測試關不受架子格數限制
		var n: int = game.relic_slots
		game.relic_slots = maxi(n, game.relics.size() + 1)
		game.add_relic(id)
		game.relic_slots = n
	_relics_changed()
	_say("%s：%s" % [String(RDB.def(id)["name"]), "開" if game.has_relic(id) else "關"])


func clear_relics() -> void:
	game.relics.clear()
	game.relic_fx.clear()
	game._sync_relics()
	_relics_changed()
	_say("道具全部清除")


# 起始接力、起始倍率這類「每隻小豬開始時」的加成要重新發這一隻才會生效
func _relics_changed() -> void:
	game.relic_sell_pick = -1
	if game.state == "build":
		game._cancel_stale_drag()
		new_ball()


# =====================================================================
# 事件紀錄：聲勢用 HUD 的即時值（balls.live_hype），接力用有效接力，記的是跟上一筆的差
# =====================================================================
func _rebase() -> void:
	base_relay = game.score.relay()
	base_hype = game.balls.live_hype()


func _log(s: String) -> void:
	log_lines.append("%.2f秒 %s" % [float(shot_step) * M.STEP, s])
	while log_lines.size() > LOG_KEEP:
		log_lines.pop_front()


func _diff() -> String:
	var r: int = game.score.relay()
	var h: float = game.balls.live_hype()
	var s := ""
	if absf(h - base_hype) >= 0.5:
		s += "　聲勢 %+d → %d" % [roundi(h - base_hype), roundi(h)]
	if r != base_relay:
		s += "　接力 %+d → %d" % [r - base_relay, r]
	_rebase()
	return s


func on_hit(p: Dictionary, d: Dictionary, gain: float) -> void:
	_log("撞%s%s" % [String(d["name"]), _diff()])
	skip_float = "+%d" % int(gain)   # 緊接著的「+N」飄字就是這次撞擊，不重複記


# 飄字就是玩家看得到的「原因」
func on_float(text: String) -> void:
	if text == skip_float:
		skip_float = ""
		return
	if game.state == "flying":
		_log(text + _diff())
	elif text.ends_with("分"):
		_log("這一投 " + text)


func on_relic(id: String, text: String) -> void:
	if game.state != "flying":
		return
	var s := _diff()
	if s != "":
		_log("道具「%s」%s%s" % [String(RDB.def(id).get("name", id)), text, s])


# 沒有飄字的變化（倍率、場地持續效果）
func _log_rest() -> void:
	if game.state != "flying" or game.balls.alive_count() == 0:
		return
	var s := _diff()
	if s != "":
		_log("其他效果" + s)


# =====================================================================
# 輸入（game 的 _on_press／_update_hover／_btn_at／_unhandled_input 轉進來）
# =====================================================================
func shown() -> bool:
	return on and not String(game.state) in HIDE_STATES


# 盤面座標 → 畫面座標（面板不跟鏡頭縮放）
func _screen(pos: Vector2) -> Vector2:
	return game.get_canvas_transform() * pos if game.is_inside_tree() else pos


# 指標在面板或小鈕上：底下的盤面、手牌都不該有反應
func covers(pos: Vector2) -> bool:
	mouse = pos
	if not shown():
		return false
	var s := _screen(pos)
	return PANEL.has_point(s) if open else TAB_BTN.has_point(s)


func btn_at(pos: Vector2) -> String:
	if not covers(pos):
		return ""
	if not open:
		return "tt:open"
	var s := _screen(pos)
	for it in items():
		if (it["r"] as Rect2).has_point(s):
			return "" if bool(it.get("off", false)) else "tt:" + String(it["id"])
	return ""


# 回傳 true＝這一下已經處理掉，不往盤面傳
func press(pos: Vector2) -> bool:
	if covers(pos):
		var id := btn_at(pos)
		if id != "":
			act(id.substr(3))
		return true
	if tap_mode == "" or not shown() or game.drag_idx >= 0 or game.move_idx >= 0:
		return false
	if not Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.LAND_Y + G.LAND_H - G.FY0).has_point(pos):
		return false
	if not String(game.state) in ["build", "flying"]:
		return String(game.state) in ["aim", "settle"]
	if tap_mode == "drop":
		drop(pos, drop_vel())
	else:
		put_hazard(pos)
	return true


func drop_vel() -> Vector2:
	for e in DIRS:
		if String(e[0]) == drop_dir:
			return (e[2] as Vector2) * DROP_SPEED
	return Vector2.ZERO


# 快捷鍵：避開既有的 Q E R C P 1 2 3 [ ] Tab Esc Enter 空白鍵 F1 F2
func key(code: int) -> bool:
	if not shown():
		return false
	match code:
		KEY_T: act("open")
		KEY_B: act("ball+")
		KEY_D: act("drop")
		KEY_F: act("again")
		KEY_X: act("recall")
		KEY_Z: act("pause")
		KEY_PERIOD: act("step")
		KEY_MINUS: act("slower")
		KEY_EQUAL: act("faster")
		KEY_K: act("wipe")
		KEY_G: act("pegs")
		KEY_S: act("save:0")
		KEY_L: act("load:0")
		KEY_PAGEUP: act("lv+")
		KEY_PAGEDOWN: act("lv-")
		KEY_M: act("shop" if not String(game.state) in ["shop", "loot"] else "back")
		KEY_O: act("body")
		KEY_U: act("data")
		KEY_I: act("log")
		KEY_Y: act("seed")
		KEY_ESCAPE:
			# 有抓著東西時 Esc 照舊是放回去
			if tap_mode == "" or game.drag_idx >= 0 or game.move_idx >= 0 or not String(game.state) in ["build", "flying"]:
				return false
			tap_mode = ""
			_say("取消點盤面")
		_:
			return false
	return true


func act(id: String) -> void:
	var arg := id.get_slice(":", 1) if id.contains(":") else ""
	match id.get_slice(":", 0):
		"open":
			open = not open
			if open:
				game._cancel_stale_drag()   # 面板蓋住手牌區，抓著的先放回去
		"page": page = arg
		"ball": ball_type = "" if ball_type == arg else arg
		"ball+":
			var ids: Array = BDB.TYPES.keys()
			ball_type = String(ids[(ids.find(ball_type) + 1) % ids.size()])
			_say("下一隻：%s" % game._ball_name(ball_type))
		"state":
			if give.has(arg):
				give.erase(arg)
			else:
				give.append(arg)
		"thorn": thorn = not thorn
		"filings": filings = int(FILINGS[(FILINGS.find(filings) + 1) % FILINGS.size()])
		"drop":
			tap_mode = "" if tap_mode == "drop" else "drop"
			_say("點盤面任一處投豬" if tap_mode == "drop" else "取消投豬")
		"dir": drop_dir = arg
		"again": repeat_last()
		"fire": game.fire()
		"recall":
			if String(game.state) in ["aim", "flying", "settle"]:
				calm()
				new_ball()
				_say("小豬收回，這一投不算")
		"rate": _lock("rate_lock", float(arg), "接力速率鎖在 ×%.2f" % float(arg), "接力速率照接力變化")
		"level": _lock("level_lock", float(arg), "每隻小豬都當第 %s 級" % arg, "聲勢級照累積聲勢算")
		"tune": tune(arg, 1 if id.ends_with("+") else -1)
		"mul": step_level_mul(1 if arg == "+" else -1)
		"push": step_push_mul(1 if arg == "+" else -1)
		"feel0":
			M.clear_ov()
			_say("衝勁全部回到正式數值")
		"pause": set_paused(not paused)
		"step": step_once()
		"speed": set_speed(float(arg))
		"slower": set_speed(float(SPEEDS[maxi(0, SPEEDS.find(speed) - 1)]))
		"faster": set_speed(float(SPEEDS[mini(SPEEDS.size() - 1, SPEEDS.find(speed) + 1)]))
		"wipe": _in_field(clear_animals)
		"pegs": _in_field(set_pegs.bind(no_pegs))
		"sow":
			peg_salt += 1
			no_pegs = false
			_in_field(sow_pegs)
		"nohaz": _in_field(clear_hazards)
		"haz": pick_hazard(arg)
		"save": _in_field(save_board.bind(int(arg)))
		"load": _in_field(load_board.bind(int(arg)))
		"lv": goto_level(int(arg))
		"lv+": goto_level(game.level + 1)
		"lv-": goto_level(game.level - 1)
		"field": real_field = not real_field
		"shop": open_shop()
		"loot": open_loot()
		"back": back_to_board()
		"coin":
			game.coin_total = game.coin_total + int(arg) if int(arg) > 0 else 0
		"relic": toggle_relic(arg)
		"norelic": clear_relics()
		"body": show_body = not show_body
		"data": show_data = not show_data
		"log": show_log = not show_log
		"seed":
			seeded = not seeded
			_say("固定種子 %d" % seed_val if seeded else "種子：隨機")
		"seed+": seed_val += 1
		"seed-": seed_val = maxi(1, seed_val - 1)
	game.queue_redraw()


# =====================================================================
# 衝勁：全部寫進 momentum.gd 的覆寫層，關掉測試關就清掉
# =====================================================================
# v < 0＝不鎖
func _lock(k: String, v: float, on_text: String, off_text: String) -> void:
	if v < 0.0:
		M.unset_ov(k)
		_say(off_text)
	else:
		M.set_ov(k, v)
		_say(on_text)


# 加減一格；低的那頭不會超過高的那頭。調回正式數值就算沒有覆寫
func tune(k: String, dir: int) -> void:
	for e in TUNE:
		if String(e[0]) != k:
			continue
		var lo := float(e[3])
		var hi := float(e[4])
		match k:
			"rate_min": hi = M.ov("rate_max")
			"rate_max": lo = M.ov("rate_min")
			"height0": hi = M.ov("height4")
			"height4": lo = M.ov("height0")
		_set_or_clear(k, clampf(snappedf(M.ov(k) + float(e[2]) * float(dir), 0.01), lo, hi))


func step_level_mul(dir: int) -> void:
	var i := 0
	for k in LEVEL_MULS.size():
		if is_equal_approx(float(LEVEL_MULS[k]), M.ov("level_mul")):
			i = k
	_set_or_clear("level_mul", float(LEVEL_MULS[clampi(i + dir, 0, LEVEL_MULS.size() - 1)]))
	var at: Array = []
	for k in range(1, M.LEVELS):
		at.append(str(roundi(float(M.LEVEL_AT[k]) * M.ov("level_mul"))))
	_say("第 1～4 級門檻：聲勢 %s" % String("／").join(at))


func step_push_mul(dir: int) -> void:
	var i := 0
	for k in PUSH_MULS.size():
		if is_equal_approx(float(PUSH_MULS[k]), M.ov("push_mul")):
			i = k
	_set_or_clear("push_mul", float(PUSH_MULS[clampi(i + dir, 0, PUSH_MULS.size() - 1)]))
	_say("最低彈開速度：0 級 %d、4 級 %d" % [roundi(M.push(0.7, 0)), roundi(M.push(0.7, 4))])


func _set_or_clear(k: String, v: float) -> void:
	M.unset_ov(k)
	if not is_equal_approx(v, M.ov(k)):
		M.set_ov(k, v)


# 盤面操作在補給站與戰利品畫面沒有意義（看不到盤面）
func _in_field(f: Callable) -> void:
	if String(game.state) in ["shop", "loot"]:
		_say("先回盤面再操作")
		return
	f.call()


func _say(s: String) -> void:
	game.message = s
	game.message_t = 1.8


# =====================================================================
# 版面：同一份 items() 同時給繪圖與點擊
#   {id, r, t 文字, k 快捷鍵, on 選取中, off 停用, pig／relic 圖示}
# =====================================================================
func _cell(row: int, col: int, cols: int, span: int = 1) -> Rect2:
	var w := (PANEL.size.x - PAD * 2.0 - GAP * float(cols - 1)) / float(cols)
	return Rect2(PAD + float(col) * (w + GAP), ROW_Y + float(row) * (ROW_H + GAP),
		w * float(span) + GAP * float(span - 1), ROW_H)


func items() -> Array:
	var out: Array = []
	for i in PAGES.size():
		out.append({"id": "page:" + String(PAGES[i][0]), "r": Rect2(PAD + float(i) * PAGE_W, HEAD_Y, PAGE_W - GAP, ROW_H),
			"t": String(PAGES[i][1]), "on": page == String(PAGES[i][0])})
	if page == "relic":
		out.append({"id": "norelic", "r": Rect2(498, HEAD_Y, 106, ROW_H), "t": "全部清除", "off": game.relics.is_empty()})
	out.append({"id": "open", "r": Rect2(612, HEAD_Y, 100, ROW_H), "t": "收合", "k": "T"})
	match page:
		"shot": _items_shot(out)
		"feel": _items_feel(out)
		"board": _items_board(out)
		"level": _items_level(out)
		"relic": _items_relic(out)
		"info": _items_info(out)
	return out


func _items_shot(out: Array) -> void:
	var ids: Array = BDB.TYPES.keys()
	for i in ids.size():
		out.append({"id": "ball:" + String(ids[i]), "r": _cell(i / 6, i % 6, 6), "t": game._ball_short(String(ids[i])),
			"on": ball_type == String(ids[i]), "pig": String(ids[i])})
	for i in STATES.KIND.size():
		var k := String(STATES.KIND[i])
		out.append({"id": "state:" + k, "r": _cell(2, i, 7), "t": String(STATES.NAME[k]), "on": give.has(k), "dot": STATES.COLOR[k]})
	out.append({"id": "thorn", "r": _cell(2, 5, 7), "t": "帶刺", "on": thorn})
	out.append({"id": "filings", "r": _cell(2, 6, 7), "t": "鐵屑 %d" % filings, "on": filings > 0})
	out.append({"id": "drop", "r": _cell(3, 0, 8, 2), "t": "點盤面投豬", "k": "D", "on": tap_mode == "drop"})
	for i in DIRS.size():
		out.append({"id": "dir:" + String(DIRS[i][0]), "r": _cell(3, 2 + i, 8), "t": String(DIRS[i][1]), "on": drop_dir == String(DIRS[i][0])})
	var fly := String(game.state) in ["aim", "flying", "settle"]
	out.append({"id": "fire", "r": _cell(3, 6, 8), "t": "發射", "off": game.state != "build"})
	out.append({"id": "recall", "r": _cell(3, 7, 8), "t": "收回", "k": "X", "off": not fly})
	out.append({"id": "again", "r": _cell(4, 0, 8, 2), "t": "再投一次", "k": "F", "off": game.state != "build"})
	out.append({"id": "pause", "r": _cell(4, 2, 8), "t": "暫停", "k": "Z", "on": paused})
	out.append({"id": "step", "r": _cell(4, 3, 8), "t": "單步", "k": "."})
	for i in SPEEDS.size():
		out.append({"id": "speed:%s" % str(SPEEDS[i]), "r": _cell(4, 4 + i, 8), "t": "×%s" % str(SPEEDS[i]).trim_suffix(".0"),
			"k": "-" if i == 0 else ("=" if i == SPEEDS.size() - 1 else ""), "on": is_equal_approx(speed, float(SPEEDS[i]))})


# lab＝只是文字，不能按
func _items_feel(out: Array) -> void:
	if seeded:
		# 固定種子時不觸發停頓與模糊：直接在這裡給一顆關掉的按鈕
		out.append({"id": "seed", "r": Rect2(502, HEAD_Y, 104, ROW_H), "t": "關種子才會停頓", "on": true})
	out.append({"id": "l:rate", "r": _cell(0, 0, 7), "t": "鎖定速率", "lab": true, "off": true})
	out.append({"id": "rate:-1", "r": _cell(0, 1, 7), "t": "照接力", "on": not M.has_ov("rate_lock")})
	for i in RATE_LOCKS.size():
		var v := float(RATE_LOCKS[i])
		out.append({"id": "rate:%.2f" % v, "r": _cell(0, 2 + i, 7), "t": "×%.2f" % v,
			"on": M.has_ov("rate_lock") and is_equal_approx(M.ov("rate_lock"), v)})
	out.append({"id": "l:level", "r": _cell(1, 0, 7), "t": "鎖定級數", "lab": true, "off": true})
	out.append({"id": "level:-1", "r": _cell(1, 1, 7), "t": "照聲勢", "on": not M.has_ov("level_lock")})
	for i in M.LEVELS:
		out.append({"id": "level:%d" % i, "r": _cell(1, 2 + i, 7), "t": "%d 級" % i,
			"on": M.has_ov("level_lock") and int(M.ov("level_lock")) == i})
	for i in TUNE.size():
		var k := String(TUNE[i][0])
		var pct := k.begins_with("height")
		_tuner(out, 2 + i / 2, (i % 2) * 4, "tune:" + k, String(TUNE[i][1]),
			"%d%%" % roundi(M.ov(k) * 100.0) if pct else "×%.2f" % M.ov(k), M.has_ov(k))
	_tuner(out, 4, 0, "mul", "門檻", "×%s" % str(M.ov("level_mul")).trim_suffix(".0"), M.has_ov("level_mul"), 12)
	_tuner(out, 4, 4, "push", "彈開", "×%s" % str(M.ov("push_mul")).trim_suffix(".0"), M.has_ov("push_mul"), 12)
	out.append({"id": "again", "r": _cell(4, 8, 12, 2), "t": "再投一次", "k": "F", "off": game.state != "build"})
	out.append({"id": "feel0", "r": _cell(4, 10, 12, 2), "t": "全部還原", "off": not M.has_ov()})


# 名稱與目前值｜－｜＋，佔 cols 欄裡的 4 欄
func _tuner(out: Array, row: int, col: int, id: String, label: String, val: String, changed: bool, cols: int = 8) -> void:
	out.append({"id": "l:" + id, "r": _cell(row, col, cols, 2), "t": "%s %s" % [label, val], "lab": true, "off": true, "on": changed})
	out.append({"id": id + ":-", "r": _cell(row, col + 2, cols), "t": "－"})
	out.append({"id": id + ":+", "r": _cell(row, col + 3, cols), "t": "＋"})


func _items_board(out: Array) -> void:
	out.append({"id": "wipe", "r": _cell(0, 0, 4), "t": "清空動物", "k": "K"})
	out.append({"id": "pegs", "r": _cell(0, 1, 4), "t": "鐵樁：%s" % ("關" if no_pegs else "開"), "k": "G", "on": not no_pegs})
	out.append({"id": "sow", "r": _cell(0, 2, 4), "t": "重灑鐵樁"})
	out.append({"id": "nohaz", "r": _cell(0, 3, 4), "t": "清空設施"})
	var hs: Array = DB.HAZARD_FIELD_IDS + ["seal"]
	for i in hs.size():
		var id := String(hs[i])
		var sel := tap_mode == "haz" and haz_id == id
		var nm := String(DB.def(id)["name"]).trim_prefix("終點站")
		out.append({"id": "haz:" + id, "r": _cell(1, i, 6), "on": sel,
			"t": nm + (" %d°" % haz_rot if sel and id != "seal" else "")})
	for i in SLOTS:
		var n := "ABC"[i]
		var sv: Dictionary = saves[i]
		out.append({"id": "save:%d" % i, "r": _cell(2, i, 3), "t": "存到 %s" % n, "k": "S" if i == 0 else ""})
		out.append({"id": "load:%d" % i, "r": _cell(3, i, 3), "k": "L" if i == 0 else "", "off": sv.is_empty(),
			"t": "%s 是空的" % n if sv.is_empty() else "讀 %s（%d 個）" % [n, (sv["rows"] as Array).size()]})


func _items_level(out: Array) -> void:
	for i in game.LEVELS:
		var lv: int = i + 1
		out.append({"id": "lv:%d" % lv, "r": _cell(0, i, game.LEVELS), "on": game.level == lv,
			"t": ("王 %d" if lv % game.BOSS_EVERY == 0 else "%d") % lv})
	out.append({"id": "lv-", "r": _cell(1, 0, 4), "t": "上一關", "k": "PgDn", "off": game.level <= 1})
	out.append({"id": "lv+", "r": _cell(1, 1, 4), "t": "下一關", "k": "PgUp", "off": game.level >= game.LEVELS})
	out.append({"id": "lv:%d" % game.level, "r": _cell(1, 2, 4), "t": "重開本關"})
	out.append({"id": "field", "r": _cell(1, 3, 4), "t": "設施代幣：%s" % ("撒" if real_field else "不撒"), "on": real_field})
	var away := String(game.state) in ["shop", "loot"]
	out.append({"id": "shop", "r": _cell(2, 0, 3), "t": "補給站", "k": "M", "on": game.state == "shop"})
	out.append({"id": "loot", "r": _cell(2, 1, 3), "t": "戰利品", "on": game.state == "loot"})
	out.append({"id": "back", "r": _cell(2, 2, 3), "t": "回盤面", "k": "M" if away else "", "off": not away})
	out.append({"id": "coin:100", "r": _cell(3, 0, 3), "t": "代幣 +100"})
	out.append({"id": "coin:1000", "r": _cell(3, 1, 3), "t": "代幣 +1000"})
	out.append({"id": "coin:0", "r": _cell(3, 2, 3), "t": "代幣歸零"})


func _items_relic(out: Array) -> void:
	var ids: Array = RDB.ids()
	for i in ids.size():
		out.append({"id": "relic:" + String(ids[i]), "r": _cell(i / 8, i % 8, 8), "t": String(RDB.def(String(ids[i]))["name"]),
			"on": game.has_relic(String(ids[i])), "relic": String(ids[i])})


func _items_info(out: Array) -> void:
	out.append({"id": "body", "r": _cell(0, 0, 14, 2), "t": "碰撞框", "k": "O", "on": show_body})
	out.append({"id": "data", "r": _cell(0, 2, 14, 2), "t": "小豬數據", "k": "U", "on": show_data})
	out.append({"id": "log", "r": _cell(0, 4, 14, 2), "t": "事件紀錄", "k": "I", "on": show_log})
	out.append({"id": "seed", "r": _cell(0, 6, 14, 4), "t": "固定種子：%s" % (str(seed_val) if seeded else "關"), "k": "Y", "on": seeded})
	out.append({"id": "seed-", "r": _cell(0, 10, 14, 2), "t": "種子 -1", "off": seed_val <= 1})
	out.append({"id": "seed+", "r": _cell(0, 12, 14, 2), "t": "種子 +1"})


# =====================================================================
# 繪圖：面板（畫面座標）
# =====================================================================
func _process(_delta: float) -> void:
	queue_redraw()
	ui.queue_redraw()


func paint_panel(ci: CanvasItem) -> void:
	if not shown():
		return
	var font: Font = game._get_ui_font()
	if show_data and String(game.state) == "flying":
		_paint_momentum(ci, font)
	if not open:
		var hov: bool = game.hover_btn == "tt:open"
		_face(ci, TAB_BTN, COMIC.SKY, hov)
		for i in 2:
			COMIC.ctext(ci, font, TAB_BTN.get_center().x, TAB_BTN.position.y + 28.0 + 21.0 * float(i), "測試"[i], 18, COMIC.INK, 0.0)
		COMIC.ctext(ci, font, TAB_BTN.get_center().x, TAB_BTN.end.y - 12.0, "T", 13, COMIC.INK, 0.0)
		_paint_badges(ci, font, Vector2(TAB_BTN.position.x, TAB_BTN.end.y + 10.0))
		if show_log and String(game.state) in ["flying", "settle"]:
			ci.draw_rect(LOG_BOX, Color(0.09, 0.08, 0.17, 0.86), true)
			ci.draw_rect(LOG_BOX, COMIC.INK, false, 3.0)
			_paint_log(ci, font, Vector2(LOG_BOX.position.x + 10.0, LOG_BOX.position.y + 16.0), LOG_BOX.size.x - 20.0)
		return
	ci.draw_rect(PANEL, COMIC.DEEP, true)
	ci.draw_line(PANEL.position, Vector2(PANEL.end.x, PANEL.position.y), COMIC.INK, 5.0)
	for it in items():
		_paint_btn(ci, font, it)
	match page:
		"board":
			_hint(ci, font, "設施：選一種再點盤面，重複點按鈕換角度。存檔關掉測試關也留著")
		"level":
			_hint(ci, font, "切關會清空盤面（可先存盤面）。補給站與戰利品回來時，關卡與盤面不變")
		"info":
			_paint_info(ci, font)


# 飛行中的速率與本投停頓：貼在畫面上，不跟著鏡頭跑
func _paint_momentum(ci: CanvasItem, font: Font) -> void:
	ci.draw_rect(INFO_BOX, Color(0.09, 0.08, 0.17, 0.86), true)
	ci.draw_rect(INFO_BOX, COMIC.INK, false, 3.0)
	COMIC.text(ci, font, INFO_BOX.position + Vector2(10, 20), momentum_text(), 15, COMIC.CREAM, 0.0)


func momentum_text() -> String:
	return "速率 ×%.2f　停頓 %.2f／%.1f 秒" % [game.time_rate, game.stop_used, M.STOP_SHOT_MAX]


func _hint(ci: CanvasItem, font: Font, s: String) -> void:
	COMIC.ctext(ci, font, PANEL.get_center().x, ROW_Y + 4.0 * (ROW_H + GAP) + 26.0, s, 14, COMIC.SILVER, 0.0)


# 收合時小鈕下面標出正在生效的設定，免得忘了自己開著什麼
func _paint_badges(ci: CanvasItem, font: Font, at: Vector2) -> void:
	var tags: Array = []
	if paused:
		tags.append("暫停")
	if not is_equal_approx(speed, 1.0):
		tags.append("×%s" % str(speed).trim_suffix(".0"))
	if tap_mode == "drop":
		tags.append("投豬")
	elif tap_mode == "haz":
		tags.append("設施")
	if M.has_ov():
		tags.append("衝勁")
	if seeded:
		tags.append("種子")
	for i in tags.size():
		var r := Rect2(at + Vector2(0, 24.0 * float(i)), Vector2(42, 20))
		COMIC.rrect(ci, r, 6.0, COMIC.YEL)
		COMIC.rrect_outline(ci, r, 6.0, COMIC.INK, 2.0)
		COMIC.ctext(ci, font, r.get_center().x, r.position.y + 15.0, String(tags[i]), 12, COMIC.INK, 0.0)


func _face(ci: CanvasItem, r: Rect2, fill: Color, hov: bool) -> void:
	ci.draw_colored_polygon(COMIC.rrect_loop(Rect2(r.position + Vector2(0, 4), r.size), 9.0), Color(0.03, 0.02, 0.06, 0.65))
	var b := Rect2(r.position + Vector2(0, -2.0 if hov else 0.0), r.size)
	COMIC.rrect(ci, b, 9.0, fill)
	COMIC.rrect_outline(ci, b, 9.0, COMIC.INK, 4.0 if hov else 3.0)


# 青色＝選取中（可以再按一下關掉），奶油色＝可按，灰＝現在不能按
func _paint_btn(ci: CanvasItem, font: Font, it: Dictionary) -> void:
	var r: Rect2 = it["r"]
	if bool(it.get("lab", false)):
		# 改過的數值用黃字
		COMIC.ctext(ci, font, r.get_center().x, r.get_center().y + 6.0, String(it["t"]),
			game._fit_fs(font, String(it["t"]), r.size.x - 4.0, 17, 10), COMIC.YEL if bool(it.get("on", false)) else COMIC.CREAM, 0.0)
		return
	var off := bool(it.get("off", false))
	var hov: bool = not off and game.hover_btn == "tt:" + String(it["id"])
	_face(ci, r, Color("#8f86ad") if off else (COMIC.SKY if bool(it.get("on", false)) else COMIC.CREAM), hov)
	var up := -2.0 if hov else 0.0
	var x0 := r.position.x + 4.0
	var t := String(it["t"])
	if it.has("pig"):
		PIG.draw_pig(ci, Vector2(r.position.x + 21.0, r.get_center().y + 1.0 + up), 10.5, String(it["pig"]))
		x0 += 32.0
	elif it.has("relic"):
		RART.badge(ci, Vector2(r.position.x + 18.0, r.get_center().y + up), 26.0, String(it["relic"]))
		x0 += 29.0
	elif it.has("dot"):
		COMIC.disc(ci, Vector2(r.position.x + 15.0, r.get_center().y + up), 5.5, it["dot"], 2.0)
		x0 += 18.0
	var k := String(it.get("k", ""))
	var x1 := r.end.x - 4.0
	if k != "":
		var kw := font.get_string_size(k, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 8.0
		var kr := Rect2(r.end.x - kw - 5.0, r.position.y + 5.0 + up, kw, 15)
		ci.draw_rect(kr, COMIC.INK, true)
		COMIC.ctext(ci, font, kr.get_center().x, kr.position.y + 12.0, k, 11, COMIC.CREAM, 0.0)
		x1 = kr.position.x - 2.0
	var cx := (x0 + x1) * 0.5
	if it.has("relic") and t.length() > 4:
		# 道具名稱長的分兩行
		var n := int(ceil(float(t.length()) * 0.5))
		var fs2: int = mini(game._fit_fs(font, t.substr(0, n), x1 - x0, 13, 9), game._fit_fs(font, t.substr(n), x1 - x0, 13, 9))
		COMIC.ctext(ci, font, cx, r.position.y + 18.0 + up, t.substr(0, n), fs2, COMIC.INK, 0.0)
		COMIC.ctext(ci, font, cx, r.position.y + 33.0 + up, t.substr(n), fs2, COMIC.INK, 0.0)
		return
	var fs: int = game._fit_fs(font, t, x1 - x0, 16, 9)
	COMIC.ctext(ci, font, cx, r.get_center().y + float(fs) * 0.38 + up, t, fs, COMIC.INK, 0.0)


func _paint_info(ci: CanvasItem, font: Font) -> void:
	var s: Dictionary = game.balls.shot_state()
	var y := ROW_Y + ROW_H + GAP + 14.0
	COMIC.text(ci, font, Vector2(PAD + 4.0, y), "接力 %d（×%.2f）　聲勢 %d　倍率 ×%.2f　這投 %d　撞擊 %d　場上 %d 隻" % [int(s["relay"]),
		game.score.relay_mul, roundi(float(s["hype"])), game.score.ball_mult, roundi(float(s["total"])),
		game.score.hits_total, game.balls.alive_count()], 14, COMIC.YEL, 0.0)
	_paint_log(ci, font, Vector2(PAD + 4.0, y + 20.0), PANEL.size.x - PAD * 2.0 - 8.0)


# 最近的事件，最新的在最下面
func _paint_log(ci: CanvasItem, font: Font, at: Vector2, w: float) -> void:
	var from := maxi(0, log_lines.size() - LOG_SHOW)
	if log_lines.is_empty():
		COMIC.text(ci, font, at, "還沒有事件，投一隻小豬看看", 13, COMIC.SILVER, 0.0)
	for i in range(from, log_lines.size()):
		var s := String(log_lines[i])
		COMIC.text(ci, font, at + Vector2(0, 15.6 * float(i - from)), s, game._fit_fs(font, s, w, 13, 9),
			COMIC.CREAM if i == log_lines.size() - 1 else COMIC.SILVER, 0.0)


# =====================================================================
# 繪圖：盤面上的疊加資訊（盤面座標）
# =====================================================================
func _draw() -> void:
	if not on or not String(game.state) in ["build", "aim", "flying", "settle"]:
		return
	var font: Font = game._get_ui_font()
	if show_body:
		_draw_bodies()
	_draw_preview(font)
	if show_data:
		for b in game.balls.balls:
			if is_instance_valid(b):
				_draw_ball_data(font, b)


# 直接讀物理引擎用的碰撞體，畫的就是真正會撞到的形狀
func _draw_bodies() -> void:
	for p in game.board.parts:
		if game.board.alive(p) and int(p["layer"]) != DB.L_MID and int(p["cx"]) >= 0:
			draw_rect(game.board.raw_rect_of(p), COMIC.VIOLET, false, 2.0)
	for body in game.board.get_children() + game.balls.balls:
		if not is_instance_valid(body) or not body is CollisionObject2D or body.is_queued_for_deletion():
			continue
		var col := COMIC.YEL if body is RigidBody2D else COMIC.GRASS
		for cs in body.get_children():
			if not cs is CollisionShape2D or cs.shape == null:
				continue
			var xf: Transform2D = body.transform * cs.transform
			var pts := _shape_pts(cs.shape)
			for i in pts.size():
				pts[i] = xf * pts[i]
			if pts.size() > 2:
				pts.append(pts[0])
				draw_polyline(pts, col, 2.5)


func _shape_pts(sh: Shape2D) -> PackedVector2Array:
	var out := PackedVector2Array()
	if sh is ConvexPolygonShape2D:
		out = sh.points.duplicate()
	elif sh is CircleShape2D:
		for k in 28:
			out.append(Vector2.from_angle(TAU * float(k) / 28.0) * sh.radius)
	elif sh is CapsuleShape2D:
		var h: float = sh.height * 0.5 - sh.radius
		for k in 26:
			var a := PI * float(k % 13) / 12.0 + (0.0 if k < 13 else PI)
			out.append(Vector2.from_angle(a) * sh.radius + Vector2(0, h if k < 13 else -h))
	elif sh is RectangleShape2D:
		var e: Vector2 = sh.size * 0.5
		out = PackedVector2Array([-e, Vector2(e.x, -e.y), e, Vector2(-e.x, e.y)])
	return out


# 升級看的是「累積撞擊聲勢」，不是上一行含倍率的聲勢
func level_text(b: RigidBody2D) -> String:
	var lv: int = game.balls.ball_level(b)
	var s := "第 %d 級　累積 %d" % [lv, roundi(float(b.get_meta("raw", 0.0)))]
	if M.has_ov("level_lock"):
		return s + "（鎖定）"
	if lv < M.LEVELS - 1:
		s += "／%d" % roundi(float(M.LEVEL_AT[lv + 1]) * M.ov("level_mul"))
	return s


func _draw_ball_data(font: Font, b: RigidBody2D) -> void:
	var lines: Array = ["速度 %d　重力 %.2f" % [roundi(b.linear_velocity.length()), b.gravity_scale],
		"聲勢 %d　接力 %d" % [roundi(game.balls.ball_value(b)), game.score.relay()],
		level_text(b)]
	var st: Array = []
	for k in STATES.list_of(b):
		st.append("%s %.1f秒" % [String(STATES.NAME[k]), float(b.get_meta("st")[k])])
	if not st.is_empty():
		lines.append(String("　").join(st))
	var ex: Array = []
	if int(b.get_meta("thorns", 0)) > 0:
		ex.append("刺 %d" % int(b.get_meta("thorns")))
	if int(b.get_meta("filings", 0)) > 0:
		ex.append("鐵屑 %d" % int(b.get_meta("filings")))
	if not ex.is_empty():
		lines.append(String("　").join(ex))
	var w := 0.0
	for s in lines:
		w = maxf(w, font.get_string_size(String(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	var r := Rect2(b.position + Vector2(34, -20), Vector2(w + 12.0, 15.0 * float(lines.size()) + 7.0))
	# 靠右或靠底時換邊，字才不會跑出盤面
	if r.end.x > G.FX1:
		r.position.x = b.position.x - 34.0 - r.size.x
	r.position.y = clampf(r.position.y, G.HEAD_CEIL, G.LAND_Y - r.size.y)
	draw_rect(r, Color(0.09, 0.08, 0.17, 0.86), true)
	draw_rect(r, COMIC.INK, false, 2.0)
	for i in lines.size():
		COMIC.text(self, font, r.position + Vector2(6, 15.0 + 15.0 * float(i)), String(lines[i]), 12, COMIC.CREAM, 0.0)


# 點盤面會發生什麼：投豬的落點與方向、設施佔的格子
func _draw_preview(font: Font) -> void:
	if tap_mode == "" or not String(game.state) in ["build", "flying"] or covers(mouse) \
			or not Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.LAND_Y + G.LAND_H - G.FY0).has_point(mouse):
		return
	if tap_mode == "drop":
		var br := BDB.radius(game.cur_ball_type())
		draw_arc(mouse, br, 0.0, TAU, 30, COMIC.INK, 6.0)
		draw_arc(mouse, br, 0.0, TAU, 30, COMIC.SKY, 3.0)
		var v := drop_vel().normalized()
		if v != Vector2.ZERO:
			draw_line(mouse, mouse + v * 48.0, COMIC.INK, 7.0)
			draw_line(mouse, mouse + v * 48.0, COMIC.SKY, 3.5)
		return
	if haz_id == "seal":
		var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
		draw_rect(Rect2(G.FX0 + w * float(game.board.slot_index(mouse.x)), G.LAND_Y, w, G.LAND_H), COMIC.SKY, false, 4.0)
		return
	var fp: Vector2i = game.board.foot(haz_id, haz_rot)
	var c := _haz_cell(mouse)
	var ok: bool = game.board.place_check(haz_id, c.x, c.y, fp.x, fp.y, -1, haz_rot, game.ban_rects)["ok"]
	var r := G.cell_rect(c.x, c.y, fp.x, fp.y)
	draw_rect(r, COMIC.INK, false, 6.0)
	draw_rect(r, COMIC.SKY if ok else COMIC.RED, false, 3.0)
	COMIC.ctext(self, font, r.get_center().x, r.position.y - 6.0, "%s %d°" % [String(DB.def(haz_id)["name"]), haz_rot], 13, COMIC.CREAM, 2.0)
