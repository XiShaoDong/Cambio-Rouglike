class_name PlayerStatPanel
extends VBoxContainer
## 玩家状态面板（单张玻璃卡）：框外上方居中「▼ 看牌」+ 框内名字(左) + 状态行。
## 当前回合时：外框=玩家色+发光、「▼ 看牌」=玩家色（居中在框外上方）。
## 金币与减分环固定色（不随主题）；底/边为玻璃（吃主题）。

const ICON_SIZE := 24
const FONT_SIZE := 15
const NAME_FONT_SIZE := 18
const CORNER_ICON_SIZE := 20
const CORNER_FONT_SIZE := 18
const CHIP_FONT_SIZE := 15
const COIN_COLOR := Color("E8B86D")
const RING_COLOR := Color("6FD3FF")

var data := {}

var _chip: Label
var _card: PanelContainer
var _inner: VBoxContainer
var _header: HBoxContainer
var _name_label: Label
var _row: HBoxContainer
var _corner := false

func set_corner_style(on := true) -> void:
	_corner = on
	if _card != null and not data.is_empty():
		set_data(str(data.get("name", "")), int(data.get("health", 0)), int(data.get("currency", 0)),
			int(data.get("cards", 0)), int(data.get("reduction", 0)), int(data.get("threshold", 0)),
			bool(data.get("active", false)), data.get("player_color", Color(0.45, 0.55, 0.9)))

func _corner_active() -> bool:
	return _corner

func _build() -> void:
	if _card != null:
		return
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_CENTER

	# 框外上方居中「▼ 看牌」（仅当前回合显示，不撑大卡片宽度）。
	_chip = Label.new()
	_chip.name = "Chip"
	_chip.text = "▼ 看牌"
	_chip.visible = false
	_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chip.size_flags_horizontal = Control.SIZE_FILL
	_chip.add_theme_font_size_override("font_size", CHIP_FONT_SIZE)
	_chip.add_theme_constant_override("outline_size", 4)
	_chip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	add_child(_chip)

	_card = PanelContainer.new()
	_card.name = "Card"
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_card)

	_inner = VBoxContainer.new()
	_inner.name = "Inner"
	_inner.add_theme_constant_override("separation", 8)
	_card.add_child(_inner)

	_header = HBoxContainer.new()
	_header.name = "Header"
	_header.add_theme_constant_override("separation", 8)
	_inner.add_child(_header)

	_name_label = Label.new()
	_name_label.name = "Name"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_name_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_name_label.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	_header.add_child(_name_label)

	_row = HBoxContainer.new()
	_row.name = "Row"
	_row.add_theme_constant_override("separation", 12)
	_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_inner.add_child(_row)

	_apply_style()

func _apply_style() -> void:
	if _card == null:
		return
	var style: StyleBoxFlat = UIStyle.panel(12, 12 if _corner_active() else 14, 8, true)
	if bool(data.get("active", false)):
		var pc: Color = data.get("player_color", Color(0.45, 0.55, 0.9))
		style.border_color = pc
		style.set_border_width_all(2)
		style.shadow_color = Color(pc.r, pc.g, pc.b, 0.55)
		style.shadow_size = 12
		style.shadow_offset = Vector2.ZERO
	_card.add_theme_stylebox_override("panel", style)

func _apply_chip(pc: Color) -> void:
	if _chip == null:
		return
	_chip.add_theme_color_override("font_color", pc.lightened(0.15))

## 更新内容。threshold>0 时第三格渲染减分圆环（否则保留牌数图标）。
func set_data(player_name: String, health: int, currency: int, cards: int, reduction: int = 0,
		threshold: int = 0, active: bool = false, player_color: Color = Color(0.45, 0.55, 0.9)) -> void:
	_build()
	data = {"name": player_name, "health": health, "currency": currency, "cards": cards,
		"reduction": reduction, "threshold": threshold, "active": active, "player_color": player_color}
	_name_label.text = player_name
	_name_label.visible = player_name != ""
	_name_label.add_theme_color_override("font_color", UITheme.color("text_primary"))
	_chip.visible = active and not _corner_active()
	_apply_chip(player_color)
	_apply_style()

	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_add_group(LifeIcon.new(), UITheme.color("danger"), health)
	_add_group(CoinIcon.new(), COIN_COLOR, currency)
	if threshold > 0:
		_add_reduction_group(reduction, threshold)
	else:
		_add_group(CardCountIcon.new(), UITheme.color("text_secondary"), cards)

func _add_group(icon: Control, color: Color, value: int) -> void:
	var icon_size := CORNER_ICON_SIZE if _corner_active() else ICON_SIZE
	var font_size := CORNER_FONT_SIZE if _corner_active() else FONT_SIZE
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.size = icon.custom_minimum_size
	icon.call("setup", color)
	_row.add_child(icon)
	var num := Label.new()
	num.text = str(value)
	num.add_theme_font_size_override("font_size", font_size)
	num.add_theme_color_override("font_color", UITheme.color("text_primary"))
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row.add_child(num)

func _add_reduction_group(reduction: int, threshold: int) -> void:
	var icon_size := CORNER_ICON_SIZE if _corner_active() else ICON_SIZE
	var font_size := CORNER_FONT_SIZE if _corner_active() else FONT_SIZE
	var ring := ReductionRing.new()
	ring.custom_minimum_size = Vector2(icon_size, icon_size)
	ring.size = ring.custom_minimum_size
	ring.setup(reduction, threshold)
	_row.add_child(ring)
	var num := Label.new()
	num.text = "%d/%d" % [reduction, threshold]
	num.add_theme_font_size_override("font_size", font_size)
	num.add_theme_color_override("font_color", RING_COLOR if reduction < threshold else Color("E8B86D"))
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row.add_child(num)

func frame_panel() -> PanelContainer:
	_build()
	return _card

func row_container() -> HBoxContainer:
	_build()
	return _row

func name_label() -> Label:
	_build()
	return _name_label

func chip_visible() -> bool:
	_build()
	return _chip != null and _chip.visible

func name_visible() -> bool:
	return _name_label != null and _name_label.visible

func name_text() -> String:
	return _name_label.text if _name_label != null else ""
