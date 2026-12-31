extends Node2D

# =====================================================================
# ZooAnimal：園區裡的一隻展示動物（v6.8）
#
# 純展示、不依賴物理：只有 idle / walk 兩個狀態在跑，全部用位移與縮放，
# 沒有 CollisionShape2D、沒有 RigidBody2D，也不會去碰 part_geom 的尺寸。
#
# 個性差異全部從 part_db 既有欄位推出來（不要在這裡寫死單一數值）：
#   hold    ── 有 hold 的動物（會「抓／丟」的）＝急性子：hold 越短跑越快
#   w × h   ── 佔格越大越慢、待機越久（大象、河馬、長頸鹿）
#   flock   ── look.flock > 0 或 eff == "flock" 的群居動物，挑目標點時優先靠近同種
# =====================================================================

const ZART = preload("res://scripts/v4/zoo_art.gd")

var id := ""
var d: Dictionary = {}
var home := Vector2.ZERO
var bounds := Rect2()
var base_k := 1.0
var speed := 34.0
var rest_lo := 0.7
var rest_hi := 1.8
var hop_amp := 0.0           # > 0：走路時用跳的（鳥、螃蟹、青蛙…）
var walked := 0.0            # 走過的距離：步伐照距離算，快慢才跟得上腳步
var flock := false

var state := "idle"
var t := 0.0
var face := 1
var timer := 0.6
var target := Vector2.ZERO
var bob := 0.0
var breathe := 0.0
var selected := false
var frozen := false
var grabbed := false              # 被抓在手上（跟著指標抖）
var hold_target := Vector2.ZERO
var park_bounds := Rect2()        # 整個園區：跑回家的路上只夾這裡，不夾自家棲地
var roam_speed := 34.0            # 平常晃的速度
var home_speed := 46.0            # 被抓到別的棲地後「慢慢跑回去」的速度
var peers: Array = []
var rng := RandomNumberGenerator.new()

var _foot := Vector2.ONE
var _size := Vector2.ONE
var _squash := Vector2.ONE
var foot_y0 := 0.0
var territory := Rect2()
var breathe_hz := 2.4


func setup(animal_id: String, data: Dictionary, at: Vector2, k: float, area: Rect2,
		tempo: Dictionary, seed_value: int) -> void:
	id = animal_id
	d = data
	home = at
	position = at
	bounds = area
	base_k = k
	speed = float(tempo.get("speed", 34.0))
	rest_lo = float(tempo.get("rest_lo", 0.7))
	rest_hi = float(tempo.get("rest_hi", 1.8))
	hop_amp = float(tempo.get("hop_amp", 0.0))
	flock = bool(tempo.get("flock", false))
	_squash = ZART.squash_of(d)
	_foot = ZART.foot_px(d)
	_size = _foot * _squash
	foot_y0 = at.y + _size.y * 0.5 * k
	territory = Rect2(at, Vector2.ZERO).grow(maxf(_size.x, _size.y) * 0.55)
	breathe_hz = float(tempo.get("breathe", ZART.BREATHE_NORMAL))
	rng.seed = seed_value
	t = rng.randf() * 3.0
	timer = rng.randf_range(rest_lo, rest_hi)
	_seed_offset = rng.randf() * TAU
	roam_speed = speed
	home_speed = clampf(speed * 1.5, 20.0, 45.0)
	queue_redraw()


var _seed_offset := 0.0
var held_t := 0.0                          # 已經抓在手上幾秒
var _strug: Dictionary = ZART.STRUGGLE_REST   # 現在的掙扎姿勢


func hit_radius() -> float:
	return ZART.zoo_hit_r(d) * base_k


func visual_foot() -> float:
	return position.y + _size.y * 0.5 * scale.y


func visual_half_w() -> float:
	return _size.x * 0.5 * absf(scale.x)


# 排場時算好的「腳底那一排」與左右界：棲架／冰台照這個固定畫，不會隨動畫抖
func home_span(extra: float) -> Array:
	return [home.x - _size.x * 0.5 * base_k - extra, home.x + _size.x * 0.5 * base_k + extra, foot_y0]


# 這一隻動物自己會走動的地盤（給園區排場用：互相不重疊、也不會飄到別人家）
func set_territory(r: Rect2) -> void:
	var half := maxf(_size.x, _size.y) * 0.55
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		territory = Rect2(home, Vector2.ZERO).grow(half)
	else:
		territory = r
		if territory.size.x < _size.x:
			territory = territory.grow_individual(_size.x * 0.5 - territory.size.x * 0.5, 0.0,
				_size.x * 0.5 - territory.size.x * 0.5, 0.0)
		if territory.size.y < _size.y * 0.5:
			territory = territory.grow_individual(0.0, _size.y * 0.25 - territory.size.y * 0.5, 0.0,
				_size.y * 0.25 - territory.size.y * 0.5)


func set_frozen(on: bool) -> void:
	frozen = on
	queue_redraw()


func set_selected(on: bool) -> void:
	selected = on
	queue_redraw()


# 同種動物的其他個體（群居動物挑目標點時靠過去用）
func set_peers(list: Array) -> void:
	peers = list


func respawn(at: Vector2) -> void:
	position = at
	state = "idle"
	timer = rng.randf_range(rest_lo, rest_hi)
	_apply()


func set_park(r: Rect2) -> void:
	park_bounds = r


# ---------------------------------------------------------------- 抓起／放下
func grab(at: Vector2) -> void:
	grabbed = true
	held_t = 0.0
	state = "held"
	hold_target = at
	frozen = false
	timer = 0.0


func drag_to(at: Vector2) -> void:
	hold_target = at


# 放下：inside＝在自己棲地裡（就留在那）；否則慢慢跑回自己的家
func drop(at: Vector2, inside: bool) -> void:
	grabbed = false
	_strug = ZART.STRUGGLE_REST
	hold_target = at
	if inside:
		position = _clamp_in(at)
		home = position
		territory = Rect2(home, Vector2.ZERO).grow(maxf(_size.x, _size.y) * 0.55)
		state = "idle"
		timer = rng.randf_range(rest_lo, rest_hi)
	else:
		state = "home"
		timer = 0.0


func is_homing() -> bool:
	return state == "home"


func _process(raw_delta: float) -> void:
	var delta := ZART.ui_delta(raw_delta)
	t += delta
	breathe = sin(t * breathe_hz + _seed_offset)
	# 抓起時在手上掙扎（跟擺放時同一套 ZooArt.struggle）；放下後角度慢慢回正
	if grabbed:
		held_t += delta
		position = position.lerp(hold_target, minf(1.0, delta * 16.0))
		_strug = ZART.struggle(id, d, held_t)
		rotation = float(_strug["rot"])
		bob = 0.0
		_apply()
		queue_redraw()
		return
	if rotation != 0.0:
		rotation = lerpf(rotation, 0.0, minf(1.0, delta * 9.0))
	if frozen:
		_apply()
		queue_redraw()
		return
	if state == "home":
		# 被放到別的棲地：慢慢跑回自己的家（只夾整個園區，不受自家棲地限制）
		var hto := home - position
		var hd := hto.length()
		if hd <= 4.0:
			state = "idle"
			timer = rng.randf_range(rest_lo, rest_hi)
			position = home
		else:
			var hstep := minf(hd, home_speed * delta)
			position += hto / hd * hstep
			var hf := signf(hto.x)
			if hf != 0.0:
				face = hf
			walked += hstep
			bob = _step_bob()
			if park_bounds.size.x > 0.0:
				var pad := _size * 0.5 * base_k
				position = Vector2(
					clampf(position.x, park_bounds.position.x + pad.x, park_bounds.end.x - pad.x),
					clampf(position.y, park_bounds.position.y + pad.y, park_bounds.end.y - pad.y))
		_apply()
		queue_redraw()
		return
	if state == "idle":
		timer -= delta
		if timer <= 0.0:
			_pick_target()
			state = "walk"
	else:
		var to := target - position
		var dist := to.length()
		if dist <= 3.0:
			state = "idle"
			timer = rng.randf_range(rest_lo, rest_hi)
		else:
			var step := minf(dist, speed * delta)
			position += to / dist * step
			walked += step
			var nx := signf(to.x)
			if nx != 0.0 and nx != face:
				face = nx
	if state == "walk":
		bob = _step_bob()
	else:
		bob = maxf(0.0, bob - delta * 90.0)
	_apply()
	queue_redraw()


func _step_bob() -> float:
	return ZART.step_curve(walked, hop_amp > 0.0) * maxf(hop_amp, ZART.WALK_BOB)


func _apply() -> void:
	# 呼吸：橫向微縮、縱向微拉（Squash & Stretch 的待機版）
	var s := 0.030 if not frozen else 0.055
	var kx := base_k * (1.0 + breathe * s * 0.6) * (float(face) if face != 0 else 1.0)
	var ky := base_k * (1.0 - breathe * s)
	if selected:
		kx *= 1.15
		ky *= 1.15
	scale = Vector2(kx, ky)


func _pick_target() -> void:
	# 群居：先看有没有同種夥伴，有的話就往夥伴旁邊靠
	if flock and peers.size() > 0:
		var p = peers[rng.randi_range(0, peers.size() - 1)]
		if p != self and is_instance_valid(p):
			var q: Vector2 = (p as Node2D).position
			target = _clamp_in(q + Vector2(rng.randf_range(-52.0, 52.0),
				rng.randf_range(-26.0, 26.0)))
			return
	var box := _walk_box()
	target = _clamp_in(Vector2(
		rng.randf_range(box.position.x, box.end.x),
		rng.randf_range(box.position.y, box.end.y)))


# 只在自己的地盤裡晃，地盤再跟棲地邊界取交集（排場不會擠成一團）
func _walk_box() -> Rect2:
	var pad := _size * 0.5 * base_k
	var lo := Vector2(maxf(territory.position.x, bounds.position.x + pad.x),
		maxf(territory.position.y, bounds.position.y + pad.y))
	var hi := Vector2(minf(territory.end.x, bounds.end.x - pad.x),
		minf(territory.end.y, bounds.end.y - pad.y))
	if hi.x < lo.x:
		hi.x = lo.x
	if hi.y < lo.y:
		hi.y = lo.y
	return Rect2(lo, hi - lo)


func _clamp_in(p: Vector2) -> Vector2:
	var pad := _size * 0.5 * base_k
	return Vector2(clampf(p.x, bounds.position.x + pad.x, bounds.end.x - pad.x),
		clampf(p.y, bounds.position.y + pad.y, bounds.end.y - pad.y))


# 影子由容器（zoo_ui 的 SortBox）先替全部動物畫完，才不會蓋到別隻身上。
# 影子留在地面（不跟 bob 往上），抓在手上時位移加大，看得出「離地了」
func paint_shadow(ci: CanvasItem) -> void:
	var off := Vector2(4, 5) * (2.2 if grabbed else 1.0)
	ci.draw_set_transform_matrix(transform.translated(off) * Transform2D(0.0, _squash, 0.0, Vector2.ZERO))
	ZART.draw_shadow(ci, d, t)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw() -> void:
	var at := Vector2(0, -bob - (6.0 if grabbed else 0.0)) + (_strug["shift"] as Vector2)
	draw_set_transform(at, 0.0, _squash * (_strug["sc"] as Vector2))
	ZART.draw_portrait(self, d, t, grabbed, "open" if _strug["flap"] else "idle")
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
