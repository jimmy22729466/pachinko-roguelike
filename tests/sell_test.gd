extends Node

# v4.52 補給站「送走夥伴」回歸測試：
#   1. 手續費 20 → 40 → 60（同一次進店線性加價）
#   2. 離店／下次進店重新從 20 起算
#   3. 代幣不夠不能送，代幣與牌組都不變
#   4. v4.54 沒有下限：可以送到牌組全空；空了之後不能再送，空牌組照樣能開局、發射
#   5. 送走後牌庫＋棄牌＋機台圖紙一致，沒有幽靈卡；送走機台上的圖紙，進新關不會回收
#   6. consume_test 的不變式：牌組總張數守恆、放上機台的唯一件不會複製

var game: Node2D
var fails := 0


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")   # 8 張：麻雀 刺蝟 海膽 犰狳×3 犀牛 大象
	await get_tree().process_frame

	# --- 1. 價格線性加價 ---
	game.level = 1
	game.coin_total = 500
	game._open_shop()
	var n0: int = game._deck_size()
	_check("START deck=%d" % n0, n0 == 8)
	var prices: Array = []
	# v4.64：群獸流開場犰狳 2 隻，第 3 張賣刺蝟
	for k in 3:
		prices.append(game._sell_price())
		_check("SELL%d" % (k + 1), game._sell_card("armadillo" if k < 2 else "hedgehog"))
	print("  prices=%s coins=%d deck=%d" % [str(prices), game.coin_total, game._deck_size()])
	_check("PRICE 20/40/60", prices == [20, 40, 60] and game.coin_total == 500 - 120)
	_check("DECK -3", game._deck_size() == n0 - 3 and _all_count("armadillo") == 0)
	_check("NO_GHOST armadillo", not game._deck_counts().has("armadillo") and not game._sell_card("armadillo"))

	# --- 2. 離店重置 ---
	game._leave_shop()
	await get_tree().process_frame
	_check("LEAVE level=%d" % game.level, game.level == 2 and game.state == "build")
	_check("DECK_KEPT after level", _all_count("armadillo") == 0 and _total() == 5)
	game.coin_total = 500
	game._open_shop()
	_check("RESET price=%d" % game._sell_price(), game._sell_price() == 20 and game.sell_count == 0)

	# --- 3. 代幣不足 ---
	game.coin_total = 15
	var before: int = game._deck_size()
	var ok: bool = game._sell_card("rhino")
	print("  broke note=%s" % game.shop_note)
	_check("BROKE", not ok and game.coin_total == 15 and game._deck_size() == before
		and game.shop_note.contains("差 5") and game._sell_block() == "broke")

	# --- 4. 沒有下限：送到全空 ---
	game.coin_total = 99999
	var guard := 0
	while game._deck_size() > 0 and guard < 40:
		var ids: Array = game._sell_ids()
		game._sell_card(String(ids[0]))
		guard += 1
	var coins_empty: int = game.coin_total
	var ok2: bool = game._sell_card("sparrow")
	print("  empty deck=%d note=%s" % [game._deck_size(), game.shop_note])
	_check("EMPTY", game._deck_size() == 0 and _total() == 0 and game._sell_ids().is_empty()
		and not ok2 and game.coin_total == coins_empty and game._sell_block() == "min")
	# 空牌組照樣能進下一關、開球、發射（手牌是空的，沒有崩潰）
	game._leave_shop()
	await get_tree().process_frame
	_check("EMPTY_PLAY hand=%d state=%s" % [game.hand.size(), game.state],
		game.hand.is_empty() and game.state == "build")
	game._launch(0.6)
	for k in 30:
		await get_tree().physics_frame
	_check("EMPTY_LAUNCH state=%s" % game.state, game.state != "build" or game.ball_index > 0)

	# --- 5. 送走機台上的圖紙：進新關不回收、不會變幽靈 ---
	game.start_run("split")   # 5 張：兔子 麻雀 刺蝟 海膽 啄木鳥
	await get_tree().process_frame
	game.hand.clear()
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	for id in ["sparrow", "hedgehog", "urchin", "woodpecker"]:
		game.deck.draw_pile.append(id)
	game.board.place("rabbit", 6, 6, 0, -1)   # 兔子在機台上（唯一件）
	game.coin_total = 100
	game._open_shop()
	_check("BOARD_COUNTED", int(game._deck_counts().get("rabbit", 0)) == 1 and game._deck_size() == 5)
	_check("SELL_BOARD", game._sell_card("rabbit"))
	_check("BOARD_SKIP", int(game.sell_board_skip.get("rabbit", 0)) == 1 and game._deck_size() == 4)
	game._leave_shop()
	await get_tree().process_frame
	print("  after leave rabbit=%d total=%d skip=%s" % [_all_count("rabbit"), _total(), str(game.sell_board_skip)])
	_check("BOARD_GONE", _all_count("rabbit") == 0 and _total() == 4 and game.sell_board_skip.is_empty())

	# --- 6. 唯一件不複製：買了不送，進新關仍只有 1 張在機台／牌組 ---
	game.start_run("split")
	await get_tree().process_frame
	game.hand.clear()
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	for id in ["sparrow", "hedgehog", "urchin", "woodpecker"]:
		game.deck.draw_pile.append(id)
	game.board.place("rabbit", 6, 6, 0, -1)
	game.coin_total = 100
	game._open_shop()
	game._sell_card("sparrow")   # 從牌庫送走，不碰機台
	game._leave_shop()
	await get_tree().process_frame
	_check("UNIQUE rabbit=%d" % _all_count("rabbit"), _all_count("rabbit") == 1 and _all_count("sparrow") == 0 and _total() == 4)

	# --- 7. UI：按鈕不重疊、清單格子在面板內（牌組已在下限：格子 hover 停用） ---
	game.coin_total = 0
	game._open_shop()
	game._toggle_sell()
	game._update_hover(game._sell_rect(0, game._sell_ids().size()).get_center())
	_check("HOVER_BROKE disabled", game.hover_btn == "")
	game.start_run("nail")
	await get_tree().process_frame
	game.coin_total = 999
	game._open_shop()
	var overlap: bool = game.SHOP_SELL.intersects(game.SHOP_REROLL) or game.SHOP_SELL.intersects(game.SHOP_LEAVE)
	game._toggle_sell()
	var ids3: Array = game._sell_ids()
	var inside := true
	for i in ids3.size():
		inside = inside and game.SELL_PANEL.encloses(game._sell_rect(i, ids3.size()))
	for n in [1, 16, 25, 29, 36, 42]:
		for i in n:
			inside = inside and game.SELL_PANEL.encloses(game._sell_rect(i, n))
	_check("UI no-overlap/inside", not overlap and inside and game.sell_open)
	game._update_hover(game._sell_rect(0, ids3.size()).get_center())
	_check("HOVER %s" % game.hover_btn, game.hover_btn == "sell:0" and game.hover_shop == -1)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	game._unhandled_input(esc)
	_check("ESC closes panel", not game.sell_open and game.state == "shop")

	await _test_return_count()

	print("RESULT %s" % ("OK" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit()


func _check(name: String, ok: bool) -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s" % [name, "OK" if ok else "FAIL"])


# 牌庫＋棄牌＋手牌（未放）＋機台圖紙（扣掉送走的）
func _total() -> int:
	return game._deck_size()


func _all_count(id: String) -> int:
	var n := 0
	for c in game.deck.draw_pile:
		if String(c) == id:
			n += 1
	for c in game.deck.discard_pile:
		if String(c) == id:
			n += 1
	for h in game.hand:
		if String(h["id"]) == id and not bool(h["placed"]):
			n += 1
	for p in game.board.parts:
		if not bool(p.get("seed", false)) and String(p["id"]) == id:
			n += 1
	return n - int(game.sell_board_skip.get(id, 0))


# 把手牌第 0 張擺上機台再收回手牌（走正式的擺放／退點流程），成功回傳 true
func _place_and_return() -> bool:
	var id := String(game.hand[0]["id"])
	var fp: Vector2i = game.board.foot(id, 0)
	for cy in range(0, 41 - fp.y + 1):
		for cx in range(0, 28 - fp.x + 1):
			if not game.board.can_place(id, cx, cy, fp.x, fp.y, -1, 0):
				continue
			var idx: int = game.board.place(id, cx, cy, 0)
			if idx < 0:
				continue
			game._mark_placed(0, idx)
			return game.return_to_hand(idx)
	return false


# --- 8. 擺下再收回手牌兩次：每張牌只算一次，送走清單沒有多出的牌 ---
func _test_return_count() -> void:
	game.start_run("nail")
	await get_tree().process_frame
	var before: Dictionary = game._deck_counts()
	var id := String(game.hand[0]["id"])
	var moved: bool = _place_and_return() and _place_and_return()
	var after: Dictionary = game._deck_counts()
	print("  return %s x2: deck=%d %s -> %s" % [id, game._deck_size(), str(before), str(after)])
	_check("RETURN_MOVED", moved)
	_check("RETURN_TOTAL deck=%d" % game._deck_size(), game._deck_size() == 8)
	_check("RETURN_COUNTS", after == before)
	# 擺著不收回：機台上的那張照樣算一次
	var fp: Vector2i = game.board.foot("sparrow", 0)
	game.hand[0] = {"id": "sparrow", "placed": false, "part": -1, "rot": 0, "spent": 0}
	var n0: int = game._deck_size()
	var on := -1
	for cx in range(0, 28 - fp.x + 1):
		if on < 0 and game.board.can_place("sparrow", cx, 4, fp.x, fp.y, -1, 0):
			on = game.board.place("sparrow", cx, 4, 0)
	game._mark_placed(0, on)
	_check("RETURN_ON_BOARD deck=%d" % game._deck_size(), on >= 0 and game._deck_size() == n0)
	# 送走清單：重開一局收回兩次後進補給站，剛好送 8 次就空
	game.start_run("nail")
	await get_tree().process_frame
	_place_and_return()
	_place_and_return()
	game._recycle_hand()
	game.coin_total = 99999
	game._open_shop()
	var sold := 0
	while sold < 40 and not game._sell_ids().is_empty() and game._sell_card(String(game._sell_ids()[0])):
		sold += 1
	_check("RETURN_SELL_LIST sold=%d" % sold, sold == 8 and game.sell_board_skip.is_empty())
