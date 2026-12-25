extends RefCounted

# =====================================================================
# DeckManager：牌庫 / 手牌 / 棄牌區（v4.17 重新定義）
#
# 一張卡的生命週期：
#   牌庫 ──每回合抽──> 手牌（一次抽 4 張，不足 4 張就只抽剩下的）
#      ├──選來放上機台──> 留在機台（這關不再回到牌庫；進新關才回收）
#      └──沒放的──> 棄牌區
#   牌庫抽完（空了）才把棄牌區洗回牌庫（v4.55，時機由 game._refill_hand 決定）；還有牌就只抽剩下的，不當場補滿。
# =====================================================================

var draw_pile: Array = []
var discard_pile: Array = []
var rng := RandomNumberGenerator.new()


func _init(cards: Array = [], seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.seed = Time.get_ticks_usec()
	draw_pile.clear()
	draw_pile.append_array(cards)
	_shuffle(draw_pile)


func draw(n: int) -> Array:
	var hand: Array = []
	for i in n:
		if draw_pile.is_empty():
			reshuffle()
		if draw_pile.is_empty():
			break
		hand.append(String(draw_pile.pop_back()))
	return hand


# 用關卡種子重設洗牌 RNG 並洗一次牌庫（每關開始時呼叫，同一關的抽牌順序可重現）
# 先把牌庫排成固定順序再洗，結果才不受之前用時間種子洗過的牌序影響
func reseed(seed_value: int) -> void:
	rng.seed = seed_value
	draw_pile.sort()
	_shuffle(draw_pile)


# 把棄牌區洗回牌庫（牌庫空了、或換關時呼叫）
func reshuffle() -> void:
	_reshuffle()


func discard(id: String) -> void:
	discard_pile.append(id)


func return_card(id: String) -> void:
	draw_pile.append(id)


func add(cards: Array) -> void:
	for c in cards:
		draw_pile.append(String(c))
	_shuffle(draw_pile)


func remove_one(id: String) -> bool:
	var i := draw_pile.find(id)
	if i < 0:
		i = discard_pile.find(id)
		if i < 0:
			return false
		discard_pile.remove_at(i)
		return true
	draw_pile.remove_at(i)
	return true


func _reshuffle() -> void:
	if discard_pile.is_empty():
		return
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	_shuffle(draw_pile)


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func total_cards() -> int:
	return draw_pile.size() + discard_pile.size()
