class_name ActionModel
extends RefCounted
## 纯函数：由快照推导「条件动作按钮」与关键可用性；2D 控制区与 3D HUD/铃铛共用。
## 不依赖任何节点；阶段数值与 GameState.Phase 对齐。

const Q_KEEP := "q_keep"
const Q_EXCHANGE := "q_exchange"
const J_KEEP := "j_keep"
const J_EXCHANGE := "j_exchange"
const JOKER := "joker"
const SIX_SWAP_POWER := "six_swap_power"

const PHASE_TURN_DRAW := 2
const PHASE_TURN_DECISION := 3
const PHASE_Q_DECISION := 4

## J 交换交互模式（本地 action_mode）：jack_target 选对方牌 → jack_own 选自己牌 → jack_ready 待确认。
const JACK_MODES := ["jack_target", "jack_own", "jack_ready"]

## 条件动作按钮：需要时出现，点了触发 request_*。
## - Q_DECISION 且当前玩家且已看自己牌 → 「Q：不交换」「Q：交换」
## - TURN_DECISION 且当前玩家且正在 J 交换（ctx.action_mode 为 jack_*）→ 「J：不交换」「J：交换」
##   （「J：交换」仅当两张牌都已选，`ctx` 由本地 interaction 提供）
## - TURN_DECISION 且当前玩家且 pending 为 JOKER 且持有 Joker 遗物 → 「变换 Joker」
static func conditional_actions(state: Dictionary, ctx: Dictionary = {}) -> Array:
	var out: Array = []
	if state.is_empty():
		return out
	var phase := int(state.get("phase", 0))
	var viewer := int(state.get("viewer_id", 0))
	if viewer != int(state.get("current_player", -1)):
		return out
	if phase == PHASE_Q_DECISION:
		var qd: Dictionary = state.get("q_decision", {})
		if bool(qd.get("own_viewed", false)):
			out.append({"action": Q_EXCHANGE, "text": "Q：交换", "enabled": true})
			out.append({"action": Q_KEEP, "text": "Q：不交换", "enabled": true})
	elif phase == PHASE_TURN_DECISION:
		var pending: Dictionary = state.get("pending", {})
		# 6 增强：抽到红 Joker 时可选择使用能力触发顺时针传递。
		if str(state.get("turn_effect", "")) == "six_swap" \
				and str(pending.get("source", "draw")) == "draw" \
				and str(pending.get("rank", "")) == "JOKER" and str(pending.get("suit", "")) == "red":
			out.append({"action": SIX_SWAP_POWER, "text": "使用能力：顺时针传递", "enabled": true})
		if str(pending.get("rank", "")) == "JOKER":
			var relics: Array = []
			for p in state.get("players", []):
				if int(p.get("id", -1)) == viewer:
					relics = p.get("relics", [])
					break
			if Relics.JOKER_TRANSFORM_ID in relics:
				out.append({"action": JOKER, "text": "变换 Joker", "enabled": true})
		# J 交换：两张都已选才能「交换」（与 Q 的确认按钮一致，仅多了"选两张牌"步骤）
		if JACK_MODES.has(str(ctx.get("action_mode", ""))):
			var both_selected := int(ctx.get("selected_their_slot", -1)) >= 0 \
				and int(ctx.get("selected_own_slot", -1)) >= 0
			out.append({"action": J_EXCHANGE, "text": "J：交换", "enabled": both_selected})
			out.append({"action": J_KEEP, "text": "J：不交换", "enabled": true})
	return out

## 结算贴牌窗口进行中（把末最终轮 / R-07 超限）：快照 settle_deadline_server_ms > 0。
## 窗口内仅允许贴牌，抽牌堆/弃牌堆/铃铛全部锁死（服务器 _guard_final_settle 同步拒绝）。
static func settle_pending(state: Dictionary) -> bool:
	if state.is_empty():
		return false
	return int(state.get("settle_deadline_server_ms", 0)) > 0

## 抽牌堆可抽：TURN_DRAW 且 viewer 为当前玩家（2D 抽牌堆高亮 / 3D 抽牌堆光晕同源）；结算贴牌窗口内锁死。
static func draw_available(state: Dictionary) -> bool:
	if state.is_empty():
		return false
	if settle_pending(state):
		return false
	return int(state.get("phase", 0)) == PHASE_TURN_DRAW \
		and int(state.get("viewer_id", 0)) == int(state.get("current_player", -1))

## 铃铛（Kongbaya）可用：与抽牌同条件（TURN_DRAW 且 viewer 为当前玩家）；
## Kongbaya 一局仅一次，已有人喊出（kong_caller != -1）即不可再点；
## 且 viewer 减分须达门槛（快照含 reduction_threshold 时才门控，旧/测试快照不门控）。
static func kongbaya_available(state: Dictionary) -> bool:
	if int(state.get("kong_caller", -1)) != -1:
		return false
	if not can_ring_reduction(state):
		return false
	return draw_available(state)

## viewer 当前减分（从公开快照 players[] 读；无则 0）。
static func _viewer_reduction(state: Dictionary) -> int:
	var vid := int(state.get("viewer_id", -1))
	for p in state.get("players", []):
		if int(p.get("id", -1)) == vid:
			return int(p.get("reduction", 0))
	return 0

## 减分是否达按铃门槛。快照无 reduction_threshold → 不门控（向后兼容）。
static func can_ring_reduction(state: Dictionary) -> bool:
	if not state.has("reduction_threshold"):
		return true
	return _viewer_reduction(state) >= int(state.get("reduction_threshold", ReductionSystem.THRESHOLD))

## 铃铛环/记分器进度 0..1（无门槛数据 → 1.0）。
static func bell_ring_progress(state: Dictionary) -> float:
	if not state.has("reduction_threshold"):
		return 1.0
	var th := int(state.get("reduction_threshold", ReductionSystem.THRESHOLD))
	if th <= 0:
		return 1.0
	return clampf(float(_viewer_reduction(state)) / float(th), 0.0, 1.0)

## 铃铛圆环状态（服务端/客户端同源）：0=隐藏(大厅/结算/商店)、1=绿(可点)、2=红(不可点)。
## 红：其它对局中状态——已抽牌 / 别人回合 / 已有人喊 Kongbaya / 非抽牌阶段 / 结算贴牌窗口。
static func bell_ring_state(state: Dictionary) -> int:
	if state.is_empty():
		return 0
	var phase := int(state.get("phase", 0))
	if phase == 0 or phase == 7 or phase == 10:  # LOBBY / GAME_OVER / SHOP
		return 0
	return 1 if kongbaya_available(state) else 2

## 弃牌堆可直接点「取弃牌顶」：TURN_DRAW 且当前玩家且弃牌堆非空；结算贴牌窗口内锁死。
static func discard_take_available(state: Dictionary) -> bool:
	if state.is_empty():
		return false
	if int(state.get("phase", 0)) != PHASE_TURN_DRAW:
		return false
	if int(state.get("viewer_id", 0)) != int(state.get("current_player", -1)):
		return false
	if settle_pending(state):
		return false
	return not (state.get("discard", {}) as Dictionary).is_empty()

## 弃牌堆可直接点「弃掉抽到的牌 / 用能力」：TURN_DECISION 且当前玩家且 pending 非空且非取自弃牌堆。
static func pending_discard_available(state: Dictionary) -> bool:
	if state.is_empty():
		return false
	if int(state.get("phase", 0)) != PHASE_TURN_DECISION:
		return false
	if int(state.get("viewer_id", 0)) != int(state.get("current_player", -1)):
		return false
	var pending: Dictionary = state.get("pending", {})
	if pending.is_empty():
		return false
	return true

## 弃牌堆在当前快照下是否可点（取弃牌顶 或 弃掉大牌 / 用能力）。
static func discard_pile_actionable(state: Dictionary) -> bool:
	return discard_take_available(state) or pending_discard_available(state)

## Ready 按钮文案（2D 固定按钮与 3D HUD 共用）。
static func ready_text(state: Dictionary, ready_clicked: bool) -> String:
	var ready_count := int(state.get("ready_count", 0))
	var total: int = (state.get("players", []) as Array).size()
	if ready_clicked:
		return "已准备（%d/%d）" % [ready_count, total]
	return "Ready（%d/%d）" % [ready_count, total]

## Ready 按钮可用性。
static func ready_enabled(state: Dictionary, ready_clicked: bool) -> bool:
	var ready_count := int(state.get("ready_count", 0))
	var total: int = (state.get("players", []) as Array).size()
	return not ready_clicked and ready_count < total
