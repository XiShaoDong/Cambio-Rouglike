class_name ReductionRing
extends Control
## 减分进度环（程序化绘制，无贴图）：8 段虚线弧，前 k 段点亮。
## 颜色：达门槛 = 金色（可考虑按铃）；进度中 = 青色；未点亮 = 暗灰。
## 与铃铛虚线环同语义（分段进度）。

const SEGMENTS := 8

var value := 0
var threshold := 8
var line_width := 3.0
var lit_color := Color("6FD3FF")
var full_color := Color("E8B86D")
var dim_color := Color(1.0, 1.0, 1.0, 0.18)

func setup(v: int, th: int) -> void:
	value = v
	threshold = maxi(th, 1)
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - line_width
	if r <= 0.0:
		return
	var ratio := clampf(float(value) / float(threshold), 0.0, 1.0)
	var lit := int(round(float(SEGMENTS) * ratio))
	var col := full_color if value >= threshold else lit_color
	var step := TAU / float(SEGMENTS)
	var span := step * 0.72  # 段间留缝
	for i in SEGMENTS:
		var a0 := -PI * 0.5 + float(i) * step + (step - span) * 0.5
		var a1 := a0 + span
		draw_arc(c, r, a0, a1, 10, col if i < lit else dim_color, line_width, true)
