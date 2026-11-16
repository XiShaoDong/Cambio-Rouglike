class_name AvatarHand
extends Node3D
## 手部模型：优先使用 VR 骨骼手（assets/hands/vr_hand_right.glb，右手 23 骨骼）；
## 资源缺失时回退旧的程序化方块手。局部约定统一为：+Y=手指方向，+Z=掌心法线。
## set_curl/set_thumb 平滑驱动手指骨骼；card_anchor 为牌挂点。

const RIG_PATH := "res://assets/hands/vr_hand_right.glb"
const CURL_SPEED := 12.0
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
const JOINT_ANGLES := [68.0, 58.0, 44.0]   # 近/中/末节
const THUMB_ANGLES := [32.0, 26.0, 20.0]

var card_anchor: Node3D
var rig_loaded := false

var _sk: Skeleton3D
var _rig: Node3D
var _bones := {}          # finger name -> {joints:[idx], axis:Vector3, sign:float}
var _thumb := {}
var _curl := 0.38
var _curl_target := 0.38
var _thumb_curl := 0.38
var _thumb_target := 0.38
# 程序化回退
var _meshes: Array[MeshInstance3D] = []
var _finger_roots: Array[Node3D] = []

func _ready() -> void:
	_build()

func _build() -> void:
	if _rig != null or not _meshes.is_empty():
		return
	if ResourceLoader.exists(RIG_PATH):
		if _build_rig():
			return
	_build_procedural()

func _build_rig() -> bool:
	var scn = load(RIG_PATH)
	if scn == null:
		return false
	var inst = scn.instantiate()
	if inst == null:
		return false
	_rig = inst
	add_child(_rig)
	_sk = _find_class(_rig, "Skeleton3D") as Skeleton3D
	if _sk == null:
		_rig.queue_free(); _rig = null
		return false
	# 姿态对齐：把骨骼手旋到 +Y 手指 / +Z 掌心。
	var hi := _sk.find_bone("J_Right_Hand")
	var ii := _sk.find_bone("J_Right_HandIndex1")
	var i2 := _sk.find_bone("J_Right_HandIndex2")
	var pi := _sk.find_bone("J_Right_HandPinky1")
	var ti := _sk.find_bone("J_Right_HandThumb1")
	if hi < 0 or ii < 0 or i2 < 0 or pi < 0:
		_rig.queue_free(); _rig = null
		return false
	var ph := _sk.get_bone_global_rest(hi).origin
	var y_dir := (_sk.get_bone_global_rest(i2).origin - _sk.get_bone_global_rest(ii).origin).normalized()
	var across := (_sk.get_bone_global_rest(ii).origin - _sk.get_bone_global_rest(pi).origin).normalized()
	var palm_n := y_dir.cross(across).normalized()
	if ti >= 0 and palm_n.dot(_sk.get_bone_global_rest(ti).origin - ph) < 0.0:
		palm_n = -palm_n
	var x_dir := y_dir.cross(palm_n).normalized()
	var fix := Basis(x_dir, y_dir, palm_n).transposed()
	_rig.transform = Transform3D(fix, Vector3.ZERO)  # 只做朝向校正（骨骼坐标是 100x 空间，不能拿骨头原点当平移）
	# 导入层级自带 0.01 缩放：按网格实际尺寸归一化到手长约 0.19m，并把掌心中心移到原点。
	var mi := _find_mesh(_rig)
	if mi != null:
		var scale_world: float = mi.global_transform.basis.get_scale().y
		var len_world: float = mi.get_aabb().size.y * maxf(scale_world, 0.0001)
		var s2: float = 0.19 / maxf(len_world, 0.0001)
		var center: Vector3 = mi.global_transform * mi.get_aabb().get_center()
		var b2 := fix.scaled(Vector3.ONE * s2)
		_rig.transform = Transform3D(b2, -(b2 * center))
	# 收集手指关节并校准弯曲轴/符号（选让指尖靠近掌心的方向）。
	var palm := _sk.get_bone_global_rest(hi).origin
	for f in FINGERS:
		var joints: Array = []
		for n in [1, 2, 3, 4]:
			var bi := _sk.find_bone("J_Right_Hand%s%d" % [f, n])
			if bi >= 0:
				joints.append(bi)
		if joints.size() >= 4:
			_bones[f] = _calibrate(joints, joints[3], palm)
	_thumb = _calibrate([_sk.find_bone("J_Right_HandThumb1"), _sk.find_bone("J_Right_HandThumb2"),
		_sk.find_bone("J_Right_HandThumb3"), _sk.find_bone("J_Right_HandThumb4")],
		_sk.find_bone("J_Right_HandThumb4"), palm)
	rig_loaded = true
	card_anchor = Node3D.new()
	card_anchor.name = "CardAnchor"
	card_anchor.position = Vector3(0, 0.08, 0.02)
	add_child(card_anchor)
	_apply_curl()
	return true

## 每个关节尝试局部 X/Z 两轴 ±，取指尖离掌心更近的轴与符号；后续统一用该轴。
func _calibrate(joints: Array, tip_i: int, palm: Vector3) -> Dictionary:
	if joints.size() < 4 or tip_i < 0:
		return {}
	var j: int = int(joints[1])
	var best := {"joints": joints, "axis": Vector3(0, 0, 1), "sign": 1.0}
	var best_d := INF
	for axis in [Vector3(0, 0, 1), Vector3(1, 0, 0)]:
		for s in [1.0, -1.0]:
			_sk.set_bone_pose_rotation(j, Quaternion(axis, deg_to_rad(30.0 * s)))
			var d := _sk.get_bone_global_pose(tip_i).origin.distance_to(palm)
			_sk.set_bone_pose_rotation(j, Quaternion())
			if d < best_d:
				best_d = d
				best = {"joints": joints, "axis": axis, "sign": s}
	return best

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _find_class(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_class(c, cls)
		if r != null:
			return r
	return null

func _build_procedural() -> void:
	var palm := BoxMesh.new()
	palm.size = Vector3(0.15, 0.13, 0.06)
	var pm := MeshInstance3D.new(); pm.mesh = palm; pm.position = Vector3(0, 0.065, 0)
	add_child(pm); _meshes.append(pm)
	for i in 4:
		var root := Node3D.new()
		root.position = Vector3((i - 1.5) * 0.036, 0.13, 0)
		add_child(root)
		var seg := MeshInstance3D.new()
		var cap := CapsuleMesh.new(); cap.radius = 0.015; cap.height = 0.05
		seg.mesh = cap; seg.position = Vector3(0, 0.025, 0)
		root.add_child(seg); _meshes.append(seg)
		_finger_roots.append(root)
	card_anchor = Node3D.new(); card_anchor.position = Vector3(0, 0.07, 0.03)
	add_child(card_anchor)
	_apply_curl()

func _process(delta: float) -> void:
	if is_equal_approx(_curl, _curl_target) and is_equal_approx(_thumb_curl, _thumb_target):
		return
	_curl = move_toward(_curl, _curl_target, delta * CURL_SPEED)
	_thumb_curl = move_toward(_thumb_curl, _thumb_target, delta * CURL_SPEED)
	_apply_curl()

func set_curl(c: float) -> void:
	_curl_target = clampf(c, 0.0, 1.0)

func set_thumb(c: float) -> void:
	_thumb_target = clampf(c, 0.0, 1.0)

func curl() -> float:
	return _curl

func snap(c: float, thumb := -1.0) -> void:
	set_curl(c)
	if thumb >= 0.0:
		set_thumb(thumb)
	_curl = _curl_target
	_thumb_curl = _thumb_target
	_apply_curl()

func set_material(mat: Material) -> void:
	_build()
	# 骨骼手自带贴图：只给程序化回退套材质。
	for mi in _meshes:
		mi.material_override = mat

func mesh_count() -> int:
	_build()
	if rig_loaded:
		var n := 0
		for c in _rig.find_children("*", "MeshInstance3D", true, false):
			n += 1
		return n
	return _meshes.size()

func _apply_curl() -> void:
	if not rig_loaded:
		for i in _finger_roots.size():
			(_finger_roots[i] as Node3D).rotation_degrees.x = 80.0 * _curl
		return
	for f in _bones.keys():
		var d: Dictionary = _bones[f]
		var joints: Array = d.joints
		var axis: Vector3 = d.axis
		var s: float = d.sign
		for k in 3:
			var j: int = int(joints[k + 1])
			_sk.set_bone_pose_rotation(j, Quaternion(axis, deg_to_rad(JOINT_ANGLES[k] * _curl * s)))
	if not _thumb.is_empty():
		var t: Dictionary = _thumb
		for k in 3:
			var j: int = int(t.joints[k + 1])
			_sk.set_bone_pose_rotation(j, Quaternion(t.axis, deg_to_rad(THUMB_ANGLES[k] * _thumb_curl * t.sign)))
