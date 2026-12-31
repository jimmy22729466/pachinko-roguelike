extends RefCounted

# 機台幾何：所有模組共用一份，畫圖與物理才不會各算各的。
# 盤面 28×42 細格、格寬 610/30×41/42；發射器在機台最右側的獨立軌道，不佔建造區。
# v4.72：盤面往下移 150 px，機台上方多出「軌道頭部」，圓弧整個搬到盤面之上，
#        盤面 28×38 全部格子都能擺零件（右上角不再有任何禁放區）。

const VIEW_W := 720.0
const VIEW_H := 1430.0

const FX0 := 55.0
const FY0 := 239.0           # v4.73：鳥園往上加 3 格（盤面頂端上移，陸/海與底部不動）
const GS := 2                            # 網格密度：每個設計格切成幾格（零件 w,h 會 ×GS）
const COLS := 28
const ROWS := 42           # v5.4：41 → 42，讓空/陸/海剛好各 14 列（三等分）
const CELL := 610.0 / 30.0 * 41.0 / 42.0   # v5.4：42 列壓進原本 41 列的高度（盤底維持 1072.7）
const FX1 := FX0 + COLS * CELL          # 610.8
const FIELD_BOTTOM := FY0 + ROWS * CELL # 1072.66（跟 v5.3 一樣，站台與手牌不用動）

const LAND_Y := 1086.0
const LAND_H := 38.0
const LAND_CELLS := 10

const BALL_R := 25.0
# v4.80：小豬整體快慢（1.0＝v4.79）。所有給小豬的速度 ×BALL_SPEED、重力 ×平方，
# 所以路線、彈跳高度都不變，只是跑得更快；要調快慢只改這一個數字，新增速度常數時也要乘它
const BALL_SPEED := 1.45   # v4.84：1.15 → 1.45，一進場就快
const BALL_GRAVITY := 1.10 * BALL_SPEED * BALL_SPEED   # v4.57：0.82 → 1.10

# --- 機台外框（v6.5：台灣夜市彈珠台「平頂＋左右兩個 90° 小圓角」＝倒 U 型圓角矩形） ---
# 外框只包住盤面整個矩形，頂端壓在資訊列（y≤52）＋代幣／道具架（56..86）之下，不再像半圓拱門衝到畫面最上面。
# 平頂水平段長度 = 總寬 − 2R ≈ 71% 總寬（規格 64–76%），R ≈ 總寬 14%（規格 12–18%），且 R = 3.8×球半徑。
# 右側純垂直發射道直接接右上 90° 圓角的內壁，中間沒有斷開的通道、也沒有懸空的青色弧線。
const RAIL_CH_X := 657.0        # 發射道球心線 x（v6.5b：往內縮 18，外框右緣才收得進機台桃紅外框內）
const RAIL_W := 25.0            # 軌道半寬（＝球半徑：球剛好躺在溝裡，右牆往上無縫接圓角）
const FRAME_L := 40.0           # 外框左緣
const FRAME_R := 697.0          # 外框右緣（＝機台桃紅外框的內緣 699，外框不再壓到／穿出機台邊）
const FRAME_T := 92.0           # 外框上緣（代幣／道具架那一列的正下方）
const FRAME_TH := 15.0          # 框厚（雙線金屬感）
const FRAME_IN_L := FRAME_L + FRAME_TH      # 55：內壁左（＝盤面 FX0）
const FRAME_IN_R := FRAME_R - FRAME_TH      # 700：內壁右（＝發射道外牆）
const FRAME_IN_T := FRAME_T + FRAME_TH      # 107：內壁頂（平頂天花板）
const CORNER_R := 96.0          # 內壁圓角半徑（≈ 總寬 675 的 14%；3.84×球半徑，不會像折角）
const ROOF_WALL_R := CORNER_R   # 屋頂內壁圓角半徑（球心空間的半徑見 RAIL_R_PATH）
# 球心貼壁半徑 r = R − 球半徑；平頂球心高度＝內壁頂 + 球半徑；圓角圓心＝(貼壁端點, 平頂球心 + r)
const RAIL_R_PATH := CORNER_R - BALL_R                    # 71
const RAIL_FLAT_Y := FRAME_IN_T + BALL_R                  # 132：平頂區球心高度
const CORNER_TR_X := RAIL_CH_X - RAIL_R_PATH              # 604：右上圓角圓心 x（＝平頂右端）
const CORNER_TL_X := FRAME_IN_L + BALL_R + RAIL_R_PATH    # 151：左上圓角圓心 x（＝平頂左端）
const CORNER_Y := RAIL_FLAT_Y + RAIL_R_PATH               # 203：兩個圓角的圓心 y（＝發射道頂端）
const WALL_LEFT := FX0 + 2.0                              # 57：左牆碰撞面（board._build_frame）；球心在 x = 57 + 球半徑時碰到
const SIDE_WALL_BOUNCE := 0.70  # 左右牆彈性（正面撞牆後剩幾成速度）：0.40 → v4.82 0.60 → v4.84 0.70
const RAIL_LEFT_X := FRAME_IN_L + BALL_R                  # 80：左側內壁的球心 x
# 力道 → 發射道初速（只決定爬升的速度感）；g=2267、從 LAUNCH_Y 爬到圓角圓心高度剛好要 sqrt(2·g·843) ≈ 1955
const LAUNCH_V_MIN := 1955.0    # 0%
const LAUNCH_V_MAX := 3312.0    # 100%
# --- 出口（拋物線飛出）：發射道頂端沿一小段曲線往左上彎，到 MOUTH 離手，之後是單純的自由落體 ---
# 離手速度不沿用發射道的速度（滿力在道頂還有約 2670，一定會貼平屋頂），而是由「弧頂多高、掉到 AIM_Y 時在哪個 x」反推，
# 所以力道 → 落點是線性的：每一格力道間隔一樣寬，滿力才碰得到左緣。
const MOUTH := Vector2(630.0, 196.0)   # 離手點（球心）；已經越過發射道內牆，不會被牆頂勾到
const BEND_Y := 262.0                  # 從這個高度開始往左彎
const BRAKE_LEN := 230.0               # 出口前這段路程把爬升速度平順降到離手速度（避免在洞口突然停一下）
const LANE_WALL_TOP := 229.0           # 發射道內牆碰撞頂端；比盤面右牆頂高 10，球停在兩道牆頂上會往盤面滑
const AIM_Y := 390.0                   # 落點基準高度（天空區中段）
const AIM_X_WEAK := 555.0              # 最輕的有效力道，掉到 AIM_Y 時的 x
const AIM_X_FULL := 77.0               # 滿力的 x；反推沒算阻尼與 120 Hz 的步進誤差，實際落在 86（左牆的球心界 82）
const RISE_WEAK := 40.0                # 離手後還會升多高（最輕／滿力）；MOUTH.y − RISE 要在 RAIL_FLAT_Y 之下
const RISE_FULL := 58.0
const BALL_DAMP := 0.02                # 小豬的線性阻尼（ball_mgr.spawn 與預測共用）
const POWER_MIN := 0.06                # 低於這個力道就滑回拉把，不算一顆球
const LAUNCH_Y := 1046.0

# 拉把：拉到底 120 px，力道在最小與最大之間線性對應（太輕會上不去，球會滾回拉把）
const LAUNCH_MIN := 1150.0   # v4.57：配合重力加大，發射力道 ×1.15
const LAUNCH_MAX := 2450.0
const PULL_MAX := 120.0
const KNOB_Y := 1006.0

# 機台上方軌道頭部：屋頂（球的硬上限）、盤面頂端、軌道槽底
const HEAD_ROOF := 101.0       # 盤面背景上緣（＝外框內壁頂 107 − 6，整塊面板收在屋頂之下）
const HEAD_CEIL := 12.0         # v4.72e：物理天花板再拉到最頂（球心最低 37），讓球可以「衝上天」
const RAIL_BOT := 1050.0        # 軌道槽底（彈簧與通道牆的下端）

# v4.72：不再有禁放區，所有格子都能擺零件（圓弧已在盤面上方，不佔任何格子）
const ARC_BLOCK_COLS := 0
const ARC_BLOCK_ROWS := 0

# 空／陸／海三區的分界（單位＝設計列，程式裡要 ×GS 才是實際格列）
# v5.4 三等分：天空 < 7*GS（格列 0–13）、陸地 7*GS..14*GS-1（14–27）、海洋 ≥ 14*GS（28–41），各 14 列＝33.3%
# 原本是 8／17：天空 16 列、陸地 18 列、海洋 7 列（39.0／43.9／17.1）
const REGION_SKY_END := 7
const REGION_SEA_START := 14


# 力道（0～1）→ 發射道初速（2.4 次方曲線）
static func launch_speed(power: float) -> float:
	var p := clampf(power, 0.0, 1.0)
	return lerpf(LAUNCH_V_MIN, LAUNCH_V_MAX, pow(p, 2.4))


# launch_speed 的反函數：軌道只記初速，出口要用力道
static func launch_power(v0: float) -> float:
	return pow(clampf((v0 - LAUNCH_V_MIN) / (LAUNCH_V_MAX - LAUNCH_V_MIN), 0.0, 1.0), 1.0 / 2.4)


# 力道 → 在 MOUTH 離手的速度。grav＝球實際感受到的重力（px/s²）
static func release_velocity(power: float, grav: float) -> Vector2:
	var k := clampf((power - POWER_MIN) / (1.0 - POWER_MIN), 0.0, 1.0)
	var rise := lerpf(RISE_WEAK, RISE_FULL, k)
	var fall := AIM_Y - (MOUTH.y - rise)
	var t := sqrt(2.0 * rise / grav) + sqrt(2.0 * fall / grav)
	return Vector2((lerpf(AIM_X_WEAK, AIM_X_FULL, k) - MOUTH.x) / t, -sqrt(2.0 * grav * rise))


static func cell_rect(cx: int, cy: int, w: int, h: int) -> Rect2:	return Rect2(FX0 + float(cx) * CELL, FY0 + float(cy) * CELL,
		float(w) * CELL, float(h) * CELL)


# v6.5：屋頂是「平頂＋兩個 90° 小圓角」，天花板只在外框高度（y < CORNER_Y）才有意義；
# 盤面（FY0 = 239 起）整個都在屋頂之下，所以一格都不會被吃掉。

# 這個 x 上「盤面天花板」的高度（球心可達的高度：平頂＝RAIL_FLAT_Y，圓角區＝沿弧下彎）
# x 落在兩個圓角之外（貼左右內壁）就回傳圓角端點的高度。整條都在盤面頂端之上，畫格線時不會裁到東西。
static func roof_y_at(x: float, r := RAIL_R_PATH) -> float:
	if x >= CORNER_TL_X and x <= CORNER_TR_X:
		return RAIL_FLAT_Y
	var cx := CORNER_TL_X if x < CORNER_TL_X else CORNER_TR_X
	var dx := minf(absf(x - cx), r)
	return CORNER_Y - sqrt(maxf(0.0, r * r - dx * dx))


# 這一點在不在屋頂的內側空間（＝球跑得到、零件擺得下的地方）
static func in_roof_room(p: Vector2) -> bool:
	if p.y >= CORNER_Y:
		return p.x >= FRAME_IN_L and p.x <= FRAME_IN_R
	return p.y > roof_y_at(p.x) - 1.0


static func cell_center(cx: float, cy: float, w: float, h: float) -> Vector2:
	return Vector2(FX0 + (cx + w * 0.5) * CELL, FY0 + (cy + h * 0.5) * CELL)


# v4.72：整個盤面都能擺（保留函式，週邊程式與畫圖共用同一個判斷）
# v6.4：屋頂弧線吃掉的角落格子算「盤面外」——擺了球也碰不到
static func blocked_cell(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= COLS or cy >= ROWS:
		return true
	return not in_roof_room(cell_center(cx, cy, 1, 1))


