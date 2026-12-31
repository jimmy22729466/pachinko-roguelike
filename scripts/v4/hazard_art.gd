extends RefCounted

# =====================================================================
# HazardArt：園方設施的程序化繪圖（v4.59）
#
# 園方紅 #e8273a＋黃黑警示斜紋＋粗墨框、硬邊陰影；方正、機械感、沒有臉，一眼和動物分開。
# 不用冷光青（青色只給可以操作的東西）。依資料的 eff 選畫法，尺寸一律讀 DB.def／PartGeom，跟碰撞同一個來源。
# =====================================================================

const COMIC = preload("res://scripts/v4/comic.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const G = preload("res://scripts/v4/geom.gd")

const RED := Color("#e8273a")
const RED_DK := Color("#a3182b")
const YEL := Color("#ffd23f")
const INK := Color("#17142b")
const CREAM := Color("#fff4dc")
const STEEL := Color("#4d4a5c")
const SHADOW := Color(0.06, 0.05, 0.08, 0.42)


# 整個設施的外加變形（被撞時壓扁，game._begin_part 設定），平常是單位矩陣
static var base := Transform2D.IDENTITY


static func _pt(ci: CanvasItem, pos := Vector2.ZERO, rot := 0.0) -> void:
	ci.draw_set_transform_matrix(base * Transform2D(rot, pos))


# 盤面上的一個設施（board 零件）。live：柵欄現在還電得到場上的小豬（電不到就不跳電弧）
static func draw(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float, font: Font, live: bool = true) -> void:
	match String(d["eff"]):
		"drain":
			_fence(ci, board, p, d, t, live)
		"damp":
			_pad(ci, board, p, d)
		"watch":
			_camera(ci, board, p, d, t)
		"glue":
			_glue(ci, board, p, d, font)
		"fan":
			_fan(ci, board, p, d, t)


# 軸對齊矩形 r 裡鋪黃黑斜紋（呼叫端先 set_transform 就能畫在旋轉的本體上）
static func stripes(ci: CanvasItem, r: Rect2, w: float = 7.0, a: Color = YEL, b: Color = INK) -> void:
	ci.draw_rect(r, a, true)
	var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var h := r.size.y
	var x := r.position.x - h
	while x < r.end.x:
		var band := PackedVector2Array([Vector2(x, r.end.y), Vector2(x + w, r.end.y),
			Vector2(x + w + h, r.position.y), Vector2(x + h, r.position.y)])
		for poly in Geometry2D.intersect_polygons(band, rp):
			if (poly as PackedVector2Array).size() >= 3:
				ci.draw_colored_polygon(poly, b)
		x += w * 2.0


# 耐久：本體下方一排小方塊（方的，跟鐵樁的圓點分開）
static func hp_pips(ci: CanvasItem, at: Vector2, p: Dictionary) -> void:
	if not p.has("hp"):
		return
	var hmax := maxi(1, int(p.get("hp_max", 1)))
	var hp := int(p["hp"])
	for k in hmax:
		var c := at + Vector2((float(k) - float(hmax - 1) * 0.5) * 8.0, 0.0)
		ci.draw_rect(Rect2(c - Vector2(3.2, 3.2), Vector2(6.4, 6.4)), INK, true)
		if k < hp:
			ci.draw_rect(Rect2(c - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), YEL, true)


# 方頭螺絲
static func _bolt(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_rect(Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), INK, true)
	ci.draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), CREAM, true)


# ---------- 電擊柵欄：兩根紅色方柱＋中間黃黑警示帶＋閃電 ----------
static func _fence(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float, live: bool) -> void:
	var ctr: Vector2 = board.center_of(p)
	var a := PG.rot_rad(int(p["rot"]))
	var half := PG.bar_half(d)
	var rad := PG.bar_radius(d)
	var body := Rect2(-half - rad, -rad, 2.0 * (half + rad), 2.0 * rad)
	_pt(ci, ctr + Vector2(6, 6), a)
	ci.draw_rect(body.grow(3.0), SHADOW, true)
	_pt(ci, ctr, a)
	ci.draw_rect(body.grow(3.5), INK, true)
	# 中段：上下兩條電線夾著警示斜紋
	var mid := Rect2(-half + rad * 0.6, -rad * 0.62, 2.0 * half - rad * 1.2, rad * 1.24)
	stripes(ci, mid, 6.0)
	ci.draw_line(Vector2(mid.position.x, -rad * 0.80), Vector2(mid.end.x, -rad * 0.80), STEEL, 2.0)
	ci.draw_line(Vector2(mid.position.x, rad * 0.80), Vector2(mid.end.x, rad * 0.80), STEEL, 2.0)
	# 兩端方柱
	for sx in [-1.0, 1.0]:
		var post := Rect2(Vector2(sx * (half + rad) - (rad * 1.5 if sx > 0 else 0.0), -rad - 2.0), Vector2(rad * 1.5, 2.0 * rad + 4.0))
		ci.draw_rect(post.grow(1.5), INK, true)
		ci.draw_rect(post, RED, true)
		_bolt(ci, post.get_center(), 2.6)
	# 中央閃電（奶油底墨框）
	var k := rad / 9.0
	var bolt := PackedVector2Array()
	for q in [Vector2(-1, -9), Vector2(5, -9), Vector2(1, -1), Vector2(5, -1), Vector2(-3, 9), Vector2(0, 1), Vector2(-4, 1)]:
		bolt.append((q as Vector2) * k)
	ci.draw_colored_polygon(bolt, CREAM)
	var ol := bolt.duplicate()
	ol.append(bolt[0])
	ci.draw_polyline(ol, INK, 2.0)
	if live:
		# 節奏用不含擊退位移的中心算：剛被撞到時本體在抖，雜湊差一點點就會亂閃
		var home: Vector2 = board.raw_center_of(p)
		_idle_arc(ci, half, rad, idle_phase(home, t), -1.0 if cos(a) >= 0.0 else 1.0, hash01(home.x, home.y))
	_pt(ci)
	hp_pips(ci, ctr + Vector2(0, maxf(rad, absf(sin(a)) * half) + 9.0), p)


# ---------- 電弧（柵欄）：墨線打底＋黃色平塗＋奶油色芯，鋸齒每秒換 12 次形狀 ----------
# 形狀只用位置／時間雜湊，不碰全域亂數（飛行中的亂數序列不能被畫面影響）
const IDLE_PERIOD := 2.6     # 平時每隔幾秒跳一次
const IDLE_ON := 0.34        # 一次跳多久
const ARC_HZ := 12.0
const ZAP_LIFE := 0.50       # 觸電放電的長度（前 60% 有電弧連到柵欄）
const ZAP_BLOCK_LIFE := 0.32 # 絕緣手套擋掉的小放電


static func hash01(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


# 這座柵欄平時電弧跳到哪（0～1；-1＝現在沒有跳）。每座的節奏依位置錯開，不會一起閃
static func idle_phase(at: Vector2, t: float) -> float:
	var u := fposmod(t + hash01(at.x, at.y) * IDLE_PERIOD, IDLE_PERIOD)
	return u / IDLE_ON if u < IDLE_ON else -1.0


static func jag(a: Vector2, b: Vector2, amp: float, key: float) -> PackedVector2Array:
	var n := clampi(int(a.distance_to(b) / 11.0), 2, 10)
	var nrm := (b - a).normalized().orthogonal()
	var out := PackedVector2Array([a])
	for i in range(1, n):
		# 左右交錯再加一點長短，才像鋸齒不像抖線
		var side := 1.0 if i % 2 == 0 else -1.0
		out.append(a.lerp(b, float(i) / float(n)) + nrm * side * amp * (0.35 + 0.65 * hash01(key, float(i))))
	out.append(b)
	return out


# 沿著圓周走的鋸齒（只往外凸，不會切進小豬身體）
static func _rim_jag(c: Vector2, r: float, a0: float, a1: float, key: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 6:
		var up := 0.0 if i % 2 == 0 else 5.0 + 5.0 * hash01(key, float(i))
		out.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / 5.0)) * (r + up))
	return out


static func arc(ci: CanvasItem, pts: PackedVector2Array, w: float) -> void:
	ci.draw_polyline(pts, INK, w + 4.0)
	ci.draw_polyline(pts, YEL, w)
	if w > 2.5:
		ci.draw_polyline(pts, CREAM, w * 0.4)


# 平時：一小段電弧沿著柵欄外緣從一根方柱爬到另一根（在柵欄自己的座標裡畫，任何角度都貼著外形）。
# side：畫在畫面上朝上的那一側，下面留給耐久方塊
static func _idle_arc(ci: CanvasItem, half: float, rad: float, u: float, side: float, key: float) -> void:
	if u < 0.0:
		return
	var x0 := lerpf(-half, half * 0.35, u)
	var x1 := minf(x0 + half * 0.75, half)
	var y := side * (rad + 7.0)
	arc(ci, jag(Vector2(x0, y), Vector2(x1, y), 6.0, key * 97.0 + floorf(u * IDLE_ON * ARC_HZ)), 2.4)


# 觸電放電（畫在小豬上層、飄字下層）。z：{a, b 兩根方柱, c 小豬圓心, r 半徑, t, life, key, block, linked, lite}
# 電弧停在小豬身體外緣，帶電的小鋸齒只繞在左右與下方：看得到小豬，也不擋上面的飄字
static func zap(ci: CanvasItem, z: Dictionary) -> void:
	var c: Vector2 = z["c"]
	var r := float(z["r"])
	var u := clampf(float(z["t"]) / float(z["life"]), 0.0, 1.0)
	var key := float(z["key"]) + floorf(float(z["t"]) * ARC_HZ) * 7.0
	var posts: Array = [z["a"], z["b"]]
	if (posts[0] as Vector2).distance_to(c) > (posts[1] as Vector2).distance_to(c):
		posts.reverse()
	var linked := bool(z["linked"])
	if bool(z["block"]):
		# 絕緣手套：一條細電弧打在奶油色護盾上就斷了，濺出三點火花，小豬身上不帶電
		var mid: Vector2 = ((posts[0] as Vector2) + (posts[1] as Vector2)) * 0.5
		var dir := (mid - c).normalized() if mid.distance_to(c) > 1.0 else Vector2.DOWN
		var hit := c + dir * (r + 8.0)
		if linked and u < 0.6:
			arc(ci, jag(posts[0], hit, 4.0, key), 2.0)
		var w := 1.0 - 0.6 * u
		ci.draw_arc(c, r + 7.0, dir.angle() - 0.85, dir.angle() + 0.85, 14, INK, 9.0 * w)
		ci.draw_arc(c, r + 7.0, dir.angle() - 0.80, dir.angle() + 0.80, 14, CREAM, 4.5 * w)
		for i in 3:
			var sd := dir.rotated((float(i) - 1.0) * 0.8)
			var s0 := c + sd * (r + 13.0 + 14.0 * u)
			ci.draw_line(s0, s0 + sd * 6.0 * w, INK, 5.0 * w)
			ci.draw_line(s0, s0 + sd * 6.0 * w, YEL, 2.5 * w)
		return
	var lite := bool(z["lite"])
	if linked and u < 0.6:
		var fat := lerpf(4.5, 2.5, u / 0.6)
		for i in (1 if lite else 2):
			var a: Vector2 = posts[i]
			arc(ci, jag(a, c + (a - c).normalized() * (r + 1.0), 8.0, key + float(i) * 31.0), fat)
	# 小豬短暫帶電：貼著身體外緣的短鋸齒（右、右下、左下、左）
	var charge := 1.0 - u
	for ang in ([0.5, 2.6] if lite else [-0.15, 0.95, 2.2, 3.3]):
		var a0 := float(ang) + (hash01(key, float(ang)) - 0.5) * 0.4
		var span := 0.30 + 0.30 * charge
		arc(ci, _rim_jag(c, r + 5.0, a0 - span, a0 + span, key + float(ang)), 1.4 + 1.6 * charge)
	# 火花：四顆小方塊往外飛（方的，跟撿代幣的圓光點分開）
	for i in (2 if lite else 4):
		var ang2 := 0.35 + float(i) * 0.8 + hash01(float(z["key"]), float(i)) * 0.5
		var q := c + Vector2.from_angle(ang2) * (r + 8.0 + 34.0 * u)
		var hs := 3.6 * charge
		ci.draw_rect(Rect2(q - Vector2(hs + 1.8, hs + 1.8), Vector2(hs + 1.8, hs + 1.8) * 2.0), INK, true)
		ci.draw_rect(Rect2(q - Vector2(hs, hs), Vector2(hs, hs) * 2.0), YEL, true)


# ---------- 吸震墊：暗紅軟墊＋直條紋路，兩端一小段警示紋 ----------
static func _pad(ci: CanvasItem, board, p: Dictionary, d: Dictionary) -> void:
	var ctr: Vector2 = board.center_of(p)
	var a := PG.rot_rad(int(p["rot"]))
	var half := PG.bar_half(d)
	var rad := PG.bar_radius(d)
	var body := Rect2(-half - rad, -rad, 2.0 * (half + rad), 2.0 * rad)
	_pt(ci, ctr + Vector2(6, 6), a)
	ci.draw_rect(body.grow(3.0), SHADOW, true)
	_pt(ci, ctr, a)
	ci.draw_rect(body.grow(3.5), INK, true)
	ci.draw_rect(body, RED_DK, true)
	# 上緣一條軟墊（亮一點的紅），表示「這面會吸震」
	ci.draw_rect(Rect2(body.position + Vector2(rad * 0.9, 2.0), Vector2(body.size.x - rad * 1.8, rad * 0.75)), RED, true)
	# 縫線：等距直線
	var x := body.position.x + rad * 1.3
	while x < body.end.x - rad * 1.2:
		ci.draw_line(Vector2(x, body.position.y + 3.0), Vector2(x, body.end.y - 3.0), INK, 2.0)
		x += 8.0
	for sx in [-1.0, 1.0]:
		var cap := Rect2(Vector2(sx * (half + rad) - (rad * 0.9 if sx > 0 else 0.0), -rad), Vector2(rad * 0.9, 2.0 * rad))
		stripes(ci, cap, 4.0)
		ci.draw_rect(cap, INK, false, 2.0)
	_pt(ci)
	hp_pips(ci, ctr + Vector2(0, maxf(rad, absf(sin(a)) * half) + 9.0), p)


# ---------- 監視器：紅色監視範圍（平塗＋虛線框＋掃描扇形）＋方形機身＋鏡頭 ----------
static func _camera(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float) -> void:
	var ctr: Vector2 = board.raw_center_of(p)
	var ar: float = board.aura_px(d)
	ci.draw_circle(ctr, ar, Color(0.91, 0.15, 0.23, 0.13))
	var segs := 20
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		ci.draw_arc(ctr, ar, a0, a0 + TAU / float(segs) * 0.55, 4, Color(0.91, 0.15, 0.23, 0.85), 2.5)
	# 掃描扇形：慢慢左右擺
	var look := PI * 0.5 + sin(t * 1.3) * 0.9
	var fan := PackedVector2Array([ctr])
	for k in 7:
		var aa := look - 0.42 + 0.84 * float(k) / 6.0
		fan.append(ctr + Vector2(cos(aa), sin(aa)) * ar * 0.96)
	ci.draw_colored_polygon(fan, Color(0.91, 0.15, 0.23, 0.16))
	# 機身（跟著擊退位移抖）
	var bc: Vector2 = board.center_of(p)
	var r := float(d.get("r", 15.0))
	var box := Rect2(bc - Vector2(r, r * 0.78), Vector2(r * 2.0, r * 1.56))
	ci.draw_rect(Rect2(box.position + Vector2(5, 5), box.size).grow(2.0), SHADOW, true)
	# 頂上的警示紋支架
	var mount := Rect2(bc + Vector2(-r * 0.55, -r * 1.25), Vector2(r * 1.1, r * 0.5))
	ci.draw_rect(mount.grow(2.0), INK, true)
	stripes(ci, mount, 3.5)
	ci.draw_rect(box.grow(3.0), INK, true)
	ci.draw_rect(box, RED, true)
	# 鏡頭朝掃描方向
	var lens := bc + Vector2(cos(look), sin(look)) * r * 0.25
	ci.draw_circle(lens, r * 0.52, INK)
	ci.draw_circle(lens, r * 0.30, STEEL)
	ci.draw_circle(lens + Vector2(-r * 0.10, -r * 0.10), r * 0.11, CREAM)
	# 錄影燈：一閃一閃
	if fmod(t, 1.0) < 0.6:
		ci.draw_rect(Rect2(box.position + Vector2(3, 3), Vector2(5, 5)), YEL, true)
	hp_pips(ci, bc + Vector2(0, r + 9.0), p)


# ---------- 黏鼠板：黃色黏板＋格線＋黏膠點，兩端紅色警示條 ----------
static func _glue(ci: CanvasItem, board, p: Dictionary, d: Dictionary, font: Font) -> void:
	var r: Rect2 = board.rect_of(p).grow(-3.0)
	ci.draw_rect(Rect2(r.position + Vector2(6, 6), r.size), SHADOW, true)
	ci.draw_rect(r.grow(3.0), INK, true)
	ci.draw_rect(r, Color(d["color"]), true)
	var step := 10.0
	var x := r.position.x + step
	while x < r.end.x:
		ci.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.09, 0.08, 0.17, 0.22), 1.5)
		x += step
	var y := r.position.y + step
	while y < r.end.y:
		ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.09, 0.08, 0.17, 0.22), 1.5)
		y += step
	# 黏膠點（固定位置，不隨機）
	var blobs := [Vector2(0.22, 0.35), Vector2(0.40, 0.70), Vector2(0.62, 0.30), Vector2(0.80, 0.68)]
	for q in blobs:
		var c := r.position + Vector2(r.size.x * (q as Vector2).x, r.size.y * (q as Vector2).y)
		ci.draw_circle(c, 4.0, Color("#b0782a"))
		ci.draw_circle(c + Vector2(-1.2, -1.2), 1.4, CREAM)
	var cap := minf(16.0, r.size.x * 0.16)
	for sx in [0.0, 1.0]:
		var cr := Rect2(Vector2(r.position.x + sx * (r.size.x - cap), r.position.y), Vector2(cap, r.size.y))
		stripes(ci, cr, 4.0, RED, INK)
		ci.draw_rect(cr, INK, false, 2.0)
	COMIC.ctext(ci, font, r.get_center().x, r.get_center().y + 6.0, "黏", 16, INK, 0.0)


# ---------- 逆風扇：紅色方框＋圓形護網＋旋轉扇葉，上方兩個往上的箭頭 ----------
static func _fan(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float) -> void:
	var r: Rect2 = board.rect_of(p).grow(-4.0)
	var c := r.get_center()
	ci.draw_rect(Rect2(r.position + Vector2(6, 6), r.size), SHADOW, true)
	ci.draw_rect(r.grow(3.5), INK, true)
	ci.draw_rect(r, RED, true)
	# 下緣警示紋
	var strip := Rect2(r.position.x, r.end.y - 9.0, r.size.x, 9.0)
	stripes(ci, strip, 5.0)
	ci.draw_line(Vector2(r.position.x, strip.position.y), Vector2(r.end.x, strip.position.y), INK, 2.0)
	var gr := minf(r.size.x, r.size.y - 9.0) * 0.40
	var gc := Vector2(c.x, c.y - 3.0)
	ci.draw_circle(gc, gr + 3.0, INK)
	ci.draw_circle(gc, gr, STEEL)
	var spin := t * 9.0
	for k in 3:
		var a := spin + TAU * float(k) / 3.0
		var dv := Vector2(cos(a), sin(a))
		var nv := Vector2(-dv.y, dv.x)
		var blade := PackedVector2Array([gc + nv * 2.0, gc + dv * gr * 0.92 + nv * gr * 0.30,
			gc + dv * gr * 0.92 - nv * gr * 0.05, gc - nv * 2.0])
		ci.draw_colored_polygon(blade, Color("#c9cede"))
	ci.draw_circle(gc, gr * 0.22, INK)
	ci.draw_circle(gc, gr * 0.10, YEL)
	# 護網兩條十字線
	ci.draw_line(gc - Vector2(gr, 0), gc + Vector2(gr, 0), Color(0.09, 0.08, 0.17, 0.55), 1.5)
	ci.draw_line(gc - Vector2(0, gr), gc + Vector2(0, gr), Color(0.09, 0.08, 0.17, 0.55), 1.5)
	# 往上吹的箭頭（左上、右上角）
	for sx in [-1.0, 1.0]:
		var ac := Vector2(c.x + sx * (r.size.x * 0.5 - 8.0), r.position.y + 10.0)
		var bob := sin(t * 6.0) * 1.5
		var tri := PackedVector2Array([ac + Vector2(0, -6 + bob), ac + Vector2(6, 3 + bob), ac + Vector2(-6, 3 + bob)])
		ci.draw_colored_polygon(COMIC.inflated(tri, 2.0), INK)
		ci.draw_colored_polygon(tri, YEL)


# ---------- 終點站封條：底部格子整格黃黑斜紋，中間紅牌「封」 ----------
static func seal_slot(ci: CanvasItem, r: Rect2, font: Font) -> void:
	stripes(ci, r, 6.0)
	ci.draw_rect(r, INK, false, 3.0)
	var tag := Rect2(r.get_center() - Vector2(14, 11), Vector2(28, 22))
	ci.draw_rect(tag.grow(2.5), INK, true)
	ci.draw_rect(tag, RED, true)
	COMIC.ctext(ci, font, tag.get_center().x, tag.get_center().y + 6.0, "封", 16, CREAM, 0.0)
