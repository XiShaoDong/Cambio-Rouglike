class_name AvatarHand
extends Node3D
## 低模机器人手 v2：圆润分段手指（4 指 × 3 节 + 指甲）+ 拇指（2 节），可程序化弯曲。
## 局部约定：+Y = 指根→指尖方向，+Z = 掌面法线（掌心侧）；curl 时手指向 +Z 合拢。
## 挂在 hand.R 骨骼（3P）或 1P 视口手臂；材质由外部 set_material 传入。

const PALM_SIZE := Vector3(0.15, 0.13, 0.06)
const FINGER_WIDTH := 0.030
const FINGER_GAP := 0.036
const SEG_LEN := [0.052, 0.044, 0.034]     # 近/中/末节
const THUMB_LEN := [0.058, 0.046]
const CURL_SPEED := 12.0                    # 每秒弯曲插值速度

var card_anchor: Node3D                    # 牌挂点（掌面侧，牌背贴掌心）

var _meshes: Array[MeshInstance3D] = []
var _finger_roots: Array[Node3D] = []
var _finger_mids: Array[Node3D] = []
var _finger_tips: Array[Node3D] = []
var _thumb_root: Node3D
var _thumb_mid: Node3D
var _curl := 0.38
var _curl_target := 0.38
var _thumb := 0.38
var _thumb_target := 0.38

func _ready() -> void:
	_build()

func _process(delta: float) -> void:
	if is_equal_approx(_curl, _curl_target) and is_equal_approx(_thumb, _thumb_target):
		return
	_curl = move_toward(_curl, _curl_target, delta * CURL_SPEED)
	_thumb = move_toward(_thumb, _thumb_target, delta * CURL_SPEED)
	_apply_curl()

## 兼容旧接口：整体弯曲度。
func set_curl(c: float) -> void:
	_curl_target = clampf(c, 0.0, 1.0)

func set_thumb(c: float) -> void:
	_thumb_target = clampf(c, 0.0, 1.0)

func curl() -> float:
	return _curl

## 一步到位（测试/初始化用）。
func snap(c: float, thumb := -1.0) -> void:
	set_curl(c)
	if thumb >= 0.0:
		set_thumb(thumb)
	_curl = _curl_target
	_thumb = _thumb_target
	_apply_curl()

func set_material(mat: Material) -> void:
	_build()
	for mi in _meshes:
		mi.material_override = mat

func mesh_count() -> int:
	_build()
	return _meshes.size()

func _build() -> void:
	if not _meshes.is_empty():
		return
	_add_box(PALM_SIZE, Vector3(0.0, PALM_SIZE.y * 0.5, 0.0))
	for i in 4:
		var x := (float(i) - 1.5) * FINGER_GAP
		var w := FINGER_WIDTH - float(i) * 0.002
		var root := Node3D.new()
		root.position = Vector3(x, PALM_SIZE.y, 0.0)
		add_child(root)
		_add_segment(root, w, SEG_LEN[0])
		_knuckle(root, w * 0.55)
		var mid := Node3D.new()
		mid.position = Vector3(0.0, SEG_LEN[0], 0.0)
		root.add_child(mid)
		_add_segment(mid, w * 0.92, SEG_LEN[1])
		_knuckle(mid, w * 0.5)
		var tip := Node3D.new()
		tip.position = Vector3(0.0, SEG_LEN[1], 0.0)
		mid.add_child(tip)
		_add_segment(tip, w * 0.84, SEG_LEN[2])
		_add_nail(tip, w * 0.84, SEG_LEN[2])
		_finger_roots.append(root)
		_finger_mids.append(mid)
		_finger_tips.append(tip)
	_thumb_root = Node3D.new()
	_thumb_root.position = Vector3(-PALM_SIZE.x * 0.42, PALM_SIZE.y * 0.55, PALM_SIZE.z * 0.5)
	_thumb_root.rotation_degrees = Vector3(10.0, 0.0, -58.0)
	add_child(_thumb_root)
	_add_segment(_thumb_root, FINGER_WIDTH * 1.15, THUMB_LEN[0])
	_thumb_mid = Node3D.new()
	_thumb_mid.position = Vector3(0.0, THUMB_LEN[0], 0.0)
	_thumb_root.add_child(_thumb_mid)
	_add_segment(_thumb_mid, FINGER_WIDTH * 1.05, THUMB_LEN[1])
	_add_nail(_thumb_mid, FINGER_WIDTH * 1.05, THUMB_LEN[1])
	card_anchor = Node3D.new()
	card_anchor.name = "CardAnchor"
	card_anchor.position = Vector3(0.0, PALM_SIZE.y * 0.55, PALM_SIZE.z * 0.5 + 0.006)
	add_child(card_anchor)
	_apply_curl()

func _add_box(size: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	add_child(mi)
	_meshes.append(mi)
	return mi

## 圆润指节：胶囊段（沿 +Y）。
func _add_segment(parent: Node3D, width: float, length: float) -> void:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = width * 0.5
	cap.height = length + width * 0.5
	mi.mesh = cap
	mi.position = Vector3(0.0, length * 0.5, 0.0)
	parent.add_child(mi)
	_meshes.append(mi)

func _knuckle(parent: Node3D, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	mi.mesh = s
	parent.add_child(mi)
	_meshes.append(mi)

## 指甲：末节背面（-Z）的小薄片。
func _add_nail(tip: Node3D, width: float, length: float) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width * 0.55, length * 0.42, 0.004)
	mi.mesh = box
	mi.position = Vector3(0.0, length * 0.58, -width * 0.48)
	mi.rotation_degrees.x = 6.0
	tip.add_child(mi)
	_meshes.append(mi)

func _apply_curl() -> void:
	for i in _finger_roots.size():
		var r: float = float(i)
		var taper := 1.0 - r * 0.06
		(_finger_roots[i] as Node3D).rotation_degrees.x = 82.0 * _curl * taper
		(_finger_mids[i] as Node3D).rotation_degrees.x = 86.0 * _curl * taper
		(_finger_tips[i] as Node3D).rotation_degrees.x = 68.0 * _curl * taper
	if _thumb_root != null and _thumb_mid != null:
		# 拇指朝掌心面（+Z）收拢，压在牌面下缘。
		_thumb_root.rotation_degrees.x = 10.0 + 42.0 * _thumb
		_thumb_mid.rotation_degrees.x = 48.0 * _thumb
