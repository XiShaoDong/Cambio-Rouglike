class_name ItemArmHand3D
extends ItemHandArt
## Space 道具手牌的手部：只显示右手（无小臂），在底部中央、手指朝上，牌在手上方。
## 用透明 SubViewport + 正交相机渲染；复用 AvatarHand 的骨骼手。

const VIEW_SCALE := 2.0
const HAND_SCALE := 0.03
## 骨骼手视觉原点偏移补偿 + 位置：让手的视觉中心落在正交相机中心。
const HAND_PIVOT := Vector3(0.0, -0.09, 0.5)
const ORTHO_SIZE := 0.68

var _rect := Rect2()
var _vp: SubViewport
var _tex: TextureRect
var _cam: Camera3D
var _pivot: Node3D
var _hand: AvatarHand
var _body_color := Color(0, 0, 0, 0)
var _selected := 0
var _count := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_build()


func _build() -> void:
	if _vp != null:
		return
	_vp = SubViewport.new()
	_vp.name = "Viewport"
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(1040, 600)
	add_child(_vp)

	_tex = TextureRect.new()
	_tex.name = "Texture"
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_tex)

	# 灯光/环境：SubViewport 是独立世界，不加灯手会发黑。
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(60, 0, 0)
	light.light_energy = 1.3
	_vp.add_child(light)

	# 手：只保留右手，手指朝上；视觉中心对齐到相机中心。
	_pivot = Node3D.new()
	_pivot.name = "HandPivot"
	_pivot.position = HAND_PIVOT
	_pivot.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	_vp.add_child(_pivot)
	_hand = AvatarHand.new()
	_hand.name = "Hand"
	# 镜像 Y 轴：右手模型变左手（道具卡用左手）。
	_hand.scale = Vector3(HAND_SCALE, -HAND_SCALE, HAND_SCALE)
	_hand.position = Vector3.ZERO
	_pivot.add_child(_hand)
	_hand.snap(0.5, 0.5)
	_apply_hand_color()

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = ORTHO_SIZE
	_cam.near = 0.05
	_cam.far = 5.0
	_cam.position = Vector3(0.0, 0.0, 1.0)
	_vp.add_child(_cam)
	_cam.make_current()


func setup(rect: Rect2) -> void:
	_rect = rect
	position = rect.position
	size = rect.size
	if _vp != null:
		_vp.size = Vector2i(maxi(1, int(rect.size.x * VIEW_SCALE)), maxi(1, int(rect.size.y * VIEW_SCALE)))
	queue_redraw()


func play_open() -> void:
	visible = true
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	modulate.a = 1.0


func play_close(_immediate: bool) -> void:
	visible = false
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func set_selected_hint(index: int, count: int) -> void:
	_selected = index
	_count = count
	if _pivot == null:
		return
	var dir := 0.0
	if count > 1:
		dir = (float(index) / float(maxi(count - 1, 1))) - 0.5
	_pivot.position = HAND_PIVOT + Vector3(dir * 0.012, 0.0, 0.0)


## 与玩家机体同色；手是皮肤材质，这里仅记录（保留接口）。
func set_body_color(color: Color) -> void:
	_body_color = color
	_apply_hand_color()


func _apply_hand_color() -> void:
	# 手模型自带肤色贴图；不强行染色，避免变成蓝手。
	pass


func viewport() -> SubViewport:
	return _vp


## 手下方淡阴影，增加"在桌面上"的贴合感。
func _draw() -> void:
	if _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		return
	var c := Vector2(_rect.size.x * 0.5, _rect.size.y * 0.92)
	for i in 3:
		draw_circle(c, 70.0 - i * 18.0, Color(0.0, 0.0, 0.0, 0.045))
