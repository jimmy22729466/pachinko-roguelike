extends RefCounted

# =====================================================================
# AnimalArt：從零件資料的 look 字典畫出動物特徵（v4.39）
#
# 盤面上的零件形狀（圓釘、徽章、桿、轉子、多邊形、弧板、場、洞口）照舊由 game.gd 畫，
# 這裡只負責「疊上去」的動物特徵，讓每種動物一眼認得出來：
#   back()  ── 畫在本體「後面」：尖刺、鬃毛、尾屏、翅膀、耳朵、冠羽、鰭、鉗、捲尾
#   front() ── 畫在本體「上面」：眼睛、嘴喙、角、鬍鬚、殼紋、鱗片
#   flock() ── 場地型動物（雁群、魚群）的小剪影
# 全部是平塗＋墨紫黑粗邊，不做漸層與柔光；座標以 ctr 為中心、r 為本體半徑等比縮放，
# 所以同一份 look 在盤面、手牌圖示與圖鑑都能用。新增動物只要寫 look，不必改這支檔案以外的繪圖程式。
#
# look 欄位：
#   eyes: "dot" | "big" | "sleepy"   beak: "short" | "long" | "hook"
#   ears: "round" | "long" | "pointy" | "tuft"
#   spikes: int  shell: "hex" | "band" | "spiral"  mane / horn / fan / fins / claws / whiskers / wings / scales: bool
#   crest: Color  tail: "curl"  flock: int
# =====================================================================

const COMIC := preload("res://scripts/v4/comic.gd")

const INK := Color("#17142b")
const CREAM := Color("#f6f4fb")
const BEAK := Color("#ffb13d")
const HORN := Color("#efe6cf")

# ---------- 貼圖型動物（v4.76）：大象用兩張手繪圖，待機／噴射 ----------
# 兩張圖是同一套裁切映射（角色中心 x、腳底 y 對齊），所以直接疊在同一個框裡不會跳位。
const SPRITE_BOX := 520.0
static var _tex_cache := {}


static func sprite_kind(d: Dictionary) -> String:
	return String(d.get("sprite", ""))


static func _tex(kind: String) -> Texture2D:
	if not _tex_cache.has(kind):
		var path := "res://art/%s.png" % kind
		_tex_cache[kind] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[kind]


# 在「目前這個 draw 變換」的原點畫貼圖型動物，w＝畫面上要幾像素寬（會等比縮放）
# state：大象 idle／fire；麻雀 idle（收翅）／open（張翅）／hit（被打到）
static func sprite(ci: CanvasItem, kind: String, state: String, w: float,
		alpha: float = 1.0, squash: Vector2 = Vector2.ONE, tint: Color = Color.WHITE) -> void:
	# tint 給近黑色就是影子：同一張圖的透明輪廓，形狀一定跟本體一樣
	var t: Texture2D = _tex("%s_%s" % [kind, state])
	if t == null:
		t = _tex("%s_idle" % kind)
	if t == null:
		return
	var s := w / SPRITE_BOX
	var hx := SPRITE_BOX * 0.5 * s * squash.x
	var hy := SPRITE_BOX * 0.5 * s * squash.y
	ci.draw_texture_rect(t, Rect2(-hx, -hy, hx * 2.0, hy * 2.0), false, Color(tint, alpha))


# 貼圖不透明部分的輪廓（中心在原點、畫布寬＝1）：給「有沒有點到牠」用
static var _sprite_polys := {}
static func sprite_polys(kind: String, state: String) -> Array:
	var key := "%s_%s" % [kind, state]
	if _sprite_polys.has(key):
		return _sprite_polys[key]
	var out: Array = []
	var t := _tex(key)
	var img: Image = t.get_image() if t != null else null
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		img.resize(128, 128, Image.INTERPOLATE_BILINEAR)
		var bm := BitMap.new()
		bm.create_from_image_alpha(img, 0.3)
		for q in bm.opaque_to_polygons(Rect2i(0, 0, 128, 128), 1.0):
			var pts := PackedVector2Array()
			for v in q:
				pts.append(v / 128.0 - Vector2(0.5, 0.5))
			out.append(pts)
	if out.is_empty():
		out = [disc_loop(Vector2.ZERO, 0.42)]
	_sprite_polys[key] = out
	return out


# 每種貼圖動物「畫多大」：以一個格子寬（G.CELL）為基準
# 大象 3×2 用 1.12（跟佔格差不多）；麻雀佔 1 格，畫 1.65（畫布 33px、鳥身約 28px），
# 跟刺蝟（本體 38px 含刺）放在一起才不會覺得麻雀比 1×1 應有的尺寸大一號
const SPRITE_W := {"elephant": 1.12, "sparrow": 1.65}


static func sprite_width(kind: String, foot_px: float) -> float:
	return foot_px * float(SPRITE_W.get(kind, 1.12))


# ---------- 本體後面 ----------
# 特徵只在 back_items() 定義一次：back() 拿去畫、outline() 拿去算影子輪廓，兩者才不會長得不一樣
static func back(ci: CanvasItem, look: Dictionary, ctr: Vector2, r: float, col: Color, t: float = 0.0) -> void:
	for it in back_items(look, ctr, r, col, t):
		match String(it["k"]):
			"poly":
				COMIC.poly(ci, it["pts"], it["fill"], it["w"])
			"disc":
				COMIC.disc(ci, it["c"], it["r"], it["fill"], it["w"])
			"dot":
				ci.draw_circle(it["c"], it["r"], it["fill"])
			"line":
				ci.draw_line(it["a"], it["b"], it["fill"], it["w"])
			"arc":
				ci.draw_arc(it["c"], it["r"], it["a0"], it["a1"], it["n"], it["fill"], it["w"])


static func _add_poly(out: Array, pts: PackedVector2Array, fill: Color, w: float) -> void:
	out.append({"k": "poly", "pts": pts, "fill": fill, "w": w})


static func _add_disc(out: Array, c: Vector2, r: float, fill: Color, w: float) -> void:
	out.append({"k": "disc", "c": c, "r": r, "fill": fill, "w": w})


static func _add_dot(out: Array, c: Vector2, r: float, fill: Color) -> void:
	out.append({"k": "dot", "c": c, "r": r, "fill": fill})


static func _add_line(out: Array, a: Vector2, b: Vector2, fill: Color, w: float) -> void:
	out.append({"k": "line", "a": a, "b": b, "fill": fill, "w": w})


static func _add_arc(out: Array, c: Vector2, r: float, a0: float, a1: float, n: int, fill: Color, w: float) -> void:
	out.append({"k": "arc", "c": c, "r": r, "a0": a0, "a1": a1, "n": n, "fill": fill, "w": w})


static func back_items(look: Dictionary, ctr: Vector2, r: float, col: Color, t: float = 0.0) -> Array:
	var out: Array = []
	if look.is_empty():
		return out
	var dark := col.darkened(0.35)
	# 尖刺：刺蝟／海膽，一圈墨邊三角
	var n := int(look.get("spikes", 0))
	if n > 0:
		var tri := PackedVector2Array()
		for i in n:
			var a := -PI * 0.5 + TAU * float(i) / float(n)
			var a0 := a - PI / float(n) * 0.75
			var a1 := a + PI / float(n) * 0.75
			tri = PackedVector2Array([ctr + Vector2(cos(a0), sin(a0)) * r * 0.82,
				ctr + Vector2(cos(a), sin(a)) * r * 1.42, ctr + Vector2(cos(a1), sin(a1)) * r * 0.82])
			_add_poly(out, tri, dark, 2.0)
	# 鬃毛：獅子，一圈鋸齒色塊
	if bool(look.get("mane", false)):
		var mane := COMIC.burst(ctr, r * 1.36, 14, 0.80)
		_add_poly(out, mane, Color("#e8892f"), 3.0)
	# 尾屏：孔雀，上半圈扇形羽毛＋眼斑
	if bool(look.get("fan", false)):
		for i in 7:
			var a := PI + PI * (float(i) + 0.5) / 7.0
			var tip := ctr + Vector2(cos(a), sin(a)) * r * 1.55
			var fp := PackedVector2Array([ctr + Vector2(cos(a - 0.20), sin(a - 0.20)) * r * 0.7,
				tip, ctr + Vector2(cos(a + 0.20), sin(a + 0.20)) * r * 0.7])
			_add_poly(out, fp, Color("#2fa58a"), 2.0)
			_add_disc(out, ctr + Vector2(cos(a), sin(a)) * r * 1.30, r * 0.11, Color("#3a5fd8"), 1.5)
	# 翅膀：左右兩片
	if bool(look.get("wings", false)):
		var flap := sin(t * WING_RATE) * 0.12
		for sx in [-1.0, 1.0]:
			var w := PackedVector2Array([ctr + Vector2(sx * r * 0.55, -r * 0.15),
				ctr + Vector2(sx * r * 1.45, -r * (0.55 + flap)),
				ctr + Vector2(sx * r * 1.30, r * 0.05), ctr + Vector2(sx * r * 0.60, r * 0.35)])
			_add_poly(out, w, dark, 2.5)
	# 耳朵
	match String(look.get("ears", "")):
		"round":
			for sx in [-1.0, 1.0]:
				_add_disc(out, ctr + Vector2(sx * r * 0.68, -r * 0.72), r * 0.32, col, 2.5)
				_add_dot(out, ctr + Vector2(sx * r * 0.68, -r * 0.72), r * 0.15, Color("#ffb4c8"))
		"long":
			for sx in [-1.0, 1.0]:
				var e := PackedVector2Array([ctr + Vector2(sx * r * 0.42, -r * 0.55),
					ctr + Vector2(sx * r * 0.62, -r * 1.65), ctr + Vector2(sx * r * 0.18, -r * 1.55),
					ctr + Vector2(sx * r * 0.08, -r * 0.62)])
				_add_poly(out, e, col, 2.5)
				_add_line(out, ctr + Vector2(sx * r * 0.30, -r * 0.75), ctr + Vector2(sx * r * 0.40, -r * 1.40),
					Color("#ffb4c8"), maxf(2.0, r * 0.10))
		"pointy":
			for sx in [-1.0, 1.0]:
				var e2 := PackedVector2Array([ctr + Vector2(sx * r * 0.25, -r * 0.70),
					ctr + Vector2(sx * r * 0.85, -r * 1.35), ctr + Vector2(sx * r * 0.82, -r * 0.40)])
				_add_poly(out, e2, dark, 2.5)
		"tuft":
			for sx in [-1.0, 1.0]:
				var e3 := PackedVector2Array([ctr + Vector2(sx * r * 0.30, -r * 0.80),
					ctr + Vector2(sx * r * 0.80, -r * 1.30), ctr + Vector2(sx * r * 0.85, -r * 0.55)])
				_add_poly(out, e3, dark, 2.5)
	# 冠羽：頭頂三片羽毛
	if look.has("crest"):
		var cc: Color = look["crest"]
		for i in 3:
			var a := -PI * 0.5 + (float(i) - 1.0) * 0.32
			var cp := PackedVector2Array([ctr + Vector2(cos(a - 0.14), sin(a - 0.14)) * r * 0.75,
				ctr + Vector2(cos(a), sin(a)) * r * 1.45, ctr + Vector2(cos(a + 0.14), sin(a + 0.14)) * r * 0.75])
			_add_poly(out, cp, cc, 2.0)
	# 鰭：背鰭＋左右胸鰭
	if bool(look.get("fins", false)):
		_add_poly(out, PackedVector2Array([ctr + Vector2(-r * 0.35, -r * 0.80),
			ctr + Vector2(r * 0.10, -r * 1.45), ctr + Vector2(r * 0.40, -r * 0.78)]), dark, 2.5)
		for sx in [-1.0, 1.0]:
			_add_poly(out, PackedVector2Array([ctr + Vector2(sx * r * 0.80, r * 0.05),
				ctr + Vector2(sx * r * 1.35, r * 0.45), ctr + Vector2(sx * r * 0.72, r * 0.50)]), dark, 2.0)
	# 鉗：螃蟹／鼴鼠，左右兩隻大鉗
	if bool(look.get("claws", false)):
		for sx in [-1.0, 1.0]:
			var cc2 := ctr + Vector2(sx * r * 1.10, -r * 0.35)
			_add_disc(out, cc2, r * 0.36, dark, 2.5)
			_add_line(out, cc2, cc2 + Vector2(sx * r * 0.30, -r * 0.30), INK, maxf(2.0, r * 0.10))
	# 捲尾：猴子
	if String(look.get("tail", "")) == "curl":
		var tc := ctr + Vector2(r * 1.05, r * 0.55)
		_add_arc(out, tc, r * 0.38, -PI * 0.2, PI * 1.5, 14, INK, maxf(4.0, r * 0.22))
		_add_arc(out, tc, r * 0.38, -PI * 0.2, PI * 1.5, 14, dark, maxf(2.0, r * 0.12))
	return out


# ---------- 影子輪廓 ----------
static func disc_loop(c: Vector2, r: float, n: int = 32) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(TAU * float(i) / float(n)) * r)
	return pts


# 本體輪廓 body ＋ look 的後方特徵，合併成外輪廓（含墨線寬度）。
# 合併過才能用半透明一次填滿，特徵跟本體重疊的地方不會疊出深色塊
static func outline(body: PackedVector2Array, look: Dictionary, ctr: Vector2, r: float, t: float = 0.0) -> Array:
	var out: Array = [body]
	for it in back_items(look, ctr, r, Color.WHITE, t):
		match String(it["k"]):
			"poly":
				for q in Geometry2D.offset_polygon(it["pts"], float(it["w"]) * 0.5):
					out = _merge_in(out, q)
			"disc":
				out = _merge_in(out, disc_loop(it["c"], float(it["r"]) + float(it["w"]), 20))
			"arc":
				var line := PackedVector2Array()
				for i in int(it["n"]) + 1:
					line.append(it["c"] + Vector2.from_angle(lerpf(it["a0"], it["a1"], float(i) / float(it["n"]))) * float(it["r"]))
				for q in Geometry2D.offset_polyline(line, float(it["w"]) * 0.5):
					if not Geometry2D.is_polygon_clockwise(q):
						out = _merge_in(out, q)
	return out


static func _merge_in(list: Array, q: PackedVector2Array) -> Array:
	var cur := q
	var rest: Array = []
	for o in list:
		var outer: Array = []
		for m in Geometry2D.merge_polygons(cur, o):
			if not Geometry2D.is_polygon_clockwise(m):   # 順時針＝洞，影子不留洞
				outer.append(m)
		if outer.size() == 1:
			cur = outer[0]
		else:
			rest.append(o)
	rest.append(cur)
	return rest


# 拍翅與群體飄動的速度（rad/s；DRIFT 是每秒幾趟）
const WING_RATE := 3.0
const FLOCK_WING_RATE := 4.0
const FLOCK_SWAY_RATE := 1.5
const FLOCK_DRIFT := 0.18


# 拍翅只取 9 段，輪廓才能快取
static func flap_step(look: Dictionary, t: float) -> int:
	return roundi(sin(t * WING_RATE) * 4.0) if bool(look.get("wings", false)) else 0


static func flap_time(step: int) -> float:
	return asin(clampf(float(step) / 4.0, -1.0, 1.0)) / WING_RATE


# ---------- 本體上面 ----------
static func front(ci: CanvasItem, look: Dictionary, ctr: Vector2, r: float, col: Color) -> void:
	if look.is_empty():
		return
	# 殼紋（畫在眼睛下面）
	match String(look.get("shell", "")):
		"hex":
			for i in 6:
				var a := TAU * float(i) / 6.0
				var q := ctr + Vector2(cos(a), sin(a)) * r * 0.48
				ci.draw_line(q, ctr + Vector2(cos(a + TAU / 6.0), sin(a + TAU / 6.0)) * r * 0.48, INK, 2.0)
				ci.draw_line(q, ctr + Vector2(cos(a), sin(a)) * r * 0.88, INK, 2.0)
		"band":
			for k in 3:
				var y := (float(k) - 1.0) * r * 0.36
				var hw := sqrt(maxf(0.0, r * r * 0.80 - y * y))
				ci.draw_line(ctr + Vector2(-hw, y), ctr + Vector2(hw, y), INK, 2.5)
		"spiral":
			var pts := PackedVector2Array()
			for k in 22:
				var a := float(k) * 0.55
				pts.append(ctr + Vector2(cos(a), sin(a)) * r * (0.12 + 0.032 * float(k)))
			ci.draw_polyline(pts, INK, 2.5)
	# 鱗片：蛇，小弧排列
	if bool(look.get("scales", false)):
		for k in 3:
			ci.draw_arc(ctr + Vector2((float(k) - 1.0) * r * 0.45, r * 0.35), r * 0.20, 0.0, PI, 6, INK, 1.5)
	# 角：犀牛
	if bool(look.get("horn", false)):
		COMIC.poly(ci, PackedVector2Array([ctr + Vector2(-r * 0.22, r * 0.05),
			ctr + Vector2(0, -r * 0.85), ctr + Vector2(r * 0.22, r * 0.05)]), HORN, 2.5)
	# 眼睛：左右兩顆，奶油眼白＋黑瞳（大眼＝貓頭鷹；瞇眼＝蝸牛／鼴鼠）
	var es := String(look.get("eyes", ""))
	if es != "":
		var ey := -r * 0.18 if not look.has("beak") else -r * 0.28
		var ex := r * 0.36
		for sx in [-1.0, 1.0]:
			var ep := ctr + Vector2(sx * ex, ey)
			match es:
				"big":
					COMIC.disc(ci, ep, r * 0.32, Color("#ffd23f"), 2.5)
					ci.draw_circle(ep, r * 0.16, INK)
					ci.draw_circle(ep + Vector2(-r * 0.05, -r * 0.06), r * 0.05, CREAM)
				"sleepy":
					ci.draw_arc(ep, r * 0.16, 0.0, PI, 8, INK, maxf(2.0, r * 0.08))
				_:
					COMIC.disc(ci, ep, r * 0.20, CREAM, 2.0)
					ci.draw_circle(ep + Vector2(0, r * 0.03), r * 0.10, INK)
	# 嘴喙／嘴型
	# 鴨嘴：扁平寬嘴
	if bool(look.get("bill", false)):
		COMIC.poly(ci, PackedVector2Array([ctr + Vector2(-r * 0.30, r * 0.06), ctr + Vector2(-r * 0.18, r * 0.50),
			ctr + Vector2(r * 0.18, r * 0.50), ctr + Vector2(r * 0.30, r * 0.06)]), BEAK, 2.5)
		ci.draw_line(ctr + Vector2(-r * 0.20, r * 0.30), ctr + Vector2(r * 0.20, r * 0.30), INK, 2.0)
	# 鱷魚長嘴：方形吻部＋上排牙
	if bool(look.get("snout", false)):
		COMIC.poly(ci, PackedVector2Array([ctr + Vector2(-r * 0.34, -r * 0.05), ctr + Vector2(r * 0.34, -r * 0.05),
			ctr + Vector2(r * 0.30, r * 0.44), ctr + Vector2(-r * 0.30, r * 0.44)]), col.lightened(0.10), 2.5)
		for k in 4:
			var tx := (float(k) - 1.5) * r * 0.16
			COMIC.poly(ci, PackedVector2Array([ctr + Vector2(tx - r * 0.05, r * 0.05),
				ctr + Vector2(tx + r * 0.05, r * 0.05), ctr + Vector2(tx, r * 0.22)]), CREAM, 1.2)
	# 青蛙大嘴：一道橫過臉的弧線
	if bool(look.get("wide_mouth", false)):
		ci.draw_arc(ctr + Vector2(0, r * 0.06), r * 0.60, 0.28, PI - 0.28, 16, INK, maxf(3.0, r * 0.13))
	match String(look.get("beak", "")):
		"short":
			COMIC.poly(ci, PackedVector2Array([ctr + Vector2(-r * 0.16, -r * 0.02),
				ctr + Vector2(r * 0.16, -r * 0.02), ctr + Vector2(0, r * 0.26)]), BEAK, 2.0)
		"long":
			COMIC.poly(ci, PackedVector2Array([ctr + Vector2(-r * 0.12, -r * 0.08),
				ctr + Vector2(r * 0.12, -r * 0.08), ctr + Vector2(0, r * 0.72)]), BEAK, 2.0)
		"hook":
			COMIC.poly(ci, PackedVector2Array([ctr + Vector2(-r * 0.20, -r * 0.08),
				ctr + Vector2(r * 0.20, -r * 0.08), ctr + Vector2(r * 0.10, r * 0.30),
				ctr + Vector2(-r * 0.04, r * 0.40)]), BEAK, 2.0)
	# 鼻孔：河馬，大鼻頭上兩個黑點
	if bool(look.get("nostrils", false)):
		var nc := ctr + Vector2(0, r * 0.35)
		COMIC.disc(ci, nc, r * 0.42, col.lightened(0.18), 2.0)
		for sx in [-1.0, 1.0]:
			ci.draw_circle(nc + Vector2(sx * r * 0.16, 0), r * 0.08, INK)
	# 鬍鬚：倉鼠／兔子／鼴鼠
	if bool(look.get("whiskers", false)):
		var nz := ctr + Vector2(0, r * 0.12)
		ci.draw_circle(nz, r * 0.09, Color("#ff7aa8"))
		for sx in [-1.0, 1.0]:
			for k in 2:
				ci.draw_line(nz + Vector2(sx * r * 0.18, 0), nz + Vector2(sx * r * 0.62, (float(k) - 0.5) * r * 0.28),
					INK, 1.5)


# ---------- 面向記號（衝撞、朝面向丟的動物）：象鼻，或一個奶油色箭頭 ----------
# dir 是面向（單位向量），reach 是從 ctr 到本體邊緣的距離
static func facing(ci: CanvasItem, look: Dictionary, ctr: Vector2, dir: Vector2, reach: float, col: Color) -> void:
	var nv := Vector2(-dir.y, dir.x)
	if bool(look.get("trunk", false)):
		# 象鼻：從臉往面向伸出去的粗管，末端微捲
		var p0 := ctr + dir * reach * 0.05
		var p1 := ctr + dir * reach * 0.62 + nv * reach * 0.06
		var p2 := ctr + dir * reach * 0.92 - nv * reach * 0.04
		var pts := PackedVector2Array([p0, p1, p2])
		var w := maxf(10.0, reach * 0.30)
		ci.draw_polyline(pts, INK, w + 6.0)
		ci.draw_polyline(pts, col.lightened(0.12), w)
		# 象鼻上的皺褶
		for k in 3:
			var q := p0.lerp(p2, 0.3 + 0.2 * float(k))
			ci.draw_line(q - nv * w * 0.35, q + nv * w * 0.35, INK, 2.0)
		ci.draw_arc(p2 + nv * w * 0.45, w * 0.45, 0.0, TAU, 10, INK, 3.0)
		return
	var tip := ctr + dir * (reach - 2.0)
	var tri := PackedVector2Array([tip, tip - dir * 14.0 + nv * 9.0, tip - dir * 9.0, tip - dir * 14.0 - nv * 9.0])
	COMIC.poly(ci, tri, CREAM, 2.5)


# ---------- 群體剪影（雁群、魚群） ----------
# kind：天空的鳥畫成 V 字小鳥，海裡的畫成小魚；dir 為行進方向
static func flock(ci: CanvasItem, look: Dictionary, a: Vector2, b: Vector2, region: String, t: float, size: float) -> void:
	var n := int(look.get("flock", 0))
	if n <= 0:
		return
	var dir := (b - a).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	for k in n:
		var ph := fmod(t * FLOCK_DRIFT + float(k) / float(n), 1.0)
		var q := a.lerp(b, ph) + nrm * sin(t * FLOCK_SWAY_RATE + float(k)) * size * 0.25
		if region == "sea":
			var body := PackedVector2Array([q + dir * size, q + nrm * size * 0.45, q - dir * size * 0.6,
				q - nrm * size * 0.45])
			COMIC.poly(ci, body, Color("#c9d6e6"), 2.0)
			COMIC.poly(ci, PackedVector2Array([q - dir * size * 0.5, q - dir * size * 1.1 + nrm * size * 0.5,
				q - dir * size * 1.1 - nrm * size * 0.5]), Color("#c9d6e6"), 2.0)
			ci.draw_circle(q + dir * size * 0.45, size * 0.12, INK)
		else:
			var flap := sin(t * FLOCK_WING_RATE + float(k) * 1.7) * size * 0.25
			var w0 := q - dir * size * 0.5 + nrm * size * 0.9 + nrm * flap
			var w1 := q - dir * size * 0.5 - nrm * size * 0.9 - nrm * flap
			ci.draw_polyline(PackedVector2Array([w0, q + dir * size * 0.4, w1]), INK, maxf(4.0, size * 0.42))
			ci.draw_polyline(PackedVector2Array([w0, q + dir * size * 0.4, w1]), Color("#5a4a3a"), maxf(2.0, size * 0.22))
			ci.draw_circle(q + dir * size * 0.55, size * 0.22, BEAK)


# ---------- 洞口動物（蛤蜊、海星、電鰻、鯨魚）：畫在結算杯上 ----------
static func pocket(ci: CanvasItem, d: Dictionary, r: Rect2, t: float) -> void:
	var c := r.get_center() + Vector2(0, -r.size.y * 0.5 - 2.0)
	var col: Color = d["color"]
	match String(d.get("eff", "")):
		"pocket_copy":
			COMIC.poly(ci, COMIC.star(c, 15.0, 6.5, 5), Color("#ff9a5c"), 2.5)
			ci.draw_circle(c + Vector2(-3, -2), 1.8, INK)
			ci.draw_circle(c + Vector2(3, -2), 1.8, INK)
		"pocket_chain":
			# 電鰻：一條鋸齒閃電身體
			var z := PackedVector2Array()
			for k in 7:
				z.append(c + Vector2(-r.size.x * 0.36 + r.size.x * 0.12 * float(k), (5.0 if k % 2 == 0 else -5.0)))
			ci.draw_polyline(z, INK, 7.0)
			ci.draw_polyline(z, Color("#ffe14d"), 3.5)
			ci.draw_circle(z[z.size() - 1], 4.5, INK)
			ci.draw_circle(z[z.size() - 1], 1.5, CREAM)
		_:
			if bool(d.get("look", {}).get("fins", false)):
				# 鯨魚：杯子兩側尾鰭＋噴水
				var tail := c + Vector2(r.size.x * 0.40, 2.0)
				COMIC.poly(ci, PackedVector2Array([tail, tail + Vector2(12, -12), tail + Vector2(14, 4)]), col.darkened(0.3), 2.5)
				var sp := 0.5 + 0.5 * sin(t * 4.0)
				for k in 3:
					var a := -PI * 0.5 + (float(k) - 1.0) * 0.45
					ci.draw_line(c + Vector2(-r.size.x * 0.20, -2), c + Vector2(-r.size.x * 0.20, -2) +
						Vector2(cos(a), sin(a)) * (10.0 + 4.0 * sp), Color("#bfe6ff"), 3.0)
			else:
				# 蛤蜊：上下兩片扇貝殼
				var sh := PackedVector2Array()
				for k in 9:
					var a2 := PI + PI * float(k) / 8.0
					sh.append(c + Vector2(cos(a2) * 15.0, sin(a2) * 11.0))
				COMIC.poly(ci, sh, Color("#f2d7b5"), 2.5)
				for k2 in 3:
					var a3 := PI + PI * (float(k2) + 1.0) / 4.0
					ci.draw_line(c, c + Vector2(cos(a3) * 13.0, sin(a3) * 9.0), INK, 1.5)
