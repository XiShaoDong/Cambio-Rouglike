class_name ReductionSystem
extends RefCounted
## 「减分」纯逻辑：操作驱动的公开计分（每局重置）+ 按铃门槛。
## 减分只增不减、公开、每局归零。来源：自贴 +3 / 贴他人 +6 / 换牌 +旧牌公开值。

const THRESHOLD := 8
const SELF_SLAP_POINTS := 3
const OTHER_SLAP_POINTS := 6

## 贴牌记分：贴自己 +3，贴他人 +6。
static func slap_points(target_is_self: bool) -> int:
	return SELF_SLAP_POINTS if target_is_self else OTHER_SLAP_POINTS

## 换牌记分：仅当换进来的牌比换掉的牌**更小**（真正降分）时，加「旧 − 新」的差值；否则 0。
static func replace_points(old_value: int, new_value: int) -> int:
	return maxi(old_value - new_value, 0)

## 是否达到按铃门槛。
static func can_ring(reduction: int) -> bool:
	return reduction >= THRESHOLD

## 进度比例 0..1（用于圆环/虚线环点亮）。
static func fraction(reduction: int) -> float:
	return clampf(float(reduction) / float(THRESHOLD), 0.0, 1.0)

## 点亮段数（如 24 段环）。
static func dashes_lit(reduction: int, total_dashes: int) -> int:
	return int(round(float(total_dashes) * fraction(reduction)))

## 对比前后快照，返回减分**增加**的玩家 [{seat, amount}]（用于 +N 飞入动画）。
## prev: {seat: 旧减分}；players: 快照 players 数组（含 id / reduction）。
static func increases(prev: Dictionary, players: Array) -> Array:
	var out: Array = []
	for p in players:
		var seat := int(p.get("id", -1))
		if seat < 0:
			continue
		var cur := int(p.get("reduction", 0))
		var old := int(prev.get(seat, 0))
		if cur > old:
			out.append({"seat": seat, "amount": cur - old})
	return out
