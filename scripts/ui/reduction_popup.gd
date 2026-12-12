class_name ReductionPopup
extends Label
## 屏幕空间「+N」飘字：较大字号、弹入 → 弧线飞向记分位 → 停留放大 → 淡出。

const HALF := Vector2(90, 30)

func play(text_str: String, col: Color, start_pos: Vector2, target_pos: Vector2) -> void:
	text = text_str
	add_theme_font_size_override("font_size", 42)
	add_theme_color_override("font_color", col)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	add_theme_constant_override("outline_size", 7)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 95
	size = HALF * 2.0
	position = start_pos - HALF
	pivot_offset = HALF
	scale = Vector2(0.7, 0.7)

	# 弹入
	var pop_in := create_tween()
	pop_in.tween_property(self, "scale", Vector2(1.18, 1.18), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop_in.tween_property(self, "scale", Vector2(1.0, 1.0), 0.18)

	# 弧线飞入记分位（慢一点）
	var mid := (start_pos + target_pos) * 0.5 + Vector2(0, -60)
	var move := create_tween()
	move.tween_property(self, "position", mid - HALF, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	move.tween_property(self, "position", target_pos - HALF, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# 到达后停留、放大一下再淡出
	var fade := create_tween()
	fade.tween_interval(1.02)
	fade.tween_property(self, "scale", Vector2(1.25, 1.25), 0.14)
	fade.tween_property(self, "modulate:a", 0.0, 0.3)
	fade.tween_callback(queue_free)
