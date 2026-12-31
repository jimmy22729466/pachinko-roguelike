extends RefCounted

# 結算演出（TALLY）的節奏表：碰撞總分移到中央 → 逐隻逐項加減 → 這投分數蓋章。
#   game.gd 照 build() 排好的步驟播。要調快慢只改這裡的常數；這裡不碰畫面，也不改分數。

const MOVE := 0.90               # 碰撞總分從算式條移到中央（緩入緩出，背景同步漸暗）
const HOLD := 0.40               # 到中央後先停，讓人記住起始數字
const LOOK := 0.20               # 加「洞口／道具 +N」前，先亮出是哪一隻、哪一格
const ADD := 0.42                # 「+N」蓋下後停多久
const HUSH := 0.50               # 終點站倍率蓋下前的安靜
const MUL := 1.30                # 終點站倍率蓋下後的停頓，再乘下面的倍數
const MUL_BY_X := 0.20           # 倍率越大停越久：×(1 + 這個 × (倍率 − 1))，最多 MUL_X_MAX 倍；折扣固定 1 倍
const MUL_X_MAX := 1.5
const LATER := 0.70              # 第 2 隻起的時間倍數（全場倍率最大的那一下不縮）
const NONE := 0.50               # 「沒有額外加減分」停多久（不屏息，總分也只停 NONE_TOTAL）
const NONE_TOTAL := 0.80
const SKIP_HOLD := 0.60          # 快轉後總分至少看得到幾秒
const OUT_QUICK := 0.08          # 立即收場的退場秒數

# 分數輕重（這投分數 ÷ 突破線）：0 小分數帶過｜1 一般｜2 大分數或這一投突破
const SMALL_AT := 0.08
const BIG_AT := 0.35
#   item 逐項加減的時間倍數｜breath 蓋總分前屏息｜total 總分停留｜out 退場
#   one／all 單隻／多隻的總長上限（秒，從移動開始算）｜shake 震動倍數｜db 音量加減
const TIERS := [
	{"item": 0.80, "breath": 0.30, "total": 0.80, "out": 0.20, "one": 5.2, "all": 8.0, "shake": 0.35, "db": -5.0},
	{"item": 1.00, "breath": 0.50, "total": 1.00, "out": 0.25, "one": 6.2, "all": 12.0, "shake": 1.0, "db": 0.0},
	{"item": 1.00, "breath": 0.70, "total": 1.20, "out": 0.25, "one": 6.8, "all": 12.0, "shake": 1.7, "db": 3.0},
]


static func tier_of(shot: float, target: float, breaks: bool) -> int:
	if breaks:
		return 2
	var r := shot / maxf(1.0, target)
	return 0 if r < SMALL_AT else (2 if r >= BIG_AT else 1)


# 一隻小豬還沒算終點站的聲勢（只有碰撞與落地基礎分）；欄位見 game._queue_tally()
static func coll_hype(q: Dictionary) -> float:
	return (float(q["raw"]) + float(q["base"])) * _own_mul(q)


static func _own_mul(q: Dictionary) -> float:
	return float(q["ball_mult"]) * float(q["settle_mul"]) * float(q["split_mul"]) * float(q["carry_mul"])


# 排出整場步驟，每一步 {k 種類, sec 秒數, to 這步之後的總分, …}：
#   move 移到中央｜hold 停｜look 亮出小豬與格子 {i, hush}｜add 加分 {i, label, n}｜mul 倍率 {i, label, m, n}
#   none 沒有加減分｜breath 屏息｜total 總分
#   n 是對總分的實際影響（已乘接力與管理費），全部加起來剛好從碰撞總分走到 shot
#   score_of 把聲勢換成分數（game 傳入，跟入帳同一套公式）
static func build(balls: Array, score_of: Callable, shot: float, tier: int) -> Array:
	var tr: Dictionary = TIERS[tier]
	var cap := float(tr["one" if balls.size() <= 1 else "all"]) - float(tr["out"])
	var items := _items(balls, score_of, shot)
	var q := 1.0
	var steps := _steps(items, tr, q)
	while seconds(steps) > cap and q > 0.15:     # 太長就只壓縮逐項的部分
		q -= 0.05
		steps = _steps(items, tr, q)
	return steps


static func seconds(steps: Array) -> float:
	var t := 0.0
	for s in steps:
		t += float(s["sec"])
	return t


# 逐隻逐項的加減分；影響是 0 的不演
static func _items(balls: Array, score_of: Callable, shot: float) -> Array:
	var h := 0.0
	for b in balls:
		h += coll_hype(b)
	var at: float = score_of.call(h)
	var out: Array = [{"k": "start", "to": at}]
	for i in balls.size():
		var b: Dictionary = balls[i]
		var extra := float(b["extra"]) * _own_mul(b)
		var m := float(b["pmul"])
		var saved := bool(b.get("saved", false))
		var tail := (coll_hype(b) + extra) * (m - 1.0)
		var label := "道具" if (b["pocket"] as Dictionary).is_empty() else "洞口"
		for it in [{"k": "add", "label": label, "h": extra},
				{"k": "mul", "label": "救生圈" if saved else "終點站", "m": m, "h": tail}]:
			h += float(it["h"])
			var to: float = score_of.call(h)
			if to == at:
				continue
			it.merge({"i": i, "n": to - at, "to": to})
			at = to
			out.append(it)
	# 浮點誤差造成的取整差併進最後一項
	out.back()["to"] = shot
	if out.size() > 1:
		out.back()["n"] = shot - float(out[out.size() - 2]["to"])
	return out


static func _steps(items: Array, tr: Dictionary, q: float) -> Array:
	var at := float(items[0]["to"])
	var out: Array = [{"k": "move", "sec": MOVE, "to": at}, {"k": "hold", "sec": HOLD, "to": at}]
	var top := 0.0
	for it in items:
		top = maxf(top, float(it.get("m", 0.0)))
	var first := -1
	for it in items.slice(1):
		if first < 0:
			first = int(it["i"])
		var f := float(tr["item"]) * q
		var later := LATER if int(it["i"]) != first else 1.0
		var mul: bool = it["k"] == "mul"
		out.append({"k": "look", "sec": (HUSH if mul else LOOK) * f * later, "to": at, "i": it["i"], "hush": mul})
		at = float(it["to"])
		var st: Dictionary = it.duplicate()
		if mul:
			var m := float(it["m"])
			st["sec"] = MUL * f * clampf(1.0 + MUL_BY_X * (m - 1.0), 1.0, MUL_X_MAX) * (1.0 if m >= top else later)
		else:
			st["sec"] = ADD * f * later
		out.append(st)
	var none := items.size() == 1
	if none:
		out.append({"k": "none", "sec": NONE, "to": at})
	else:
		out.append({"k": "breath", "sec": tr["breath"], "to": at})
	out.append({"k": "total", "sec": minf(NONE_TOTAL, float(tr["total"])) if none else tr["total"], "to": at})
	return out
