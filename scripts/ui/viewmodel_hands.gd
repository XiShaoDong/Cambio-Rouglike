class_name ViewmodelHands
extends Node3D
## 第一人称视口手臂 v2（按最终 SVG）：只露手 + 一小段小臂。
## HOLD：双手在牌下缘左右两侧，拇指压牌面、四指在牌后；PEEK：右手单手把牌举到视线下方。
## 牌以底边中点为公共轴心展开（扇形），默认单张 pending；支持 1..5 张（Q 看两张等）。
## 纯表现层：不改规则/协议/快照；牌面数据由外部 set_card(s) 传入（仅自己可见的内容）。

const SKIN_COLOR := Color(0.788, 0.608, 0.494)
const SLEEVE_COLOR := Color(0.43, 0.23, 0.27)
const REST_R := Vector3(0.22, -0.30, -0.34)
const REST_L := Vector3(-0.22, -0.30, -0.34)
const HOLD_R := Vector3(0.115, -0.155, -0.335)
const HOLD_L := Vector3(-0.115, -0.155, -0.335)
const PEEK_R := Vector3(0.105, -0.075, -0.30)
const PEEK_L := Vector3(-0.24, -0.32, -0.34)
const CARD_HOLD := Vector3(0.0, -0.075, -0.355)
const CARD_PEEK := Vector3(0.0, -0.005, -0.30)
const CARD_W := 0.20
const CARD_H := 0.28
const STATE_SPEED := 6.0
const PEEK_DUR := 1.5
const MAX_CARDS := 5

var _left: Node3D
var _right: Node3D
var _card_holder: Node3D
var _slots: Array[Node3D] = []
var _faces: Array[MeshInstance3D] = []
var _ranks: Array[Label3D] = []
var _suits: Array[Label3D] = []
var _state := "idle"
var _t := 0.0
var _w := 0.0
var _peek_w := 0.0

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
	_right = _make_arm(skin, sleeve, false)
	add_child(_right)
	_left = _make_arm(skin, sleeve, true)
	add_child(_left)
	_card_holder = Node3D.new()
	_card_holder.name = "Card"
	_card_holder.visible = false
	add_child(_card_holder)
	for i in MAX_CARDS:
		var slot := Node3D.new()
		slot.visible = false
		_card_holder.add_child(slot)
		var face := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(CARD_W, CARD_H)
		face.mesh = q
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.96, 0.96, 0.98)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		face.material_override = mat
		face.position = Vector3(0, -CARD_H * 0.5, 0)
		slot.add_child(face)
		var rank := Label3D.new()
		rank.font_size = 300
		rank.pixel_size = 0.00035
		rank.position = Vector3(-CARD_W * 0.28, -0.045, 0.002)
		slot.add_child(rank)
		var suit := Label3D.new()
		suit.font_size = 220
		suit.pixel_size = 0.00035
		suit.position = Vector3(CARD_W * 0.28, -CARD_H + 0.05, 0.002)
		slot.add_child(suit)
		_slots.append(slot)
		_faces.append(face)
		_ranks.append(rank)
		_suits.append(suit)
	_apply(0.0, 1.0)

func _make_arm(skin: Material, sleeve: Material, mirrored: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Left" if mirrored else "Right"
	var seg := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.033
	cyl.bottom_radius = 0.05
	cyl.height = 0.16
	seg.mesh = cyl
	seg.material_override = sleeve
	seg.rotation_degrees.x = 64.0
	seg.position = Vector3(0.015 if mirrored else -0.015, -0.105, 0.06)
	root.add_child(seg)
	var hand := AvatarHand.new()
	hand.name = "Hand"
	hand.scale = Vector3.ONE * 1.1
	root.add_child(hand)
	hand.set_material(skin)
	if mirrored:
		root.scale = Vector3(-1, 1, 1)
	return root

func _hand_of(root: Node3D) -> AvatarHand:
	return root.get_node_or_null("Hand") as AvatarHand

## 单张（pending / 看牌）。
func set_card(card: Dictionary) -> void:
	set_cards([card] if not card.is_empty() else [])

## 1..5 张（公共底边轴心展开；顺序从左到右）。
func set_cards(cards: Array) -> void:
	_build()
	var n := mini(cards.size(), MAX_CARDS)
	for i in MAX_CARDS:
		_slots[i].visible = false
	if n <= 0:
		return
	var step_deg := 12.0 if n > 1 else 0.0
	for i in n:
		var card: Dictionary = cards[i]
		var rank_s := str(card.get("rank", ""))
		var suit_s := str(card.get("suit", ""))
		_ranks[i].text = "JK" if rank_s == "JOKER" else rank_s
		var red := suit_s in ["♥", "♦"] or (rank_s == "JOKER" and suit_s == "red")
		_suits[i].text = "" if rank_s == "JOKER" else suit_s
		_suits[i].modulate = Color(0.85, 0.22, 0.3) if red else Color(0.1, 0.1, 0.12)
		_ranks[i].modulate = _suits[i].modulate
		# 公共轴心：底边中点；牌围绕轴心旋转，顶部展开。
		_slots[i].position = Vector3((float(i) - float(n - 1) * 0.5) * 0.016, 0.0, 0.0)
		_slots[i].rotation_degrees = Vector3(0, 0, (float(i) - float(n - 1) * 0.5) * step_deg)
		_slots[i].visible = true

## state: "idle" | "hold" | "peek"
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
		_peek_w = move_toward(_peek_w, 0.0, delta * STATE_SPEED)
	else:
		_w = move_toward(_w, 1.0, delta * STATE_SPEED)
		if _state == "peek":
			_t += delta
			_peek_w = move_toward(_peek_w, 1.0, delta * STATE_SPEED)
			if _t >= PEEK_DUR:
				_state = "idle"
		else:
			_peek_w = move_toward(_peek_w, 0.0, delta * STATE_SPEED)
	_apply(k, delta)

func _apply(k: float, _delta: float) -> void:
	visible = _w > 0.01
	if not visible:
		return
	# 手：从 REST 滑入 HOLD；PEEK 时右手跟牌、左手垂下。
	var right_pos := REST_R.lerp(HOLD_R, _w).lerp(PEEK_R, _peek_w)
	var left_pos := REST_L.lerp(HOLD_L, _w).lerp(PEEK_L, _peek_w)
	_right.position = _right.position.lerp(right_pos, k)
	_left.position = _left.position.lerp(left_pos, k)
	_card_holder.position = _card_holder.position.lerp(CARD_HOLD.lerp(CARD_PEEK, _peek_w), k)
	_card_holder.rotation_degrees = Vector3(-6.0 + 16.0 * _peek_w, 0.0, 0.0)
	var show_cards := _w > 0.55
	# 手型：双手握时两指包牌下缘；PEEK 右手握、左手放松。
	var hold_curl := 0.78 * _w
	var hr := _hand_of(_right)
	var hl := _hand_of(_left)
	if hr != null:
		hr.set_curl(hold_curl)
		hr.set_thumb(hold_curl)
	if hl != null:
		hl.set_curl(lerpf(hold_curl, 0.4 * _w, _peek_w))
		hl.set_thumb(lerpf(hold_curl, 0.4 * _w, _peek_w))
	if _card_holder.get_child_count() > 0:
		var any := false
		for s in _slots:
			if s.visible:
				any = true
				break
		_card_holder.visible = any and show_cards
