extends RefCounted

# 比對「同一種投法重投」的路線用：每個物理步記下引擎剛解完、遊戲程式還沒動手時的位置、速度與接觸點。
#
# 同一步碰到兩個以上的碰撞面時，引擎解算的先後不固定：同速率、沒停頓重投一次也可能不同，之後的路線自然分岔。
# engine_split() 只認這一種：第一個不同的那一步，兩邊碰到的東西一樣而且不只一處。
# 遊戲自己的程式造成的差異會晚一步才出現（那時已經離開接觸點），不會被當成引擎造成的。

var rows: Array = []
var _bm: Node = null
var _ball: RigidBody2D = null
var _t0 := 0


func start(bm: Node, ball: RigidBody2D) -> void:
	_bm = bm
	_ball = ball
	_t0 = bm.step_n
	bm.get_tree().physics_frame.connect(_step)


func stop() -> void:
	_bm.get_tree().physics_frame.disconnect(_step)


func _step() -> void:
	if not is_instance_valid(_ball) or _ball.freeze:
		return
	var st := PhysicsServer2D.body_get_direct_state(_ball.get_rid())
	if st == null:
		return
	var touch: Array = []
	for i in st.get_contact_count():
		var o: Object = st.get_contact_collider_object(i)
		touch.append([int(o.get_meta("pi", -1)) if o != null else -9, st.get_contact_collider_position(i)])
	touch.sort()
	rows.append([_bm.step_n - _t0, _ball.position, _ball.linear_velocity, _ball.angular_velocity, touch])


static func engine_split(a: Array, b: Array) -> bool:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			var ta: Array = a[i][4]
			var tb: Array = b[i][4]
			return a[i][0] == b[i][0] and ta.size() > 1 and ta.map(func(c): return c[0]) == tb.map(func(c): return c[0])
	return false
