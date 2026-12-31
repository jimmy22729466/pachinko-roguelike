extends Node

# v4.40 UI/UX 改善回歸測試（headless）：
#   hover_fire           build 狀態游標停在發射鈕 → hover_btn = "fire"
#   hover_disabled_fire  非 build 狀態停在發射鈕 → 沒有 hover 目標
#   cursor_school        封面停在流派卡 → 手指游標
#   cursor_plunger       build 狀態停在拉把 → 抓取游標
#   tray_tap             沒有 motion 直接點球種托盤 → hover_ball 正確、盤面零件沒被拿起
#   over_retry／over_menu／clear_retry／over_miss  失敗／全破畫面的按鈕
#   shop_hover_part      停在零件貨架卡 → hover_shop 設定
#   shop_hover_sold      已售出的卡不是 hover 目標
#   reroll_disabled      金幣不足時刷新鈕不是 hover 目標
#   shelf_no_overlap     HUD 道具架（一般關／魔王關、0～上限件）不壓到手牌、按鈕、資訊框，點得到且不搶手牌
#   top_no_overlap       頂部介面（資訊列、代幣、道具架、魔王橫幅、訊息）彼此不重疊，也不碰發射軌道與軌道上的小豬
#   boss_chips_fit       第 3／6／9 關＋最長的手段組合：每一項都畫得出來，且在橫幅內
#   block_*              放不下的原因：拖曳、點放、搬動、旋轉失敗都說得出同一套原因；放回手牌與取消不誤報
#   zap_*                電擊柵欄放電：每次觸電都重播且不疊、手套是擋下版、拆掉就斷弧、飄字不蓋小豬不疊行、時間到收掉、不動全域亂數
#   block_tag_area       原因小牌在每個落點都留在盤面範圍內，不碰頂部介面、軌道、托盤，也不在指尖底下
#   codex_relic_fit      圖鑑道具卡的說明全部排得進卡片，卡片不壓到分頁按鈕
#   codex_v3_*           名冊夥伴頁：欄數照 CDX_P_COLS、1 與 3 欄說明都不切字、捲動上下限、滾輪／拖曳／卷軸、輕點與拖曳分得開、可視區外不命中
#   sum_*                每種動物的效果摘要跟程式行為一致；tip_height：39 隻說明視窗都放得進畫面
#   shop_card_desc       補給站夥伴卡只寫第一段（不含「連動：」），39 隻都放得進卡片
#   codex_v3_newline     說明裡的 "\n連動：…" 會換段，名冊卡與說明視窗都把它算進高度
#   sell_loot_warn       賣魔王專屬道具的第一次點擊要加註「買不回來」，一般道具不加，第一次點都不會賣掉
#   desc_*               說明摘要、手牌短字、盤面小標的倍率種類與數值跟實際生效的欄位相同；設施寫對觸發次數
#   shelf_drag_quiet     拖著手牌經過道具架不跳道具說明

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")

var game: Node2D = null


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame

	_check("hover_fire", _hover_fire())
	_check("hover_disabled_fire", _hover_disabled_fire())
	_check("cursor_school", _cursor_school())
	_check("cursor_plunger", _cursor_plunger())
	_check("tray_tap", _tray_tap())
	_check("over_retry", _result_btn("over", game.RES_RETRY.get_center(), "build"))
	_check("over_menu", _result_btn("over", game.RES_MENU.get_center(), "select"))
	_check("clear_retry", _result_btn("clear", game.RES_RETRY.get_center(), "build"))
	_check("over_miss", _result_btn("over", Vector2(360, 300), "over"))
	_check("shop_hover_part", _shop_hover_part())
	_check("shop_hover_sold", _shop_hover_sold())
	_check("reroll_disabled", _reroll_disabled())
	_check("shelf_no_overlap", _shelf_no_overlap())
	_check("shelf_drag_quiet", _shelf_drag_quiet())
	_check("top_no_overlap", _top_no_overlap())
	_check("boss_chips_fit", _boss_chips_fit())
	_block_reasons()
	_check("block_tag_area", _block_tag_area())
	_zap_checks()
	_check("codex_relic_fit", _codex_relic_fit())
	_check("sell_loot_warn", _sell_loot_warn())
	_shot_bar_checks()
	_desc_checks()
	_codex_scroll_checks()
	_check("shop_card_desc", _shop_card_desc())
	_summary_checks()
	for c in [3, 1]:
		game.cdx_cols = c
		game.cdx_layout = {}
		_check("codex_v3_newline_%dcol" % c, _codex_newline())
	get_tree().quit()


func _check(name: String, ok: bool, info: String = "") -> void:
	print("CHECK %s %s%s" % [name, "OK" if ok else "FAIL", "" if ok or info == "" else "  " + info])


# headless 拿不到真的滑鼠位置（_unhandled_input 讀 get_global_mouse_position），直接呼叫底層函式
func _move(pos: Vector2) -> void:
	game._update_hover(pos)


func _click(pos: Vector2) -> void:
	game._on_press(pos)


func _hover_fire() -> bool:
	game.state = "build"
	_move(game.BTN_MAIN.get_center())
	return game.hover_btn == "fire" and game._cursor_shape == Input.CURSOR_POINTING_HAND


func _hover_disabled_fire() -> bool:
	game.state = "flying"
	_move(game.BTN_MAIN.get_center())
	var ok: bool = game.hover_btn == ""
	game.state = "build"
	_move(Vector2(5, 5))
	return ok and game._cursor_shape == Input.CURSOR_ARROW


func _cursor_school() -> bool:
	game.state = "select"
	_move(game._school_rect(1).get_center())
	var ok: bool = game.hover_btn == "school:1" and game._cursor_shape == Input.CURSOR_POINTING_HAND
	game.state = "build"
	return ok


func _cursor_plunger() -> bool:
	game.state = "build"
	_move(game._plunger_rect().get_center())
	return game.hover_btn == "" and game._cursor_shape == Input.CURSOR_DRAG


func _tray_tap() -> bool:
	game.state = "build"
	_move(Vector2(5, 5))
	var i: int = game.ball_index + 1
	var p: Vector2 = game._ball_dot_pos(i)
	# 在托盤正下方放一個零件，確認點擊不會穿透去拿起它（id 取零件表第一個，零件改名也能跑）
	var pid := String(DB.PARTS.keys()[0])
	var fp: Vector2i = game.board.foot(pid, 0)
	var cx := int((p.x - G.FX0) / G.CELL) - fp.x / 2
	var cy := int((p.y - G.FY0) / G.CELL) - fp.y / 2
	game.board.place(pid, cx, cy, 0)
	var parts_n: int = game.board.parts.size()
	_click(p)
	print("  tray hover_ball=%d part_under=%d drag=%d move=%d state=%s" % [game.hover_ball,
		game._part_at(p), game.drag_idx, game.move_idx, game.state])
	return (game.hover_ball == i and game._part_at(p) >= 0 and game.drag_idx < 0 and game.move_idx < 0
		and game.state == "build" and game.board.parts.size() == parts_n)


func _result_btn(st: String, pos: Vector2, want: String) -> bool:
	game.state = st
	game.level = 4
	_click(pos)
	var ok: bool = game.state == want
	if want == "build":
		ok = ok and game.level == 1
	print("  %s click %s -> %s level=%d" % [st, str(pos), game.state, game.level])
	game.state = "build"
	return ok


func _open_shop_with(coins: int) -> void:
	game.level = 2
	game.coin_total = coins
	game._open_shop()


func _shop_hover_part() -> bool:
	_open_shop_with(999)
	for i in game.shop_items.size():
		if String(game.shop_items[i]["kind"]) == "part":
			_move(game._shop_rect(i).get_center())
			return game.hover_shop == i and game.hover_btn == "shop:%d" % i
	return false


func _shop_hover_sold() -> bool:
	_open_shop_with(999)
	game._buy_shop(0)
	_move(game._shop_rect(0).get_center())
	return bool(game.shop_items[0]["sold"]) and game.hover_btn == "" and game.hover_shop == -1


func _reroll_disabled() -> bool:
	_open_shop_with(0)
	_move(game.SHOP_REROLL.get_center())
	var a: bool = game.hover_btn == ""
	game.coin_total = 999
	_move(Vector2(5, 5))
	_move(game.SHOP_REROLL.get_center())
	return a and game.hover_btn == "reroll"


# 道具架 vs 手牌：手牌 1～8 張（目前規則最多 4 張，多測幾張當餘裕）× 道具 0～SLOTS_MAX 件 × 一般／魔王關
func _shelf_no_overlap() -> bool:
	var ok := true
	var view := Rect2(0, 0, G.VIEW_W, G.VIEW_H)
	for lv in [1, 3]:
		game.level = lv
		game._start_level()
		game.state = "build"
		game.cam_zoom = 1.0
		game.place_left = 99   # 只驗位置：每張都點得起來
		var hand0: Array = game.hand.duplicate(true)
		for nr in game.RDB.SLOTS_MAX + 1:
			game.relics = game.RDB.RELICS.keys().slice(0, nr)
			for nh in range(1, 9):
				game.hand.clear()
				for k in nh:
					game.hand.append(hand0[k % hand0.size()].duplicate(true))
				game._sync_hand_walk()   # 換了手牌，站的位置要先重排
				var solid: Array = [game._hand_panel(), game.BTN_MAIN, game.INFO_BOX, game.SCORE_BOX]
				for k in nh:
					solid.append(game._hand_rect(k))
					# v6.9.3 起動物會在手牌台上走動 → 點「動物現在站的位置」，不是格子正中心
					var hr: Rect2 = game._hand_rect(k)
					_click(Vector2(game._hand_at_x(k), hr.position.y + 27.0))
					ok = ok and game.hover_relic == "" and game.drag_idx == k
					game.drag_idx = -1
					game.drag_hold = false
				for i in nr:
					var hit: Rect2 = game._hud_relic_rect(i).grow(3.0)
					ok = ok and view.encloses(hit)
					for r in solid:
						ok = ok and not hit.intersects(r)
					_click(hit.get_center())
					ok = ok and game.hover_relic == "hud:%d" % i and game.hover_card == -1 \
						and game.drag_idx == -1 and game.state == "build"
		game.hand = hand0
		print("  level %d boss=%s shelf y=%.0f ok=%s" % [lv, str(game.boss), game._hud_relic_rect(0).position.y, str(ok)])
	return ok


func _shelf_drag_quiet() -> bool:
	game.drag_idx = 0
	_move(game._hud_relic_rect(0).get_center())
	var ok: bool = game.hover_relic == ""
	game.drag_idx = -1
	_move(game._hud_relic_rect(0).get_center())
	return ok and game.hover_relic == "hud:0"


# 某個方框離軌道（v6.5 平頂＋左右小圓角外框＋沿軌道跑的小豬）最近多遠；< 0 就是重疊
func _rail_gap(r: Rect2) -> float:
	var nr = preload("res://scripts/v4/launch_rail.gd").new()
	var gap := INF
	for q in nr.path_pts():
		var p: Vector2 = q
		gap = minf(gap, p.distance_to(p.clamp(r.position, r.end)) - (G.RAIL_W + 2.0))
	return gap


# 只量右側發射道（球貼軌上升那一段）。
# v6.2 之後拱門橫跨整個盤面上方（寬度 425＝發射道的兩倍），HUD 一定壓在拱門上，
# 所以這裡只保證「HUD 不蓋到發射道與拉把」——球從拉把一路爬上去的整段都看得見。
func _lane_gap(r: Rect2) -> float:
	var gap := INF
	var y := G.CORNER_Y
	while y <= G.LAUNCH_Y:
		var p := Vector2(G.RAIL_CH_X, y)
		gap = minf(gap, p.distance_to(p.clamp(r.position, r.end)) - (G.RAIL_W + 2.0))
		y += 24.0
	return gap


func _top_no_overlap() -> bool:
	var ok := true
	var font: Font = game._get_ui_font()
	for lv in [1, 3, 6, 9]:
		game.relics = game.RDB.RELICS.keys().slice(0, game.RDB.SLOTS_MAX)
		game.level = lv
		game._start_level()
		var msg: Rect2 = game._message_rect(font, game.message, 12)
		var rects: Array = [game.HUD_BAR.grow(2.5), game.HUD_COIN.grow(1.5)]
		for i in game.relics.size():
			rects.append(game._hud_relic_rect(i).grow(3.0))
		if game.boss:
			rects.append(game.BOSS_BAR.grow(2.25))
		rects.append(msg.grow(2.0))
		var gap := INF
		for i in rects.size():
			gap = minf(gap, _lane_gap(rects[i]))
			for j in range(i + 1, rects.size()):
				# 相鄰徽章的點擊範圍剛好貼齊，縮一點點再比
				if (rects[i] as Rect2).grow(-0.05).intersects((rects[j] as Rect2).grow(-0.05)):
					print("  level %d overlap %s %s" % [lv, rects[i], rects[j]])
					ok = false
		print("  level %d rail gap %.1f msg w=%.0f" % [lv, gap, msg.size.x])
		ok = ok and gap > 0.0 and msg.size.x <= game.HUD_RIGHT - game.HUD_LEFT
	return ok


func _boss_chips_fit() -> bool:
	var ok := true
	var font: Font = game._get_ui_font()
	for lv in [3, 6, 9]:
		game.level = lv
		game._start_level()
		var rects: Array = game._boss_chip_rects(font)
		ok = ok and rects.size() == game.boss_mods.size()
		for r in rects:
			ok = ok and game.BOSS_BAR.encloses(r)
		print("  level %d chips %d/%d" % [lv, rects.size(), game.boss_mods.size()])
	return ok


# 盤面清空、手牌第 0 張換成指定動物，按住卡片準備拖
func _grab(id: String) -> void:
	game.message = ""
	game.message_t = 0.0
	game.block_hint_t = 0.0
	game._cancel_stale_drag()
	if game.hand.is_empty():
		game.hand.append({"id": id, "placed": false, "part": -1, "rot": 0, "spent": 0})
	game.hand[0] = {"id": id, "placed": false, "part": -1, "rot": 0, "spent": 0}
	game.place_left = 9
	game.hand_placed_ball = 0
	game._hand_roam_reset()
	_click(game._hand_rect(0).get_center())
	game.drag_tap_ok = false


func _drop_at(cx: int, cy: int) -> Dictionary:
	var n0: int = game.board.parts.size()
	var p := G.cell_center(float(cx), float(cy), 2.0, 2.0)
	game._pointer_move(p)
	game._on_release(p)
	var grew: bool = game.board.parts.size() == n0 + 1
	return {"grew": grew, "idx": game.board.parts.size() - 1 if grew else -1}


func _said(why: String) -> bool:
	return String(game.message).contains(why) and game.block_hint_t > 0.0 and String(game.block_hint["text"]).contains(why) \
		and game.drag_idx == -1 and game.move_idx == -1


# v6.6：拖到別人／界外改成「貼邊滑移」與「夾回盤面」，一定放得下（只滑開）；
# 只剩跨區、封鎖線這種硬性禁區會擋下並說原因
func _slide_at(id: String, cx: int, cy: int) -> Dictionary:
	var at := G.cell_center(float(cx), float(cy), 2.0, 2.0)
	_grab(id)
	var dr: Dictionary = _drop_at(cx, cy)
	var pi: int = int(dr["idx"])
	var out := {"placed": bool(dr["grew"]), "at": at, "idx": pi, "ok": false, "slid": 0.0, "quiet": game.block_hint_t == 0.0}
	if pi >= 0:
		var b = game.board
		var c: Vector2 = b.center_of(b.parts[pi])
		out["slid"] = c.distance_to(at)
		out["ok"] = bool(b.free_check(id, 0, c, pi)["ok"])
	return out


func _block_reasons() -> void:
	game.level = 1
	game._start_level()
	game.state = "build"
	var b = game.board
	b.reset()
	b.place_hazard("fence", 8, 20, 150)
	b.place_seed("stone", 16, 20)
	b.place("lion", 20, 20, 0)
	game.ban_rects = [Rect2(22, 24, 4, 3)]
	for q in [["hazard", 8, 21], ["peg", 16, 20], ["animal", 20, 20]]:
		var r: Dictionary = _slide_at("armadillo", int(q[1]), int(q[2]))
		# 被推開、貼著不重疊、而且不會跳出「擋住」訊息
		_check("slide_drag_%s" % q[0], bool(r["placed"]) and bool(r["ok"]) and float(r["slid"]) > 1.0 and bool(r["quiet"]),
			"placed=%s slid=%.1f" % [r["placed"], r["slid"]])
	# 界外→夾回盤面（貼著外牆放，不報錯）
	for q in [["bounds_l", -1, 22], ["bounds_r", 27, 18]]:
		var r: Dictionary = _slide_at("armadillo", int(q[1]), int(q[2]))
		var box := Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.FY0)
		_check("clamp_drag_%s" % q[0], bool(r["placed"]) and bool(r["ok"]) and bool(r["quiet"]),
			"placed=%s at=%s dpos=%s chk=%s" % [r["placed"], r["at"], game.drag_pos, game.drag_check])
		_check("clamp_in_%s" % q[0], bool(r["ok"]), "%s" % [box])
	for q in [["bounds_t", "sparrow", -1], ["bounds_b", "duck", 40]]:
		var r: Dictionary = _slide_at(String(q[1]), 12, int(q[2]))
		_check("clamp_drag_%s" % q[0], bool(r["placed"]) and bool(r["ok"]) and bool(r["quiet"]),
			"placed=%s" % [r["placed"]])
	# 硬性禁區還是擋：跨區、封鎖線
	for q in [["region", 4, 4, "只能放在陸區"], ["ban", 23, 24, "封鎖線"]]:
		_grab("armadillo")
		var br: Dictionary = _drop_at(int(q[1]), int(q[2]))
		_check("block_drag_%s" % q[0], _said(String(q[3])) and not bool(br["grew"]),
			"msg=%s grew=%s" % [game.message, str(br["grew"])])
	# 點一下抓起 → 點在被柵欄擋的位置：貼邊滑開照樣放得下，不跳擋住訊息
	_grab("armadillo")
	var n_hold: int = b.parts.size()
	game.drag_hold = true
	game._pointer_move(G.cell_center(8, 21, 2, 2))
	_click(G.cell_center(8, 21, 2, 2))
	_check("hold_slide_ok", b.parts.size() == n_hold + 1 and game.block_hint_t == 0.0 and game.drag_idx == -1,
		"parts=%d hint=%.2f drag=%d msg=%s" % [b.parts.size() - n_hold, game.block_hint_t, game.drag_idx, game.message])
	# 派遣點不夠
	_grab("armadillo")
	game.place_left = 0
	game._drag_update(G.cell_center(14, 24, 2, 2))
	_check("block_afford", game._drag_block_text().contains("派遣點不夠"))
	game._hold_cancel()
	# 正常操作不誤報：拖回手牌、Esc 取消、成功放下
	_grab("armadillo")
	game._pointer_move(G.cell_center(8, 21, 2, 2))
	var home: Vector2 = game._hand_panel().get_center()
	game._pointer_move(home)
	var quiet: bool = game._drag_block_text() == ""
	game._on_release(home)
	_check("block_quiet_hand", quiet and game.message == "" and game.block_hint_t == 0.0 and game.drag_idx == -1)
	_grab("armadillo")
	game._pointer_move(G.cell_center(8, 21, 2, 2))
	game._hold_cancel()
	_check("block_quiet_cancel", game.message == "" and game.block_hint_t == 0.0)
	_grab("armadillo")
	var n_ok: int = b.parts.size()
	_drop_at(14, 24)
	_check("block_quiet_ok", b.parts.size() == n_ok + 1 and game.block_hint_t == 0.0)
	# 搬動盤面上的夥伴：拖到鐵樁上會滑開（照樣放得下）；拖進封鎖線才擋下並回原位說原因
	var mi: int = b.parts.size() - 1
	var home_cell := Vector2i(int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"]))
	game._begin_move(mi, G.cell_center(14, 24, 2, 2))
	game.move_tap_ok = false
	_drop_at(16, 20)
	var moved: Vector2i = Vector2i(int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"]))
	var slid_ok: bool = bool(b.free_check("armadillo", 0, b.center_of(b.parts[mi]), mi)["ok"]) and game.block_hint_t == 0.0
	game.message = ""
	home_cell = Vector2i(int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"]))
	game._begin_move(mi, b.center_of(b.parts[mi]))
	game.move_tap_ok = false
	_drop_at(23, 24)
	_check("block_move", slid_ok and _said("封鎖線") and Vector2i(int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"])) == home_cell,
		"slid=%s now=(%d,%d) home=%s" % [moved, int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"]), home_cell])
	game.message = ""
	game._begin_move(mi, b.center_of(b.parts[mi]))
	game.move_tap_ok = false
	_drop_at(home_cell.x, home_cell.y)
	_check("block_quiet_move_back", game.message == "" and game.block_hint_t == 0.0)
	# 旋轉失敗：長頸鹿兩側都有鐵樁
	b.reset()
	var gi: int = b.place("giraffe", 12, 22, 0)
	var gp: Dictionary = b.parts[gi]
	for y in range(18, 27):
		for x in range(8, 21):
			b.place_seed("stone", x, y)
	game._begin_move(gi, b.raw_rect_of(gp).get_center())
	game._tap_rotate(gi)
	game.move_idx = -1
	_check("block_rotate", _said("擋住") and String(game.message).contains("轉不過去") and int(gp["rot"]) == 0)
	game.ban_rects = []


func _codex_relic_fit() -> bool:
	var font: Font = game._get_ui_font()
	game.codex_tab = 2
	var ids: Array = game._codex_items()
	var ok := true
	for i in ids.size():
		var r: Rect2 = game._codex_rect(i, ids.size())
		var n: int = game._tidy_lines(font, String(game.RDB.def(String(ids[i]))["desc"]), r.size.x - 22.0, 10).size()
		# 說明從卡片上緣 +56 起，第 n 行基線在 +70 + 15×(n-1)，下緣留 4 px
		if 70.0 + 15.0 * float(n - 1) + 4.0 > r.size.y or r.end.y > game.CDX_TAB_RELICS.position.y:
			print("  %s lines=%d %s" % [ids[i], n, r])
			ok = false
	game.codex_tab = 0
	return ok


func _sell_loot_warn() -> bool:
	game.state = "shop"
	game.relics = ["whistle", "ground_hammer", "office_key"]
	var ok := true
	for i in 3:
		game.relic_sell_pick = -1
		_click(game._held_rect(i, game.SHOP_HELD_Y).get_center())
		ok = ok and game.relics.size() == 3 and String(game.shop_note).contains("買不回來") == (i > 0)
	game.relic_sell_pick = -1
	game.relics = []
	return ok


func _block_tag_area() -> bool:
	var ok := true
	var font: Font = game._get_ui_font()
	var texts: Array = ["超出盤面", "被電擊柵欄等 12 個擋住"]
	for id in DB.card_ids():
		texts.append(game._block_text(String(id), {"reason": "region"}))
	for bz in [false, true]:
		game.boss = bz
		var top: float = game._message_rect(font, "測", 12).end.y + 2.0
		var area := Rect2(24, top, 634 - 24, 962 - top)
		for sz in [2, 4, 6]:
			for cy in range(-3, 42):
				for cx in range(-3, 29):
					var r := G.cell_rect(cx, cy, sz, sz)
					for t in texts:
						var tag: Rect2 = game._block_tag_rect(font, r, String(t))
						var tip := r.get_center()
						if not area.encloses(tag.grow(2.0)) or tag.grow(8.0).has_point(tip):
							if ok:
								print("  tag %s ghost %s %s boss=%s" % [tag, r, t, bz])
							ok = false
	game.boss = false
	return ok


func _zap_ball(at: Vector2) -> RigidBody2D:
	var b: RigidBody2D = game.balls.spawn(at, Vector2.ZERO, Color.WHITE, 0, {}, "basic")
	b.freeze = true
	b.set_meta("raw", 100.0)
	return b


func _zap_checks() -> void:
	game.relics = []
	game._sync_relics()
	game.level = 1
	game._start_level()
	game.board.reset()
	var d: Dictionary = DB.def("fence")
	var f: int = game.board.place_hazard("fence", 10, 20, 30)
	var p: Dictionary = game.board.parts[f]
	var at: Vector2 = game.board.center_of(p) + Vector2(0, -38)
	p["hp"] = 9
	_check("zap_idle_live", game.zaps.is_empty() and game._hazard_live(p))
	var b := _zap_ball(at)
	game.balls._hazard_hit(b, p, d, f)
	_check("zap_hit", game.zaps.size() == 1 and not game.zaps[0]["block"] and game.zaps[0]["linked"] and game._hazard_live(p))
	# 同一隻再撞：規則又電一次，放電從頭重播、仍然只有一份；飄字原地換新，也只有一份
	game._update_zaps(0.2)
	game.balls._hazard_hit(b, p, d, f)
	_check("zap_replay", float(b.get_meta("raw")) == 100.0 - 2.0 * float(d["drain_pts"]) and game.zaps.size() == 1 \
		and float(game.zaps[0]["t"]) == 0.0 and _shocks().size() == 1 and int(_shocks()[0]["row"]) == 0)
	# 貼著抖動（fresh＝false）規則不電，畫面也不重播
	game._update_zaps(0.1)
	game.balls._hazard_hit(b, p, d, f, false)
	_check("zap_not_fresh", game.zaps.size() == 1 and is_equal_approx(float(game.zaps[0]["t"]), 0.1))
	_check("zap_float_clear", absf(float((_shocks()[0]["p"] as Vector2).y) - b.position.y) > 60.0)
	var b2 := _zap_ball(at + Vector2(60, 0))
	_check("zap_next_ball_live", game._hazard_live(p))
	game.balls.no_drain_pts = true
	game.balls._hazard_hit(b2, p, d, f)
	_check("zap_block", game.zaps.size() == 2 and game.zaps[1]["block"] and float(b2.get_meta("raw")) == 100.0)
	game.balls.no_drain_pts = false
	# 撞壞的那一下：小豬還帶電，但柵欄已經沒了，不再拉電弧
	var b3 := _zap_ball(at)
	p["hp"] = 1
	game.balls._hazard_hit(b3, p, d, f)
	game._update_zaps(0.0)
	_check("zap_dead_not_live", not game._hazard_live(p))
	_check("zap_broken", not game.board.alive(p) and game.zaps.size() == 3 and not game.zaps[2]["linked"])
	game._update_zaps(1.0)
	_check("zap_end", game.zaps.is_empty())
	# 放電的更新與上限都不碰全域亂數
	seed(77)
	var want := randi()
	seed(77)
	for i in 12:
		game._add_zap([b, b2, b3][i % 3], p, i % 2 == 0)
		game._update_zaps(0.01)
	_check("zap_no_global_rng", randi() == want and game.zaps.size() == 3)
	for q in [b, b2, b3]:
		game.balls.balls.erase(q)
		q.free()
	game._update_zaps(0.01)
	_check("zap_ball_gone", game.zaps.is_empty())
	# 五隻同時觸電：最多三行，行與行不重疊
	game.board.reset()
	game.floaters.clear()
	f = game.board.place_hazard("fence", 10, 20, 0)
	p = game.board.parts[f]
	p["hp"] = 99
	var many: Array = []
	for i in 5:
		many.append(_zap_ball(game.board.center_of(p) + Vector2(float(i) * 8.0 - 16.0, -37)))
		game.balls._hazard_hit(many[i], p, d, f)
	var ys: Array = _shocks().map(func(q): return float(q["p"].y))
	ys.sort()
	_check("zap_float_rows", ys.size() == 3 and ys[1] - ys[0] > 20.0 and ys[2] - ys[1] > 20.0)
	for q in many:
		game.balls.balls.erase(q)
		q.free()
	game._update_floaters(0.1)
	# 救援提示：分母跟規則的上限一致
	var nb := _zap_ball(Vector2(300, 600))
	game.floaters.clear()
	game.on_ball_nudge(nb, 1)
	_check("nudge_max", String(game.floaters[0]["text"]).ends_with("1/%d" % game.balls.MAX_NUDGE))
	game.balls.balls.erase(nb)
	nb.free()


# 算式條：畫面上的「接力 × 聲勢 × 管理費」取整後一定等於這投分數；不壓到操作區；黏鼠板寫出減半前後
func _shot_bar_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad := 0
	for tax in [1.0, 0.85]:
		game.score_tax = tax
		for i in 4000:
			game.balls.clear_all()
			game.score.combo = rng.randi_range(0, 400)
			game.score.hype_pool = rng.randf_range(0.0, 60000.0) if i % 9 != 0 else 0.0
			var e: Dictionary = game._shot_eq()
			var v := roundf(String(e["hype_s"]).to_float() * float(e["relay"]) * tax)
			if v != float(e["score"]) or absf(String(e["hype_s"]).to_float() - float(e["hype"])) > 1.11:
				bad += 1
	_check("shot_eq_exact", bad == 0)
	game.score_tax = 1.0
	game.score.begin_shot()
	var box: Rect2 = game.SHOT_BAR.grow(2.5)
	_check("shot_bar_clear", Rect2(0, 0, 720, 1430).encloses(box) and not box.intersects(game.BTN_MAIN.grow(2.0))
		and not box.intersects(game.INFO_BOX.grow(2.0)) and not box.intersects(game.SCORE_BOX.grow(2.0)))
	var b := _zap_ball(Vector2(300, 600))
	game.floaters.clear()
	game.on_hazard_effect(b, {}, game.DB.def("glue"), {"combo": 7, "before": 13, "after": 6})
	_check("glue_half_text", String(game.floaters[0]["text"]).contains("13→6"))
	_check("glue_half_desc", String(game._effect_summary(game.DB.def("glue"))).contains("接力 ×0.5"))
	game.balls.balls.erase(b)
	b.free()


# 說明文字跟資料一致：有 relay_mul 的寫 ×接力，沒有的維持 mult_step；設施依 every_hit 寫觸發次數
func _desc_checks() -> void:
	var pea: Dictionary = DB.def("peacock")
	var sar: Dictionary = DB.def("sardine")
	var ps: String = game._effect_summary(pea)
	var ss: String = game._effect_summary(sar)
	print("  peacock: %s | %s | %s" % [ps, game._hand_label(pea), game._badge_label(pea)])
	print("  sardine: %s | %s" % [ss, game._hand_label(sar)])
	_check("desc_peacock", ps.contains("×接力 1.25") and not ps.contains("聲勢 ×"))
	_check("desc_sardine", ss.contains("經過：×接力 1.12") and not ss.contains("聲勢 ×"))
	_check("desc_hand_label", game._hand_label(pea) == "接力×1.25" and game._hand_label(sar) == "過接力×1.12"
		and game._hand_label(DB.def("sparrow")) == "+10" and game._hand_label(DB.def("kangaroo")) == "接+24")
	_check("desc_badge_label", game._badge_label(pea) == "×接力 1.25")
	# 沒有 relay_mul 的 mult／boost 維持 mult_step
	var old := pea.duplicate()
	old.erase("relay_mul")
	old["mult_step"] = 1.3
	var ok: bool = (game._effect_summary(old).contains("聲勢 ×1.30") and game._hand_label(old) == "×1.30"
		and game._badge_label(old) == "聲勢 ×1.30")
	old["eff"] = "boost"
	_check("desc_mult_step", ok and game._effect_summary(old).contains("經過：聲勢 ×1.30") and game._hand_label(old) == "過×1.30")
	# 園方設施
	var fence: String = game._effect_summary(DB.def("fence"))
	print("  fence: ", fence)
	_check("desc_fence", fence.contains("每次撞到都觸發") and not fence.contains("每隻小豬一次"))
	var plain := true
	for id in ["pad", "camera", "glue", "fan"]:
		var hs: String = game._effect_summary(DB.def(id))
		plain = plain and hs.contains("每隻小豬一次") and not hs.contains("每次撞到都觸發")
	_check("desc_hazard_once", plain)
	# 蝸牛（減速帶 × 黏液）、翠鳥（海區不接住）、水獺（每隻小豬對每隻水獺一次）
	var snail: String = game._effect_summary(DB.def("snail"))
	var king: String = game._effect_summary(DB.def("kingfisher"))
	var ott: String = game._effect_summary(DB.def("otter"))
	print("  snail: %s\n  kingfisher: %s\n  otter: %s" % [snail, king, ott])
	_check("desc_snail", snail.contains("×0.62") and not snail.contains("狀態"))
	_check("desc_kingfisher", king.contains("直接往上射 850") and not king.contains("接住"))
	_check("desc_otter", ott.contains("每隻小豬對每隻水獺一次") and not ott.contains("每次被撞"))


func _shocks() -> Array:
	return game.floaters.filter(func(q): return q.has("shock"))


# 送真的滑鼠事件進視窗（走 _unhandled_input）
func _mouse(pos: Vector2, button: int = 0, down: bool = true) -> void:
	var ev: InputEventMouse
	if button == 0:
		ev = InputEventMouseMotion.new()
	else:
		ev = InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = down
	ev.position = game.get_canvas_transform() * pos   # 鏡頭可能還在歸位
	ev.global_position = ev.position
	get_viewport().push_input(ev, true)


func _wheel(pos: Vector2, button: int, n: int) -> void:
	for i in n:
		_mouse(pos, button)
		_mouse(pos, button, false)


func _press_key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	get_viewport().push_input(ev, true)


# 某張夥伴卡：說明一字不漏、每行不超寬、最後一行的字底在卡片內、名稱與分類放得下、不跟前面的卡重疊
func _codex_card_ok(i: int, ids: Array) -> bool:
	var font: Font = game._get_ui_font()
	var n := ids.size()
	var r: Rect2 = game._codex_rect(i, n)
	var d: Dictionary = DB.def(String(ids[i]))
	var lines: PackedStringArray = game._codex_part_layout()["lines"][i]
	var st: Dictionary = game._codex_style()
	var fs := int(st["fs"])
	var w: float = r.size.x - (st["desc"] as Vector2).x - game.CDX_P_PAD
	var ok: bool = "".join(lines).replace(" ", "") == String(d["desc"]).replace("\n", "").replace(" ", "")
	for ln in lines:
		ok = ok and font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w
	var last: float = (st["desc"] as Vector2).y + float(fs) + 1.0 + float(lines.size() - 1) * float(st["line"])
	ok = ok and last + font.get_descent(fs) <= r.size.y - 2.0
	var sub := "%s・%s" % [DB.region_label(String(ids[i])), String(d.get("cat", "夥伴"))]
	if game.cdx_cols == 1:   # 名稱、分類、派遣點排在同一行
		var ss: int = game.CDX_P_WIDE_SUB
		var used: float = 100.0 + font.get_string_size(String(d["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, game.CDX_P_WIDE_NAME).x \
			+ font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
		ok = ok and used + 12.0 <= r.size.x - 16.0 - font.get_string_size("派遣 %d 點" % DB.dp(String(ids[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
	else:
		ok = ok and 74.0 + font.get_string_size(String(d["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x <= r.size.x - 4.0
		ok = ok and font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= w
	ok = ok and r.position.x >= 0.0 and r.end.x <= game.CDX_VIEW.end.x
	for j in range(maxi(0, i - game.cdx_cols), i):
		ok = ok and not r.intersects(game._codex_rect(j, n))
	if not ok:
		print("  %s %s lines=%d" % [ids[i], r, lines.size()])
	return ok


func _codex_scroll_checks() -> void:
	const L := MOUSE_BUTTON_LEFT
	var view: Rect2 = game.CDX_VIEW
	game.state = "select"
	_press_key(KEY_C)
	_check("codex_v3_open", game.state == "codex" and game.codex_tab == 0 and game.cdx_scroll == 0.0)
	var ids: Array = game._codex_part_ids()
	var n := ids.size()
	var mx: float = game._codex_scroll_max()
	# 預設欄數與 1、3 欄都檢查：欄數正確、每一張的說明都沒被切
	_check("codex_v3_cols", game.cdx_cols == game.CDX_P_COLS)
	for c in [1, 3]:
		game.cdx_cols = c
		game.cdx_layout = {}
		var cols := {}
		var fit: bool = int(game._codex_style()["fs"]) == (16 if c == 1 else 20)
		var hs: Array = []
		for i in n:
			cols[game._codex_rect(i, n).position.x] = true
			hs.append(game._codex_rect(i, n).size.y)
			fit = _codex_card_ok(i, ids) and fit
		print("  cards=%d cols=%d height %.0f~%.0f scroll_max=%.0f" % [n, cols.size(), hs.min(), hs.max(), game._codex_scroll_max()])
		_check("codex_v3_fit_%dcol" % c, fit and cols.size() == c)
	game.cdx_cols = game.CDX_P_COLS
	game.cdx_layout = {}

	# 滾輪：頂端不能再往上、往下捲、到底停住
	var mid := view.get_center()
	_wheel(mid, MOUSE_BUTTON_WHEEL_UP, 3)
	var ok: bool = game.cdx_scroll == 0.0 and game._codex_rect(0, n).position.y >= view.position.y
	_wheel(mid, MOUSE_BUTTON_WHEEL_DOWN, 1)
	ok = ok and game.cdx_scroll == game.CDX_WHEEL
	_wheel(mid, MOUSE_BUTTON_WHEEL_DOWN, 200)
	var end_gap: float = view.end.y - game._codex_rect(n - 1, n).end.y
	_check("codex_v3_wheel", ok and mx > 0.0 and game.cdx_scroll == mx and end_gap >= 6.0 and end_gap <= 40.0)

	# 可視區外（標題、分頁列、返回、卷軸）在任何捲動位置都不命中卡片
	ok = true
	for k in 41:
		game._codex_scroll_to(mx * float(k) / 40.0)
		for x in range(4, 720, 12):
			for y in [40, 98, 126, 172, 186, 1314, 1330, 1350, 1374, 1406]:
				ok = ok and game._codex_at(Vector2(x, y)) == -1
		for p in [game.CDX_BACK.get_center(), game.CDX_TAB_PARTS.get_center(), Vector2(360, 120), game.CDX_BAR.get_center()]:
			_mouse(p)
			ok = ok and game.hover_codex == -1
	_check("codex_v3_clip_hit", ok)

	# 拖曳內容：跟著手指、不亮卡片；放開在返回鈕／分頁上也不觸發；拖過頭會停在頭尾
	game._codex_scroll_to(500.0)
	_mouse(Vector2(120, 900), L)
	_mouse(Vector2(124, 895))
	ok = game.cdx_scroll == 500.0   # 門檻內不動
	_mouse(Vector2(120, 700))
	ok = ok and game.cdx_scroll == 700.0 and game.hover_codex == -1
	_mouse(Vector2(120, 700), L, false)
	ok = ok and game.hover_codex == -1 and game.cdx_grab == ""
	_mouse(Vector2(120, 900))
	ok = ok and game.cdx_scroll == 700.0   # 放開後移動不再捲
	for tgt in [game.CDX_BACK.get_center(), game.CDX_TAB_BALLS.get_center(), game.CDX_TAB_RELICS.get_center()]:
		_mouse(Vector2(300, 600), L)
		_mouse(tgt)
		_mouse(tgt, L, false)
		ok = ok and game.state == "codex" and game.codex_tab == 0 and game.hover_codex == -1 and game.cdx_scroll == 0.0
	_mouse(Vector2(300, 1300), L)
	_mouse(Vector2(300, -9000))
	ok = ok and game.cdx_scroll == mx
	_mouse(Vector2(300, -9000), L, false)
	_check("codex_v3_drag", ok)

	# 輕點（含手指微抖）：放開後顯示那張卡；沒有中間 motion 的快速滑動也算拖曳
	game._codex_scroll_to(300.0)
	var items_n: int = game._codex_items().size()
	var tap := Vector2(120, 700)
	for i in items_n:
		var cr: Rect2 = game._codex_rect(i, items_n)
		if game.CDX_VIEW.encloses(cr.grow(-6.0)):
			tap = cr.get_center()
			break
	_mouse(tap, L)
	_mouse(tap + Vector2(3, 4), L, false)
	ok = game.hover_codex >= 0 and game.hover_codex == game._codex_at(tap) and game.cdx_scroll == 300.0
	_mouse(tap, L)
	_mouse(tap - Vector2(0, 80), L, false)
	_check("codex_v3_tap", ok and game.hover_codex == -1 and game.cdx_scroll == 380.0)

	# 卷軸：抓滑塊拖到底／頂，按軌道跳過去
	game._codex_scroll_to(0.0)
	_mouse(game._codex_thumb().get_center(), L)
	ok = game.cdx_scroll == 0.0 and game.hover_btn == "cdx_bar"
	_mouse(Vector2(200, 5000))
	ok = ok and game.cdx_scroll == mx and game.hover_codex == -1 and is_equal_approx(game._codex_thumb().end.y, game.CDX_BAR.end.y)
	_mouse(Vector2(200, -5000))
	ok = ok and game.cdx_scroll == 0.0
	_mouse(Vector2(200, 700), L, false)
	ok = ok and game.hover_codex == -1 and game.hover_btn == ""
	game._codex_scroll_to(0.0)
	_mouse(game.CDX_BAR.get_center(), L)
	ok = ok and absf(game.cdx_scroll - mx * 0.5) <= 2.0
	_mouse(game.CDX_BAR.get_center(), L, false)
	_check("codex_v3_bar", ok and game.cdx_grab == "")

	# 切分頁保留位置；滾輪在其他分頁沒作用；重開名冊回到頂端
	var keep: float = game.cdx_scroll
	_mouse(game.CDX_TAB_RELICS.get_center(), L)
	_mouse(game.CDX_TAB_RELICS.get_center(), L, false)
	_wheel(mid, MOUSE_BUTTON_WHEEL_DOWN, 2)
	ok = game.codex_tab == 2 and keep > 0.0
	_mouse(game.CDX_TAB_PARTS.get_center(), L)
	_mouse(game.CDX_TAB_PARTS.get_center(), L, false)
	ok = ok and game.codex_tab == 0 and game.cdx_scroll == keep
	_mouse(game.CDX_BACK.get_center(), L)
	_mouse(game.CDX_BACK.get_center(), L, false)
	ok = ok and game.state == "select"
	_click(game.CDX_OPEN.get_center())
	_check("codex_v3_reopen", ok and game.state == "codex" and game.codex_back == "select" and game.cdx_scroll == 0.0)

	# 拖到一半按 Esc 離開，放開不會影響原畫面
	_mouse(Vector2(300, 900), L)
	_mouse(Vector2(300, 700))
	_press_key(KEY_ESCAPE)
	_mouse(Vector2(300, 700), L, false)
	_check("codex_v3_esc_mid_drag", game.state == "select" and game.cdx_grab == "")


# 測試用說明：長說明＋換段的「連動：」（DB.def 的 desc 暫時換掉，測完還原）
func _codex_newline() -> bool:
	var font: Font = game._get_ui_font()
	var ids: Array = game._codex_part_ids()
	var n := ids.size()
	var i := ids.find("lion")
	var d: Dictionary = DB.def("lion")
	var old := String(d["desc"])
	var link := "連動：場上每隻小豬接力 +2，援軍越多吼越響。"
	game.codex_tab = 0
	# 固定的長說明當基準，比同列其他卡都長；不受 part_db 改文案影響
	var base := "測試用的長說明：撞一次 +15 聲勢，每次吼叫讓場上每一隻小豬都接力 +2。".repeat(6)
	d["desc"] = base
	game.cdx_layout = {}
	var h0: float = game._codex_rect(i, n).size.y
	var t0: Dictionary = game._tip_layout(font, d, 372.0)
	var n0: int = game._codex_part_layout()["lines"][i].size()
	d["desc"] = base + "\n" + link
	game.cdx_layout = {}
	var lines: PackedStringArray = game._codex_part_layout()["lines"][i]
	var add: int = lines.size() - n0
	var t1: Dictionary = game._tip_layout(font, d, 372.0)
	var tip_add: int = game._tidy_lines(font, link, 342.0, 17).size()
	print("  newline card +%d lines h %.0f->%.0f  tip +%d lines h %.0f->%.0f" % [add, h0,
		game._codex_rect(i, n).size.y, int(t1["desc"]) - int(t0["desc"]), t0["h"], t1["h"]])
	var ok: bool = add >= 1 and "".join(lines.slice(n0)) == link and _codex_card_ok(i, ids) \
		and is_equal_approx(game._codex_rect(i, n).size.y - h0, float(add) * float(game._codex_style()["line"])) \
		and int(t1["desc"]) == int(t0["desc"]) + tip_add and is_equal_approx(float(t1["h"]) - float(t0["h"]), 22.0 * tip_add)
	d["desc"] = old
	game.cdx_layout = {}
	return ok


# 行距＝字級＋5，第一行基線在說明區上緣＋字級＋4（_wrap_ci）；最後一行的字底要在下框線以內
func _shop_card_desc() -> bool:
	var font: Font = game._get_ui_font()
	var fs: int = game.SHOP_DESC_FS
	var ok := true
	var linked := 0
	var most := 0
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		var full := String(d["desc"])
		var txt: String = game._desc_main(d)
		linked += int(full.contains("\n連動："))
		ok = ok and txt != "" and full.begins_with(txt) and not txt.contains("連動：") and not txt.contains("\n")
		if not (txt != "" and full.begins_with(txt) and not txt.contains("連動：") and not txt.contains("\n")):
			print("  shop card bad %s txt=%s" % [id, txt.substr(0, 60)])
		var n: int = game._count_lines(font, txt, game.SHOP_DESC.size.x, fs)
		most = maxi(most, n)
		var room := int((game.SHOP_CARD_H - 4.0 - font.get_descent(fs) - game.SHOP_DESC.position.y - float(fs) - 4.0) / float(fs + 5)) + 1
		if n > room:
			print("  shop card %s lines=%d over=%d" % [id, n, n - room])
			ok = false
	print("  shop cards linked=%d max_lines=%d" % [linked, most])
	return ok


# 效果摘要：id → 一定要有的字、不能再出現的舊說法
const SUM_WANT := {
	"mole": [["傳送到另一隻", "臨時洞口優先"], []],
	"penguin": [["轉成滑行方向（太慢會加速）", "每點接力 +5 聲勢"], ["速度不變"]],
	"owl": [["聲勢 ×1.8", "效果再發動一次"], []],
	"clam": [["第 2 次進站才收下（之前會吐回）"], []],
	"whale": [["第 3 次進站才收下（之前會吐回）：聲勢 ×2.5"], ["狀態"]],
	"eel": [["第 2 次進站才收下（之前會吐回）：聲勢 ×1.5・接力 +6"], ["狀態"]],
	"turtle": [["本關每被撞約 +5 聲勢（最多約 +19）"], ["×3"]],
	"lion": [["其他實體動物", "有小豬進站或這一投結束時回原位"], ["全盤"]],
	"croc": [["斜坡加速 ×1.35、往上偏 15°"], ["時針"]],
	"hummingbird": [["旋轉甩出"], ["彈回"]],
	"woodpecker": [["啄鐵樁或設施 1 點", "再發動一次"], []],
	"kingfisher": [["空：俯衝 900、接力再 +2"], ["狀態"]],
	"starfish": [["進站：生出一隻援軍"], ["分身", "吐回"]],
	"hedgehog": [["撞碎鐵樁或設施 +30"], []],
	"frog": [["被撞再 +15 聲勢"], []],
	"hermit": [["+20 聲勢（沒設施 +10）"], []],
	"duck": [["空往上／陸左右／海往下", "丟出接力 +2"], ["朝面向"]],
	"snail": [["速度約 ×0.62"], ["黏液", "狀態"]],
	"crab": [["橫丟向最近的終點站動物或河馬"], ["往左右丟"]],
	"monkey": [["丟向最近的陸地夥伴"], ["朝面向"]],
}


func _summary_checks() -> void:
	for id in SUM_WANT:
		var txt: String = game._effect_summary(DB.def(id))
		var ok := true
		for q in SUM_WANT[id][0]:
			ok = ok and txt.contains(q)
		for q in SUM_WANT[id][1]:
			ok = ok and not txt.contains(q)
		if not ok:
			print("  %s: %s" % [id, txt])
		_check("sum_" + String(id), ok)
	# 數值讀資料、不認 id：改欄位就跟著變
	var ok2: bool = game._effect_summary({"eff": "pocket", "pocket_mult": 3.0, "reentry": 4}).contains("第 5 次進站才收下（之前會吐回）：聲勢 ×3.0") \
		and game._effect_summary({"eff": "grow", "pts": 10, "grow_step": 3.0}).contains("約 +7 聲勢（最多約 +48）") \
		and game._effect_summary({"eff": "croc", "ramp_deg": 20.0}).contains("往上偏 20°") \
		and game._effect_summary({"eff": "catch", "aim": "nearest", "aim_region": "sea"}).contains("最近的海洋夥伴")
	_check("sum_data_driven", ok2)
	# 手牌短字與盤面小標：接住型寫法一致，不再用「分」
	ok2 = game._hand_label(DB.def("croc")) == "接+43" and game._hand_label(DB.def("duck")) == "接+29"
	for id in DB.card_ids():
		var bl: String = game._badge_label(DB.def(String(id)))
		ok2 = ok2 and not bl.contains("分") and (bl == "接住再丟") == (String(DB.def(String(id))["eff"]) in ["catch", "croc", "carry"])
	_check("sum_real_pts", _real_pts())
	_check("sum_labels", ok2 and game._badge_label(DB.def("whale")) == "+260 聲勢")
	# 說明視窗高度：39 隻都放得進畫面（上下各留 8）
	var font: Font = game._get_ui_font()
	var top := 0.0
	var who := ""
	for id in DB.card_ids():
		var h: float = game._tip_layout(font, DB.def(String(id)), 372.0)["h"]
		if h > top:
			top = h
			who = String(id)
	print("  tallest tip %s %.0f" % [who, top])
	_check("tip_height", top > 0.0 and top <= G.VIEW_H - 16.0)
	# 烏龜加長的浮字：真的加長兩次，依序顯示 1/2、2/2
	game.board.reset()
	var ti: int = game.board.place("turtle", 10, 24, 0)
	var tp: Dictionary = game.board.parts[ti]
	var said: Array = []
	for k in 2:
		game.board.grow_bar(ti, 1)
		game.floaters.clear()
		game.on_turtle_grow(null, game.board.center_of(tp), roundi(float(int(DB.def("turtle")["w"])) * float(tp["len_mul"])))
		said.append(String(game.floaters[0]["text"]))
	print("  turtle grow: ", said)
	_check("turtle_grow_float", said == ["吃鐵變長 1/2", "吃鐵變長 2/2"] and not game.board.grow_bar(ti, 1))
	game.board.reset()


# 顯示的 +N＝實際拿到的聲勢：會碰撞的動物放上盤面用 score.hit 量；終點站點數不乘
func _real_pts() -> bool:
	game.relics = []
	game._sync_relics()
	game.score.flat_pts = 0.0
	var ok := true
	var n := 0
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		var txt: String = "・" + game._effect_summary(d) + "・"
		if String(d["shape"]) == "zone":
			ok = ok and txt.contains("・+%d 聲勢・" % int(d["pts"])) and game._hand_label(d) == "+%d" % int(d["pts"])
			continue
		if int(d["layer"]) != DB.L_MID:
			continue
		game.board.reset()
		var p: Dictionary = {}
		var rows: Vector2i = DB.region_rows_of(DB.region_of(String(id)))
		for cy in range(rows.x, rows.y + 1):
			var pi: int = game.board.place(String(id), 10, cy, 0)
			if pi >= 0:
				p = game.board.parts[pi]
				break
		if p.is_empty():
			print("  %s not placed" % id)
			ok = false
			continue
		var real := int(game.score.hit(p, d))
		var lb: String = game._hand_label(d)
		n += 1
		if not txt.contains("・+%d 聲勢・" % real) or (lb.begins_with("+") and lb != "+%d" % real) \
				or (lb.begins_with("接+") and lb != "接+%d" % real):
			print("  %s real=%d hand=%s sum=%s" % [id, real, lb, txt])
			ok = false
	# 成長上限：滿級那一撞比沒成長的多多少
	var td: Dictionary = DB.def("turtle")
	var a := int(game.score.hit({"id": "turtle", "boost": 1.0}, td))
	var b := int(game.score.hit({"id": "turtle", "boost": 1.0, "grow_add": float(td["pts"]) * 2.0}, td))
	ok = ok and game._effect_summary(td).contains("（最多約 +%d）" % (b - a))
	print("  real pts checked on %d solid animals" % n)
	game.score.begin_shot()
	game.board.reset()
	return ok and n > 0



