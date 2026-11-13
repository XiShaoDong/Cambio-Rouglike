class_name HandPoseMachine
extends RefCounted
## 手部动作状态机（纯逻辑，headless 可测）。
## draw 链：reach → grasp → lift → hold（保持，直到 place/清空）
## place 链：place → release → idle；peek 独立：peek → idle。

const DUR := {
	"reach": 0.18,
	"grasp": 0.14,
	"lift": 0.22,
	"peek": 1.5,
	"place": 0.28,
	"release": 0.16,
}

var _state := "idle"
var _next := ""
var _t := 0.0

func state() -> String:
	return _state

func progress() -> float:
	var d: float = DUR.get(_state, 0.0)
	return 1.0 if d <= 0.0 else clampf(_t / d, 0.0, 1.0)

func busy() -> bool:
	return _state != "idle"

## action: "draw" | "peek" | "place" | "idle"
func request(action: String) -> void:
	match action:
		"draw":
			_state = "reach"
			_next = "grasp"
			_t = 0.0
		"peek":
			_state = "peek"
			_next = "idle"
			_t = 0.0
		"place":
			_state = "place"
			_next = "release"
			_t = 0.0
		_:
			_to_idle()

## 推进计时，返回当前应渲染的姿态名。
func update(delta: float) -> String:
	if _state == "idle":
		return "idle"
	_t += delta
	var d: float = DUR.get(_state, 0.0)
	if _state != "hold" and d > 0.0 and _t >= d:
		var nx: String = _next
		_t = 0.0
		match nx:
			"grasp":
				_state = "grasp"
				_next = "lift"
			"lift":
				_state = "lift"
				_next = "hold"
			"hold":
				_state = "hold"
				_next = ""
			"release":
				_state = "release"
				_next = "idle"
			_:
				_to_idle()
	return _state

func _to_idle() -> void:
	_state = "idle"
	_next = ""
	_t = 0.0
