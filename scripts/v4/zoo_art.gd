extends RefCounted

# =====================================================================
# ZooArt：動物園展示用的「肖像」繪製（v6.8）
#
# 只負責畫、不建立任何碰撞體。尺寸全部沿用盤面的像素單位（G.CELL），
# 由呼叫端的 Node2D.scale 統一縮放，所以同一份資料在盤面與園區看起來是同一隻動物：
#   circle / badge ── 圓身＋動物特徵
#   rect          ── 膠囊長條（烏龜、長頸鹿、鱷魚…）
#   poly / arc    ── 用 part_geom 的輪廓直接畫
#   rotor         ── 轉盤底座
#   field         ── 半透明場地牌（雁群、沙丁魚群在牌上飛）
#   zone          ── 深色洞口台（蛤蜊、海星、鯨魚）
# 貼圖型動物（大象、麻雀）直接叫 animal_art.sprite。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const ART = preload("res://scripts/v4/animal_art.gd")
const COMIC = preload("res://scripts/v4/comic.gd")

const SHADOW := Color(0.05, 0.04, 0.08, 0.30)


static func foot_px(d: Dictionary) -> Vector2:
	return Vector2(float(int(d.get("w", 1))) * G.CELL, float(int(d.get("h", 1))) * G.CELL)


static func hit_r(d: Dictionary) -> float:
	var f := foot_px(d)
	return maxf(f.x, f.y) * 0.5 + 2.0


static func feature_r(d: Dictionary) -> float:
	var f := foot_px(d)
	if String(d.get("shape", "")) == "circle" or String(d.get("shape", "")) == "badge":
		return maxf(8.0, float(d.get("r", 20.0)))
	return maxf(8.0, minf(f.x, f.y) * 0.42)


# 園區用：長條型（8×2 的長頸鹿、鱷魚…）把長邊壓到「特徵大小的 3.2 倍」，
# 臉才讀得出來；圓身動物維持 1:1，跟盤面上看到的是同一隻。
static func squash_of(d: Dictionary) -> Vector2:
	var f := foot_px(d)
	var lim := feature_r(d) * 3.2
	return Vector2(minf(1.0, lim / maxf(f.x, 1.0)), minf(1.0, lim / maxf(f.y, 1.0)))


static func zoo_size(d: Dictionary) -> Vector2:
	return foot_px(d) * squash_of(d)


static func zoo_hit_r(d: Dictionary) -> float:
	var s := zoo_size(d)
	return maxf(s.x, s.y) * 0.5 + 2.0


# ── 節奏總表：要調快慢只改這裡（純顯示，不影響規則與種子）──
const PACE_SPEED := 0.5         # 走路速度倍率
const PACE_REST := 1.6          # 走走停停的停頓倍率
const BREATHE_JUMPY := 1.7      # 呼吸 rad/s：會跳的／一般／大隻慢郎中
const BREATHE_NORMAL := 1.3
const BREATHE_BIG := 1.0
const HOP_AIR := 0.55           # 站著小跳一下的滯空秒數，每大一格再多 HOP_AIR_AREA
const HOP_AIR_AREA := 0.04
const HOP_GAP_LO := 0.9         # 兩下小跳之間站著不動的秒數（每隻固定，照 id 分散）
const HOP_GAP_HI := 2.2
const HOP_CROUCH := 0.12        # 起跳前／落地後壓扁的秒數
const WALK_STRIDE := 14.0       # 走路每 14 px 踏一步：步伐跟著走過的距離，不會滑行也不會原地踏步
const HOP_STRIDE := 18.0        # 用跳的動物每 18 px 跳一下
const WALK_BOB := 2.0           # 走路時身體上下頂的高度


# 展示節奏：從 part_db 既有欄位推導（hold＝會抓／丟的動物、w×h＝體型、flock＝群居）
# v6.9：從 zoo_ui 搬到這裡，讓園區與「擺放中的候選動物」共用同一套個性來源。
static func tempo_of(id: String, d: Dictionary) -> Dictionary:
	var eff := String(d.get("eff", ""))
	var look: Dictionary = d.get("look", {})
	# 體型用設計格算：DB.def 的 w／h 已經乘過 GS，直接相乘會變 4 倍，跳得又急又高
	var area := maxi(1, int(d.get("w", 1)) * int(d.get("h", 1)) / (G.GS * G.GS))
	var speed := 40.0
	var lo := 0.8
	var hi := 1.8
	if d.has("hold"):
		var h := clampf(float(d["hold"]), 0.1, 1.0)
		speed = lerpf(74.0, 24.0, h)          # hold 越短＝越急
		lo = 0.30 + h * 0.5
		hi = 0.75 + h * 1.1
	elif area <= 1:
		speed = 30.0
		lo = 0.9
		hi = 2.2
	else:
		speed = clampf(56.0 / float(area) * 1.6, 14.0, 52.0)
		lo = 0.6 + float(area) * 0.28
		hi = 1.4 + float(area) * 0.5
	var jumpy := String(d.get("region", "")) == "sky" or eff == "hop" or id in ["crab", "kangaroo", "rabbit", "frog"]
	var flock := eff == "flock" or int(look.get("flock", 0)) > 0
	return {
		"speed": speed * PACE_SPEED, "rest_lo": lo * PACE_REST, "rest_hi": hi * PACE_REST,
		"breathe": BREATHE_JUMPY if jumpy else (BREATHE_BIG if area >= 3 else BREATHE_NORMAL),
		"hop_air": HOP_AIR + float(area) * HOP_AIR_AREA,
		"hop_gap": lerpf(HOP_GAP_LO, HOP_GAP_HI, float(absi(hash(id)) % 101) / 100.0),
		"hop_amp": (5.0 + float(area) * 1.5) if jumpy else 0.0,
		"flock": flock,
	}


# 站著的小跳：跳一下、站一會兒再跳。回傳 x＝離地 0..1、y＝壓扁 0..1（起跳前與落地時）
static func hop_curve(t: float, tp: Dictionary) -> Vector2:
	if float(tp["hop_amp"]) <= 0.0:
		return Vector2.ZERO
	var air := float(tp["hop_air"])
	var cycle := air + float(tp["hop_gap"])
	var u := fposmod(t, cycle)
	var edge := minf(minf(u, absf(u - air)), cycle - u)
	return Vector2(sin(PI * u / air) if u < air else 0.0, maxf(0.0, 1.0 - edge / HOP_CROUCH))


# 走路的上下頂 0..1：照走過的距離算，走多快步伐就多快
static func step_curve(dist: float, jumpy: bool) -> float:
	return absf(sin(PI * dist / (HOP_STRIDE if jumpy else WALK_STRIDE)))


# ---------- 被抓起來的掙扎 ----------
# 猛掙幾下 → 喘一口氣 → 再掙；剛抓起來最用力，過幾秒力氣小一點但不會停。純顯示、沒有亂數：
# 每隻的快慢與先後照 id 分散，體型（設計格）大的慢而重、小的快而急。
# held＝已經抓了幾秒（負數＝沒抓著）。回傳疊在原本姿勢上的 rot（弧度）、shift（px）、sc（倍率）、
# force 0..1 現在多用力（喘氣時 0）、flap 這一瞬間張翅
const STRUGGLE_ROT := 0.165         # 最多歪約 9.5°
const STRUGGLE_LIFT := 6.0          # 往上掙的高度
const STRUGGLE_SIDE := 3.0
const STRUGGLE_STRETCH := 0.10
const STRUGGLE_REST := {"rot": 0.0, "shift": Vector2.ZERO, "sc": Vector2.ONE, "force": 0.0, "flap": false}


static func struggle(id: String, d: Dictionary, held: float) -> Dictionary:
	if held < 0.0:
		return STRUGGLE_REST
	var area := float(maxi(1, int(d.get("w", 1)) * int(d.get("h", 1)) / (G.GS * G.GS)))
	var big := clampf((area - 1.0) / 5.0, 0.0, 1.0)
	var h := absi(hash(id))
	var own := 0.88 + 0.24 * float(h % 97) / 96.0
	var on := lerpf(0.62, 0.95, big) * own           # 掙扎多久
	var gap := lerpf(0.34, 0.55, big) / own          # 喘多久
	var n := int(held / (on + gap))
	var u := held - float(n) * (on + gap)
	if u >= on:
		# 喘氣：身體一脹一縮，頭尾接回原狀
		var v := (u - on) / gap
		var puff := sin(TAU * 2.0 * v) * sin(PI * v) * 0.035
		return STRUGGLE_REST.merged({"sc": Vector2(1.0 + puff, 1.0 - puff)}, true)
	var b := u / on
	var tired := lerpf(1.0, 0.6, smoothstep(0.5, 5.0, held))
	var force := smoothstep(0.0, 0.10, b) * (1.0 - smoothstep(0.62, 1.0, b)) * tired
	force *= [1.0, 0.8, 0.92][(n + h) % 3] if n > 0 else 1.0     # 每一輪力氣不太一樣
	var w := TAU * lerpf(5.6, 3.0, big) * own * u * (1.0 - 0.18 * b)   # 越掙越慢
	var side := 1.0 if (n + h / 7) % 2 == 0 else -1.0
	var wag := (sin(w) + 0.28 * sin(w * 2.3)) / 1.2 * side
	var yank := maxf(0.0, sin(w * 0.5 + 0.6))
	var st := sin(w * 0.5 + 0.6) * STRUGGLE_STRETCH * force
	return {
		"rot": clampf(wag * force, -1.0, 1.0) * STRUGGLE_ROT * lerpf(1.0, 0.75, big),
		"shift": Vector2(cos(w) * STRUGGLE_SIDE * side, -yank * STRUGGLE_LIFT) * force,
		"sc": Vector2(1.0 - st * 0.8, 1.0 + st),
		"force": force, "flap": force > 0.2 and sin(w) > 0.0,
	}


# 介面動畫用的 delta：扣掉慢動作與測試倍速，跟繪圖用的真實時間同一個時鐘
static func ui_delta(delta: float) -> float:
	return delta / Engine.time_scale if Engine.time_scale > 0.0 else delta


# 肖像的外輪廓（中心在原點，含墨線與後方特徵）：影子與「點數不足」的灰罩共用
static var _outlines: Dictionary = {}


static func outline(d: Dictionary, t: float) -> Array:
	var look: Dictionary = d.get("look", {})
	var step := ART.flap_step(look, t)
	var key := "%s:%d" % [String(d.get("name", "")), step]
	if _outlines.has(key):
		return _outlines[key]
	var tq := ART.flap_time(step)
	var fr := feature_r(d)
	var out: Array = []
	match String(d.get("shape", "circle")):
		"rect":
			out = ART.outline(_grow(PG.bar_points(d, Vector2.ZERO, 0), 2.0), look, Vector2.ZERO, fr, tq)
		"poly":
			out = ART.outline(_grow(PG.poly_points(d, Vector2.ZERO, 0), 2.0), look, Vector2.ZERO, fr, tq)
		"arc":
			out = ART.outline(_grow(PG.arc_points(d, Vector2.ZERO, 0, 14)["loop"], 2.0), look, Vector2.ZERO, fr, tq)
		"rotor":
			out = ART.outline(ART.disc_loop(Vector2.ZERO, maxf(10.0, PG.rotor_radius(d)) + 4.0), look,
				Vector2(0, -maxf(6.0, PG.rotor_height(d)) * 0.1), fr * 0.9, tq)
		"field", "zone":
			var f := foot_px(d)
			out = [COMIC.rrect_loop(Rect2(-f * 0.5, f), 9.0)]
		_:
			var r := maxf(8.0, float(d.get("r", 20.0)))
			out = ART.outline(ART.disc_loop(Vector2.ZERO, r + 4.0), look, Vector2.ZERO, r, tq)
	_outlines[key] = out
	return out


static func _grow(pts: PackedVector2Array, pad: float) -> PackedVector2Array:
	var g := Geometry2D.offset_polygon(pts, pad)
	return g[0] if g.size() > 0 else pts


# 用單色畫出整隻的剪影（在目前的繪圖變換裡）
static func draw_silhouette(ci: CanvasItem, d: Dictionary, t: float, col: Color) -> void:
	var sk := ART.sprite_kind(d)
	if sk != "":
		ART.sprite(ci, sk, "idle", ART.sprite_width(sk, foot_px(d).x), col.a, Vector2.ONE, col)
		return
	for q in outline(d, t):
		ci.draw_colored_polygon(q, col)


# 影子：跟本體同一個輪廓。由呼叫端用「跟本體相同、只多一段位移」的變換先畫，
# 有很多隻時要先畫完全部影子再畫本體，影子才不會蓋到別隻身上。
# 半透明的場地牌與洞口台不畫（會從牌面透出來）
static func draw_shadow(ci: CanvasItem, d: Dictionary, t: float) -> void:
	if ART.sprite_kind(d) == "" and String(d.get("shape", "")) in ["field", "zone"]:
		return
	draw_silhouette(ci, d, t, SHADOW)


# 畫一隻動物本體（中心在原點，不含影子，影子見 draw_shadow）。ow＝啾啾眼（被抓起來）。state＝貼圖型用哪張圖。dim＝被選取時的其他動物壓暗由呼叫端的 modulate 負責，這裡不動顏色。
static func draw_portrait(ci: CanvasItem, d: Dictionary, t: float, ow := false, state := "idle") -> void:
	var look: Dictionary = d.get("look", {})
	var col: Color = d.get("color", Color("#c9cede"))
	var shape := String(d.get("shape", "circle"))
	var sk := ART.sprite_kind(d)
	var f := foot_px(d)
	var fr := feature_r(d)

	# 貼圖型：手繪圖（待機圖）
	if sk != "":
		ART.sprite(ci, sk, state, ART.sprite_width(sk, f.x), 1.0, Vector2.ONE, Color.WHITE,
			d.get("sprite_eyes", {}) if ow else {})
		return

	match shape:
		"rect":
			var pts := PG.bar_points(d, Vector2.ZERO, 0)
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			COMIC.poly(ci, pts, col, 4.0)
			ci.draw_circle(Vector2(-fr * 0.42, -fr * 0.46), fr * 0.16, COMIC.CREAM)
			_capsule_fade(ci, pts, col)
			ART.front(ci, look, Vector2.ZERO, fr, col, ow)
		"poly":
			var pp := PG.poly_points(d, Vector2.ZERO, 0)
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			COMIC.poly(ci, pp, col, 4.0)
			ART.front(ci, look, Vector2.ZERO, fr, col, ow, true)
		"arc":
			var g := PG.arc_points(d, Vector2.ZERO, 0, 14)
			var loop: PackedVector2Array = g["loop"]
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			COMIC.poly(ci, loop, col, 4.0)
			ART.front(ci, look, Vector2.ZERO, fr, col, ow, true)
		"rotor":
			_rotor(ci, d, col, look, fr, t, ow)
		"field":
			_plate(ci, f, Color(col.r, col.g, col.b, 0.26), col)
			if int(look.get("flock", 0)) > 0:
				ART.flock(ci, look, Vector2(-f.x * 0.30, 0), Vector2(f.x * 0.30, 0),
					String(d.get("region", "sky")), t, minf(f.x, f.y) * 0.16, ow)
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			ART.front(ci, look, Vector2.ZERO, fr, col, ow)
		"zone":
			_plate(ci, f, Color(col.r, col.g, col.b, 0.55), col)
			ci.draw_circle(Vector2(0, f.y * 0.18), minf(f.x, f.y) * 0.26, Color(0.05, 0.04, 0.10, 0.55))
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			ART.front(ci, look, Vector2(0, -f.y * 0.10), fr, col, ow)
		_:
			var r := maxf(8.0, float(d.get("r", 20.0)))
			ART.back(ci, look, Vector2.ZERO, r, col, t)
			COMIC.disc(ci, Vector2.ZERO, r, col, 4.0)
			ci.draw_circle(Vector2(-r * 0.42, -r * 0.46), r * 0.18, COMIC.CREAM)
			ART.front(ci, look, Vector2.ZERO, r, col, ow)


# 長條型：靠兩端加一點內縮陰影，膠囊看起來有厚度
static func _capsule_fade(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	var xs := 9999.0
	var xe := -9999.0
	for p in pts:
		xs = minf(xs, (p as Vector2).x)
		xe = maxf(xe, (p as Vector2).x)
	if xe - xs < 12.0:
		return
	ci.draw_line(Vector2(xe - 8.0, -3.0), Vector2(xe - 8.0, 3.0), col.darkened(0.22), 3.0)
	ci.draw_line(Vector2(xs + 8.0, -3.0), Vector2(xs + 8.0, 3.0), col.darkened(0.22), 3.0)


static func _plate(ci: CanvasItem, f: Vector2, fill: Color, edge: Color) -> void:
	var r := Rect2(-f * 0.5, f)
	COMIC.rrect(ci, r, 9.0, fill)
	COMIC.rrect_outline(ci, r, 9.0, edge.darkened(0.25), 3.0)
	# 四角的短斜線，像場地牌的邊界記號
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c := Vector2(sx * (f.x * 0.5 - 7.0), sy * (f.y * 0.5 - 7.0))
			ci.draw_line(c, c + Vector2(-sx * 5.0, 0), COMIC.INK, 2.0)
			ci.draw_line(c, c + Vector2(0, -sy * 5.0), COMIC.INK, 2.0)


static func _rotor(ci: CanvasItem, d: Dictionary, col: Color, look: Dictionary, fr: float, t: float, ow := false) -> void:
	var rr := maxf(10.0, PG.rotor_radius(d))
	var hh := maxf(6.0, PG.rotor_height(d))
	COMIC.disc(ci, Vector2.ZERO, rr, col.lightened(0.10), 4.0)
	# 轉盤輻條（慢慢轉，讓觀眾看得出這是一顆會轉的零件）
	for k in 6:
		var a := t * 0.5 + TAU * float(k) / 6.0
		ci.draw_line(Vector2.ZERO, Vector2(cos(a), sin(a)) * rr * 0.92, Color(1, 1, 1, 0.35), 2.0)
	COMIC.disc(ci, Vector2.ZERO, rr * 0.30, COMIC.INK, 0.0)
	ci.draw_circle(Vector2(0, -hh * 0.1), maxf(6.0, fr * 0.7), col)
	ART.back(ci, look, Vector2(0, -hh * 0.1), fr * 0.9, col, t)
	ART.front(ci, look, Vector2(0, -hh * 0.1), fr * 0.9, col, ow)
