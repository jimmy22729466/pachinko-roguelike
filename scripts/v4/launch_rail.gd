extends RefCounted
# 發射軌道（幾何＋預測）
#
# 球心線＝ ① 發射道純垂直上升（x=RAIL_CH_X，LAUNCH_Y → BEND_Y）
#          ＋② 出口曲線（三次貝茲）：從垂直平順彎到離手方向，終點 G.MOUTH
# 到 MOUTH 就離手，速度＝G.release_velocity(力道)，之後是單純的自由落體拋物線，不貼屋頂。
#
# 速度：發射道只受重力減速；最後 BRAKE_LEN 改成把 v² 線性收到離手速度，交接時沒有突然的停頓。
# step() 是唯一的推進規則，ball_mgr（實跑）與 simulate()（預測）共用。

const G = preload("res://scripts/v4/geom.gd")

enum {ON, OUT, BACK}   # step() 的結果：還在軌道上／到洞口離手／滑回拉把

const BEND_SEG := 40           # 出口曲線切幾段
const BEND_IN := 42.0          # 曲線起點的把手長（往上）
const BEND_OUT := 28.0         # 曲線終點的把手長（沿離手方向往回）

var grav := 980.0 * G.BALL_GRAVITY   # 球實際感受到的重力（px/s²）
var lane_len := G.LAUNCH_Y - G.BEND_Y   # 直線段長度


# 離手速度為 rel 時的出口曲線（取樣點）與總長
func bend(rel: Vector2) -> Dictionary:
	var p0 := Vector2(G.RAIL_CH_X, G.BEND_Y)
	var c1 := p0 + Vector2(0.0, -BEND_IN)
	var c2: Vector2 = G.MOUTH - rel.normalized() * BEND_OUT
	var pts := PackedVector2Array()
	var length := 0.0
	for i in BEND_SEG + 1:
		var p := p0.bezier_interpolate(c1, c2, G.MOUTH, float(i) / float(BEND_SEG))
		if i > 0:
			length += p.distance_to(pts[i - 1])
		pts.append(p)
	return {"pts": pts, "len": length}


# 推進一步。st 由呼叫端保管，開始時只需要 {"s": 0.0, "v": 初速}，其餘在第一步補上
func step(st: Dictionary, delta: float) -> int:
	if not st.has("rel"):
		var rel: Vector2 = G.release_velocity(G.launch_power(float(st["v"])), grav)
		var bd := bend(rel)
		st["rel"] = rel
		st["bend"] = bd["pts"]
		st["total"] = lane_len + float(bd["len"])
	var v := float(st["v"])
	var total := float(st["total"])
	var brake := total - G.BRAKE_LEN
	if float(st["s"]) >= brake:
		var v_in := float(st.get("vin", v))
		st["vin"] = v_in
		var k := clampf((float(st["s"]) - brake) / G.BRAKE_LEN, 0.0, 1.0)
		v = sqrt(lerpf(v_in * v_in, (st["rel"] as Vector2).length_squared(), k))
	else:
		v -= grav * delta
	st["v"] = v
	st["s"] = float(st["s"]) + v * delta
	if float(st["s"]) <= 0.0:
		return BACK
	return OUT if float(st["s"]) >= total else ON


# 目前走到的位置
func pos_on(st: Dictionary) -> Vector2:
	var s := float(st["s"])
	if s <= lane_len:
		return Vector2(G.RAIL_CH_X, G.LAUNCH_Y - s)
	s -= lane_len
	var pts: PackedVector2Array = st["bend"]
	for i in range(1, pts.size()):
		var d := pts[i - 1].distance_to(pts[i])
		if s <= d:
			return pts[i - 1].lerp(pts[i], s / d)
		s -= d
	return G.MOUTH


# 小豬會經過的範圍取樣（給 HUD 讓位檢查用）：發射道＋滿力的出口曲線與拋物線
func path_pts() -> Array:
	var sim := simulate(G.LAUNCH_V_MAX)
	var pts: Array = Array(sim["pts"] as PackedVector2Array)
	pts.append_array(Array(sim["flight"] as PackedVector2Array))
	return pts


# 依初速 v0 預測整條路線：{ok, why, pts, th, v, vel, flight, land}
#   pts＝軌道段；vel／v／th＝離手速度、速率、仰角（弧度）；flight＝離手後的自由落體，畫到 y_end 為止；land＝最後一點
func simulate(v0: float, dt := 1.0 / 120.0, y_end := G.FY0) -> Dictionary:
	var pts := PackedVector2Array([Vector2(G.RAIL_CH_X, G.LAUNCH_Y)])
	var st := {"s": 0.0, "v": v0}
	var res := ON
	for i in 6000:
		res = step(st, dt)
		if res != ON:
			break
		pts.append(pos_on(st))
	if res != OUT:
		return {"ok": false, "why": "力道不足，滑回拉把", "pts": pts, "th": 0.0, "v": 0.0,
			"vel": Vector2.ZERO, "flight": PackedVector2Array(), "land": Vector2.ZERO}
	pts.append(G.MOUTH)
	var rel: Vector2 = st["rel"]
	var vel := rel
	var p := G.MOUTH
	var fl := PackedVector2Array([p])
	for i in 900:
		vel.y += grav * dt
		vel *= 1.0 - G.BALL_DAMP * dt
		p += vel * dt
		if p.x < G.WALL_LEFT + G.BALL_R and vel.x < 0.0:      # 左牆反彈
			p.x = G.WALL_LEFT + G.BALL_R
			vel.x *= -G.SIDE_WALL_BOUNCE
		fl.append(p)
		if p.y >= y_end:
			break
	return {"ok": true, "why": "拋物線飛出", "pts": pts, "th": atan2(-rel.y, -rel.x), "v": rel.length(),
		"vel": rel, "flight": fl, "land": p}
