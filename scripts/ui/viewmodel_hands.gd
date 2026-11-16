class_name ViewmodelHands
extends Node3D
## 第一人称单手（按最终 SVG）：只露右手 + 一小段小臂。
## 四指水平、掌心朝上，拇指内扣向手掌（留缝）；牌不使用代理模型——
## 直接由 table3d_view 把原来的大牌摆到相机前，本组件只负责手的姿态与位置。

const SKIN_COLOR := Color(0.788, 0.608, 0.494)
const SLEEVE_COLOR := Color(0.43, 0.23, 0.27)
const REST_POS := Vector3(0.24, -0.32, -0.34)
const HOLD_POS := Vector3(0.115, -0.185, -0.34)   # 牌下缘右侧（原大牌在 z≈-0.38）
const PEEK_POS := Vector3(0.115, -0.165, -0.30)   # 抬到视线下方
const HOLD_CURL := 0.62
const HOLD_THUMB := 0.55                          # 拇指内扣但留缝
const STATE_SPEED := 6.0
const PEEK_DUR := 1.5
## 调试开关：false = 本机持牌时先不显示原大牌（只看手）；true = 显示缩小后的牌。
const SHOW_CARD := false
const CARD_SCALE := 0.62

var _right: Node3D
var _hand: AvatarHand
var _state := "idle"
var _t := 0.0
var _w := 0.0

func _ready() -> void:
	_build()

func _build() -> void:
	if _right != null:
		return
	var skin := StandardMaterial3D.new()
	skin.albedo_color = SKIN_COLOR
	skin.roughness = 0.8
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = SLEEVE_COLOR
	sleeve.roughness = 0.9
	_right = Node3D.new()
	_right.name = "Right"
	add_child(_right)
	var seg := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.033
	cyl.bottom_radius = 0.05
	cyl.height = 0.17
	seg.mesh = cyl
	seg.material_override = sleeve
	seg.rotation_degrees.x = 66.0
	seg.position = Vector3(-0.02, -0.115, 0.06)
	_right.add_child(seg)
	_hand = AvatarHand.new()
	_hand.name = "Hand"
	_hand.scale = Vector3.ONE * 1.15
	_right.add_child(_hand)
	_hand.set_material(skin)
	# 单手握法：局部 +Y（手指）→ 水平 +X，局部 +Z（掌心）→ 上 +Y，拇指（-X）朝相机一侧。
	_right.transform = Transform3D(
		Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)),
		REST_POS)
	_apply(0.0, 1.0)

## 兼容接口：牌由外部（世界大牌）显示，本组件不绘制牌面。
func set_card(_card: Dictionary) -> void:
	pass

func set_cards(_cards: Array) -> void:
	pass

func set_state(state: String) -> void:
	_build()
	if state == _state:
		return
	if state == "peek":
		_t = 0.0
	_state = state

func state() -> String:
	return _state

func _process(delta: float) -> void:
	var k := 1.0 - exp(-STATE_SPEED * delta)
	if _state == "idle":
		_w = move_toward(_w, 0.0, delta * STATE_SPEED)
	else:
		_w = move_toward(_w, 1.0, delta * STATE_SPEED)
		if _state == "peek":
			_t += delta
			if _t >= PEEK_DUR:
				_state = "idle"
	_apply(k, delta)

func _apply(k: float, _delta: float) -> void:
	visible = _w > 0.01
	if not visible:
		return
	var target := REST_POS.lerp(HOLD_POS, _w)
	if _state == "peek":
		target = target.lerp(PEEK_POS, clampf(_t / 0.25, 0.0, 1.0))
	_right.position = _right.position.lerp(target, k)
	var curl := HOLD_CURL * _w
	if _hand != null:
		_hand.set_curl(curl)
		_hand.set_thumb(HOLD_THUMB * _w)
