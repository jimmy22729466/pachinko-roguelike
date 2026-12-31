extends Node2D

# =====================================================================
# 第 4 級重擊的畫面演出（純視覺，只在真的觸發停頓時出現）
#   模糊：以撞擊點為中心的放射狀模糊，中心附近清楚、越往外越糊。平塗風格的唯一例外，別的地方不要用。
#         讀「到目前為止畫好的畫面」，所以要排在盤面、小豬、特效之後，HUD 與算式條（overlay）之前。
#   衝擊線：撞擊點往外的一圈尖條，畫在模糊上面。
# 時間用 host.fx_clock（真實秒數），平常整個隱藏，沒有成本。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")
const COMIC = preload("res://scripts/v4/comic.gd")

const RISE := 0.02          # 幾秒內到最強
const FADE := 0.20          # 停頓結束後幾秒內退掉
const CLEAR_R := 105.0      # 這個半徑內完全清楚（盤面 px）
const FULL_R := 380.0       # 到這個半徑糊到最強
const STREAK := 44.0        # 最強時往中心拖多長（盤面 px）；再長，10 次取樣就看得出一格一格的殘影
const LINES := 16
# 蓋住盤面與機台框；算式條與浮字畫在更上層，不受影響；左上角分數牌見 Lines
const AREA := Rect2(-80, -80, 880, 1590)

const CODE := """
shader_type canvas_item;
render_mode unshaded, blend_mix;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 center;
uniform float power = 0.0;
uniform float streak = 44.0;
uniform float clear_r = 105.0;
uniform float full_r = 380.0;
varying vec2 wp;

void vertex() {
	wp = VERTEX;
}

void fragment() {
	// 盤面 px 換成螢幕 UV 的比例：直接量，鏡頭縮放、位移、震動都自動算對
	vec2 per = vec2(dFdx(SCREEN_UV.x) / dFdx(wp.x), dFdy(SCREEN_UV.y) / dFdy(wp.y));
	vec2 d = wp - center;
	float m = smoothstep(clear_r, full_r, length(d));
	vec2 stp = normalize(d + vec2(0.001)) * per * streak * power * m / 9.0;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 10; i++) {
		c += textureLod(screen_tex, SCREEN_UV - stp * float(i), 0.0).rgb;
	}
	COLOR = vec4(c * 0.1, 1.0);
}
"""

var host: Node2D = null
var at := Vector2.ZERO
var t0 := 0.0
var hold := 0.0
var spin := 0.0
var blur: Node2D = null
var mat: ShaderMaterial = null


class Quad extends Node2D:
	func _draw() -> void:
		draw_rect(AREA, Color.WHITE, true)


class Lines extends Node2D:
	func _draw() -> void:
		get_parent().paint_lines(self)
		# 飛行分數牌畫在盤面那層，會一起被糊掉：在模糊上面補一張清楚的
		get_parent().host._draw_flight_score(self, get_parent().host._get_ui_font())


func _init() -> void:
	name = "ImpactFx"
	var sh := Shader.new()
	sh.code = CODE
	mat = ShaderMaterial.new()
	mat.shader = sh
	for q in [["streak", STREAK], ["clear_r", CLEAR_R], ["full_r", FULL_R]]:
		mat.set_shader_parameter(String(q[0]), float(q[1]))
	blur = Quad.new()
	blur.material = mat
	add_child(blur)
	add_child(Lines.new())
	visible = false


# pos＝撞擊點（盤面座標）、sec＝停頓的真實秒數、ang＝衝擊線的起始角度
func start(pos: Vector2, sec: float, ang: float) -> void:
	at = pos
	hold = sec
	spin = ang
	t0 = host.fx_clock
	mat.set_shader_parameter("center", pos)
	visible = true
	_apply()


func clear() -> void:
	visible = false
	hold = 0.0


# 模糊強度 0～1：停頓期間最強，結束後 FADE 秒內退到 0
func power() -> float:
	if not visible:
		return 0.0
	var age: float = host.fx_clock - t0
	if age <= hold:
		return clampf(0.5 + age / RISE, 0.0, 1.0)
	var k := clampf(1.0 - (age - hold) / FADE, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _process(_delta: float) -> void:
	if visible:
		_apply()


func _apply() -> void:
	if host.state != "flying" or host.fx_clock - t0 >= hold + FADE:
		clear()
		return
	mat.set_shader_parameter("power", power())
	get_child(1).queue_redraw()


# 長短相間的尖條：停頓時貼在撞擊點外圈，彈開後往外飛並變細
func paint_lines(ci: Node2D) -> void:
	var out := clampf((host.fx_clock - t0 - hold) / FADE, 0.0, 1.0)
	var wide := 9.0 * (1.0 - out)
	if wide < 0.6:
		return
	for i in LINES:
		var u := Vector2.from_angle(spin + TAU * float(i) / float(LINES))
		var n := u.orthogonal()
		var long := i % 2 == 0
		var a := at + u * ((86.0 if long else 104.0) + 90.0 * out)
		var b := at + u * ((206.0 if long else 160.0) + 130.0 * out)
		var w := wide * (1.0 if long else 0.65)
		ci.draw_colored_polygon(PackedVector2Array([a - u * 6.0, b + n * (w + 3.5), b + u * 4.0, b - n * (w + 3.5)]), COMIC.INK)
		ci.draw_colored_polygon(PackedVector2Array([a + u * 6.0, b + n * w - u * 3.0, b - n * w - u * 3.0]),
			COMIC.CREAM if long else COMIC.YEL)
