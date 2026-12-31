extends Node2D

# =====================================================================
# BallManager：彈珠生命週期、碰撞事件、上層場效果、停止判定、落地結算
#
# 一顆「發射的球」可以分裂成多顆分身，但全部算在同一顆球的分數裡，
# 所以傷害/分數累積在 ball 的 meta（hits / raw / used）上，
# 倍率與連擊則放在 ScoreManager（同一投共用）。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const SC = preload("res://scripts/v4/score_mgr.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const STATES = preload("res://scripts/v4/states.gd")   # v5.0 小豬狀態（黏液／濕透／魚腥／帶電／超重）
const LR = preload("res://scripts/v4/launch_rail.gd")  # v6.2 貼軌發射軌道
const M = preload("res://scripts/v4/momentum.gd")      # 衝勁數值表（聲勢級 → 彈力）

const MAX_BALLS := 6
const MAX_R := 17.0
# v4.58：不再用 10 秒壽命判定出界；改成偵測「真的被困住」才救援／判停（見 _stuck_check）。
# HARD_LIFE 只是防無限迴圈的保險（正常不會碰到）
const HARD_LIFE := 45.0
const STUCK_WINDOW := 3.0     # 看最近幾秒的軌跡
const STUCK_SPAN := 90.0      # 這段時間內活動範圍長寬都小於它 → 困在原地
const LOOP_HITS := 6          # 這段時間內撞了這麼多次……
const LOOP_PARTS := 2         # ……卻只撞這幾隻動物……
const LOOP_SPAN_X := 140.0    # ……而且左右幾乎沒移動 → 原地彈跳迴圈（例如象鼻朝上一直彈）
const TRACK_STEP := 0.1       # 軌跡取樣間隔（秒）
const STUCK_GRACE := 0.5      # v4.59：被園方設施減速／吹起後這幾秒內不做困住判定（被黏住但還在前進不算困住）
# 園方設施（v4.59）：倍率類減益最低到 ×0.5
const HAZ_MULT_FLOOR := 0.5
const HITS_CAP := 70
const IDLE_LIMIT := 0.6
const IDLE_SPEED := 14.0
const MAX_NUDGE := 2
const HIT_COOLDOWN_MS := 150   # v6.6：同一個零件計分冷卻 0.15 遊戲秒（零件可貼邊擺出窄縫，微彈不會無限刷分）
# v6.6 卡球脫困：看「位移」不看速度，抓得到原地高頻震動
const ANCHOR_STUCK := 0.7      # 位移停滯這麼久就脫困彈射
const ANCHOR_R := 0.8          # 位移小於 ballRadius × 它就算沒動
const ESCAPE_SPEED := 0.9      # 脫困往上的速度（× G.BALL_SPEED）
const ESCAPE_LAT := 0.4        # 脫困的橫向偏移比例
const ESCAPE_MAX := 3          # 逃脫這麼多次還被塞住 → 開穿透保護
const PASS_MS := 250           # 穿透保護時間（毫秒）
# 落地聲勢：(碰撞總和 + LAND_BASE×(1+LAND_PER_HIT×碰撞次數) + 洞口點數) × 倍率…… × SPLIT_DECAY^分裂層數
const LAND_BASE := 70.0
const LAND_PER_HIT := 0.06
# 結算原因：只有落進底部終點站格子（SETTLE_LANDED）才計分（v4.50）
const SETTLE_LANDED := "洞口"
const SETTLE_SEALED := "封條"   # v4.59：落在封住的終點站格子，跟出界一樣 0 分
const SETTLE_STUCK := "停止"    # 推滿 MAX_NUDGE 次還卡住：0 分沒收
# 卡球提示（v4.68）：每次救援後在小豬外畫 STUCK_CUE 秒的格子環（剩幾格＝還能救幾次）；最後一次救援後一直顯示到結算
const STUCK_CUE := 2.2
const SPLIT_DECAY := 0.45   # 分身每多一層只算 45%（v4.2 定下的平衡值）
# 所有球種共用同一個質量與物理材質（v4.41 起速度與彈性一致，球種資料改不到）
const BALL_MASS := 0.70
# v4.57：動物推出小豬的力道（彈射、衝撞、躍起、接住再丟）全域放大，彈得更大力；實際再乘聲勢級倍率（見 impulse）
const IMPULSE_SCALE := 1.25 * G.BALL_SPEED
# 接住再丟（catch）：每顆球最多被接 CATCH_MAX 次；被接住時球凍結、壽命暫停、卡球救援忽略
const CATCH_MAX := 6
# v4.85 固定推力（各級數值在 momentum.PUSH_BASE／PUSH_HIGH）
const PUSH_TILT_DEG := 15.0   # 站在平的頂面上時，推的方向往外側偏幾度（不然會原地上下彈）
const PUSH_FLAT := 0.96       # 法線朝上超過這個程度（約 16 度內）算平的頂面
const PUSH_HOLD := 0.10       # 動物效果剛改過小豬速度時，這隻動物幾秒內不推（別蓋掉俯衝、衝撞）
const TOUCH_GAP := 6          # 離開不到這麼多物理步（0.05 秒）又碰到同一個東西，算同一次撞擊（貼著的抖動）
const CATCH_SNAP := 0.08   # 從碰撞點移到動物手上／嘴裡的時間
# 成長（grow）：本關每被撞一次 +grow_step，最多累積到原本點數的 GROW_MAX_MUL 倍
const GROW_MAX_MUL := 3.0
# 模仿（echo）不能重播的效果（避免互相無限模仿；洞口不是碰撞）
const ECHO_SKIP := ["echo"]
# 模仿時只補分、不重播效果的動詞（導引要沿著長條身體滑，鸚鵡是圓的）
const ECHO_PTS_ONLY := ["guide"]

var host: Node2D = null
var board = null
var score = null
var balls: Array = []
var shot_born := 0              # 這一投總共生過幾隻小豬（只在 spawn 累加；發射與清場歸零），> 1 就沒有免費重拉
var pass_t := 0.0               # v6.6：穿透保護剩餘秒數（> 0 時場上零件不擋球）
var flame_tick := 0
# 抗爭道具（v4.65）：game._sync_relics() 寫入
var split_decay_add := 0.0     # 育嬰室保溫燈：援軍每層保留比例 +N
var no_drain_pts := false      # 絕緣手套：電擊柵欄不扣聲勢
var slow_resist := 0.0         # v4.67 止滑襪：吸震墊、黏鼠板的減速只吃 (1-N)
var chip_add := 0              # v4.67 鐵剪：撞鐵樁、設施多削 N 點耐久
var charge_mul := 0.0          # v4.67 象腳印章：衝撞甩出速度 ×(1+N)
var charge_combo := 0          # v4.67 象腳印章：衝撞時接力 +N
var haz_break_pts := 0.0       # 動土典禮鐵鎚：拆掉園方設施時聲勢再 +N
var roar_n := 0                # 這一投第幾次獅吼換位（換位種子用，離開飛行與清場歸零）
var step_n := 0                # 規則時鐘：累計物理步數（每步 1/120 遊戲秒）。加速、頓幀、慢動作、暫停都不會走樣
var _scramble_pending := false  # v5.0 獅吼亂跑：一次吼叫只排一次搬遷，避免每顆球各搬一次


# 規則用的毫秒：由物理步換算，不看系統時鐘
func _now_ms() -> int:
	return step_n * 1000 / M.STEPS


func setup(host_node: Node2D, board_node, score_mgr) -> void:
	host = host_node
	board = board_node
	score = score_mgr


# =====================================================================
# 生成 / 清除
# =====================================================================
func spawn(pos: Vector2, vel: Vector2, tint: Color = Color("#f2f7ff"),
		splits: int = 0, used: Dictionary = {}, btype: String = "basic") -> RigidBody2D:
	if balls.size() >= MAX_BALLS:
		return null
	var bdef: Dictionary = BDB.def(btype)
	var br: float = float(bdef.get("r", G.BALL_R))
	var ball := RigidBody2D.new()
	ball.position = pos
	ball.mass = BALL_MASS
	# v4.79：只用自己的 0.02，不再疊加引擎預設的 0.1（不然彈性開滿也只彈回 87%）
	ball.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	ball.linear_damp = G.BALL_DAMP
	ball.angular_damp = 0.06
	ball.gravity_scale = G.BALL_GRAVITY
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.collision_layer = 1
	ball.collision_mask = 2
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	# 物理材質：全球種都用預設材質（不覆寫），彈性一致
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = br
	cs.shape = c
	ball.add_child(cs)
	var vis := BallVisual.new()
	vis.radius = br
	vis.tint = tint
	vis.btype = btype
	ball.add_child(vis)
	ball.set_meta("br", br)
	ball.set_meta("btype", btype)
	ball.set_meta("beff", BDB.eff(btype))   # 行為依資料表的 eff 分派，不看球種 id
	ball.set_meta("mark_last", Vector2(-999, -999))
	ball.set_meta("web_used", false)
	ball.set_meta("fuse_t", 0.0)
	ball.set_meta("fuse_on", true)
	ball.set_meta("hits", 0)
	ball.set_meta("raw", 0.0)
	ball.set_meta("splits", splits)
	ball.set_meta("used", used)
	ball.set_meta("field_used", {})
	ball.set_meta("life", 0.0)
	ball.set_meta("idle", 0.0)
	ball.set_meta("nudge", 0)
	ball.set_meta("last_hit", {})
	# 固定推力用（見 _note_touch）：最近一次撞到的東西、還欠一次推力的零件、那次撞擊的物理幀
	ball.set_meta("touch_last", [])
	ball.set_meta("push_due", [])
	ball.set_meta("bounce_due", [])  # 還沒照聲勢級修正彈力的撞擊（見 _bounce_step）
	ball.set_meta("touch_frame", -1)
	ball.set_meta("touch_exit", [])
	ball.set_meta("trail", [])
	ball.set_meta("path", [])
	ball.set_meta("settled", false)
	# v7.0 路徑序列：這顆球每碰到一隻動物（每隻一次）就記一筆，進槽後照這個順序回放計分
	ball.set_meta("tally", [])
	ball.set_meta("tally_seen", {})
	ball.set_meta("catches", 0)
	ball.set_meta("last_eff", -1)
	ball.set_meta("thorns", 0)
	ball.set_meta("thorn_bonus", 0.0)
	# v5.0：跨物種交互用的記帳（v6.0 起狀態與合體都下線，只剩鐵屑與搬運次數）
	ball.set_meta("st", {})          # 保留欄位（states 已下線，恆為空）
	ball.set_meta("filings", 0)      # 吸到的鐵屑
	ball.set_meta("layers", 0)       # 保留欄位（合體已移除）
	ball.set_meta("move_n", 0)       # v6.0 搬運次數（每搬一次聲勢 ×1.2）
	ball.set_meta("carry", 0)        # 背上黏著的麻雀（黏液移除後不再增加，只留欄位）
	ball.set_meta("depth", 0)        # 觸發遞迴深度（≤ TRIGGER_DEPTH）
	ball.set_meta("slide_t", -9.0)   # 上一次走滑道／導引的時間（接駁 ×接力）
	ball.set_meta("boom_t", -9.0)    # 上一次音爆的時間
	ball.set_meta("reentry", {})     # 每個洞口的回場次數（疲勞）
	ball.set_meta("owl_used", {})    # 貓頭鷹重觸發過的動物（每球每隻一次）
	ball.set_meta("aura_marks", {})  # 老鷹養蠱／孔雀掉羽的計時
	ball.set_meta("pad", 0)          # 麻雀彈墊剩餘次數
	ball.set_meta("spmax", 0.0)      # 這顆球自己的歷史最快速度（除錯／平衡量測用，音爆不看它）
	ball.linear_velocity = vel
	# 固定發射：首球不給隨機自旋，確保每次發射軌跡一致（可重現）
	ball.angular_velocity = 0.0 if splits == 0 else randf_range(-3.5, 3.5)
	ball.body_entered.connect(_on_body.bind(ball))
	ball.body_exited.connect(_on_body_left.bind(ball))
	add_child(ball)
	balls.append(ball)
	shot_born += 1
	return ball


# 清場（開新局、測試用）：先標成已結算再釋放，已排程的分裂、接住、傳送等延後行為看到標記就放棄
func clear_all() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.set_meta("settled", true)
			b.queue_free()
	balls.clear()
	shot_born = 0
	# v6.6：清場時一定要把穿透保護收掉，否則零件會一直不擋球
	if pass_t > 0.0:
		pass_t = 0.0
		board.set_parts_collision(true)
	roar_n = 0
	_scramble_pending = false
	queue_redraw()


func alive_count() -> int:
	var n := 0
	for b in balls:
		if is_instance_valid(b):
			n += 1
	return n


# =====================================================================
# 每物理幀：磁力、場效果、卡球救援、落地判定
# =====================================================================
# =====================================================================
# 發射軌道：球凍結、沿發射道與出口曲線移動，到洞口（G.MOUTH）離手交給物理
# =====================================================================
var rail = null


func rail_path():
	if rail == null:
		rail = LR.new()
	return rail


# 路線與速度規則都在 launch_rail.step()，預測（simulate）也走同一支，實跑才會跟預測一致
func _advance_lrail(b, delta: float) -> void:
	var nr = rail_path()
	var st: Dictionary = b.get_meta("lrail")
	match nr.step(st, delta):
		LR.BACK:
			# 爬不到洞口就滑回拉把 → 單隻免費重拉
			b.remove_meta("lrail")
			b.freeze = false
			b.linear_velocity = Vector2.ZERO
			_return_to_plunger(b)
		LR.OUT:
			b.position = G.MOUTH
			_detach_rail(b, st["rel"])
		_:
			b.set_meta("lrail", st)
			b.position = nr.pos_on(st)


func _detach_rail(b, vel: Vector2) -> void:
	b.remove_meta("lrail")
	b.set_meta("lrail_done", true)   # 單向擋片：出過軌的球不許再掉回發射道
	b.freeze = false
	var out := vel
	if out.length() < 8.0:
		out = Vector2(0.0, 120.0)
	b.linear_velocity = out
	if host.has_method("on_rail_detach"):
		host.on_rail_detach(b, out)


# 單向擋片（邏輯鎖）：球已經離開軌道、又跑到發射道正上方往下掉時，把它推回遊戲區
func _rail_gate(b: RigidBody2D) -> bool:
	if not b.has_meta("lrail_done"):
		return false
	if b.linear_velocity.y <= 0.0:
		return false
	if absf(b.position.x - G.RAIL_CH_X) >= G.RAIL_W:
		return false
	if b.position.y >= G.LAUNCH_Y:
		return false
	b.position.x = G.RAIL_CH_X - G.RAIL_W - 3.0
	b.linear_velocity = Vector2(-maxf(absf(b.linear_velocity.x), 150.0), -absf(b.linear_velocity.y) * 0.45)
	return true


# 機台外框＝真的牆（v6.5）：平頂＋左右兩個 90° 小圓角，自由落體的球撞到內壁會沿著它滑，不會穿出去
#   屋頂與圓角反彈係數 0：只把「朝外」的徑向速度吃掉，切線分量原封不動 → 貼著滑，不會彈開
#   左牆跟右牆一樣交給物理反彈（SIDE_WALL_BOUNCE）；這裡只救整顆球心穿進牆裡的情況，
#   不能在球剛碰到牆時就改速度，否則會搶在物理反彈之前把它吃掉
func _roof_clamp(b: RigidBody2D, delta: float) -> void:
	var p := b.position
	# 屋頂高度（圓角圓心以上）：平頂＋兩個圓角
	if p.y < G.CORNER_Y:
		if p.x > G.CORNER_TR_X or p.x < G.CORNER_TL_X:
			var cx := G.CORNER_TR_X if p.x > G.CORNER_TR_X else G.CORNER_TL_X
			_push_inside_circle(b, Vector2(cx, G.CORNER_Y), G.RAIL_R_PATH, delta)
			return
		if p.y < G.RAIL_FLAT_Y:
			var vy := b.linear_velocity.y
			var inset := clampf(-vy * delta, 0.0, 14.0)
			b.position.y = G.RAIL_FLAT_Y + inset
			if vy < 0.0:
				b.linear_velocity.y = 0.0
			return
		return
	# 圓角以下：左牆，以及發射道的球心線
	if p.x < G.WALL_LEFT:
		b.position.x = G.WALL_LEFT + float(b.get_meta("br"))
		if b.linear_velocity.x < 0.0:
			b.linear_velocity.x *= -G.SIDE_WALL_BOUNCE
	elif p.x > G.RAIL_CH_X:
		b.position.x = G.RAIL_CH_X
		b.linear_velocity.x = minf(b.linear_velocity.x, 0.0)


func _push_inside_circle(b: RigidBody2D, c: Vector2, rin: float, delta: float) -> void:
	var d := b.position - c
	var dist := d.length()
	if dist <= rin or dist < 0.001:
		return
	var n := d / dist
	var vr := b.linear_velocity.dot(n)
	# 依「這一幀最多會往外走多遠」先往內收一點，避免高速正面撞牆時整顆球壓進外框
	var inset := clampf(vr * delta, 0.0, 16.0)
	b.position = c + n * (rin - inset)
	if vr > 0.0:
		b.linear_velocity -= n * vr


# 軌道導引：球沿著預先算好的折線以固定速度前進，走完才解除凍結交給物理
func _advance_guide(b, delta: float) -> void:
	var pth: Array = b.get_meta("gpath")
	var gi := int(b.get_meta("gi"))
	var move := float(b.get_meta("gspeed")) * delta
	while move > 0.0 and gi < pth.size() - 1:
		var target: Vector2 = pth[gi + 1]
		var d: float = b.position.distance_to(target)
		if d <= move:
			b.position = target
			move -= d
			gi += 1
		else:
			b.position += (target - b.position).normalized() * move
			move = 0.0
	b.set_meta("gi", gi)
	if gi >= pth.size() - 1:
		b.set_meta("gpath", [])
		b.freeze = false
		b.linear_velocity = b.get_meta("gvel")
		if b.has_meta("gbonus"):
			_push_hold(b, int((b.get_meta("gbonus") as Dictionary)["pi"]), Vector2.INF)
			_guide_bonus(b)


# 長頸鹿滑到底：拿 guide_pts 的分（跟撞擊聲勢同一個公式：聚光燈、球種加成）
func _guide_bonus(b: RigidBody2D) -> void:
	var gb: Dictionary = b.get_meta("gbonus")
	b.remove_meta("gbonus")
	var pi := int(gb["pi"])
	var boost := 1.0
	if pi >= 0 and pi < board.parts.size():
		boost = float(board.parts[pi].get("boost", 1.0))
	var gain := roundf(float(gb["pts"]) * boost * SC.HIT_SCALE) * BDB.gain_mul(String(b.get_meta("btype")))
	if gain <= 0.0:
		return
	b.set_meta("raw", float(b.get_meta("raw")) + gain)
	if host.has_method("on_guide_end"):
		host.on_guide_end(b, gain)


# 畫面用的位置：每秒物理步數不再是畫面幀率的整數倍（×0.85、慢動作、停頓），直接畫物理位置會一頓一頓。
# 記下最近兩步的位置，畫的時候照目前走到兩步之間的哪裡內插（最多落後一步）。純視覺，規則一律用 b.position
const DRAW_SNAP := 60.0   # 兩步差這麼多就是被傳送或搬走，不內插


func _note_draw_pos() -> void:
	for b in balls:
		if not is_instance_valid(b):
			continue
		b.set_meta("draw0", b.get_meta("draw1", b.position))
		b.set_meta("draw1", b.position)
		b.set_meta("v_in", b.linear_velocity)   # 撞擊回饋要知道「撞進來」的方向：碰撞回呼時速度已經反彈了


func draw_pos(b) -> Vector2:
	var at := _draw_base(b)
	# 重擊停頓：畫面定格在貼著夥伴壓扁的樣子（只影響外觀）
	if b.has_meta("impact") and not bool(b.get_meta("settled", false)) and host != null and host.has_method("impact_pos"):
		return host.impact_pos(b, at)
	return at


func _draw_base(b) -> Vector2:
	var p1: Vector2 = b.get_meta("draw1", b.position)
	if not is_physics_processing() or bool(b.get_meta("settled", false)) or p1.distance_to(b.position) > 0.01:
		return b.position   # 暫停、已結算，或這一步剛被傳送
	var p0: Vector2 = b.get_meta("draw0", p1)
	if p0.distance_to(p1) > DRAW_SNAP:
		return p1
	return p0.lerp(p1, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


func _physics_process(delta: float) -> void:
	# 速率不同時引擎給的 delta 會差在最後一位：固定成同一個數，累計的壽命與計時才會逐位元相同
	if absf(delta - M.STEP) < 0.00001:
		delta = M.STEP
	step_n += 1
	if host != null and host.has_method("on_rule_step"):
		host.on_rule_step(delta)
	var fields: Array = board.fields()
	balls = balls.filter(func(q): return is_instance_valid(q))
	# v6.6：穿透保護倒數（球被零間距的零件塞死時，暫時穿過零件、只留外框牆）
	if pass_t > 0.0:
		pass_t -= delta
		if pass_t <= 0.0:
			pass_t = 0.0
			board.set_parts_collision(true)
	# 走這一步開始時的快照（由後往前）：更新途中別顆可能離場（河馬吸球）或新生成，都不影響其他球各更新一次
	var step := balls.duplicate()
	step.reverse()
	for b in step:
		if not is_instance_valid(b) or bool(b.get_meta("settled")):
			continue
		if b.has_meta("lrail"):
			# 貼軌發射中：位置由軌道決定，不跑磁場、卡球與落地判定
			b.set_meta("life", float(b.get_meta("life")) + delta)
			_advance_lrail(b, delta)
			queue_redraw()
			continue
		if b.has_meta("hold"):
			# 被動物接住：壽命暫停、不做卡球救援與落地判定，時間到再丟出去
			_advance_hold(b, delta)
			queue_redraw()
			continue
		if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
			b.set_meta("life", float(b.get_meta("life")) + delta)
			_advance_guide(b, delta)
			queue_redraw()
			continue
		_rail_gate(b)
		_roof_clamp(b, delta)
		_apply_fields(b, fields)
		_apply_auras(b)
		if b.get_contact_count() > 0:
			# 延後到這一步的動物效果（接住、傳送、導引）都做完、物理計算之前再推
			call_deferred("_push_late", b)
		_fan_step(b, delta)
		_apply_marks(b)
		_type_step(b, delta)
		STATES.tick(b, delta)
		_aura_tick(b)
		_track_path(b)
		_anchor_stuck(b, delta)
		_drop_mark(b)
		var br := float(b.get_meta("br"))
		var t := float(b.get_meta("life")) + delta
		b.set_meta("life", t)
		if b.position.y >= G.LAND_Y - br and b.position.x < G.FX1 + 4.0:
			_settle(b, SETTLE_LANDED)
		elif b.position.y > G.LAUNCH_Y + 6.0 and absf(b.position.x - G.RAIL_CH_X) < 32.0 \
				and b.linear_velocity.y > 40.0:
			# 球沒過弧頂或掉回通道，滾回拉把 → 單隻免費重拉，多隻照出界結算
			_return_to_plunger(b)
			continue
		elif t > HARD_LIFE or b.position.x < G.FX0 - 40.0 or b.position.x > G.FX1 + 60.0 \
				or b.position.y > G.VIEW_H + 40.0:
			_settle(b, "出界")
		elif _stuck_check(b, t):
			# 真的被困住（原地打轉或同兩隻動物之間來回彈）：先推一把救援，推了 MAX_NUDGE 次還困住才判停
			b.set_meta("trk", [])
			b.set_meta("hitlog", [])
			var side := -1.0 if randf() < 0.5 else 1.0
			_nudge(b, t, Vector2(side * randf_range(220.0, 320.0), -260.0) * G.BALL_SPEED, true)
		elif b.linear_velocity.length() < IDLE_SPEED:
			var idle := float(b.get_meta("idle")) + delta
			b.set_meta("idle", idle)
			if idle > IDLE_LIMIT:
				b.set_meta("idle", 0.0)
				_nudge(b, t, Vector2(randf_range(-210, 210), -230.0) * G.BALL_SPEED, false)
		else:
			b.set_meta("idle", 0.0)
	_note_draw_pos()
	queue_redraw()


# v6.6 卡球脫困：零件可以零間距貼邊擺，會夾出 V 型凹槽與窄縫。
# 這裡只看「位移」——原地高頻震動的速度不算小，看速度抓不到，所以用錨點。
# 位移停滯 ANCHOR_STUCK 秒 → 往上帶一點橫向彈出去；連續逃脫 ESCAPE_MAX 次還被塞住，
# 就開 PASS_MS 的穿透保護（暫時不撞場上零件，只留外框牆），讓球掉回下方開放區。
func _anchor_stuck(b: RigidBody2D, delta: float) -> void:
	var br := float(b.get_meta("br"))
	if not b.has_meta("ax"):
		b.set_meta("ax", b.position.x)
		b.set_meta("ay", b.position.y)
		b.set_meta("stk", 0.0)
		b.set_meta("esc", 0)
		b.set_meta("away", b.position)
		return
	var anchor := Vector2(float(b.get_meta("ax")), float(b.get_meta("ay")))
	if b.position.distance_to(anchor) > br * ANCHOR_R:
		b.set_meta("ax", b.position.x)
		b.set_meta("ay", b.position.y)
		b.set_meta("stk", 0.0)
		# 真的離開原本卡點夠遠 → 逃脫次數歸零
		if b.position.distance_to(Vector2(b.get_meta("away", b.position))) > br * 3.0:
			b.set_meta("esc", 0)
		return
	var st := float(b.get_meta("stk")) + delta
	if st < ANCHOR_STUCK:
		b.set_meta("stk", st)
		return
	b.set_meta("stk", 0.0)
	var sp := ESCAPE_SPEED * G.BALL_SPEED
	var side := -1.0 if randf() < 0.5 else 1.0
	b.linear_velocity = Vector2(side * ESCAPE_LAT * sp, -sp)
	# 脫困算一種救援：把舊的「推滿就判停」計數與困住軌跡一起清掉，不要搶先判 0 分
	b.set_meta("nudge", 0)
	b.set_meta("trk", [])
	b.set_meta("hitlog", [])
	var n := int(b.get_meta("esc")) + 1
	b.set_meta("esc", n)
	b.set_meta("away", b.position)
	if n >= ESCAPE_MAX:
		b.set_meta("esc", 0)
		pass_t = float(PASS_MS) / 1000.0
		board.set_parts_collision(false)
	if host.has_method("on_ball_nudge"):
		host.on_ball_nudge(b, n, ESCAPE_MAX)


# 卡球救援（v4.58 判定、v4.68 提示）：推一把並記下時間給卡球提示環用；推滿 MAX_NUDGE 次還卡住就判停（0 分）
# replace＝true 直接改速度（困住），false 疊加在原速度上（靜止）
func _nudge(b: RigidBody2D, t: float, v: Vector2, replace: bool) -> void:
	var n := int(b.get_meta("nudge")) + 1
	b.set_meta("nudge", n)
	if n > MAX_NUDGE:
		_settle(b, SETTLE_STUCK)
		return
	b.set_meta("nudge_t", t)
	b.linear_velocity = v if replace else b.linear_velocity + v
	if host.has_method("on_ball_nudge"):
		host.on_ball_nudge(b, n, MAX_NUDGE)


# 困住偵測（v4.58）：最近 STUCK_WINDOW 秒的軌跡夠小（原地打轉），或一直只撞同一兩隻動物、左右幾乎不動（彈跳迴圈）
func _stuck_check(b: RigidBody2D, t: float) -> bool:
	var trk: Array = b.get_meta("trk", [])
	if trk.is_empty() or t - float((trk[trk.size() - 1] as Vector3).z) >= TRACK_STEP:
		trk.append(Vector3(b.position.x, b.position.y, t))
	while trk.size() > 0 and t - float((trk[0] as Vector3).z) > STUCK_WINDOW:
		trk.pop_front()
	b.set_meta("trk", trk)
	var hl: Array = b.get_meta("hitlog", [])
	while hl.size() > 0 and t - float((hl[0] as Vector2).x) > STUCK_WINDOW:
		hl.pop_front()
	b.set_meta("hitlog", hl)
	# 剛被園方設施減速／吹起：被黏住但還在前進，不算困住
	if t < float(b.get_meta("grace_until", -1.0)):
		return false
	# 軌跡還不滿一個觀察窗就不判斷
	if trk.size() < 2 or t - float((trk[0] as Vector3).z) < STUCK_WINDOW - TRACK_STEP * 1.5:
		return false
	var x0 := INF
	var x1 := -INF
	var y0 := INF
	var y1 := -INF
	for v in trk:
		var q := v as Vector3
		x0 = minf(x0, q.x)
		x1 = maxf(x1, q.x)
		y0 = minf(y0, q.y)
		y1 = maxf(y1, q.y)
	if x1 - x0 < STUCK_SPAN and y1 - y0 < STUCK_SPAN:
		return true
	if hl.size() >= LOOP_HITS and x1 - x0 < LOOP_SPAN_X:
		var seen := {}
		for h in hl:
			seen[int((h as Vector2).y)] = true
		if seen.size() <= LOOP_PARTS:
			return true
	return false


# 滾回拉把。整投只有這一隻：直接移除、免費重拉（不結算、不算這顆球）。
# 這一投生過別的小豬（還在飛或已離場都算）：這隻照一般出界結算，這一投繼續走到 settle
func _return_to_plunger(ball: RigidBody2D) -> void:
	if shot_born > 1:
		_settle(ball, "出界")
		return
	ball.set_meta("settled", true)
	balls.erase(ball)
	ball.queue_free()
	if host.has_method("on_ball_returned"):
		host.on_ball_returned()


# 記錄完整球路（每移動 10px 取一點，最多 220 點），供練習/測試 AI 與之後的路徑提示用
func _track_path(b: RigidBody2D) -> void:
	var path: Array = b.get_meta("path")
	if path.size() > 0:
		var lp: Vector2 = path[path.size() - 1]
		if b.position.distance_to(lp) < 10.0:
			return
	path.append(b.position)
	if path.size() > 220:
		path.remove_at(0)
	b.set_meta("path", path)


func _apply_fields(b: RigidBody2D, fields: Array) -> void:
	for f in fields:
		var d: Dictionary = DB.def(String(f["id"]))
		var ctr: Vector2 = board.raw_center_of(f)
		var rad := float(d["r"])
		var dist := b.position.distance_to(ctr)
		var eff := String(d["eff"])
		if eff == "magnet":
			if dist < rad and dist > 8.0:
				var pull := float(d["p"]) * (1.0 - dist / rad)
				b.apply_central_force((ctr - b.position).normalized() * pull)
			continue
		if eff == "catch":
			# 光環型接住（老鷹／鯨魚…）：小豬進入半徑 r 就被抓走，一隻對一顆球只抓一次
			# v6.0：捕食者光環固定大小（魚腥加倍已移除）
			var crad := rad
			var fi2 := int(f["idx"])
			var used2: Dictionary = b.get_meta("field_used")
			if dist < crad and not used2.has(fi2):
				used2[fi2] = true
				b.set_meta("field_used", used2)
				if int(b.get_meta("catches")) < CATCH_MAX:
					call_deferred("_catch_late_ref", weakref(b), fi2, d)
			continue
		# 非磁力的場（加速／減速／聚光燈）用佔用格判定，所以桿狀場也能用
		var rect: Rect2 = board.raw_rect_of(f).grow(2.0)
		if not rect.has_point(b.position):
			continue
		var used: Dictionary = b.get_meta("field_used")
		var fi := int(f["idx"])
		if used.has(fi):
			continue
		used[fi] = true
		b.set_meta("field_used", used)
		# 連擊一律讀場零件的 combo 欄位（加速道 2、減速帶 0、倍率帶 1），說明視窗也是讀這個欄位
		var fcombo := int(d.get("combo", 0))
		if fcombo > 0:
			score.add_combo(fcombo)
		if eff == "accel":
			b.linear_velocity = b.linear_velocity * 1.10 + Vector2(0.0, 260.0) * G.BALL_SPEED
			_sonic_step(b)
			# v5.0 雁群「風吹散羽」：背著麻雀的球穿過雁群，麻雀被順風吹散、各自撞一下附近動物
			if int(b.get_meta("carry")) > 0:
				_scatter_sparrows(b, ctr)
		elif eff == "decel":
			b.linear_velocity *= STATES.SLIME_SLOW
		elif eff == "slide":
			# 滑行（企鵝）：方向轉成企鵝面向（旋轉 0° 朝右），速率不變（太慢的球給一點底速，免得停在冰上）
			var sdir := Vector2.RIGHT.rotated(deg_to_rad(float(int(f.get("rot", 0)))))
			b.linear_velocity = sdir * maxf(b.linear_velocity.length(), float(d.get("slide_min", 180.0)) * G.BALL_SPEED)
			# v6.0：結冰暴衝（濕透）已移除，只留「接力轉聲勢」
			if bool(d.get("ice", false)):
				_penguin_relay_pts(b, ctr)
		elif eff == "boost":
			# v5.0：沙丁魚群改成「×接力」獨立乘算（原本是 ball_mult）
			if d.has("relay_mul"):
				score.add_relay_mul(float(d["relay_mul"]))
				if host.has_method("on_relay_mul"):
					host.on_relay_mul(b, score.relay_mul, ctr)
				# v5.0 沙丁魚「魚群回游」：海豚／企鵝在場時，魚腥豬再觸發一次倍率
				_sardine_school(b, d, int(f["idx"]))
			else:
				score.ball_mult = minf(score.mult_cap, score.ball_mult * float(d.get("mult_step", 1.10)))
				if host.has_method("on_ball_mult"):
					host.on_ball_mult(b, score.ball_mult)
		elif bool(d.get("hazard", false)):
			# 園方設施的穿過型（黏鼠板、逆風扇）：效果另外分派，不觸發一般場的回饋
			_hazard_effect(b, f, d)
			continue
		# v5.0：穿過型動物帶來的狀態與滑道接駁
		_give_states(b, d)
		if _has_tag(d, "slide"):
			_note_slide(b)
		if host.has_method("on_field_trigger"):
			host.on_field_trigger(b, ctr, d, f)


# 光環型園方設施（監視器）：小豬進入半徑 aura_r 就觸發一次（同一個設施對同一隻小豬只一次）
func _apply_auras(b: RigidBody2D) -> void:
	for a in board.auras():
		var d: Dictionary = DB.def(String(a["id"]))
		if b.position.distance_to(board.raw_center_of(a)) > board.aura_px(d):
			continue
		var used: Dictionary = b.get_meta("field_used")
		var ai := int(a["idx"])
		if used.has(ai):
			continue
		used[ai] = true
		b.set_meta("field_used", used)
		_hazard_effect(b, a, d)


# 逆風扇：吹起的期間重力被抵消（再多一點往上），時間到恢復成當下狀態應有的重力（濕透的小豬比較重）
func _fan_step(b: RigidBody2D, delta: float) -> void:
	if not b.has_meta("fan_left"):
		return
	var left := float(b.get_meta("fan_left")) - delta
	if left <= 0.0:
		b.remove_meta("fan_left")
		STATES.apply_physics(b)
		return
	b.set_meta("fan_left", left)


# =====================================================================
# 園方設施（v4.59）：依資料 eff 分派，不看 id。呼叫端保證同一個設施對同一隻小豬只進來一次（every_hit 的每撞一次進來一次）。
#   drain 扣聲勢＋接力｜damp 減速｜watch 倍率打折｜glue 減速＋接力打折｜fan 往上吹
# =====================================================================
func _hazard_effect(b: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	var eff := String(d["eff"])
	var info := {}
	match eff:
		"drain":
			var before := float(b.get_meta("raw"))
			# 絕緣手套（抗爭道具）：不扣聲勢，接力照扣
			var after := before if no_drain_pts else maxf(0.0, before - float(d.get("drain_pts", 30.0)))
			b.set_meta("raw", after)
			var cmb := mini(int(score.combo), int(d.get("drain_combo", 2)))
			score.combo = maxi(0, int(score.combo) - int(d.get("drain_combo", 2)))
			info = {"pts": before - after, "combo": cmb, "immune": no_drain_pts}
		"damp":
			b.linear_velocity *= lerpf(float(d.get("damp_mul", 0.45)), 1.0, slow_resist)
			info = {"resist": slow_resist > 0.0}
			_stuck_grace(b)
		"watch":
			score.ball_mult = maxf(HAZ_MULT_FLOOR, score.ball_mult * float(d.get("watch_mul", 0.85)))
			info = {"mult": score.ball_mult}
		"glue":
			b.linear_velocity *= lerpf(float(d.get("glue_mul", 0.5)), 1.0, slow_resist)
			# 接力 × glue_combo_mul（無條件捨去）；combo＝扣掉的量，before／after＝打折前後
			var cb := int(score.combo)
			var ca := int(floorf(float(cb) * float(d.get("glue_combo_mul", 0.5))))
			score.combo = ca
			info = {"combo": cb - ca, "before": cb, "after": ca, "resist": slow_resist > 0.0}
			_stuck_grace(b)
		"fan":
			b.set_meta("fan_left", float(d.get("fan_t", 0.6)))
			b.gravity_scale = G.BALL_GRAVITY * (1.0 - float(d.get("fan_lift", 1.0)))
			b.linear_velocity.y = minf(b.linear_velocity.y, 0.0) - float(d.get("fan_push", 0.0)) * G.BALL_SPEED
			_stuck_grace(b)
		_:
			return
	if host != null and host.has_method("on_hazard_effect"):
		host.on_hazard_effect(b, p, d, info)


func _stuck_grace(b: RigidBody2D) -> void:
	b.set_meta("grace_until", float(b.get_meta("life")) + STUCK_GRACE)
	b.set_meta("idle", 0.0)


# 撞到實體設施：先套效果（每隻小豬一次；資料有 every_hit 的每撞一次都套，fresh＝false 是貼著的抖動，不算），有耐久的再削耐久（跟鐵樁同一套削法：一般 1、刀珠 2、帶刺多 1）
func _hazard_hit(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int, fresh: bool = true) -> void:
	p["hit_t"] = Time.get_ticks_msec()
	if host != null and host.has_method("on_hazard_touch"):
		host.on_hazard_touch(ball, p)
	var used: Dictionary = ball.get_meta("used")
	var first := not used.has(idx)
	if first:
		used[idx] = true
		ball.set_meta("used", used)
	if (fresh if bool(d.get("every_hit", false)) else first):
		_hazard_effect(ball, p, d)
	if p.has("hp"):
		var chip := int(_bp(ball, "peg_chip", 1))
		var thorned := int(ball.get_meta("thorns")) > 0
		if thorned:
			chip = 3 if chip >= 2 else 2
			ball.set_meta("thorns", int(ball.get_meta("thorns")) - 1)
		chip += chip_add
		var ctr: Vector2 = board.center_of(p)
		var hp: int = board.damage_peg(idx, chip)
		_hazard_damaged(ball, ctr, d, hp)
		if thorned and hp <= 0:
			var tb := float(ball.get_meta("thorn_bonus"))
			ball.set_meta("raw", float(ball.get_meta("raw")) + tb)
			if host.has_method("on_thorn_break"):
				host.on_thorn_break(ball, ctr, tb)


# 設施被削耐久：拆掉時這隻小豬拿 break_pts 聲勢（走 raw，落進終點站才算），代幣由 host 加
func _hazard_damaged(ball: RigidBody2D, ctr: Vector2, d: Dictionary, hp: int) -> void:
	if hp <= 0:
		# 動土典禮鐵鎚（抗爭道具 haz_break_pts）：加在同一筆獎勵上
		var bonus := float(d.get("break_pts", 0.0)) + haz_break_pts
		ball.set_meta("raw", float(ball.get_meta("raw")) + bonus)
		if host != null and host.has_method("on_hazard_broken"):
			host.on_hazard_broken(ball, ctr, d, bonus)
	elif host != null and host.has_method("on_hazard_chip"):
		host.on_hazard_chip(ball, ctr, d, hp)


# 球種行為參數（讀 ball_db，球種沒填就用 fallback＝基本珠行為）
func _bp(b: RigidBody2D, key: String, fallback: Variant) -> Variant:
	return BDB.param(String(b.get_meta("btype")), key, fallback)


# =====================================================================
# 痕跡（彩帶珠撒彩帶、火焰珠火痕）：eff 是 MARK_KINDS 之一的球沿路留痕，
# 痕跡帶著留痕球種的效果參數（加分、加連擊），別的球壓到就生效，踩過一次就消失。
# 痕跡不改變球速或方向（v4.41 起所有球速度一致）
# =====================================================================
const MARK_KINDS := ["confetti", "ember"]


func _drop_mark(b: RigidBody2D) -> void:
	var kind := String(b.get_meta("beff"))
	if not MARK_KINDS.has(kind):
		return
	if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
		return
	var last: Vector2 = b.get_meta("mark_last")
	if b.position.distance_to(last) < float(_bp(b, "mark_gap", 46.0)):
		return
	b.set_meta("mark_last", b.position)
	if host.has_method("add_mark"):
		host.add_mark(kind, b.position, float(_bp(b, "mark_life", 8.0)), {
			"pts": float(_bp(b, "mark_pts", 0.0)),
			"combo": int(_bp(b, "mark_combo", 0)),
		})


# 每種痕跡每幀最多吃一個（先彩帶後火）；球不吃和自己 eff 相同的痕跡
func _apply_marks(b: RigidBody2D) -> void:
	var own := String(b.get_meta("beff"))
	var br := float(b.get_meta("br"))
	for kind in MARK_KINDS:
		if own == kind:
			continue
		var raw = host.get(String(kind) + "_marks")
		if not (raw is Array):
			continue
		for m in (raw as Array):
			if bool(m.get("used", false)):
				continue
			if b.position.distance_to(m["p"]) > br + 16.0:
				continue
			m["used"] = true
			var fx: Dictionary = m.get("fx", {})
			var pts := float(fx.get("pts", 0.0))
			if pts > 0.0:
				b.set_meta("raw", float(b.get_meta("raw")) + pts)
			var cmb := int(fx.get("combo", 0))
			if cmb > 0:
				score.add_combo(cmb)
			var hook := "on_%s_hit" % String(kind)
			if host.has_method(hook):
				host.call(hook, b, m["p"])
			break


# 逐球種的每幀行為（目前只有引信自爆）
func _type_step(b: RigidBody2D, delta: float) -> void:
	if String(b.get_meta("beff")) != "fuse":
		return
	if not bool(b.get_meta("fuse_on")):
		return
	var ft := float(b.get_meta("fuse_t")) + delta
	b.set_meta("fuse_t", ft)
	if ft < float(_bp(b, "fuse_t", 1.6)):
		return
	b.set_meta("fuse_on", false)
	var bvx := float(_bp(b, "burst_vx", 360.0))
	var bvy: Array = _bp(b, "burst_vy", [-900.0, -560.0])
	b.linear_velocity = Vector2(randf_range(-bvx, bvx), randf_range(float(bvy[0]), float(bvy[1]))) * G.BALL_SPEED
	score.add_combo(int(_bp(b, "burst_combo", 2)))
	if host.has_method("on_fuse_burst"):
		host.on_fuse_burst(b.position)



# =====================================================================
# 碰撞
# =====================================================================
# v7.0：路徑序列記帳。每個零件對每顆球只記一次（跟效果用的 used 同一套防爆概念），
# 只記「撞到誰、在哪、這次加了多少基礎分」，不影響任何物理與計分公式。
func _tally_note(ball: RigidBody2D, idx: int, p: Dictionary, add: float) -> void:
	# v7.1：純演出用的路徑紀錄——同一隻動物被彈幾下就記幾拍（物理計分的防爆照舊不動），
	#       只把「同一次接觸的抖動」在 90ms 內併成同一拍，避免一拍被拆成十幾筆。
	var tl: Array = ball.get_meta("tally", [])
	var now := _now_ms()
	if tl.size() > 0:
		var last: Dictionary = tl[tl.size() - 1]
		if int(last.get("idx", -2)) == idx and now - int(last.get("ms", -9999)) < 90:
			last["add"] = float(last.get("add", 0.0)) + add
			return
	if tl.size() >= 40:
		return
	tl.append({"idx": idx, "id": String(p["id"]), "at": board.raw_center_of(p), "add": add, "ms": now})
	ball.set_meta("tally", tl)


func _on_body(other: Node, ball: RigidBody2D) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	var fresh := _note_touch(ball, other)
	if not other.has_meta("pi"):
		return
	var idx := int(other.get_meta("pi"))
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p) or int(p["layer"]) != DB.L_MID:
		return
	var now := _now_ms()
	var last: Dictionary = ball.get_meta("last_hit")
	if last.has(idx) and now - int(last[idx]) < HIT_COOLDOWN_MS:
		return
	last[idx] = now
	ball.set_meta("last_hit", last)
	# 困住偵測用的撞擊紀錄：[壽命秒數, 動物索引]
	var hl: Array = ball.get_meta("hitlog", [])
	hl.append(Vector2(float(ball.get_meta("life")), float(idx)))
	ball.set_meta("hitlog", hl)

	var d: Dictionary = DB.def(String(p["id"]))
	# 園方設施（v4.59）：不是夥伴，不算接力、不給碰撞分，只套減益與耐久
	if bool(d.get("hazard", false)):
		_hazard_hit(ball, p, d, idx, fresh)
		return

	if int(ball.get_meta("hits")) >= HITS_CAP:
		return  # 防爆：同一顆球最多計算 70 次碰撞
	if score.hits_capped():
		return  # 防爆：本投（含分裂球）碰撞次數上限

	var bt := String(ball.get_meta("btype"))
	var gain: float = score.hit(p, d) * BDB.gain_mul(bt)
	# v5.0 猴子智慧傳球：傳到指定目標 → 這個目標的效果 ×1.5
	if int(ball.get_meta("pass_pi", -1)) == idx:
		ball.set_meta("pass_pi", -1)
		gain *= 1.5
		score.add_combo(1)
		if host.has_method("on_smart_pass_hit"):
			host.on_smart_pass_hit(ball, board.center_of(p), gain)
	# v5.0 袋鼠俯衝：蹬出去後的下一撞 ×2
	if bool(ball.get_meta("dive2", false)) and not bool(p.get("seed", false)):
		ball.set_meta("dive2", false)
		gain *= 2.0
		if host.has_method("on_kangaroo_dive_hit"):
			host.on_kangaroo_dive_hit(ball, board.center_of(p), gain)
	# v5.0 河馬合體巨豬：揉進幾層就一次觸發幾次（等效放大聲勢）
	# v6.0：合體已移除（layers 永遠是 0），這段留著只為相容舊存檔資料
	var lay := int(ball.get_meta("layers"))
	if lay > 0 and not bool(p.get("seed", false)):
		gain *= (1.0 + float(lay))
		if host.has_method("on_layer_hit"):
			host.on_layer_hit(ball, board.center_of(p), lay)
	# v5.0 蛤蜊珍珠豬：每次撞動物再偷抄一次進站洞口的基礎聲勢
	var pearl := _pearl_points(ball)
	if pearl > 0.0 and not bool(p.get("seed", false)):
		gain += pearl
		if host.has_method("on_pearl_steal"):
			host.on_pearl_steal(ball, board.center_of(p), pearl)
	ball.set_meta("raw", float(ball.get_meta("raw")) + gain)
	ball.set_meta("hits", int(ball.get_meta("hits")) + 1)
	_tally_note(ball, idx, p, gain)
	if host.has_method("on_ball_hit"):
		host.on_ball_hit(ball, p, d, gain)
	# 起始圓釘是可破壞的：每次削球種 peg_chip 點（一般球 1、刀珠 2），耐久歸零就碎掉
	if bool(p.get("seed", false)) and p.has("hp"):
		var chip2 := int(_bp(ball, "peg_chip", 1))
		# 帶刺（刺蝟給的）：每根刺讓這次多削一點（一般 2、刀珠 3），用掉一根
		var thorned := int(ball.get_meta("thorns")) > 0
		if thorned:
			chip2 = 3 if chip2 >= 2 else 2
			ball.set_meta("thorns", int(ball.get_meta("thorns")) - 1)
		# v6.0：帶電（撞樁秒碎）與流星錘（黏液＋刺）已移除，刺就是刺
		# 螃蟹武器投擲：甩出去的帶刺球沿途多削 1 點耐久
		if bool(ball.get_meta("crab_cut", false)):
			chip2 += 1
		chip2 += chip_add
		var pctr: Vector2 = board.raw_center_of(p)
		var php: int = board.damage_peg(idx, chip2)
		if host.has_method("on_peg_hit"):
			host.on_peg_hit(ball, pctr, php, php <= 0)
		# v5.0 鐵屑：鐵樁碎掉會噴出可回收的鐵屑（烏龜吃長、刺蝟吃變鋼刺、河馬吃增傷）
		if php <= 0:
			ball.set_meta("filings", int(ball.get_meta("filings")) + 2)
			if host.has_method("on_filings"):
				host.on_filings(ball, pctr, 2)
			_on_stone_break(pctr)
		if thorned and php <= 0:
			var tb := float(ball.get_meta("thorn_bonus"))
			ball.set_meta("raw", float(ball.get_meta("raw")) + tb)
			if host.has_method("on_thorn_break"):
				host.on_thorn_break(ball, pctr, tb)
	# 成長（烏龜）：每被撞一次，本關點數永久 +grow_step（上限原本的 3 倍；換關盤面重建就歸零）
	if String(d["eff"]) == "grow":
		var cap := float(d["pts"]) * (GROW_MAX_MUL - 1.0)
		p["grow_add"] = minf(cap, float(p.get("grow_add", 0.0)) + float(d.get("grow_step", 2.0)))

	# 球種的每碰撞行為（不只觸發一次，每次撞擊都算），依資料表 eff 分派
	match String(ball.get_meta("beff")):
		"hive":
			if randf() < float(_bp(ball, "split_p", 0.45)) and int(ball.get_meta("splits")) < 2:
				call_deferred("_split_late", ball)
		"beat":
			# 節拍珠：每次有效碰撞額外加接力
			score.add_combo(int(_bp(ball, "hit_combo", 1)))
		"mult":
			score.ball_mult = minf(score.mult_cap, score.ball_mult * float(_bp(ball, "hit_mult", 1.06)))
			if host.has_method("on_ball_mult"):
				host.on_ball_mult(ball, score.ball_mult)
		"lucky":
			_lucky_roll(ball)

	# 衝撞（犀牛）只在從正面某個角度範圍撞上才觸發，其他方向當一般碰撞（不消耗這隻的效果）
	if String(d["eff"]) == "charge" and not charge_in_cone(ball, p, d):
		return
	var used: Dictionary = ball.get_meta("used")
	if used.has(idx):
		return
	used[idx] = true
	ball.set_meta("used", used)
	if String(d["eff"]) == "echo":
		var ve := ball.linear_velocity
		_echo(ball, p, d, idx)
		_push_hold(ball, idx, ve)
		return
	var v0 := ball.linear_velocity
	ball.set_meta("touch_done", {})
	_part_effect(ball, p, d, idx)
	_push_hold(ball, idx, v0)
	# 記下這顆球「上一隻觸發效果的動物」，給鸚鵡模仿（石頭不算）
	if not bool(p.get("seed", false)):
		ball.set_meta("last_eff", idx)
	_owl_repeat(ball, p, d, idx)


# =====================================================================
# 聲勢管彈力：等級由這隻小豬累積的撞擊聲勢（raw）即時算，不另存狀態；援軍從 0 開始就是第 0 級。
# =====================================================================
func ball_level(b: RigidBody2D) -> int:
	return M.level(float(b.get_meta("raw", 0.0)))


# 動物把小豬推出去的力道倍率：全域放大 × 這隻小豬的聲勢級
func impulse(b: RigidBody2D) -> float:
	return IMPULSE_SCALE * M.throw_mul(ball_level(b))


# 接觸點的編號，照位置排好。引擎給的順序不固定，而修正是一個一個累加的：
# 不排的話，同時碰到兩點時，一樣的投法會走出不一樣的路線
func _contacts(st: PhysicsDirectBodyState2D) -> Array:
	var out := range(st.get_contact_count())
	if out.size() > 1:
		out.sort_custom(func(a, c): return st.get_contact_collider_position(a) < st.get_contact_collider_position(c))
	return out


# 碰撞後的彈力修正：零件材質固定是第 M.BASE_LV 級，這裡把沿法線離開的速度換成小豬目前那一級。
# 每次撞擊一次；動物效果剛改過速度的不修正；會轉的零件只算相對於接觸點的速度。
# 還在往裡面走（引擎這一步還沒解出反彈）就留到下一步
func _bounce_step(b: RigidBody2D, st: PhysicsDirectBodyState2D) -> void:
	var due: Array = b.get_meta("bounce_due")
	if due.is_empty():
		return
	var hold: Vector2 = b.get_meta("push_hold", Vector2(-1.0, -1.0))
	var t := float(b.get_meta("life"))
	var reach := float(b.get_meta("br")) + 6.0
	var lv := ball_level(b)
	var v := b.linear_velocity
	var order := _contacts(st)
	due.sort_custom(func(a, c): return int(a[1]) < int(c[1]))
	for i in range(due.size() - 1, -1, -1):
		var e: Array = due[i]
		if int(hold.y) == int(e[1]) and t < hold.x:
			due.remove_at(i)
			continue
		var ratio := M.bounce_ratio(float(e[2]), lv)
		for k in order:
			if st.get_contact_collider_id(k) != int(e[0]):
				continue
			# 引擎解完反彈後又往前走了一步，快撞會離接觸點十幾 px：退回那一步才是真正的法線
			var rel := b.position - b.linear_velocity * M.STEP - st.get_contact_collider_position(k)
			if rel.length() < 1.0 or rel.length() > reach:
				continue   # 已經被傳送或搬走
			var n := rel.normalized()
			var out := v.dot(n) - st.get_contact_collider_velocity_at_position(k).dot(n)
			if out <= 1.0:
				continue
			v += n * out * (ratio - 1.0)
			due.remove_at(i)
			break
	b.linear_velocity = v


# =====================================================================
# 固定推力（v4.85）：貼著會碰撞的零件時，沿法線離開的速度補到該級最低值（momentum.push，看零件分級與聲勢級）。
# 每次撞擊最多推一次；連續撞同一個東西（中間沒撞到別的，牆也算別的），第 2 次起不推。
# 只改速度，不記撞擊、不加分、不觸發效果。
# =====================================================================
# 記下撞到的東西，決定這次撞擊給不給推力。回傳 false＝不是新的一次撞擊，只是貼著的抖動（見 TOUCH_GAP）。
# body_entered 一次接觸只來一次，貼著不放不會重複算。
# 零件認的是盤面資料本身（is_same），不是索引或位置：搬動後還是同一隻，拆掉後索引重用算別的東西；牆認碰撞體。
# 同一物理步撞到好幾個算同一次撞擊，誰先誰後不影響結果。
func _note_touch(ball: RigidBody2D, other: Node) -> bool:
	var what: Variant = _touch_key(other)
	var frame := step_n
	if int(ball.get_meta("touch_frame")) != frame:
		ball.set_meta("touch_frame", frame)
		ball.set_meta("touch_prev", ball.get_meta("touch_last"))
		ball.set_meta("touch_last", [])
	(ball.get_meta("touch_last") as Array).append(what)
	var again := _has_same(ball.get_meta("touch_prev"), what)
	if again:
		for e in ball.get_meta("touch_exit"):
			if is_same(e[0], what) and frame - int(e[1]) <= TOUCH_GAP:
				return false
	var due: Array = ball.get_meta("push_due")
	_erase_same(due, what)
	if not again:
		due.append(what)
	# 彈力修正每次撞擊都要做（連續撞同一個零件也算）。記碰撞體編號與彈性：零件這一下就碎掉也照樣彈
	var idx := int(other.get_meta("pi", -1))
	if idx >= 0 and idx < board.parts.size():
		var bd: Array = ball.get_meta("bounce_due")
		var id := other.get_instance_id()
		for i in range(bd.size() - 1, -1, -1):
			if int(bd[i][0]) == id:
				bd.remove_at(i)
		bd.append([id, idx, float(DB.def(String(board.parts[idx]["id"]))["bounce"])])
	return true


# 撞到的東西：零件＝盤面資料，牆＝碰撞體編號
func _touch_key(other: Node) -> Variant:
	var idx := int(other.get_meta("pi", -1))
	if idx >= 0 and is_instance_valid(board) and idx < board.parts.size():
		return board.parts[idx]
	return other.get_instance_id()


func _on_body_left(other: Node, ball: RigidBody2D) -> void:
	if not is_instance_valid(ball) or not is_instance_valid(other):
		return
	var frame := step_n
	var out: Array = (ball.get_meta("touch_exit") as Array).filter(func(e): return frame - int(e[1]) <= TOUCH_GAP)
	out.append([_touch_key(other), frame])
	ball.set_meta("touch_exit", out)


func _has_same(list: Array, what: Variant) -> bool:
	for q in list:
		if is_same(q, what):
			return true
	return false


func _erase_same(list: Array, what: Variant) -> void:
	for i in range(list.size() - 1, -1, -1):
		if is_same(list[i], what):
			list.remove_at(i)


# 動物效果改過小豬速度（跟 before 不同）就暫時不讓這隻動物推；before 給 Vector2.INF＝一定暫停（丟出、滑到底放手）
func _push_hold(ball: RigidBody2D, idx: int, before: Vector2) -> void:
	if not ball.linear_velocity.is_equal_approx(before):
		ball.set_meta("push_hold", Vector2(float(ball.get_meta("life")) + PUSH_HOLD, float(idx)))


func _push_late(b: RigidBody2D) -> void:
	if not is_instance_valid(b) or b.freeze or bool(b.get_meta("settled")):
		return
	var st := PhysicsServer2D.body_get_direct_state(b.get_rid())
	if st == null:
		return
	_bounce_step(b, st)
	b.set_meta("v_in", b.linear_velocity)
	var lv := ball_level(b)
	var hold: Vector2 = b.get_meta("push_hold", Vector2(-1.0, -1.0))
	var t := float(b.get_meta("life"))
	var reach := float(b.get_meta("br")) + 6.0
	var v := b.linear_velocity
	var cap := v.length()
	var pushed := 0
	var due: Array = b.get_meta("push_due")
	var done: Array = []   # 這一步推過的零件（同一隻可能有好幾個接觸點，都算完才劃掉）
	for i in _contacts(st):
		var other = st.get_contact_collider_object(i)
		if other == null or not other.has_meta("pi"):
			continue   # 牆、軌道不推
		var idx := int(other.get_meta("pi"))
		if idx < 0 or idx >= board.parts.size() or not board.alive(board.parts[idx]):
			continue
		if not _has_same(due, board.parts[idx]):
			continue   # 這次撞擊已經推過，或連續撞同一個東西
		if int(hold.y) == idx and t < hold.x:
			continue
		var push: float = M.push(float(DB.def(String(board.parts[idx]["id"]))["bounce"]), lv)
		if push <= 0.0:
			continue
		# 小豬是圓的：法線＝接觸點指向圓心，不管對方是轉動的、多邊形還是凹角
		var rel := b.position - st.get_contact_collider_position(i)
		if rel.length() < 1.0 or rel.length() > reach:
			continue   # 這一步已經被傳送或搬走，接觸點過期了
		var n := rel.normalized()
		# 會轉的零件：離開速度相對於撞到的那一點（只算往外掃的，往內收的不扣）
		var want := push + maxf(0.0, st.get_contact_collider_velocity_at_position(i).dot(n))
		var vn := v.dot(n)
		if vn >= want or vn < -push:
			continue   # 已經夠快；或正高速撞進來，交給物理反彈
		var add := n * (want - vn)
		if n.y < -PUSH_FLAT:
			# 平的頂面：往離零件中心比較遠的那一側偏，讓小豬離開，不在原地上下彈
			var side := signf(b.position.x - board.raw_center_of(board.parts[idx]).x)
			if side == 0.0:
				side = 1.0
			var drift := want * tan(deg_to_rad(PUSH_TILT_DEG))
			if v.x * side < drift:
				add.x += drift * side - v.x
		v += add
		pushed += 1
		done.append(board.parts[idx])
		cap = maxf(cap, want)
	if pushed == 0:
		return
	for q in done:
		_erase_same(due, q)
	# 同時碰到兩處（凹面、兩隻動物之間）：方向取合力，快慢不疊加
	if pushed > 1:
		v = v.limit_length(cap)
	b.linear_velocity = v
	b.set_meta("v_in", v)


# 模仿（鸚鵡）：重播這顆球上一隻觸發效果的動物——補一次牠的點數（×p），再用鸚鵡的位置與旋轉角重播牠的效果。
# 還沒碰過別的動物就只有鸚鵡自己的基本分。不能模仿 echo。
func _echo(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> void:
	var si := int(ball.get_meta("last_eff"))
	if si < 0 or si >= board.parts.size() or not board.alive(board.parts[si]):
		if host.has_method("on_echo"):
			host.on_echo(ball, p, {})
		return
	var sp: Dictionary = board.parts[si]
	var sd: Dictionary = DB.def(String(sp["id"]))
	if ECHO_SKIP.has(String(sd["eff"])):
		return
	var k := float(d.get("p", 1.0))
	var bonus := roundf(SC.part_pts(sp, sd) * k * float(p["boost"]) * SC.HIT_SCALE) \
		* BDB.gain_mul(String(ball.get_meta("btype")))
	ball.set_meta("raw", float(ball.get_meta("raw")) + bonus)
	# v5.0 鸚鵡：模仿到含 ×接力 的動物，威力再 ×1.2
	if sd.has("relay_mul"):
		score.add_relay_mul(1.2)
		if host.has_method("on_echo_relay"):
			host.on_echo_relay(ball, board.center_of(p))
	if not ECHO_PTS_ONLY.has(String(sd["eff"])):
		_part_effect(ball, p, sd, idx)
	# v5.0 鸚鵡「雙吼」：模仿獅子，0.4 秒後再用鸚鵡的位置吼一次
	if String(sd["eff"]) == "roar" and not ECHO_PTS_ONLY.has("roar_second"):
		_echo_roar_late(ball, p, sd)
	if host.has_method("on_echo"):
		host.on_echo(ball, p, sd, bonus)


# =====================================================================
# =====================================================================
# v5.0 共用底層：狀態賦予、標籤、滑道接駁、音爆、震波、防死鎖
# =====================================================================
const SONIC_MIN := 1400.0        # px/s，吃到衝量後的速度門檻（沒吃衝量不檢查，所以不會「沒事就爆」）
const SONIC_CD := 0.6
const TRIGGER_DEPTH := 3         # 連鎖遞迴深度上限
const SLIDE_WINDOW := 1.2        # 滑道接駁的有效秒數
const SLIDE_MUL := 1.25          # 每轉乘一段 ×接力
const CARRY_MAX := 3             # 背上最多黏幾隻麻雀
const SHOCK_R := 1.0             # 震波半徑（格）
# v6.0 搬運連段：同一顆球每被搬運一次，落地聲勢 ×1.2（上限 6 次＝×2.99）
#   小學生看到的是一行「×1.2 → ×1.44 → ×1.73」；大學生靠老鷹→袋鼠→猴子→河馬→大象串起來
const CARRY_MUL := 1.2
const CARRY_CAP := 6
const STEEL_MUL := 3.0           # 鋼刺：帶刺撞碎獎勵 ×3（碎樁升級、吸鐵屑都是這一種，不疊乘）


func _has_tag(d: Dictionary, tag: String) -> bool:
	var tg: Array = d.get("tags", [])
	return tg.has(tag)


# v6.0：動物不再給球掛狀態（黏液／濕透／魚腥／帶電已移除），資料端的 "gives" 一律忽略
func _give_states(_ball: RigidBody2D, _d: Dictionary) -> void:
	pass


# 滑道接駁、硬殼電容這種「前後兩次之間」的效果，同一次碰觸只算一次：
# 貓頭鷹重播時（replay），原本那次已經做過的就跳過，不會自己接自己。回傳 false＝這次不做
func _once_per_touch(ball: RigidBody2D, key: String) -> bool:
	var done: Dictionary = ball.get_meta("touch_done", {})
	if bool(ball.get_meta("replay", false)) and done.has(key):
		return false
	done[key] = true
	ball.set_meta("touch_done", done)
	return true


# 共用標籤的物理反應（鐵屑、鋼刺、烏龜變長、蛇／長頸鹿掃蕩）
# v6.0：硬殼電容（帶電）、流星錘（黏液）、麻雀搭便車（黏液）、超重震波、滑道接駁全部移除
func _tag_effects(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	# 硬殼（犰狳／烏龜）：純碰撞件，不再當電容
	# 刺蝟吸鐵屑：這顆球的刺變鋼刺（撞碎獎勵＝資料值 ×STEEL_MUL）＋2 根刺。
	# 鋼刺跟附近碎樁的升級是同一種，已經是鋼刺就只多 2 根刺，不再乘
	if String(d["eff"]) == "thorn" and int(ball.get_meta("filings")) > 0:
		ball.set_meta("filings", 0)
		ball.set_meta("thorn_bonus", maxf(float(ball.get_meta("thorn_bonus")), float(d.get("thorn_bonus", 30.0)) * STEEL_MUL))
		ball.set_meta("thorns", int(ball.get_meta("thorns")) + 2)
		if host.has_method("on_steel_thorn"):
			host.on_steel_thorn(ball, board.center_of(p))
	# v6.0：麻雀搭便車（黏液）、超重震波、滑道接駁全部移除
	# 蛇「氣流掃蕩」／長頸鹿「沿途點名」：貼著弧面或脖子滑過就掃動相鄰動物
	if String(p["id"]) == "snake" or String(p["id"]) == "giraffe":
		_swat(ball, p)
	# 烏龜「吃鐵變長」：吃到的鐵屑每 2 片把板子加長一級（最多 2 級，見 board.grow_bar）
	if String(p["id"]) == "turtle" and int(ball.get_meta("filings")) >= 2:
		var n := int(ball.get_meta("filings")) / 2
		ball.set_meta("filings", int(ball.get_meta("filings")) - n * 2)
		var grew := 0
		for k in n:
			if board.grow_bar(int(p["idx"]), 1):
				grew += 1
		if grew > 0:
			if host.has_method("on_turtle_grow"):
				host.on_turtle_grow(ball, board.center_of(p), roundi(float(int(d["w"])) * float(p["len_mul"])))
			# 承重震波：變長同時把板子撐開，擠掉旁邊的鐵屑
			_shockwave(ball, board.raw_center_of(p))


# 超重震波：半徑 1 格內的零件各補一次聲勢（同一顆球同一個零件只震一次）
func _shockwave(ball: RigidBody2D, ctr: Vector2) -> void:
	var used: Dictionary = ball.get_meta("shock_used", {})
	if used.is_empty() and not ball.has_meta("shock_used"):
		ball.set_meta("shock_used", used)
	var rad := SHOCK_R * float(G.GS) * G.CELL
	for q in board.parts:
		if not board.alive(q):
			continue
		var key := int(q.get("idx", -1))
		if used.has(key):
			continue
		if board.raw_center_of(q).distance_to(ctr) > rad:
			continue
		used[key] = true
		score.add_combo(1)
		ball.set_meta("raw", float(ball.get_meta("raw")) + 8.0)
	ball.set_meta("shock_used", used)
	if host.has_method("on_shockwave"):
		host.on_shockwave(ball, ctr, rad)


# v6.0：滑道接駁（兩隻滑道動物 1.2 秒內相接就打 ×1.25）已移除。
# 保留函式簽名讓舊呼叫點不必全改，但什麼都不做。
func _note_slide(_ball: RigidBody2D) -> void:
	pass


# v6.0 搬運連段：被動物搬一次就 +1（上限 6），落地聲勢乘 1.2^n
func _add_carry(ball: RigidBody2D) -> void:
	var n := mini(CARRY_CAP, int(ball.get_meta("move_n")) + 1)
	ball.set_meta("move_n", n)
	if host.has_method("on_carry_chain"):
		host.on_carry_chain(ball, n, pow(CARRY_MUL, n))


# 這顆球目前的搬運倍率
func carry_mul(ball: RigidBody2D) -> float:
	return pow(CARRY_MUL, mini(CARRY_CAP, int(ball.get_meta("move_n"))))


# 音爆：小豬被環境（加速道、冰面、旋轉體）甩到突破門檻時的畫面回饋＋接力，每球一次，不生球（v5.0 修正④）。
# 只在吃到大衝量之後檢查，不每幀比速度；動物固定甩出的不算（v5.0 修正②）。
func _sonic_step(ball: RigidBody2D) -> void:
	if ball.freeze or bool(ball.get_meta("boom_done", false)):
		return
	if int(ball.get_meta("hits")) < 1:
		return
	var sp := ball.linear_velocity.length()
	if sp < SONIC_MIN:
		return
	var t := float(ball.get_meta("life"))
	if t - float(ball.get_meta("boom_t")) < SONIC_CD:
		return
	ball.set_meta("boom_t", t)
	ball.set_meta("boom_done", true)
	if host.has_method("on_sonic"):
		host.on_sonic(ball, ball.position, sp)
	# v5.0 修正④：音爆不再「分裂出殘影球」——玩家連續兩次反映「憑空多一顆小豬」，
	# 這裡改成純視覺＋聲勢回饋（每球一次），速度照樣保留，不再新增任何球體。
	score.add_combo(2)


# 把球從洞口吐回場上（蛤蜊珍珠／電鰻跳電逃脫／鯨魚噴泉）
#   spit: same＝原洞口上方｜land＝陸地區中央｜sky＝天空區
func _spit_back(ball: RigidBody2D, rp: Dictionary, pid: String = "") -> void:
	ball.set_meta("settled", false)
	ball.set_meta("depth", int(ball.get_meta("depth")) + 1)
	var where := String(rp.get("spit", "same"))
	var tx := clampf(ball.position.x, G.FX0 + 90.0, G.FX1 - 90.0)
	var ty := G.LAND_Y - 40.0
	match where:
		"land":
			tx = (G.FX0 + G.FX1) * 0.5
			ty = G.FIELD_BOTTOM - 260.0
		"sky":
			tx = lerpf(ball.position.x, (G.FX0 + G.FX1) * 0.5, 0.4)
			ty = G.FY0 + 150.0
	ball.global_position = Vector2(tx, ty)
	var up := Vector2(0.0, -1.0).rotated(randf_range(-0.22, 0.22))
	ball.linear_velocity = up * 880.0 * G.BALL_SPEED
	ball.angular_velocity = 0.0
	# v5.0 蛤蜊「珍珠吐出」：裹成珍珠豬往上吐，反彈力 ×1.5，之後每撞動物偷抄一次洞口聲勢
	if pid == "clam":
		ball.linear_velocity *= 1.5
		ball.set_meta("pearl", true)
		ball.set_meta("pearl_pts", float(rp.get("pts", 90.0)))
		if host.has_method("on_pearl_spit"):
			host.on_pearl_spit(ball, Vector2(tx, ty))
	# v5.0 鯨魚「永動噴泉」：噴回天空時留下 whale_spit 讓海豚再接力（v6.0：濕透已移除）
	if pid == "whale":
		ball.set_meta("whale_spit", true)
		if host.has_method("on_whale_fountain"):
			host.on_whale_fountain(ball, Vector2(tx, ty))
	if host.has_method("on_pocket_spit"):
		host.on_pocket_spit(ball, Vector2(tx, ty), where)


# v5.0 鸚鵡「雙吼」：0.4 秒後以鸚鵡所在位置再吼一次（連擊照算，不重播點數）
func _echo_roar_late(ball: RigidBody2D, p: Dictionary, sd: Dictionary) -> void:
	if not is_instance_valid(ball) or not board.alive(p):
		return
	var n := maxi(1, alive_count())
	var at: Vector2 = board.center_of(p)
	# 等 0.4 遊戲秒：數物理步，不用計時器（計時器跟著畫面幀跑，速率不同會差一兩步）
	var due := step_n + roundi(0.4 * float(M.STEPS))
	while step_n < due and is_instance_valid(ball):
		await get_tree().physics_frame
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")) or not board.alive(p):
		return
	score.add_combo(int(sd.get("roar", 2)) * n)
	if host.has_method("on_roar"):
		host.on_roar(ball, p, int(sd.get("roar", 2)) * n)
	if host.has_method("on_echo_second_roar"):
		host.on_echo_second_roar(at)


# =====================================================================
# v5.0 第二批：天空區 9 隻的跨物種交互
#   麻雀 黏著搭便車／受驚救球｜鸚鵡 雙吼、模仿 ×接力｜啄木鳥 拆樁掉鐵屑／空啄補刀
#   蜂鳥 音爆推進／甩電球·甩膠｜孔雀 生態加成／慢球掉羽｜蝙蝠 智慧回聲／共振導引
#   老鷹 魚腥磁吸／慢球養蠱｜貓頭鷹 魔法重觸發／協同瞄準｜雁群 滑道接駁／風吹散羽
# =====================================================================
const AURA_TICK := 0.25          # 養蠱／掉羽的結算間隔
const PEACOCK_BIRD_STEP := 0.05  # 每多一種鳥類，×接力 再 +0.05
const GLUE_R := 1.0              # 蜂鳥、倉鼠甩膠：動物佔格框外幾格（見 _near_body）
const SCATTER_R := 1.6           # 雁群吹散麻雀的觸發半徑（格）


# 貓頭鷹光環：回傳覆蓋這個零件的貓頭鷹（沒有就空字典）
func _focus_of(p: Dictionary) -> Dictionary:
	var pr: Rect2 = board.raw_rect_of(p)
	for t in board.parts:
		if not board.alive(t) or int(t["layer"]) != DB.L_TOP:
			continue
		var td: Dictionary = DB.def(String(t["id"]))
		if String(td["eff"]) != "focus":
			continue
		if (board.raw_rect_of(t) as Rect2).intersects(pr):
			return t
	return {}


# 貓頭鷹「魔法重觸發」：被光環罩住的動物，效果額外結算一次（每球每隻限一次）
func _owl_repeat(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> void:
	if bool(p.get("seed", false)):
		return
	if _focus_of(p).is_empty():
		return
	var used: Dictionary = ball.get_meta("owl_used")
	if used.has(idx):
		return
	used[idx] = true
	ball.set_meta("owl_used", used)
	ball.set_meta("depth", int(ball.get_meta("depth")) + 1)
	ball.set_meta("replay", true)
	_part_effect(ball, p, d, idx)
	ball.set_meta("replay", false)
	ball.set_meta("depth", maxi(0, int(ball.get_meta("depth")) - 1))
	if host.has_method("on_owl_repeat"):
		host.on_owl_repeat(ball, board.center_of(p))


# 蝙蝠「協同瞄準」：光環裡有蝙蝠時，蝙蝠改咬光環內價值最高的動物
func _focus_best(ball: RigidBody2D, idx: int) -> Vector2:
	var best := Vector2.ZERO
	var best_v := -1.0
	for t in board.parts:
		if not board.alive(t) or int(t["layer"]) != DB.L_MID:
			continue
		if int(t["idx"]) == idx or bool(t.get("seed", false)):
			continue
		if _focus_of(t).is_empty():
			continue
		var td: Dictionary = DB.def(String(t["id"]))
		var val := float(td.get("pts", 0.0)) + float(td.get("cost", 0.0)) * 0.05
		if val > best_v:
			best_v = val
			best = board.raw_center_of(t)
	return best


# 這顆球身上有沒有正在養蠱／掉羽的計時（回傳 true＝這一格時間到，該結算）
func _aura_due(ball: RigidBody2D, key: String) -> bool:
	var t := float(ball.get_meta("life"))
	var marks: Dictionary = ball.get_meta("aura_marks")
	var last := float(marks.get(key, -99.0))
	if t - last < AURA_TICK:
		return false
	marks[key] = t
	ball.set_meta("aura_marks", marks)
	return true


# 每幀的光環結算：老鷹養蠱、孔雀掉羽、長頸鹿磨脖子
# v6.0：原本要「黏液慢球」才啟動，黏液移除後改成看球速——慢球（< SLOW_BALL_SPD）就會被餵
const SLOW_BALL_SPD := 320.0


func _aura_tick(ball: RigidBody2D) -> void:
	if ball.linear_velocity.length() > SLOW_BALL_SPD * G.BALL_SPEED:
		return
	_giraffe_tick(ball)
	for p in board.parts:
		if not board.alive(p):
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		var eff := String(d["eff"])
		var c: Vector2 = board.raw_center_of(p)
		if eff == "catch":
			# 老鷹：光環內每 0.25 秒 +5 聲勢 / +1 接力
			var rad := float(d.get("r", 72.0))
			if ball.position.distance_to(c) <= rad:
				if _aura_due(ball, "eagle_" + str(int(p["idx"]))):
					ball.set_meta("raw", float(ball.get_meta("raw")) + 5.0)
					score.add_combo(1)
					if host.has_method("on_eagle_feed"):
						host.on_eagle_feed(ball, c)
		elif String(p["id"]) == "peacock":
			# 孔雀：慢球停在旁邊，每 0.25 秒掉一根尾羽 +6 聲勢
			if ball.position.distance_to(c) <= float(G.GS) * G.CELL * 1.2:
				if _aura_due(ball, "pea_" + str(int(p["idx"]))):
					ball.set_meta("raw", float(ball.get_meta("raw")) + 6.0)
					if host.has_method("on_peacock_feather"):
						host.on_peacock_feather(ball, c)


# 孔雀「生態加成」：場上每多一種不同的鳥類，×接力 再 +0.05
const BIRDS := ["sparrow", "parrot", "woodpecker", "hummingbird", "peacock", "bat", "eagle", "owl", "geese"]


func peacock_species_bonus() -> float:
	var seen: Dictionary = {}
	for p in board.parts:
		if not board.alive(p) or bool(p.get("seed", false)):
			continue
		var pid := String(p["id"])
		if BIRDS.has(pid):
			seen[pid] = true
	return 1.0 + PEACOCK_BIRD_STEP * float(maxi(0, seen.size() - 1))


# q 的中心在不在 p 的「周圍 cells 格」裡：從 p 的佔格框邊緣量起。
# 從中心量的話，大隻動物自己的身體就佔掉整個範圍，緊鄰的動物也碰不到
func _near_body(p: Dictionary, q: Dictionary, cells: float) -> bool:
	var r: Rect2 = board.raw_rect_of(p)
	var c: Vector2 = board.raw_center_of(q)
	return c.distance_to(c.clamp(r.position, r.end)) <= cells * float(G.GS) * G.CELL + 0.01


# v6.0：蜂鳥／倉鼠甩膠、動物沾膠的機制隨黏液一起移除（難度減法）
func _splat_glue(_p: Dictionary) -> int:
	return 0


func _glue_touch(_ball: RigidBody2D, _p: Dictionary) -> void:
	pass


# 雁群「風吹散羽」：背著麻雀的球穿過雁群，麻雀被吹散、各自撞一下附近的動物
func _scatter_sparrows(ball: RigidBody2D, at: Vector2) -> void:
	var n := int(ball.get_meta("carry"))
	if n <= 0:
		return
	ball.set_meta("carry", 0)
	var r := SCATTER_R * float(G.GS) * G.CELL
	var hit := 0
	for q in board.parts:
		if not board.alive(q) or int(q["layer"]) != DB.L_MID or bool(q.get("seed", false)):
			continue
		if hit >= n:
			break
		if board.raw_center_of(q).distance_to(at) <= r:
			hit += 1
			score.add_combo(2)
			ball.set_meta("raw", float(ball.get_meta("raw")) + 8.0)
	if hit > 0:
		if host.has_method("on_scatter"):
			host.on_scatter(ball, at, hit)



# v6.0：蝙蝠原本靠「會給狀態的動物」導航，狀態移除後這段不再使用（保留函式避免舊呼叫點報錯）
func _state_part(_ball: RigidBody2D, _idx: int, _kind: String) -> Vector2:
	return Vector2.ZERO


# =====================================================================
# v5.0 第三批：陸地區 14 隻的跨物種交互
#   刺蝟 流星錘／鋼刺｜犰狳 硬殼電容／拆樁共振｜烏龜 吃鐵變長／承重震波
#   犀牛 正面衝鋒／音爆拆遷｜蛇 滑道接駁／氣流掃蕩｜袋鼠 寶貝回送／空中接力
#   猴子 智慧傳球／黏液手滑｜倉鼠 受驚狂奔／馬達發電｜獅子 恐懼鏈引擎
#   大象 超重砲口／水砲連發｜長頸鹿 滑道主幹／沿途點名｜兔子 血脈繼承／受驚生子
#   鼴鼠 碎樁開洞／魚腥標記｜蝸牛 黏液起點／受驚縮殼
# =====================================================================
const SWAT_R := 1.0            # 蛇氣流掃蕩半徑（格，含緊鄰的鄰居）
const WET_SPLASH_R := 1.5      # 大象水砲：動物佔格框外幾格（見 _near_body）
const MOLE_HOLES := 3          # 鼴鼠每關最多多開幾個洞

var digs: Array = []           # 鼴鼠挖出來的臨時洞口（世界座標，每關開始時清空）


# 鐵樁碎掉時的連鎖（拆樁共振、鋼刺升級、鼴鼠開洞）
func _on_stone_break(pos: Vector2) -> void:
	# 犰狳／烏龜（硬殼）：同步跳 +8 聲勢
	var shells := 0
	for p in board.parts:
		if not board.alive(p) or not _has_tag(DB.def(String(p["id"])), "shell"):
			continue
		shells += 1
		p["res_t"] = float(Time.get_ticks_msec()) * 0.001
	if shells > 0:
		var cur := active_ball()
		if cur != null:
			cur.set_meta("raw", float(cur.get_meta("raw")) + 8.0 * float(shells))
		if host.has_method("on_shell_resonance"):
			host.on_shell_resonance(pos, shells)
	# 刺蝟：附近鐵樁碎裂 → 背刺升級鋼刺（獎勵 ×3，每隻只升級一次）
	for p in board.parts:
		if not board.alive(p) or String(p["id"]) != "hedgehog" or bool(p.get("steel", false)):
			continue
		if board.raw_center_of(p).distance_to(pos) <= 3.0 * float(G.GS) * G.CELL:
			p["steel"] = true
			p["thorn_bonus"] = float(DB.def(String(p["id"])).get("thorn_bonus", 30.0)) * STEEL_MUL
			if host.has_method("on_steel_upgrade"):
				host.on_steel_upgrade(board.center_of(p))
	# 鼴鼠：碎樁原位免費挖一個臨時洞口（每關上限 3 個）
	if digs.size() < MOLE_HOLES and _has_mole():
		digs.append(pos)
		if host.has_method("on_mole_dig"):
			host.on_mole_dig(pos, digs.size())


func _has_mole() -> bool:
	for p in board.parts:
		if board.alive(p) and String(p["id"]) == "mole":
			return true
	return false


# 這顆球現在是哪一顆（鼴鼠共振要灌聲勢用）：優先取「不是分身」的那顆
func active_ball() -> RigidBody2D:
	var best: RigidBody2D = null
	for b in balls:
		if not is_instance_valid(b) or bool(b.get_meta("settled")):
			continue
		if best == null or int(b.get_meta("splits")) < int(best.get_meta("splits")):
			best = b
	return best


# v6.0 大象「象鼻重擊」：撞上象鼻的當下，把象鼻前方 1.5 格內的鐵樁直接震碎
# （原本是「超重 5 秒後撞硬物才震波」，玩家要記重量，改成看得見的「象鼻橫掃」）
func _elephant_smash(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	var c: Vector2 = board.raw_center_of(p)
	var nose: Vector2 = c + face_vec(p, d) * (float(G.CELL) * 0.5)
	var r := 1.5 * float(G.GS) * G.CELL
	var hit_idx: Array = []
	var hit_pos: Array = []
	for q in board.parts:
		if not board.alive(q) or not bool(q.get("seed", false)) or not q.has("hp"):
			continue
		if board.raw_center_of(q).distance_to(nose) > r:
			continue
		hit_idx.append(int(q["idx"]))
		hit_pos.append(board.raw_center_of(q))
	var n := 0
	for k in hit_idx.size():
		board.damage_peg(int(hit_idx[k]), 99)
		n += 1
		_on_stone_break(hit_pos[k])
	if n > 0:
		ball.set_meta("filings", int(ball.get_meta("filings")) + n * 2)
		_shockwave(ball, nose)
		if host.has_method("on_demolish"):
			host.on_demolish(ball, nose, n)


# 犀牛「音爆拆遷」：音爆球從正面撞上 → 震碎周圍 1.5 格所有鐵樁並噴鐵屑
# （v6.0：超重條件已移除，只剩音爆）
func _rhino_demolish(ball: RigidBody2D, p: Dictionary) -> void:
	if not bool(ball.get_meta("boom_done", false)):
		return
	var c: Vector2 = board.raw_center_of(p)
	var r := 1.5 * float(G.GS) * G.CELL
	var hit_idx: Array = []
	var hit_pos: Array = []
	for q in board.parts:
		if not board.alive(q) or not bool(q.get("seed", false)) or not q.has("hp"):
			continue
		if board.raw_center_of(q).distance_to(c) > r:
			continue
		hit_idx.append(int(q["idx"]))
		hit_pos.append(board.raw_center_of(q))
	var n := 0
	for k in hit_idx.size():
		board.damage_peg(int(hit_idx[k]), 99)
		n += 1
		_on_stone_break(hit_pos[k])
	if n > 0:
		ball.set_meta("filings", int(ball.get_meta("filings")) + n * 2)
		_shockwave(ball, c)
		if host.has_method("on_demolish"):
			host.on_demolish(ball, c, n)


# 蛇「氣流掃蕩」：球貼著弧面滑過，隔空掃動相鄰 0.5 格的動物各觸發 1 次聲勢
func _swat(ball: RigidBody2D, p: Dictionary) -> void:
	var used: Dictionary = ball.get_meta("swat_used", {})
	var key := int(p["idx"])
	if used.has(key):
		return
	used[key] = true
	ball.set_meta("swat_used", used)
	var c: Vector2 = board.raw_center_of(p)
	var r := SWAT_R * float(G.GS) * G.CELL + 12.0
	var n := 0
	var add := 0.0
	for q in board.parts:
		if not board.alive(q) or int(q["layer"]) != DB.L_MID or bool(q.get("seed", false)) or is_same(q, p):
			continue
		if board.raw_center_of(q).distance_to(c) > r:
			continue
		var qd: Dictionary = DB.def(String(q["id"]))
		add += float(qd.get("pts", 0.0)) * SC.HIT_SCALE * 0.5
		n += 1
	if n > 0:
		ball.set_meta("raw", float(ball.get_meta("raw")) + add)
		if host.has_method("on_swat"):
			host.on_swat(ball, c, n, add)


# 貓頭鷹以外的「慢球養分」：長頸鹿脖子上的黏液球每 0.25 秒 +4，並沿途點名貼著脖子的小動物
func _giraffe_tick(ball: RigidBody2D) -> void:
	for p in board.parts:
		if not board.alive(p) or String(p["id"]) != "giraffe":
			continue
		var d: Dictionary = DB.def("giraffe")
		var half := PG.bar_half(d)
		var c: Vector2 = board.raw_center_of(p)
		var axis := Vector2.RIGHT.rotated(deg_to_rad(float(int(p.get("rot", 0)))))
		var rel := ball.position - c
		var along := clampf(rel.dot(axis), -half, half)
		var dist := (rel - axis * along).length()
		if dist > PG.bar_radius(d) + float(ball.get_meta("br")) + 26.0:
			continue
		# v6.0：慢球（速度在 _aura_tick 檢查）每 0.25 秒 +4；黏液條件已移除
		if _aura_due(ball, "gir_" + str(int(p["idx"]))):
			ball.set_meta("raw", float(ball.get_meta("raw")) + 4.0)
			if host.has_method("on_giraffe_grind"):
				host.on_giraffe_grind(ball, c)
		_swat(ball, p)


# =====================================================================
# v5.0 第四批：海洋區 10 隻
#   海膽 濕刺雙用／養肥終點｜螃蟹 橫向控球／武器投擲｜海豚 補濕救球／鯨魚接力
#   沙丁魚 雙狀態核心／魚群回游｜企鵝 超導冰球／接力轉聲勢｜河馬 合體壓縮爐／吞吐發酵
#   蛤蜊 珍珠吐出｜海星 拆分炸彈｜電鰻 全場感電／跳電逃脫｜鯨魚 永動噴泉
# =====================================================================
const URCHIN_POCKET_STEP := 0.1   # 每隻海膽讓海洋洞口 ×接力 +0.1
const HIPPO_FER_T := 0.2           # 河馬吞吐發酵的間隔
const HIPPO_FER_MUL := 1.15        # 每次 +15% 目前聲勢
const HIPPO_VAC_R := 86.0          # 河馬吸塵器半徑（魚腥 ×2）
const EEL_CHAIN_CELLS := 1.5       # 電鰻串聯半徑（格）


func urchin_count() -> int:
	var n := 0
	for p in board.parts:
		if board.alive(p) and String(p["id"]) == "urchin":
			n += 1
	return n


# 海膽「養肥終點」：海洋區每個洞口進站的 ×接力 多 +0.1／隻
func urchin_pocket_bonus() -> float:
	return 1.0 + URCHIN_POCKET_STEP * float(urchin_count())


# 螃蟹「橫向控球」：最近的終點站動物（shape＝zone）或河馬；穿過型的沙丁魚群、企鵝也在下層，但不是洞口
func crab_aim(ball: RigidBody2D) -> Vector2:
	var best: Vector2 = Vector2.INF
	var bd := 1e9
	for p in board.parts:
		if not board.alive(p):
			continue
		var pd: Dictionary = DB.def(String(p["id"]))
		var is_pocket := String(pd["shape"]) == "zone"
		var is_hippo := String(p["id"]) == "hippo"
		if not is_pocket and not is_hippo:
			continue
		var c: Vector2 = board.raw_center_of(p)
		var dist := ball.position.distance_to(c)
		# 洞口只在海洋列才當目標（螃蟹自己在海區，往下丟才進得了站）
		if is_pocket and DB.region_at_row(int(p["cy"])) != "sea":
			continue
		if dist < bd:
			bd = dist
			best = c
	return best


# 螃蟹丟出的起手位置與方向。dir 是 catch_dir 給的隨機左右（帶一點往上）。
#   有目標就丟向目標那一側，起手位置也在同一側（不然小豬會撞到螃蟹自己彈回來）；
#   那一側有牆或別的動物、放不下小豬就改丟另一側；兩側都放不下就從小豬現在的位置往上拋。
func _crab_throw(ball: RigidBody2D, p: Dictionary, dir: Vector2) -> Dictionary:
	var br := float(ball.get_meta("br"))
	var ctr: Vector2 = board.raw_center_of(p)
	var aim := crab_aim(ball)
	var side := signf(dir.x)
	if aim != Vector2.INF and not is_equal_approx(aim.x, ctr.x):
		side = signf(aim.x - ctr.x)
	for s in [side, -side]:
		var out := Vector2(absf(dir.x) * s, dir.y)
		var spot := ctr + out * (part_extent(p, out) + br + 3.0)
		if not board.spot_free(spot, br, int(p["idx"])):
			continue
		if aim != Vector2.INF and s == side:
			var dd := (aim - spot).normalized()
			out = Vector2(maxf(absf(dd.x), 0.94) * s, clampf(dd.y, -0.14, 0.14)).normalized()
			if host.has_method("on_crab_aim"):
				host.on_crab_aim(ball, aim)
		return {"spot": spot, "dir": out}
	return {"spot": ball.position, "dir": Vector2.UP}


# v6.0：海豚的「魚腥導向」與沙丁魚「魚群回游（再乘一次 ×1.12）」都移除。
# 沙丁魚只保留穿過時的基本 ×接力 1.12（在 _apply_fields 的 boost 分支）。
func _sardine_school(_ball: RigidBody2D, _d: Dictionary, _idx: int) -> void:
	pass


# 企鵝「接力轉聲勢」：經過時把目前每一層接力換成 +5 聲勢（接力本身不消耗）
func _penguin_relay_pts(ball: RigidBody2D, at: Vector2) -> void:
	var layers := float(score.relay())
	if layers <= 1.0:
		return
	var add := 5.0 * layers
	ball.set_meta("raw", float(ball.get_meta("raw")) + add)
	if host.has_method("on_penguin_relay"):
		host.on_penguin_relay(ball, at, add)


# 河馬「吞吐發酵」：含住期間每 0.2 秒 +15% 聲勢
# v6.0：合體壓縮爐（把附近小豬揉成一隻、合體層數）已移除，河馬只負責發酵＋呸出去
func _hippo_furnace(ball: RigidBody2D, pi: int, delta: float) -> void:
	if pi < 0 or pi >= board.parts.size():
		return
	var p: Dictionary = board.parts[pi]
	if not p.has("id"):
		return
	if String(p["id"]) != "hippo" or not board.alive(p):
		return
	var ctr: Vector2 = board.center_of(p)
	# 發酵：每 0.2 秒 +15% 目前聲勢
	var h: Dictionary = ball.get_meta("hold")
	var fer := float(h.get("fer", 0.0)) + delta
	if fer >= HIPPO_FER_T:
		h["fer"] = fmod(fer, HIPPO_FER_T)
		ball.set_meta("hold", h)
		ball.set_meta("raw", float(ball.get_meta("raw")) * HIPPO_FER_MUL)
		if host.has_method("on_hippo_ferment"):
			host.on_hippo_ferment(ball, ctr)
	else:
		h["fer"] = fer
		ball.set_meta("hold", h)


# 蛤蜊「珍珠吐出」：珍珠豬之後每撞一隻動物都再抄 1 次進站洞口的基礎聲勢
func _pearl_points(ball: RigidBody2D) -> float:
	if not bool(ball.get_meta("pearl", false)):
		return 0.0
	return float(ball.get_meta("pearl_pts"))


# v6.0：電鰻「全場感電」隨黏／濕狀態一起移除，進站只給自己的倍率與接力
func _eel_chain(_ball: RigidBody2D, _ctr: Vector2) -> int:
	return 0


# 海星「拆分炸彈」：進站再生 1 顆援軍（v6.0：合體巨豬按層數加生的規則已移除）
func _star_burst(ball: RigidBody2D, at: Vector2) -> int:
	var count := 1
	var made := 0
	for k in count:
		if balls.size() >= MAX_BALLS:
			break
		var spread := float(k) - float(count - 1) * 0.5
		var child := spawn(at + Vector2(spread * 26.0, -20.0),
			Vector2(spread * 150.0, -420.0 * G.BALL_SPEED),
			Color("#ffb3c1"), int(ball.get_meta("splits")) + 1, {}, String(ball.get_meta("btype")))
		if child == null:
			break
		child.set_meta("filings", int(ball.get_meta("filings")))
		made += 1
	if made > 0 and host.has_method("on_star_burst"):
		host.on_star_burst(ball, at, made)
	return made


# 零件效果（同一隻動物對同一顆球只觸發一次），依資料的 eff 分派，不看動物 id。
#   p＝提供位置／旋轉的盤面零件，d＝提供效果參數的資料
# =====================================================================
func _part_effect(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> void:
	# v5.0 防死鎖：連鎖遞迴超過 3 層就停止再觸發（鸚鵡學獅子、兩隻鸚鵡互學…）
	if int(ball.get_meta("depth")) > TRIGGER_DEPTH:
		return
	var eff := String(d["eff"])
	if eff == "mult":
		# v5.0：孔雀開屏改成「×接力」獨立乘算（每顆球合計限 relay_cap 次，所有孔雀共用）
		if d.has("relay_mul"):
			var cap := int(d.get("relay_cap", 2))
			var kn := int(ball.get_meta("peacock_used", 0))
			if kn < cap:
				ball.set_meta("peacock_used", kn + 1)
				# v5.0 孔雀「生態加成」：場上每多一種鳥類，這次開屏再多 +0.05
				var species := peacock_species_bonus()
				score.add_relay_mul(float(d["relay_mul"]) * species)
				if host.has_method("on_relay_mul"):
					host.on_relay_mul(ball, score.relay_mul, board.center_of(p))
				if species > 1.0 and host.has_method("on_peacock_ecology"):
					host.on_peacock_ecology(ball, board.center_of(p), species)
		else:
			score.ball_mult = minf(score.mult_cap, score.ball_mult * float(d.get("mult_step", 1.4)))
			if host.has_method("on_ball_mult"):
				host.on_ball_mult(ball, score.ball_mult)
	elif eff == "split":
		if randf() < float(d["p"]) and int(ball.get_meta("splits")) < 2:
			# 物理回呼中不能直接新增節點，延後到下一幀
			call_deferred("_split_late", ball)
	elif eff == "kick" or eff == "swing" or eff == "wheel":
		# 主動彈射／機械裝置：沿撞擊方向再給一股衝量，把球彈離原位
		var dir: Vector2 = (ball.position - board.raw_center_of(p))
		if dir.length() < 4.0:
			dir = Vector2(0.0, -1.0)
		dir = dir.normalized()
		if eff == "swing":
			var tan := Vector2(-dir.y, dir.x)
			ball.linear_velocity += (tan * 260.0 + dir * 120.0) * G.BALL_SPEED
		elif eff == "wheel":
			var tan2 := Vector2(-dir.y, dir.x)
			var sgn := 1.0 if int(p.get("spin", 1)) >= 0 else -1.0
			ball.linear_velocity += (tan2 * 220.0 * sgn + dir * 90.0) * G.BALL_SPEED
			# v6.0：倉鼠的「帶電三連電球／黏液甩膠」已移除，滾輪只負責甩球
			# 旋轉體是「真的被甩到」的物理碰撞，保留音爆判定；動物固定甩出（象鼻／踢／躍起／俯衝）不再判
			_sonic_step(ball)
		else:
			ball.linear_velocity += dir * float(d.get("kick", 400.0)) * impulse(ball)
	elif eff == "leap":
		# 海豚躍起：不管從哪邊撞來，都把球往上拋（水平往遠離海豚的那一側），讓快落地的球回到陸區再撞一輪
		# v5.0 海豚「鯨魚接力」：鯨魚噴回天空的球路過海豚時再被頂一次
		if bool(ball.get_meta("whale_spit", false)):
			ball.set_meta("whale_spit", false)
			score.add_combo(3)
			if host.has_method("on_dolphin_relay"):
				host.on_dolphin_relay(ball, board.center_of(p))
		# v6.0：魚腥導向已移除，海豚固定把球往上拋回陸區
		var side := 1.0 if ball.position.x >= board.raw_center_of(p).x else -1.0
		ball.linear_velocity = Vector2(side * 160.0 * G.BALL_SPEED + ball.linear_velocity.x * 0.3, -float(d.get("leap", 780.0)) * impulse(ball))
		if host.has_method("on_leap"):
			host.on_leap(ball, board.center_of(p))
	elif eff == "portal":
		call_deferred("_portal_late", ball, idx)
	elif eff == "rotor":
		var tangent := Vector2(-ball.linear_velocity.y, ball.linear_velocity.x).normalized()
		var spin := 1.0 if int(p.get("spin", 1.0)) >= 0 else -1.0
		ball.linear_velocity += tangent * 210.0 * spin * G.BALL_SPEED
		# v6.0：蜂鳥的「帶電三連電球／黏液濺射」已移除，旋翼只負責甩球
	elif eff == "thorn":
		# 帶刺（刺蝟）：之後 thorn_n 次撞石頭（園方鐵樁）多削耐久，撞碎時再加 thorn_bonus（鋼刺刺蝟的值記在盤面零件上）
		ball.set_meta("thorns", maxi(int(ball.get_meta("thorns")), int(d.get("thorn_n", 3))))
		var tbonus := float(p.get("thorn_bonus", d.get("thorn_bonus", 30.0)))
		ball.set_meta("thorn_bonus", maxf(float(ball.get_meta("thorn_bonus")), tbonus))
		if host.has_method("on_thorn"):
			host.on_thorn(ball, int(ball.get_meta("thorns")))
	elif eff == "charge":
		# 衝撞：不管從哪邊撞來，一律朝動物面對的方向推出去（蝙蝠回聲定位：推向最近、還沒碰過的動物）
		var cdir := charge_dir(ball, p, d, idx)
		if cdir != Vector2.ZERO:
			ball.linear_velocity = cdir * float(d.get("kick", 650.0)) * impulse(ball) * (1.0 + charge_mul)
			if charge_combo > 0:
				score.add_combo(charge_combo)
			if host.has_method("on_charge"):
				host.on_charge(ball, p, d, cdir)
		# v5.0 犀牛「音爆拆遷」：超重／音爆球從正面撞上 → 震碎周圍 1.5 格鐵樁
		if String(p["id"]) == "rhino":
			_rhino_demolish(ball, p)
	elif eff == "guide":
		# 導引：沿著動物的長軸滑到底（凍結＋手動擺位，跟軌道同一招），物理回呼裡不能凍結，延後一幀
		if int(p.get("cw", 0)) > 0 and String(DB.def(String(p["id"]))["shape"]) == "rect":
			call_deferred("_guide_late", ball, idx, d)
	elif eff == "roar":
		# 吼叫（獅子）：場上每一顆小豬都連擊 +roar（連擊是同一投共用，所以＝roar × 場上球數）
		var n_live := maxi(1, alive_count())
		score.add_combo(int(d.get("roar", 2)) * n_live)
		if host.has_method("on_roar"):
			host.on_roar(ball, p, int(d.get("roar", 2)) * n_live)
		# v5.0 獅吼：全盤動物（天空／陸地／海洋）一起嚇到亂跑，各自搬到同區隨機空格；
		# 等球結算時再由 restore_homes() 全部放回原位。物理回呼裡不能搬身體，延後一幀。
		if not _scramble_pending:
			_scramble_pending = true
			call_deferred("_scramble_late", idx)
		if host.has_method("on_roar_scramble"):
			host.on_roar_scramble(board.center_of(p))
	elif eff == "catch":
		# 接住再丟：物理回呼裡不能凍結球，延後到下一幀
		if int(ball.get_meta("catches")) < CATCH_MAX:
			# v6.0 大象「象鼻重擊」：撞上象鼻的當下就把前方 1.5 格內的鐵樁震碎（不再靠超重 5 秒）
			if String(p["id"]) == "elephant":
				_elephant_smash(ball, p, d)
			call_deferred("_catch_late_ref", weakref(ball), idx, d)
	elif eff == "croc":
		# 鱷魚（v4.70，陸／海）：陸＝咬住翻滾甩出，海＝浮水斜坡（速度 ×ramp_mul、往上導，見 ramp_up）
		if DB.region_at_row(int(p["cy"])) == "sea":
			var cv := ball.linear_velocity
			if cv.length() > 8.0:
				ball.linear_velocity = ramp_up(cv, absf(float(d.get("ramp_deg", 15.0))),
					ball.position.x - board.raw_center_of(p).x) * float(d.get("ramp_mul", 1.35))
			if host.has_method("on_croc_ramp"):
				host.on_croc_ramp(ball, board.center_of(p))
		else:
			if int(ball.get_meta("catches")) < CATCH_MAX:
				call_deferred("_catch_late_ref", weakref(ball), idx, d)
	elif eff == "hop":
		# 青蛙：被撞先拿 +hop_pts，再朝面向跳 hop_cells 格（每關 hop_max 次）
		var hb := float(d.get("hop_pts", 15.0))
		ball.set_meta("raw", float(ball.get_meta("raw")) + hb)
		if host.has_method("on_frog_hop"):
			host.on_frog_hop(ball, board.center_of(p), hb)
		if int(p.get("hops", 0)) < int(d.get("hop_max", 3)):
			call_deferred("_hop_late", idx, d)
	elif eff == "shell":
		call_deferred("_shell_late", ball, idx, d)
	elif eff == "dive":
		# 翠鳥（空／海）：撞到當下直接改速度（不接住）。空＝往下 dive、接力 +dive_combo，海＝往上 launch；水平速度留 1/4
		if DB.region_at_row(int(p["cy"])) == "sea":
			ball.linear_velocity = Vector2(ball.linear_velocity.x * 0.25,
				-float(d.get("launch", 850.0)) * impulse(ball))
			if host.has_method("on_leap"):
				host.on_leap(ball, board.center_of(p))
		else:
			ball.linear_velocity = Vector2(ball.linear_velocity.x * 0.25,
				float(d.get("dive", 900.0)) * impulse(ball))
			score.add_combo(int(d.get("dive_combo", 2)))
			if host.has_method("on_dive"):
				host.on_dive(ball, board.center_of(p))
	elif eff == "coin":
		# 水獺：每顆球對每隻水獺只給一次代幣，海區比較多；每關上限由 game 端逐隻記帳
		var sea_hit := DB.region_at_row(int(p["cy"])) == "sea"
		var nc := int(d.get("coin_sea", 3)) if sea_hit else int(d.get("coin_hit", 2))
		if host.has_method("on_otter_coin"):
			host.on_otter_coin(ball, idx, nc, int(d.get("coin_cap", 12)))
	elif eff == "carry":
		# 鴨子：接住載著走，放手方向依區域（空＝上、陸＝左右、海＝下）
		if int(ball.get_meta("catches")) < CATCH_MAX:
			# 用 weakref 延後：小豬可能在下一幀前就被清掉（原本直接傳物件會噴 deferred 轉型錯誤）
			call_deferred("_catch_late_ref", weakref(ball), idx, d)
	# 叩叩叩（啄木鳥）：順便削附近最近的一根石頭（園方鐵樁）或可拆的園方設施 peck 點
	if int(d.get("peck", 0)) > 0:
		_peck(ball, p, d)
	# v5.0 跨物種：狀態賦予與共用標籤的物理反應
	_give_states(ball, d)
	_tag_effects(ball, p, d)


func _peck(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	var ctr: Vector2 = board.raw_center_of(p)
	var reach := float(d.get("peck_r", 2.5)) * float(G.GS) * G.CELL
	var best := -1
	var best_d := reach
	for q in board.parts:
		if not board.alive(q) or not bool(q.get("seed", false)) or not q.has("hp"):
			continue
		var dist: float = ctr.distance_to(board.raw_center_of(q))
		if dist <= best_d:
			best_d = dist
			best = int(q["idx"])
	if best < 0:
		# v5.0 啄木鳥「空啄補刀」：附近沒鐵樁，就啄最近的一隻動物，強制再觸發牠的效果 1 次
		_peck_animal(ball, p, ctr, reach)
		return
	var sc: Vector2 = board.center_of(board.parts[best])
	var target: Dictionary = board.parts[best]
	var td: Dictionary = DB.def(String(target["id"]))
	var hp: int = board.damage_peg(best, int(d["peck"]))
	if bool(td.get("hazard", false)):
		# v4.59：也會叩最近的可拆園方設施，拆掉一樣給拆除獎勵
		_hazard_damaged(ball, sc, td, hp)
	elif host.has_method("on_peg_hit"):
		host.on_peg_hit(ball, sc, hp, hp <= 0)
	if host.has_method("on_peck"):
		host.on_peck(ctr, sc)


# v5.0 啄木鳥「空啄補刀」：啄最近的一隻動物，強制再結算牠的效果 1 次（連擊 +2）
func _peck_animal(ball: RigidBody2D, p: Dictionary, ctr: Vector2, reach: float) -> void:
	if int(ball.get_meta("depth")) > TRIGGER_DEPTH:
		return
	var best := -1
	var best_d := reach * 2.0
	for q in board.parts:
		if not board.alive(q) or int(q["layer"]) != DB.L_MID:
			continue
		if bool(q.get("seed", false)) or is_same(q, p):
			continue
		var dist: float = ctr.distance_to(board.raw_center_of(q))
		if dist <= best_d:
			best_d = dist
			best = int(q["idx"])
	if best < 0:
		return
	var tq: Dictionary = board.parts[best]
	var td: Dictionary = DB.def(String(tq["id"]))
	ball.set_meta("depth", int(ball.get_meta("depth")) + 1)
	score.add_combo(2)
	_part_effect(ball, tq, td, best)
	ball.set_meta("depth", maxi(0, int(ball.get_meta("depth")) - 1))
	if host.has_method("on_peck_animal"):
		host.on_peck_animal(ball, ctr, board.center_of(tq))


# =====================================================================
# 荷葉跳（hop，青蛙 v4.70）：朝面向跳 hop_cells 格，滿格卡住就退成半格，再不行就原地留著。
# 物理回呼裡不能搬零件，延後一幀再改盤面。
# =====================================================================
func _hop_late(idx: int, d: Dictionary) -> void:
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p) or String(DB.def(String(p["id"]))["eff"]) != "hop":
		return
	if int(p.get("hops", 0)) >= int(d.get("hop_max", 3)):
		return
	var dir := face_vec(p, d)
	var step := int(d.get("hop_cells", 2)) * G.GS
	var dx := int(round(dir.x * float(step)))
	var dy := int(round(dir.y * float(step)))
	if dx == 0 and dy == 0:
		dy = -step
	var from: Vector2 = board.center_of(p)
	var rot := int(p.get("rot", 0))
	# 每次被撞都算一次跳（跳不動也算），避免卡在牆邊一直刷 +15
	p["hops"] = int(p.get("hops", 0)) + 1
	for k in [1.0, 0.5]:
		var nx := int(p["cx"]) + int(round(float(dx) * float(k)))
		var ny := int(p["cy"]) + int(round(float(dy) * float(k)))
		if nx == int(p["cx"]) and ny == int(p["cy"]):
			continue
		if board.move_to(idx, nx, ny, rot):
			if host.has_method("on_frog_jump"):
				host.on_frog_jump(from, board.center_of(p))
			return


# =====================================================================
# 換殼（shell，寄居蟹 v4.70）：每關第一次被撞，吃掉 3 格內最近的園方設施（封條除外）。
# =====================================================================
func _shell_late(ball: RigidBody2D, idx: int, d: Dictionary) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p) or String(DB.def(String(p["id"]))["eff"]) != "shell":
		return
	if bool(p.get("shelled", false)):
		return
	var ctr: Vector2 = board.raw_center_of(p)
	var reach := float(d.get("shell_r", 3.0)) * float(G.GS) * G.CELL
	var best := -1
	var best_d := reach
	for q in board.parts:
		if not board.alive(q) or not bool(q.get("hazard", false)):
			continue
		if String(q["id"]) == "seal":
			continue
		var dist: float = ctr.distance_to(board.raw_center_of(q))
		if dist <= best_d:
			best_d = dist
			best = int(q["idx"])
	p["shelled"] = true
	var bonus := float(d.get("shell_bare", 10.0))
	var nm := ""
	if best >= 0:
		nm = String(DB.def(String(board.parts[best]["id"]))["name"])
		bonus = float(d.get("shell_pts", 20.0))
		board.remove_idx(best)
	ball.set_meta("raw", float(ball.get_meta("raw")) + bonus)
	if host.has_method("on_shell_eat"):
		host.on_shell_eat(board.center_of(p), nm, bonus)


# =====================================================================
# 接住再丟（catch）：袋鼠、猴子、螃蟹……
#   hold   停留秒數    throw  丟出速度    spread 方向隨機偏移（度）
#   aim    facing（依旋轉角＋face_deg）｜up（往上）｜side（左右擇一）｜random（隨機，不往正下方丟）
#          nearest（v4.64：丟向最近一隻 aim_region 區域的實體夥伴，含拋物線補償；沒有就往正下方丟）
#   throw_combo 丟出時這顆球的連擊加成
# 球被凍結、手動擺到動物身上（跟軌道導引同一招），時間到再解凍、給丟出速度。
# =====================================================================
func _catch_late_ref(wr: WeakRef, idx: int, d: Dictionary) -> void:
	var b = wr.get_ref()
	if b == null:
		return
	_catch_late(b, idx, d)


func _catch_late(ball: RigidBody2D, idx: int, d: Dictionary) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")) or ball.has_meta("hold"):
		return
	if ball.has_meta("gpath") and (ball.get_meta("gpath") as Array).size() > 0:
		return
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p):
		return
	var n := int(ball.get_meta("catches"))
	if n >= CATCH_MAX:
		return
	ball.set_meta("catches", n + 1)
	var dir := catch_dir(p, d, impulse(ball))
	var ctr: Vector2 = board.raw_center_of(p)
	var spot: Vector2 = ctr + dir * (part_extent(p, dir) + float(ball.get_meta("br")) + 3.0)
	# v5.0 螃蟹「橫向控球」：橫向平推，優先朝最近的終點站動物或河馬嘴（±8°）
	if String(p["id"]) == "crab":
		var ct := _crab_throw(ball, p, dir)
		dir = ct["dir"]
		spot = ct["spot"]
	elif not board.spot_free(spot, float(ball.get_meta("br")), idx):
		# 起手位置會插進牆或別的零件：沿動物外圍往兩旁找空位
		spot = _side_spot(ball, p, dir)
		if String(d.get("aim", "")) == "nearest":
			dir = _aim_nearest(p, d, impulse(ball), spot)   # 目標不變，從新位置重新瞄準
	# 保留一部分原本動能（v4.70 鴨子：放手時 520 加上原本動能的 30%）
	var keep: Vector2 = Vector2.ZERO
	if float(d.get("keep_mul", 0.0)) > 0.0:
		keep = ball.linear_velocity * float(d.get("keep_mul", 0.0))
		if keep.length() > 420.0 * G.BALL_SPEED:
			keep = keep.normalized() * 420.0 * G.BALL_SPEED
	ball.freeze = true
	ball.linear_velocity = Vector2.ZERO
	ball.angular_velocity = 0.0
	# v4.76：帶 kick 的接住型動物（大象象鼻）沿用「衝撞」的加成：象腳印章的 ×(1+N) 與接力 +N
	var spd := float(d.get("throw", 650.0))
	var cmb := int(d.get("throw_combo", 0))
	if d.has("kick"):
		spd *= (1.0 + charge_mul)
		cmb += charge_combo
	# v6.0 螃蟹「武器投擲」：甩出去的帶刺球，沿途經過的鐵樁多削 1 耐久
	if String(p["id"]) == "crab":
		if int(ball.get_meta("thorns")) > 0:
			ball.set_meta("crab_cut", true)
			if host.has_method("on_crab_weapon"):
				host.on_crab_weapon(ball, ctr)
	ball.set_meta("hold", {
		"t": 0.0, "dur": float(d.get("hold", 0.25)), "from": ball.position, "to": spot,
		"vel": dir * spd * impulse(ball) + keep, "combo": cmb,
		"push": dir * spd, "keep": keep,
		"pi": idx, "word": String(d.get("throw_word", "丟！")),
	})
	if host.has_method("on_catch"):
		host.on_catch(ball, p, d)
	# v6.0 猴子「智慧傳球」：固定丟向最近的陸地夥伴，命中時 ×1.5（不再看球上狀態）
	if String(p["id"]) == "monkey":
		var tgt := _monkey_target(ball)
		if tgt >= 0:
			ball.set_meta("pass_pi", tgt)
			if host.has_method("on_smart_pass"):
				host.on_smart_pass(ball, ctr, tgt)
	# v6.0 袋鼠「俯衝」：蹬出後落地前的下一撞一律 ×2
	if String(p["id"]) == "kangaroo":
		ball.set_meta("dive2", true)
		if host.has_method("on_kangaroo_dive"):
			host.on_kangaroo_dive(ball, ctr)


# 接住後的起手位置被擋住時，從丟出方向往兩旁每 SPOT_STEP 度找一個放得下的位置（先試小豬現在的那一側）。
# 最多轉到 SPOT_MAX 度：不到 90 度，照原方向丟出去才不會撞回接住牠的動物。都放不下就留在小豬現在的位置
const SPOT_STEP := 10
const SPOT_MAX := 80


func _side_spot(ball: RigidBody2D, p: Dictionary, dir: Vector2) -> Vector2:
	var br := float(ball.get_meta("br"))
	var ctr: Vector2 = board.raw_center_of(p)
	var side := 1.0 if dir.cross(ball.position - ctr) >= 0.0 else -1.0
	for a in range(SPOT_STEP, SPOT_MAX + 1, SPOT_STEP):
		for s in [side, -side]:
			var to := dir.rotated(deg_to_rad(float(a) * s))
			var spot := ctr + to * (part_extent(p, to) + br + 3.0)
			if board.spot_free(spot, br, int(p["idx"])):
				return spot
	return ball.position


func _advance_hold(b: RigidBody2D, delta: float) -> void:
	var h: Dictionary = b.get_meta("hold")
	var t := float(h["t"]) + delta
	h["t"] = t
	# v5.0 河馬「合體壓縮爐／吞吐發酵」：含住期間吸球＋每 0.2 秒 +15% 聲勢
	_hippo_furnace(b, int(h.get("pi", -1)), delta)
	h = b.get_meta("hold")
	b.position = (h["from"] as Vector2).lerp(h["to"], clampf(t / CATCH_SNAP, 0.0, 1.0))
	if t < float(h["dur"]):
		return
	b.remove_meta("hold")
	b.position = h["to"]
	b.freeze = false
	h["vel"] = (h["push"] as Vector2) * impulse(b) + (h["keep"] as Vector2)   # 含住期間可能升級（河馬發酵）
	b.linear_velocity = h["vel"]
	_push_hold(b, int(h["pi"]), Vector2.INF)
	b.set_meta("idle", 0.0)
	# v6.0 搬運連段：每被動物搬一次（丟／蹬／呸／噴／拋／載），這顆球聲勢 ×1.2
	_add_carry(b)
	var cmb := int(h["combo"])
	if cmb > 0:
		score.add_combo(cmb)
	# v5.0 袋鼠「空中接力」：踢進老鷹光環或猴子手裡就 +3 接力
	if int(h.get("pi", -1)) >= 0 and int(h.get("pi", -1)) < board.parts.size():
		var src: Dictionary = board.parts[int(h["pi"])]
		if String(src["id"]) == "kangaroo":
			for q in board.parts:
				if not board.alive(q):
					continue
				var qid := String(q["id"])
				if qid == "eagle":
					var rad := float(DB.def("eagle").get("r", 72.0))
					if b.position.distance_to(board.raw_center_of(q)) <= rad:
						score.add_combo(3)
						if host.has_method("on_air_relay"):
							host.on_air_relay(b, board.center_of(q), 3)
						break
				elif qid == "monkey":
					if b.position.distance_to(board.raw_center_of(q)) <= 1.2 * float(G.GS) * G.CELL:
						score.add_combo(3)
						if host.has_method("on_air_relay"):
							host.on_air_relay(b, board.center_of(q), 3)
						break
	if host.has_method("on_throw"):
		host.on_throw(b, h)


# 猴子「智慧傳球」：魚腥→河馬／老鷹、超重→犀牛、帶電→硬殼，找不到就往下丟（回 -1）
# v6.0：狀態導向的智慧傳球（魚腥找河馬／超重找犀牛／帶電找硬殼）已移除。
# 猴子改成固定丟向「最近的陸地夥伴」，那一下命中一律 ×1.5（見 _hit 的 pass_pi 判定）
func _monkey_target(ball: RigidBody2D) -> int:
	var best := -1
	var bd := 1e9
	for q in board.parts:
		if not board.alive(q) or bool(q.get("seed", false)) or int(q["layer"]) != DB.L_MID:
			continue
		if String(q["id"]) == "monkey":
			continue
		if DB.region_of(String(q["id"])) != "land" and not (DB.regions_of(String(q["id"])) as Array).has("land"):
			continue
		var dist := ball.position.distance_to(board.raw_center_of(q))
		if dist < bd:
			bd = dist
			best = int(q["idx"])
	return best


# =====================================================================
# 衝撞（charge）：犀牛、大象；seek＝蝙蝠回聲定位
#   kick 推出速度  face_deg 面向（0＝旋轉 0° 時朝上，順時針）  cone 正面觸發角度（0＝任何方向）
# =====================================================================
func face_vec(p: Dictionary, d: Dictionary) -> Vector2:
	return Vector2(0.0, -1.0).rotated(deg_to_rad(float(int(p.get("rot", 0))) + float(d.get("face_deg", 0.0))))


# 斜坡（海區鱷魚）：把速度往正上方轉 deg 度，速率不變。左右對稱；離正上方不到 deg 度就轉成正上方，不會轉過頭。
# 直直往下掉（分不出左右）時，往 side 的那一側轉（小豬在動物右邊就往右，剛好在正中央也往右）
static func ramp_up(v: Vector2, deg: float, side: float) -> Vector2:
	var lim := deg_to_rad(deg)
	var turn := v.angle_to(Vector2.UP)
	if absf(v.x) < 0.001 and v.y > 0.0:
		turn = PI if side < 0.0 else -PI
	return v.rotated(clampf(turn, -lim, lim))


func charge_in_cone(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> bool:
	var cone := float(d.get("cone", 0.0))
	if cone <= 0.0 or bool(d.get("seek", false)):
		return true
	var rel: Vector2 = ball.position - board.raw_center_of(p)
	if rel.length() < 1.0:
		return true
	return absf(rel.angle_to(face_vec(p, d))) <= deg_to_rad(cone * 0.5)


func charge_dir(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> Vector2:
	if not bool(d.get("seek", false)):
		return face_vec(p, d)
	# v6.0 蝙蝠「回聲定位」：優先咬貓頭鷹罩住的那隻，沒有就找最近、還沒碰過的動物
	var owl_tgt := _focus_best(ball, idx)
	if owl_tgt != Vector2.ZERO:
		return (owl_tgt - ball.position).normalized()
	# 回聲定位：最近一隻還沒被這顆球觸發過的實體動物（不含石頭、不含自己）；都碰過就找最近的任何一隻
	var used: Dictionary = ball.get_meta("used")
	var best := Vector2.ZERO
	var best_d := INF
	var any := Vector2.ZERO
	var any_d := INF
	for q in board.parts:
		if not board.alive(q) or int(q["layer"]) != DB.L_MID or bool(q.get("seed", false)) or int(q["idx"]) == idx:
			continue
		var c: Vector2 = board.raw_center_of(q)
		var dist: float = ball.position.distance_to(c)
		if dist < 1.0:
			continue
		if dist < any_d:
			any_d = dist
			any = c
		if not used.has(int(q["idx"])) and dist < best_d:
			best_d = dist
			best = c
	var tgt := best if best_d < INF else any
	if (best_d == INF and any_d == INF):
		return Vector2.ZERO
	return (tgt - ball.position).normalized()


# =====================================================================
# 獅吼亂跑（延後一幀做，因為這裡常在碰撞回呼裡，不能直接搬物理body）
# =====================================================================
func _scramble_late(idx := -1) -> void:
	if not _scramble_pending:
		return   # 排程後這一投已結束或已清場（end_flight／clear_all 取消了）
	_scramble_pending = false
	# 同一步裡先吼叫、後離場：場上沒有小豬就不搬，免得換位留到擺盤
	if alive_count() == 0:
		return
	var moved: Array = board.scramble_animals(idx, host.roar_seed(roar_n) if host.has_method("roar_seed") else roar_n)
	roar_n += 1
	if moved.is_empty():
		return
	if host.has_method("on_roar_scramble_moved"):
		host.on_roar_scramble_moved(moved)


# 獅吼還原：被搬走的動物全部放回原位，並通知畫面滑回去（沒有動物帶 home 就什麼都不做）
func restore_scramble() -> void:
	if not board.has_homes():
		return
	var before := {}
	for q in board.parts:
		if board.alive(q) and q.has("home"):
			before[int(q["idx"])] = board.center_of(q)
	board.restore_homes()
	if host.has_method("on_scramble_restore"):
		host.on_scramble_restore(before)


# 一投結束（場上沒有小豬、離開 flying）：不論小豬怎麼離場，進入擺盤前盤面一定是原樣
func end_flight() -> void:
	_scramble_pending = false
	roar_n = 0
	restore_scramble()


# =====================================================================
# 導引（guide）：長頸鹿。小豬貼著長條身體的那一側，沿長軸滑到底，滑到底再拿 guide_pts 的分。
# 方向：撞上時沿長軸的速度分量；分量太小就往下滑（橫擺時沿原本的水平方向）。
# =====================================================================
const GUIDE_MIN := 420.0 * G.BALL_SPEED
const GUIDE_MAX := 900.0 * G.BALL_SPEED


func _guide_late(ball: RigidBody2D, idx: int, d: Dictionary) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")) or ball.has_meta("hold"):
		return
	if ball.has_meta("gpath") and (ball.get_meta("gpath") as Array).size() > 0:
		return
	if idx < 0 or idx >= board.parts.size() or not board.alive(board.parts[idx]):
		return
	var p: Dictionary = board.parts[idx]
	var pd: Dictionary = DB.def(String(p["id"]))
	var g := guide_path(ball.position, ball.linear_velocity, p, pd, float(ball.get_meta("br")))
	ball.freeze = true
	ball.set_meta("gpath", [g["start"], g["end"]])
	ball.set_meta("gi", 0)
	ball.set_meta("gspeed", float(g["speed"]))
	ball.set_meta("gvel", g["vel"])
	ball.set_meta("gbonus", {"pts": float(d.get("guide_pts", 0.0)), "pi": idx})
	ball.position = g["start"]
	if host.has_method("on_guide"):
		host.on_guide(ball, p, d)


# 滑行路線（世界座標）：start／end 是球心位置（貼在桿子外側），vel 是滑到底時放出去的速度
func guide_path(pos: Vector2, vel: Vector2, p: Dictionary, pd: Dictionary, br: float) -> Dictionary:
	var ctr: Vector2 = board.raw_center_of(p)
	var axis := Vector2.RIGHT.rotated(deg_to_rad(float(int(p.get("rot", 0)))))
	var nrm := Vector2(-axis.y, axis.x)
	var rel := pos - ctr
	if rel.dot(nrm) < 0.0:
		nrm = -nrm
	var half := PG.bar_half(pd)
	var off := PG.bar_radius(pd) + br + 2.0
	var along := vel.dot(axis)
	var sgn := signf(along)
	if absf(along) < 80.0:
		sgn = signf(axis.y) if absf(axis.y) > 0.1 else (signf(vel.x) if absf(vel.x) > 1.0 else 1.0)
	if sgn == 0.0:
		sgn = 1.0
	var t := clampf(rel.dot(axis), -half, half)
	var spd := clampf(vel.length(), GUIDE_MIN, GUIDE_MAX)
	return {
		"start": ctr + axis * t + nrm * off,
		"end": ctr + axis * (half * sgn) + nrm * off,
		"speed": spd,
		"vel": axis * sgn * spd,
	}


# 被接住的球（給繪圖與測試用）
func is_held(b) -> bool:
	return is_instance_valid(b) and b.has_meta("hold")


# 丟出方向（單位向量）；imp＝推出力道倍率（拋物線瞄準要用真正的丟出速度）
func catch_dir(p: Dictionary, d: Dictionary, imp := IMPULSE_SCALE) -> Vector2:
	var base := Vector2(0.0, -1.0)
	match String(d.get("aim", "up")):
		"facing":
			base = Vector2(0.0, -1.0).rotated(deg_to_rad(float(int(p.get("rot", 0))) + float(d.get("face_deg", 0.0))))
		"side":
			base = Vector2(1.0 if randf() < 0.5 else -1.0, -0.45).normalized()
		"down":
			base = Vector2(0.0, 1.0)
		"auto":
			# 跨區動物（v4.70 鴨子）：放手方向由擺在哪一區決定
			match DB.region_at_row(int(p["cy"])):
				"sky":
					base = Vector2(0.0, -1.0)
				"sea":
					base = Vector2(0.0, 1.0)
				_:
					base = Vector2(1.0 if randf() < 0.5 else -1.0, 0.0)
		"random":
			# 隨機方向，但不往正下方 60° 範圍丟（直接丟進洞口太無聊）
			base = base.rotated(randf_range(deg_to_rad(-150.0), deg_to_rad(150.0)))
		"nearest":
			base = _aim_nearest(p, d, imp)
	var spread := float(d.get("spread", 0.0))
	if spread > 0.0:
		base = base.rotated(deg_to_rad(randf_range(-spread, spread)))
	return base.normalized()


# 丟向最近的同區域夥伴（只算會碰撞的中層動物，不算鐵樁、園方設施、自己）。
# 直線瞄準會因重力掉到目標下方，所以把瞄準點往上抬 ½·g·t²（t＝距離／丟出速度）。
# from＝起手位置（沒給就從動物中心瞄準）；挑哪一隻一律以動物中心算
func _aim_nearest(p: Dictionary, d: Dictionary, imp := IMPULSE_SCALE, from := Vector2.INF) -> Vector2:
	var region := String(d.get("aim_region", d.get("region", "land")))
	var ctr: Vector2 = board.raw_center_of(p)
	var best := Vector2.ZERO
	var best_d := INF
	for q in board.parts:
		if q == p or not board.alive(q) or bool(q.get("seed", false)) or int(q["layer"]) != DB.L_MID:
			continue
		var qd: Dictionary = DB.def(String(q["id"]))
		if bool(qd.get("wild", false)) or String(qd.get("region", "")) != region:
			continue
		var qc: Vector2 = board.raw_center_of(q)
		var dist := ctr.distance_to(qc)
		if dist < best_d:
			best_d = dist
			best = qc
	if best_d == INF:
		return Vector2.DOWN
	if from != Vector2.INF:
		ctr = from
		best_d = from.distance_to(best)
	var spd := float(d.get("throw", 650.0)) * imp
	var t := best_d / maxf(1.0, spd)
	var g := float(ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)) * G.BALL_GRAVITY
	var aim := best - Vector2(0.0, 0.5 * g * t * t)
	return (aim - ctr).normalized()


# 零件中心沿 dir 到本體邊緣的距離：圓形用半徑，其他形狀用佔格框（中心不一定在框的正中間）
func part_extent(p: Dictionary, dir: Vector2) -> float:
	var d: Dictionary = DB.def(String(p["id"]))
	var fw := int(p["cw"])
	var fh := int(p["ch"])
	if String(d["shape"]) in ["circle", "badge"]:
		return PG.radius_of(d, fw, fh)
	var pv := PG.pivot(d, int(p["rot"]))
	var hx := (float(fw) - pv.x if dir.x >= 0.0 else pv.x) * G.CELL
	var hy := (float(fh) - pv.y if dir.y >= 0.0 else pv.y) * G.CELL
	var tx := hx / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var ty := hy / absf(dir.y) if absf(dir.y) > 0.001 else INF
	return minf(tx, ty)


# 幸運珠：luck_p 機率觸發，依 luck_w 權重抽「加分／加連擊／倍率」其中之一
func _lucky_roll(ball: RigidBody2D) -> void:
	if randf() >= float(_bp(ball, "luck_p", 0.10)):
		return
	var w: Array = _bp(ball, "luck_w", [0.40, 0.35, 0.25])
	var roll := randf()
	if roll < float(w[0]):
		var pts := float(_bp(ball, "luck_pts", 60.0))
		ball.set_meta("raw", float(ball.get_meta("raw")) + pts)
		if host.has_method("on_lucky"):
			host.on_lucky(ball, "+%d 聲勢" % int(pts), Color("#b9ff9e"))
	elif roll < float(w[0]) + float(w[1]):
		var c := int(_bp(ball, "luck_combo", 3))
		score.add_combo(c)
		if host.has_method("on_lucky"):
			host.on_lucky(ball, "接力 +%d" % c, Color("#ffd166"))
	else:
		var m := float(_bp(ball, "luck_mult", 1.05))
		score.ball_mult = minf(score.mult_cap, score.ball_mult * m)
		if host.has_method("on_lucky"):
			host.on_lucky(ball, "聲勢 ×%.2f" % m, Color("#8ee6c8"))


# 傳送門：傳到另一顆傳送門；沒有配對就隨機換一個盤面位置
func _portal_late(src: RigidBody2D, from_idx: int) -> void:
	if not is_instance_valid(src) or bool(src.get_meta("settled")):
		return
	if _now_ms() - int(src.get_meta("portal_lock", -9999)) < 260:
		return
	var dest: Dictionary = {}
	for p in board.parts:
		if int(p["idx"]) == from_idx or not board.alive(p):
			continue
		if String(DB.def(String(p["id"]))["eff"]) == "portal":
			dest = p
			break
	var target: Vector2
	if dest.is_empty():
		target = Vector2(randf_range(G.FX0 + 80.0, G.FX1 - 80.0), randf_range(G.FY0 + 120.0, G.FY0 + 320.0))
	else:
		target = board.raw_center_of(dest)
	# v5.0 鼴鼠「碎樁開洞」：場上有挖出來的臨時洞口就優先當出口（避免只走固定兩個洞口）
	if not digs.is_empty():
		var pick: Vector2 = digs[randi() % digs.size()]
		target = pick
	src.set_meta("portal_lock", _now_ms())
	var spd: float = maxf(src.linear_velocity.length(), 700.0 * G.BALL_SPEED)
	var ang := randf_range(deg_to_rad(60.0), deg_to_rad(120.0))
	src.position = target - Vector2(0.0, 46.0)
	src.linear_velocity = Vector2(cos(ang), sin(ang)) * spd
	var used: Dictionary = src.get_meta("used")
	used[from_idx] = true
	src.set_meta("used", used)
	if host.has_method("on_portal"):
		host.on_portal(src.position, target)


func _split_late(src: RigidBody2D) -> void:
	if not is_instance_valid(src) or bool(src.get_meta("settled")):
		return
	_split(src)


func _split(src: RigidBody2D) -> void:
	# v5.0 防死鎖：場上超過 6 隻時，新的分身不生成，改轉成「＋1 層」灌進來源球
	var used2: Dictionary = (src.get_meta("used") as Dictionary).duplicate()
	var child := spawn(src.position + Vector2(randf_range(-12, 12), -2),
		src.linear_velocity * 0.72 + Vector2(randf_range(-160, 160), randf_range(-40, 90)) * G.BALL_SPEED,
		Color("#8ee6c8"), int(src.get_meta("splits")) + 1, used2, String(src.get_meta("btype")))
	if child == null:
		_overflow_layer(src)
		return
	child.set_meta("depth", int(src.get_meta("depth")) + 1)
	child.set_meta("st", (src.get_meta("st") as Dictionary).duplicate())   # 血脈繼承全狀態
	STATES.apply_physics(child)   # 只補重力與質量，黏液減速不再套一次
	child.set_meta("carry", int(src.get_meta("carry")))
	if host.has_method("on_ball_split"):
		host.on_ball_split(src, child)


# 分裂溢出：不生成新球，改成＋1 層（聲勢 +6、接力 +1），讓「滿場」也有回饋
func _overflow_layer(src: RigidBody2D) -> void:
	var lv := int(src.get_meta("layers")) + 1
	src.set_meta("layers", lv)
	src.set_meta("raw", float(src.get_meta("raw")) + 6.0)
	score.add_combo(1)
	if host.has_method("on_layer_overflow"):
		host.on_layer_overflow(src, lv)


# =====================================================================
# 蜘蛛珠：發射後可以指定一次方向，射出蜘蛛絲把球拉過去
# =====================================================================
func live_spider() -> RigidBody2D:
	for b in balls:
		if not is_instance_valid(b):
			continue
		if String(b.get_meta("beff")) != "spider":
			continue
		if bool(b.get_meta("settled")) or bool(b.get_meta("web_used")):
			continue
		# 還在軌道導引階段（球是凍住的）不算，避免白白浪費一次射絲
		if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
			continue
		if b.has_meta("lrail"):
			continue
		if b.has_meta("hold"):
			continue
		return b
	return null


func web_pull(target: Vector2) -> bool:
	var b := live_spider()
	if b == null:
		return false
	var from: Vector2 = b.position
	var dir: Vector2 = target - from
	if dir.length() < 8.0:
		dir = Vector2(0.0, 1.0)
	dir = dir.normalized()
	b.set_meta("web_used", true)
	var spd: float = maxf(b.linear_velocity.length() * float(_bp(b, "web_keep", 0.9)),
		float(_bp(b, "web_speed", 820.0)) * G.BALL_SPEED)
	b.linear_velocity = dir * spd
	b.set_meta("path", (b.get_meta("path") as Array))
	if host.has_method("on_web_shot"):
		host.on_web_shot(from, target)
	return true


# =====================================================================
# 結算
# =====================================================================
# 落地聲勢的唯一公式（不含接力）：落地結算與飛行中的即時值（extra=0、pmul=1）都用這個
func ball_value(ball: RigidBody2D, extra: float = 0.0, pmul: float = 1.0) -> float:
	return float(value_parts(ball, extra, pmul)["total"])


# ball_value 的各個因子（結算演出照這份拆解）：
#   total ＝ (raw + base + extra) × ball_mult × pmul × settle_mul × split_mul × carry_mul
func value_parts(ball: RigidBody2D, extra: float = 0.0, pmul: float = 1.0) -> Dictionary:
	var hits := int(ball.get_meta("hits"))
	var raw := float(ball.get_meta("raw"))
	var base := LAND_BASE * (1.0 + LAND_PER_HIT * float(hits))
	# 球種的落地倍率（金幣珠 ×2）
	var settle_mul := BDB.settle_mul(String(ball.get_meta("btype")))
	# 分裂出來的分身每層只算 45%，避免分裂流滾出離譜分數
	var split_mul := pow(SPLIT_DECAY + split_decay_add, float(int(ball.get_meta("splits"))))
	# v6.0 搬運連段：被動物搬幾次就 ×1.2^幾（上限 6 次）
	var carry := carry_mul(ball)
	return {
		"raw": raw, "base": base, "extra": extra, "hits": hits, "ball_mult": float(score.ball_mult), "pmul": pmul,
		"settle_mul": settle_mul, "split_mul": split_mul, "carry_mul": carry,
		"total": (raw + base + extra) * score.ball_mult * pmul * settle_mul * split_mul * carry,
	}


# 整投即時分數（含管理費）：由 game 算，跟算式條的「這投分數」同一個數字
func _host_shot() -> float:
	return float(host._live_shot()) if host != null and host.has_method("_live_shot") else 0.0


# 目前聲勢：已進站的池＋場上每隻小豬現在落在 ×1 格子會拿到的聲勢
func live_hype() -> float:
	var v: float = score.hype_pool
	for b in balls:
		if is_instance_valid(b) and not bool(b.get_meta("settled")):
			v += ball_value(b)
	return v


# HUD 的單一資料來源：接力 × 聲勢 ＝ 加總（跟結算同一套 relay／ball_value／shot_score；不含魔王關管理費）
#   combo 原始接力｜relay 有效接力（最少 1）
#   banked 已進站聲勢｜hype 目前聲勢（含場上小豬）｜total 加總
func shot_state() -> Dictionary:
	var hype := live_hype()
	return {
		"combo": int(score.combo), "relay": score.relay(), "banked": float(score.hype_pool), "hype": hype,
		"total": score.shot_score(hype),
	}


func _settle(ball: RigidBody2D, reason: String) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	# 沒進站時要從即時分數扣掉的量：趁牠還算在場上時先記下（暫估聲勢、整投即時分數）
	var lost_hype := 0.0
	var shot0 := 0.0
	if reason != SETTLE_LANDED:
		lost_hype = ball_value(ball)
		shot0 = _host_shot()
	ball.set_meta("settled", true)
	# v4.50：小豬一定要落進最底下的終點站格子才計分；出界、逾時、卡住都是 0 分
	# v4.67 救生圈（抗爭道具）：每關 1 次，沒進站的小豬改算落在 ×save 的格子（host 決定給不給）
	if reason != SETTLE_LANDED and host != null and host.has_method("relic_miss_save"):
		var save := float(host.relic_miss_save(ball))
		if save > 0.0:
			var sparts := value_parts(ball, 0.0, save)
			var stotal: float = sparts["total"]
			score.hype_pool += stotal
			balls.erase(ball)
			if host.has_method("on_ball_path"):
				host.on_ball_path(ball.get_meta("path"))
			if host.has_method("on_ball_landed"):
				host.on_ball_landed(Vector2(clampf(ball.position.x, G.FX0 + 1.0, G.FX1 - 1.0), G.LAND_Y), stotal, {}, save)
			if host.has_method("on_ball_saved"):
				host.on_ball_saved(ball, sparts, ball.get_meta("tally", []))
			ball.queue_free()
			return
	if reason != SETTLE_LANDED:
		if host != null and host.get("debug") == true:
			print("MISS reason=%s hits=%d raw=%.0f" % [reason, int(ball.get_meta("hits")), float(ball.get_meta("raw"))])
		balls.erase(ball)
		if host.has_method("on_ball_path"):
			host.on_ball_path(ball.get_meta("path"))
		if host.has_method("on_ball_missed"):
			host.on_ball_missed(ball.position, reason, lost_hype, shot0 - _host_shot())
		ball.queue_free()
		return
	var x := clampf(ball.position.x, G.FX0 + 1.0, G.FX1 - 1.0)
	# v4.59：落在被封條封住（而且沒被終點站動物蓋掉）的格子＝沒進站，0 分
	if board.slot_sealed(x):
		ball.set_meta("settled", false)
		_settle(ball, SETTLE_SEALED)
		return
	var hits := int(ball.get_meta("hits"))
	var raw := float(ball.get_meta("raw"))
	var pocket: Dictionary = board.pocket_at(x)
	# v5.0 獅吼亂跑：第一顆球結算時，全盤動物滑回原位（之後吼叫才又會重新亂跑）
	restore_scramble()
	# v5.0 防死鎖（單球迴圈體力）：蛤蜊 1 次、電鰻 1 次、鯨魚 2 次，超過就照常進站結算
	if not pocket.is_empty():
		if host != null and host.has_method("on_pocket_enter"):
			host.on_pocket_enter(pocket)
		var rp: Dictionary = DB.def(String(pocket["id"]))
		_give_states(ball, rp)
		# v5.0 電鰻「全場感電」：帶濕／帶黏的球進站，串聯半徑內所有動物各跳一次
		if String(pocket["id"]) == "eel":
			_eel_chain(ball, board.raw_center_of(pocket))
		var lim := int(rp.get("reentry", 0))
		if lim > 0:
			var rc: Dictionary = ball.get_meta("reentry")
			var key := String(pocket["id"])
			var got := int(rc.get(key, 0))
			if got < lim:
				rc[key] = got + 1
				_spit_back(ball, rp, String(pocket["id"]))
				return
	var extra := 0.0
	# v4.56：底部每格有自己的倍率（×0.25～×5）；被終點站動物蓋住的格子改用動物的效果
	var pmul: float = board.slot_mul_at(x)
	if not pocket.is_empty():
		var pd: Dictionary = DB.def(String(pocket["id"]))
		# 福袋珠這類球種：進洞時洞口點數 ×pocket_pts_mul、洞口倍率 +pocket_mult_add
		extra = float(pd["pts"]) * float(_bp(ball, "pocket_pts_mul", 1.0))
		pmul = float(pd.get("pocket_mult", 1.0)) + float(_bp(ball, "pocket_mult_add", 0.0))
		# v5.0 海膽「養肥終點」：海洋區每個洞口 ×接力 多 +0.1／隻
		if DB.region_at_row(int(pocket["cy"])) == "sea":
			pmul += urchin_pocket_bonus() - 1.0
	# 抗爭道具的落地加成（開幕彩帶等）：加在 extra，照樣乘倍率，仍只走 ball_value
	if host != null and host.has_method("relic_land_bonus"):
		extra += float(host.relic_land_bonus(ball))
	if host != null and host.has_method("relic_land_mul"):
		pmul *= float(host.relic_land_mul())
	var parts := value_parts(ball, extra, pmul)
	var total: float = parts["total"]
	var peff := ""
	if not pocket.is_empty():
		peff = String(DB.def(String(pocket["id"]))["eff"])
	if peff == "pocket_chain":
		score.add_combo(6)
	if peff == "pocket_copy":
		# v5.0 海星「拆分炸彈」：正常一顆援軍；合體巨豬則按層數整批還原炸裂
		# 分裂最多 2 層：第 2 層分身一律不生援軍，合體層數也不能放寬
		var lay := int(ball.get_meta("layers"))
		if int(ball.get_meta("splits")) < 2 and (lay > 0 or balls.size() < MAX_BALLS):
			_star_burst(ball, board.raw_center_of(pocket))
	if host != null and host.get("debug") == true:
		print("LAND x=%.0f hits=%d raw=%.0f total=%.0f pocket=%s" %
			[x, hits, raw, total, String(pocket.get("id", "none"))])
	score.hype_pool += total
	balls.erase(ball)
	if host.has_method("on_ball_path"):
		host.on_ball_path(ball.get_meta("path"))
	if host.has_method("on_ball_landed"):
		host.on_ball_landed(ball.position, total, pocket, pmul)
	# v7.0：不刪節點，改收進終點洞口的集球槽（凍結＋關碰撞，純展示，不會干擾還在飛的球）
	_catch(ball, x, total, pocket, pmul, parts)


# v7.0 集球槽：把已經結算的小豬留成一顆展示球
#   凍結剛體、清掉碰撞層與監測、從 balls 陣列移除（已在上游 erase），
#   交給 host 排進洞口槽位並收下回放資料（全部離場後才播）。物理結果早已算完，這裡只做視覺留存。
func _catch(ball: RigidBody2D, x: float, total: float, pocket: Dictionary, pmul: float, parts: Dictionary) -> void:
	ball.set_meta("settled", true)
	# v7.1：進槽後小豬已經停在集球槽裡，飛行拖尾要收掉，否則結算暗場上會留一條紅色長尾巴
	ball.set_meta("trail", [])
	ball.queue_redraw()
	ball.set_meta("bin_total", total)
	ball.set_meta("bin_pmul", pmul)
	ball.set_meta("bin_pocket", String(pocket.get("id", "")))
	if host != null and host.has_method("on_ball_caught"):
		host.on_ball_caught(ball, x, total, pocket, pmul, ball.get_meta("tally", []), parts)
	else:
		ball.queue_free()


# =====================================================================
# 繪圖：拖尾（連擊越高，拖尾越長越亮，還會著火）
# =====================================================================
func combo_tier() -> int:
	var c: int = int(score.combo)
	if c >= 50:
		return 4
	if c >= 30:
		return 3
	if c >= 20:
		return 2
	if c >= 10:
		return 1
	return 0


func trail_color(tier: int) -> Color:
	match tier:
		4:
			return Color("#fff3b0")
		3:
			return Color("#ff3b30")
		2:
			return Color("#ff8a1f")
		1:
			return Color("#ffd166")
	return Color("#7fd4ff")


func _draw() -> void:
	var tier := combo_tier()
	var col := trail_color(tier)
	var now := Time.get_ticks_msec() / 1000.0
	_draw_held()
	_draw_thorns()
	_draw_stuck_cue(now)
	for b in balls:
		if not is_instance_valid(b):
			continue
		var rr := float(b.get_meta("br"))
		var trail: Array = b.get_meta("trail")
		var n := trail.size()
		if n < 2:
			continue
		# v7.1：已經進集球槽停穩的小豬不再畫拖尾／著火光，結算暗場才乾淨
		if bool(b.get_meta("settled", false)) or bool(b.freeze):
			continue
		# v7.4：結算演出期間（含進退場）不畫拖尾，中央面板才看得清楚
		if host != null and host.has_method("tally_presenting") and host.tally_presenting():
			continue
		# 外層：寬而淡的拖尾光暈（連擊越高越粗）
		for k in range(1, n):
			var f := float(k) / float(n)
			var wdt := rr * (0.5 + 0.6 * f) * (1.0 + 0.45 * float(tier))
			var a := (0.05 + 0.11 * f) * (1.0 + 0.30 * float(tier))
			draw_line(trail[k - 1], trail[k], Color(col.r, col.g, col.b, a), wdt)
		# 內層：細亮線
		for k in range(1, n):
			var f2 := float(k) / float(n)
			draw_line(trail[k - 1], trail[k], Color(1, 1, 1, 0.08 + 0.16 * f2), 1.8 + 2.0 * f2)
		# 著火：球身外一圈脈動光
		if tier >= 1:
			var pulse := 0.5 + 0.5 * sin(now * (5.0 + 2.6 * float(tier)))
			draw_circle(draw_pos(b), rr * (1.3 + 0.4 * pulse) * (1.0 + 0.3 * float(tier)),
				Color(col.r, col.g, col.b, 0.10 + 0.12 * pulse))
			draw_arc(draw_pos(b), rr * (1.15 + 0.2 * pulse), 0.0, TAU, 20,
				Color(col.r, col.g, col.b, 0.45 + 0.3 * pulse), 2.0)


# 帶刺的小豬：外圈剩幾根刺就畫幾根墨邊短三角（用完就收掉）
func _draw_thorns() -> void:
	for b in balls:
		if not is_instance_valid(b) or int(b.get_meta("thorns", 0)) <= 0:
			continue
		var n := int(b.get_meta("thorns"))
		var rr := float(b.get_meta("br")) + 3.0
		for k in n:
			var a: float = -PI * 0.5 + TAU * float(k) / float(n) + b.rotation
			var dv := Vector2(cos(a), sin(a))
			var nv := Vector2(-dv.y, dv.x)
			var base: Vector2 = draw_pos(b) + dv * rr
			var tri := PackedVector2Array([base + nv * 6.0, base + dv * 13.0, base - nv * 6.0])
			draw_colored_polygon(tri, Color("#b08a64"))
			var ol := tri.duplicate()
			ol.append(tri[0])
			draw_polyline(ol, Color("#17142b"), 2.0)


# 卡球提示環（v4.68）：墨色粗圈切成 MAX_NUDGE 格，還能救的格子塗洋紅、用掉的留暗色；
# 最後一次救援後環會閃，提醒「再卡住就 0 分」
func stuck_cue_on(b) -> bool:
	if not is_instance_valid(b) or not b.has_meta("nudge_t") or is_held(b):
		return false
	var n := int(b.get_meta("nudge"))
	return n >= MAX_NUDGE or float(b.get_meta("life")) - float(b.get_meta("nudge_t")) < STUCK_CUE


func _draw_stuck_cue(now: float) -> void:
	for b in balls:
		if not stuck_cue_on(b):
			continue
		var n := int(b.get_meta("nudge"))
		var left := MAX_NUDGE - n
		var rr := float(b.get_meta("br")) + 8.0
		var seg := TAU / float(MAX_NUDGE)
		var gap := 0.22
		var last := left <= 0
		var blink := last and fmod(now, 0.5) < 0.25
		draw_arc(draw_pos(b) + Vector2(3, 3), rr, 0.0, TAU, 32, Color(0.09, 0.08, 0.17, 0.35), 7.0)
		for k in MAX_NUDGE:
			var a0 := -PI * 0.5 + seg * float(k) + gap * 0.5
			var a1 := a0 + seg - gap
			draw_arc(draw_pos(b), rr, a0, a1, 10, Color("#17142b"), 7.0)
			var col := Color("#d81b70") if k < left else Color("#4a4560")
			if last:
				col = Color("#ff3b30") if blink else Color("#17142b")
			draw_arc(draw_pos(b), rr, a0, a1, 10, col, 4.0)


# 被接住的小豬：墨色粗圈＋黃色倒數弧（剩越少弧越短），看得出「被抓著、快要丟出去」
func _draw_held() -> void:
	for b in balls:
		if not is_held(b):
			continue
		var h: Dictionary = b.get_meta("hold")
		var rr := float(b.get_meta("br")) + 7.0
		var left := 1.0 - clampf(float(h["t"]) / maxf(0.01, float(h["dur"])), 0.0, 1.0)
		draw_arc(draw_pos(b), rr, 0.0, TAU, 28, Color("#17142b"), 6.0)
		draw_arc(draw_pos(b), rr, -PI * 0.5, -PI * 0.5 + TAU * left, 28, Color("#ffd23f"), 3.5)
		# 丟出方向的小箭頭
		var v: Vector2 = h["vel"]
		if v.length() > 1.0:
			var dv := v.normalized()
			var tip: Vector2 = draw_pos(b) + dv * (rr + 14.0)
			var nv := Vector2(-dv.y, dv.x)
			draw_colored_polygon(PackedVector2Array([tip, tip - dv * 11.0 + nv * 7.0, tip - dv * 11.0 - nv * 7.0]),
				Color("#17142b"))


func _process(_delta: float) -> void:
	var tier := combo_tier()
	var max_len := 10 + tier * 9
	flame_tick += 1
	var spawn := tier >= 1 and flame_tick % maxi(1, 4 - mini(tier, 3)) == 0
	# v7.4：結算演出期間不冒火、不留新拖尾，暗場才乾淨（球本身仍照物理飛）
	var calm: bool = host != null and host.has_method("tally_presenting") and host.tally_presenting()
	if calm:
		spawn = false
	for b in balls:
		if not is_instance_valid(b):
			continue
		var trail: Array = b.get_meta("trail")
		if calm:
			trail.clear()             # 進結算就把舊尾跡清掉，不要拖一條紅彩帶
		else:
			trail.append(draw_pos(b))
		while trail.size() > max_len:
			trail.remove_at(0)
		b.set_meta("trail", trail)
		if spawn and host != null and host.has_method("on_combo_flame"):
			host.on_combo_flame(draw_pos(b), tier)
			# 拖尾後段也冒火，讓整條尾跡燒起來
			if trail.size() > 6:
				host.on_combo_flame(Vector2(trail[trail.size() - 5]), tier)
			if trail.size() > 14 and tier >= 2:
				host.on_combo_flame(Vector2(trail[trail.size() - 13]), tier)
	queue_redraw()


class BallVisual extends Node2D:
	# 小豬彈珠（v4.42）：捲成一團的小豬，節點跟著球體旋轉，所以豬鼻會跟著滾
	# v4.89：跳動時做擠壓伸展（squash & stretch）——沿運動方向拉長、垂直方向壓扁，
	#        撞到東西時依「速度變化方向」補一次較大的彈性變形，約 0.16 秒回彈。
	const PIG = preload("res://scripts/v4/pig_art.gd")
	const ST = preload("res://scripts/v4/states.gd")
	#        動畫時間用 game 的真實秒數，停頓時才不會跟著凍住。
	const M = preload("res://scripts/v4/momentum.gd")
	const PULSE_SEC := 0.16       # 撞牆的變形幾秒回彈
	const SPEED_REF := 1250.0     # 到這個速度時「飛行拉長」到滿
	var radius := 10.0
	var tint := Color("#f2f7ff")
	var btype := "basic"
	var along := 1.0              # 目前沿變形軸的倍率（測試也讀這兩個）
	var across := 1.0
	var _axis := Vector2.DOWN
	var _pulse := 0.0
	var _prev_v := Vector2.ZERO

	func _process(delta: float) -> void:
		var body := get_parent() as RigidBody2D
		if body == null:
			return
		var mgr := body.get_parent()
		var game: Node = mgr.host if mgr != null and "host" in mgr else null
		var v := body.linear_velocity
		var spd := v.length()
		var dv := v - _prev_v
		_prev_v = v
		# 飛行速度越快，沿運動方向拉得越長
		var amp := 0.10 * clampf(spd / SPEED_REF, 0.0, 1.0)
		var fly_axis := v / spd if spd > 24.0 else Vector2.DOWN
		var hit: Array = game.pig_impact(body) if game != null and game.has_method("pig_impact") else []
		along = 1.0
		across = 1.0
		if not hit.is_empty():
			# 撞夥伴：照回饋級壓扁、停住、拉長（game.pig_impact）
			along = hit[0]
			across = hit[1]
			_axis = hit[2]
			amp *= 1.0 - absf(float(hit[3]))
			_pulse = 0.0
		else:
			# 撞牆、被動物推出去：軸取「速度變化方向」，最多到第 1 級
			if dv.length() > 240.0:
				_axis = dv.normalized()
				_pulse = clampf(dv.length() / 1500.0, 0.18, 1.0)
			else:
				_pulse = maxf(0.0, _pulse - (game.real_delta(delta) if game != null and game.has_method("real_delta") else delta) / PULSE_SEC)
			var rng: Array = M.SQUASH[mini(M.FEEL_MISC_MAX, mgr.ball_level(body) if mgr != null and mgr.has_method("ball_level") else 0)]
			along = lerpf(1.0, float(rng[0]), _pulse)
			across = lerpf(1.0, float(rng[1]), _pulse)
			amp *= 1.0 - _pulse
		# 變形軸是盤面方向，節點卻跟著球滾：先轉、再照盤面方向壓，長軸才會朝著該朝的方向
		var sq := _axis_scale(fly_axis, 1.0 + amp, 1.0 - 0.78 * amp) * _axis_scale(_axis, along, across)
		var at: Vector2 = mgr.draw_pos(body) if mgr != null and mgr.has_method("draw_pos") else body.position
		var xf := sq * Transform2D(body.rotation, Vector2.ZERO)
		xf.origin = at
		transform = body.transform.affine_inverse() * xf
		queue_redraw()

	# 沿 axis 縮放 a、垂直方向縮放 c
	func _axis_scale(axis: Vector2, a: float, c: float) -> Transform2D:
		var k := a - c
		return Transform2D(Vector2(c + k * axis.x * axis.x, k * axis.x * axis.y),
			Vector2(k * axis.x * axis.y, c + k * axis.y * axis.y), Vector2.ZERO)

	func _draw() -> void:
		var off: Vector2 = global_transform.affine_inverse().basis_xform(Vector2(6, 6))
		var body0 := get_parent()
		# v6.0：小豬身上不再有狀態，外觀固定（刺的數量另外畫在球框上）
		var rr := radius
		# v4.90：全部球種（含基本珠貼圖）都跟著球體轉，只額外做擠壓變形
		PIG.draw_pig(self, Vector2.ZERO, rr, btype, 0.0, true, off)
