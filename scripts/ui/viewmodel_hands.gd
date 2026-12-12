class_name ViewmodelHands
extends Node3D
## 第一人称单手：只显示右手，不显示小臂。
## 抽到牌/看牌时从右下角出现，手指朝上，手背朝相机；牌仍由 table3d_view 摆到相机前。
## 注意：VR 骨骼手的视觉原点不在手腕（约在指尖附近），所以下面用「缩放 + 反向平移」
## 把手腕对齐到节点原点；改缩放时必须同步改 _hand.position，否则手会甩出画面。

const SKIN_COLOR := Color(0.788, 0.608, 0.494)
const HOLD_POS := Vector3(0.34, -0.36, -0.36)   # 右下角（手指朝上）
const PEEK_POS := Vector3(0.32, -0.30, -0.32)   # 抬到视线下方
const HOLD_CURL := 0.62
const HOLD_THUMB := 0.55                          # 拇指内扣但留缝
const STATE_SPEED := 6.0
const PEEK_DUR := 1.5
## 本机持牌时是否显示抽到的牌；以及牌的缩放。
const SHOW_CARD := true
const CARD_SCALE := 0.5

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
	_right = Node3D.new()
	_right.name = "Right"
	add_child(_right)
	# 只显示手：不再创建小臂/袖口。
	_hand = AvatarHand.new()
	_hand.name = "Hand"
	# 骨骼手实测轴向：+X=手腕方向（-X=手指），+Y=手宽，Z=掌面法线。
	# 视觉手腕离节点原点约 0.75 * scale；用 position=-0.75*scale 把手腕拉回原点。
	_hand.scale = Vector3.ONE * 0.03
	_hand.position = Vector3(-0.0225, 0.0, 0.0)
	_right.add_child(_hand)
	_hand.set_material(skin)
	# 绕 Z 轴 -90°：手指 -X → 世界 +Y（朝上），手腕在右下；手背朝向相机。
	_right.transform = Transform3D(
		Basis(Vector3(0, 0, 1), deg_to_rad(-90.0)),
		HOLD_POS)
	visible = false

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
	if state == "idle":
		# 闲置（别人的回合 / 已替换完牌）直接消失，不保留静止的手。
		_w = 0.0
		visible = false

func state() -> String:
	return _state

func _process(delta: float) -> void:
	if _state == "idle":
		return
	var k := 1.0 - exp(-STATE_SPEED * delta)
	_w = move_toward(_w, 1.0, delta * STATE_SPEED)
	if _state == "peek":
		_t += delta
		if _t >= PEEK_DUR:
			set_state("idle")
			return
	visible = true
	var target := HOLD_POS
	if _state == "peek":
		target = HOLD_POS.lerp(PEEK_POS, clampf(_t / 0.25, 0.0, 1.0))
	_right.position = _right.position.lerp(target, k)
	var curl := HOLD_CURL * _w
	if _hand != null:
		_hand.set_curl(curl)
		_hand.set_thumb(HOLD_THUMB * _w)
