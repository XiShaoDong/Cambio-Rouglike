extends Node
## headless：手部模型 v2（分段手指）/ 姿态纯函数 / 状态机 / Robot 接线 / 1P 视口手臂。

var failures := 0
var checks := 0

func _ready() -> void:
	await _run()
	print("=== HAND POSE RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _run() -> void:
	await _test_hand()
	_test_machine()
	await _test_robot()
	await _test_viewmodel()

func _test_hand() -> void:
	var h := AvatarHand.new()
	add_child(h)
	await get_tree().process_frame
	_check("手模型有网格（掌+指节+指甲）", h.mesh_count() >= 6)
	_check("牌挂点存在", h.card_anchor != null)
	h.snap(1.0, 1.0)
	var root: Node3D = h._finger_roots[0]
	_check("curl=1 指根弯曲>60°", absf(root.rotation_degrees.x) > 60.0)
	h.snap(0.0, 0.0)
	_check("curl=0 指根回直", absf(root.rotation_degrees.x) < 1.0)
	h.set_curl(0.5)
	_check("set_curl 平滑未立即到位", h.curl() < 0.5)
	h.queue_free()
	await get_tree().process_frame

func _test_machine() -> void:
	var m := HandPoseMachine.new()
	_check("初始 idle", m.state() == "idle" and not m.busy())
	m.request("draw")
	_check("draw→reach", m.state() == "reach")
	m.update(0.19)
	_check("reach 完成→grasp", m.state() == "grasp")
	m.update(0.15)
	_check("grasp 完成→lift", m.state() == "lift")
	m.update(0.23)
	_check("lift 完成→hold 保持", m.state() == "hold" and m.busy())
	m.request("place")
	m.update(0.29)
	_check("place 完成→release", m.state() == "release")
	m.update(0.17)
	_check("release 完成→idle", m.state() == "idle" and not m.busy())
	m.request("peek")
	m.update(1.51)
	_check("peek 超时回 idle", m.state() == "idle")

func _test_robot() -> void:
	var robot := RobotAvatar.new()
	add_child(robot)
	await get_tree().process_frame
	robot.set_seat_yaw(0.0)
	robot.set_hand_action("draw")
	for i in 40:
		robot._process(1.0 / 60.0)
	_check("draw 链推进到 lift/hold", robot._machine.state() in ["lift", "hold"])
	_check("动作权重到位", robot._action_w > 0.8)
	_check("手指弯曲>0.5", robot._curl > 0.5)
	var up_i: int = robot._skeleton.find_bone("upper_arm.R")
	var pose: Transform3D = robot._skeleton.get_bone_global_pose(up_i)
	_check("大臂离开 idle 垂下方向", pose.basis.y.dot(Vector3.DOWN) < 0.9)
	# 3P FK 回归：手必须在身体前方（朝桌心 +Z），不能停 T-pose（侧向）或插进身体。
	var hp: Vector3 = robot.hand_world_transform().origin - robot.global_transform.origin
	_check("3P 手在身体前方", hp.z > 0.35)
	_check("3P 手不在侧向 T-pose", absf(hp.x) < 0.6)
	_check("3P 手在胸口高度", hp.y > 1.0 and hp.y < 2.4)
	robot.set_hand_action("place")
	for i in 90:
		robot._process(1.0 / 60.0)
	_check("place→release→idle 后回直", robot._action_w < 0.05 and robot._curl < 0.45)
	robot.queue_free()
	await get_tree().process_frame

func _test_viewmodel() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	var vm := ViewmodelHands.new()
	cam.add_child(vm)
	await get_tree().process_frame
	_check("初始隐藏", not vm.visible)
	vm.set_card({"rank": "7", "suit": "♥"})
	vm.set_state("hold")
	for i in 40:
		vm._process(1.0 / 60.0)
	_check("hold 可见", vm.visible)
	_check("hold 显示牌", vm._card_holder.visible)
	var card_bottom: float = vm._card_holder.position.y - 0.28
	_check("HOLD 手在牌下缘（握住牌）", absf(vm._right.position.y - card_bottom) < 0.07)
	_check("HOLD 手在牌前面（拇指压面）", vm._right.position.z > vm._card_holder.position.z)
	_check("双手左右分开不重叠", absf(vm._right.position.x - vm._left.position.x) > 0.15)
	var hold_y: float = vm._card_holder.position.y
	vm.set_state("peek")
	for i in 30:
		vm._process(1.0 / 60.0)
	_check("peek 牌抬高", vm._card_holder.position.y > hold_y + 0.02)
	for i in 130:
		vm._process(1.0 / 60.0)
	_check("peek 1.5s 后回 idle 隐藏", vm.state() == "idle" and not vm.visible)
	vm.queue_free()
	cam.queue_free()
