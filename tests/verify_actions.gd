extends Node
## headless 单元测试：ActionModel（2D/3D 共用的动作与可用性判定）。

var failures := 0
var checks := 0

func _ready() -> void:
	_run()
	print("=== ACTIONS RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _run() -> void:
	var q_ready := {"phase": 4, "viewer_id": 0, "current_player": 0, "q_decision": {"own_viewed": true}}
	var q_acts := ActionModel.conditional_actions(q_ready)
	_check("Q 两按钮（肯定在左）", q_acts.size() == 2 and q_acts[0].action == ActionModel.Q_EXCHANGE and q_acts[1].action == ActionModel.Q_KEEP)
	_check("Q 未看自己牌无按钮", ActionModel.conditional_actions({"phase": 4, "viewer_id": 0, "current_player": 0, "q_decision": {"own_viewed": false}}).is_empty())
	_check("非当前玩家无动作", ActionModel.conditional_actions({"phase": 4, "viewer_id": 1, "current_player": 0, "q_decision": {"own_viewed": true}}).is_empty())
	var j_state := {"phase": 3, "viewer_id": 1, "current_player": 1, "pending": {"rank": "JOKER"}, "players": [{"id": 1, "relics": [Relics.JOKER_TRANSFORM_ID]}]}
	var j_acts := ActionModel.conditional_actions(j_state)
	_check("Joker 变换按钮", j_acts.size() == 1 and j_acts[0].action == ActionModel.JOKER)
	_check("无遗物无 Joker 按钮", ActionModel.conditional_actions({"phase": 3, "viewer_id": 1, "current_player": 1, "pending": {"rank": "JOKER"}, "players": [{"id": 1, "relics": []}]}).is_empty())
	_check("非 JOKER pending 无按钮", ActionModel.conditional_actions({"phase": 3, "viewer_id": 1, "current_player": 1, "pending": {"rank": "7"}, "players": [{"id": 1, "relics": [Relics.JOKER_TRANSFORM_ID]}]}).is_empty())
	_check("空快照无动作", ActionModel.conditional_actions({}).is_empty())
	# J 交换：与 Q 同款确认按钮，多"选两张牌"步骤（交换仅在两张已选时可用）
	var jt := {"phase": 3, "viewer_id": 0, "current_player": 0, "pending": {"rank": "J"}}
	var j_sel := ActionModel.conditional_actions(jt, {"action_mode": "jack_target", "selected_their_slot": -1, "selected_own_slot": -1})
	_check("J 选择中出现交换/不交换（肯定在左）", j_sel.size() == 2 and j_sel[0].action == ActionModel.J_EXCHANGE and j_sel[1].action == ActionModel.J_KEEP)
	_check("J 未选齐时交换禁用", not bool(j_sel[0].enabled))
	var j_both := ActionModel.conditional_actions(jt, {"action_mode": "jack_ready", "selected_their_slot": 1, "selected_own_slot": 0})
	_check("J 两张已选交换启用", bool(j_both[0].enabled))
	_check("J 非 jack 模式无按钮", ActionModel.conditional_actions(jt, {"action_mode": "replace"}).is_empty())
	_check("J 非当前玩家无按钮", ActionModel.conditional_actions({"phase": 3, "viewer_id": 1, "current_player": 0}, {"action_mode": "jack_ready", "selected_their_slot": 0, "selected_own_slot": 0}).is_empty())
	_check("抽牌堆可抽（TURN_DRAW 当前）", ActionModel.draw_available({"phase": 2, "viewer_id": 0, "current_player": 0}))
	_check("非当前不可抽", not ActionModel.draw_available({"phase": 2, "viewer_id": 1, "current_player": 0}))
	_check("非抽牌阶段不可抽", not ActionModel.draw_available({"phase": 3, "viewer_id": 0, "current_player": 0}))
	_check("空快照抽牌堆不可抽", not ActionModel.draw_available({}))
	_check("kongbaya 可用", ActionModel.kongbaya_available({"phase": 2, "viewer_id": 0, "current_player": 0}))
	_check("kongbaya 非当前不可用", not ActionModel.kongbaya_available({"phase": 2, "viewer_id": 1, "current_player": 0}))
	_check("kongbaya 非抽牌阶段不可用", not ActionModel.kongbaya_available({"phase": 3, "viewer_id": 0, "current_player": 0}))
	_check("空快照 kongbaya 不可用", not ActionModel.kongbaya_available({}))
	_check("kongbaya 已被喊出不可用", not ActionModel.kongbaya_available({"phase": 2, "viewer_id": 0, "current_player": 0, "kong_caller": 1}))
	# 铃铛圆环状态：0=隐藏 1=绿(可点) 2=红(不可点)
	_check("铃环 绿=自己等待抽牌", ActionModel.bell_ring_state({"phase": 2, "viewer_id": 0, "current_player": 0, "kong_caller": -1}) == 1)
	_check("铃环 红=别人回合", ActionModel.bell_ring_state({"phase": 2, "viewer_id": 1, "current_player": 0}) == 2)
	_check("铃环 红=已抽牌(Settle 窗口)", ActionModel.bell_ring_state({"phase": 2, "viewer_id": 0, "current_player": 0, "settle_deadline_server_ms": 123}) == 2)
	_check("铃环 红=已有人喊 Kongbaya", ActionModel.bell_ring_state({"phase": 2, "viewer_id": 0, "current_player": 0, "kong_caller": 2}) == 2)
	_check("铃环 红=非抽牌阶段", ActionModel.bell_ring_state({"phase": 3, "viewer_id": 0, "current_player": 0}) == 2)
	_check("铃环 红一局后期阶段均不可点(Duel)", ActionModel.bell_ring_state({"phase": 8, "viewer_id": 0, "current_player": 0}) == 2)
	_check("铃环 隐藏=大厅/结算/商店", ActionModel.bell_ring_state({"phase": 0}) == 0 \
		and ActionModel.bell_ring_state({"phase": 7}) == 0 and ActionModel.bell_ring_state({"phase": 10}) == 0)
	var r := {"ready_count": 1, "players": [{}, {}]}
	_check("Ready 文案", ActionModel.ready_text(r, false) == "Ready（1/2）")
	_check("已准备文案", ActionModel.ready_text(r, true) == "已准备（1/2）")
	_check("Ready 可用", ActionModel.ready_enabled(r, false))
	_check("点击后不可用", not ActionModel.ready_enabled(r, true))
	_check("全员 ready 不可用", not ActionModel.ready_enabled({"ready_count": 2, "players": [{}, {}]}, false))
	# 弃牌堆可用性（取弃牌顶 / 弃大牌）
	var take := {"phase": 2, "viewer_id": 0, "current_player": 0, "discard": {"rank": "7", "suit": "♣"}}
	_check("取弃牌顶可用", ActionModel.discard_take_available(take))
	_check("弃牌堆空不可取", not ActionModel.discard_take_available({"phase": 2, "viewer_id": 0, "current_player": 0, "discard": {}}))
	_check("非当前不可取弃牌顶", not ActionModel.discard_take_available({"phase": 2, "viewer_id": 1, "current_player": 0, "discard": {"rank": "7", "suit": "♣"}}))
	_check("非抽牌阶段不可取", not ActionModel.discard_take_available({"phase": 3, "viewer_id": 0, "current_player": 0, "discard": {"rank": "7", "suit": "♣"}}))
	var pend := {"phase": 3, "viewer_id": 0, "current_player": 0, "pending": {"rank": "7", "source": "draw"}}
	_check("弃大牌可用", ActionModel.pending_discard_available(pend))
	_check("取自弃牌堆的 pending 也可弃", ActionModel.pending_discard_available({"phase": 3, "viewer_id": 0, "current_player": 0, "pending": {"rank": "7", "source": "discard"}}))
	_check("非当前不可弃大牌", not ActionModel.pending_discard_available({"phase": 3, "viewer_id": 1, "current_player": 0, "pending": {"rank": "7", "source": "draw"}}))
	_check("无 pending 不可弃", not ActionModel.pending_discard_available({"phase": 3, "viewer_id": 0, "current_player": 0, "pending": {}}))
	_check("弃牌堆 actionable 合并", ActionModel.discard_pile_actionable(take) and ActionModel.discard_pile_actionable(pend))
	_check("空快照弃牌堆不可点", not ActionModel.discard_pile_actionable({}))
