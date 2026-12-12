extends Node
## headless 单元测试：PlayerStatPanel（单张玻璃卡 · 名字左对齐 · 回合描边 · 减分圆环 · 看牌胶囊）。

var failures := 0
var checks := 0

func _ready() -> void:
	_run()
	print("=== STAT PANEL RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _run() -> void:
	var panel := PlayerStatPanel.new()
	add_child(panel)
	panel.set_data("甲", 2, 100, 4)
	_check("data 记录", panel.data.get("name") == "甲" and int(panel.data.get("health")) == 2 and int(panel.data.get("currency")) == 100 and int(panel.data.get("cards")) == 4)
	_check("名字显示", panel.name_visible() and panel.name_text() == "甲")
	_check("名字左对齐", panel.name_label().horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT)
	panel.set_data("", 1, 0, 0)
	_check("无名字时隐藏名字行", not panel.name_visible())
	var style: StyleBoxFlat = panel.frame_panel().get_theme_stylebox("panel")
	_check("玻璃底（alpha>0.6）", style != null and style.bg_color.a > 0.6)
	# 当前回合：外框=玩家色（更粗）+「看牌」胶囊
	var pc := Color(0.3, 0.4, 1.0)
	panel.set_data("乙", 2, 100, 4, 3, 8, true, pc)
	var s2: StyleBoxFlat = panel.frame_panel().get_theme_stylebox("panel")
	_check("当前回合外框=玩家色", s2 != null and s2.border_color.is_equal_approx(pc) and s2.border_width_left >= 2)
	_check("当前回合显示看牌胶囊", panel.chip_visible())
	var has_ring := false
	for c in panel.row_container().get_children():
		if c is ReductionRing:
			has_ring = true
	_check("第三格渲染减分圆环", has_ring)
	_check("减分/门槛记录", int(panel.data.get("reduction")) == 3 and int(panel.data.get("threshold")) == 8)
	# 非当前回合：中性外框、无胶囊
	panel.set_data("乙", 2, 100, 4, 3, 8, false, pc)
	var s3: StyleBoxFlat = panel.frame_panel().get_theme_stylebox("panel")
	_check("非当前回合外框中性", s3 != null and not s3.border_color.is_equal_approx(pc))
	_check("非当前回合无胶囊", not panel.chip_visible())
