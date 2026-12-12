class_name HiddenInfo
extends RefCounted
## 隐藏信息系统（Feature 13）
## 职责：把服务器完整状态投影成每个玩家看到的快照。
## 服务器保存完整牌堆和手牌；客户端根据接收者身份投影不同状态，
## 未知牌只提供无语义令牌（card_id）和槽位，不泄漏真实卡牌。
## 本类是纯函数工具：不持有状态，输入为 GameState 的当前内部数据。

## 生成某个 viewer（seat_id）视角的快照。
## state: GameState 实例（读取其内部字段）；viewer_id: 该快照的接收者 seat id。
static func snapshot_for(state: Node, viewer_id: int) -> Dictionary:
	var snapshot_players: Array = []
	var phase: int = int(state.phase)
	var turn_order: Array = state.turn_order
	var players: Dictionary = state.players
	for seat in turn_order:
		var reveal_all: bool = phase == GameState.Phase.GAME_OVER
		var peek_slots: Array[int] = []
		if phase == GameState.Phase.INITIAL_PEEK:
			peek_slots = [2, 3]
		snapshot_players.append(_player_snapshot(state, int(seat), reveal_all, viewer_id, peek_slots))
	var current_seat := int(state.current_player_id)
	var snapshot := {
		"protocol_version": state.PROTOCOL_VERSION,
		"match_id": state.match_id,
		"state_revision": state.state_revision,
		"phase": phase,
		"phase_name": _phase_name(phase),
		"viewer_id": viewer_id,
		"room_host": int(state.host_seat),  # 动态房主座位（只读；供客户端判房主 UI）
		"current_player": current_seat,
		"current_name": players.get(current_seat, {}).get("name", ""),
		"players": snapshot_players,
		"draw_count": state.deck.size(),
		"discard": public_card(state, str(state.discard_pile.back())) if not state.discard_pile.is_empty() else {},
		"discard_count": state.discard_pile.size(),
		# 弃牌历史（曾出现过的牌，公开信息；供 stats 面板）。
		"discard_history": _discard_history_snapshot(state),
		"slap_rank": state.slap_rank,
		"slap_open": bool(state.slap_open),
		# 最终轮结算贴牌窗口 deadline（服务器时钟 ms；0=不在窗口）。期间仅可贴牌，到时结算。
		"settle_deadline_server_ms": int(state.final_settle_deadline_ms) if state.final_settle_pending else 0,
		# 本局效果展示阶段 deadline（服务器时钟 ms；0=不在展示）。
		"effect_reveal_deadline_server_ms": int(state.effect_reveal_deadline_ms) if phase == GameState.Phase.EFFECT_REVEAL else 0,
		"slap_duel": _slap_duel_snapshot(state) if phase == GameState.Phase.SLAP_DUEL else {},
		"slap_exchange_actor": int(state.slap_exchange.get("actor", 0)),
		"q_decision": _q_decision_snapshot(state) if phase == GameState.Phase.Q_DECISION else {},
		"suspended": _suspended(state),
		"offline_players": _offline_players(state),
		"kong_caller": state.kong_caller,
		"reduction_threshold": ReductionSystem.THRESHOLD,
		"match_number": state.match_number,
		"turn_index": int(state.turn_index),
		"turn_effect": str(state.turn_effect_id),
		# Joker 增强选牌阶段（仅公开轮到谁，不公开选择的牌面）。
		"effect_pass": _effect_pass_snapshot(state) if phase == GameState.Phase.EFFECT_PASS else {},
		"ready_count": state.initial_confirmed.size() if phase == GameState.Phase.INITIAL_PEEK else 0,
		"event_log": state.event_log.duplicate(),
		"result": state.last_result.duplicate(),
		"run": _run_snapshot(state),
		"shop": _shop_snapshot(state, viewer_id) if int(state.phase) == GameState.Phase.SHOP else {},
		"shop_result": state.shop_result.duplicate() if not state.shop_result.is_empty() else {},
		# 道具卡库存私有：只给 viewer 本人的卡 id 列表；其他玩家看不到。
		"item_cards": (state.run_state.get("item_inventories", {}).get(viewer_id, []) as Array).duplicate(),
		"item_card_used": int(state.item_used_turn.get(viewer_id, -999)) == int(state.turn_index),
	}
	if (phase == GameState.Phase.TURN_DECISION or phase == GameState.Phase.Q_DECISION) and not state.pending_draw.is_empty():
		if viewer_id == current_seat:
			var pending: Dictionary = public_card(state, str(state.pending_draw.card_id))
			pending["source"] = str(state.pending_draw.get("source", "draw"))
			var granted := str(state.pending_draw.get("granted_ability", ""))
			if not granted.is_empty():
				pending["granted_ability"] = granted
			snapshot["pending"] = pending
		else:
			# 其他玩家：只看到一张背面大牌（仅无语义令牌，不泄漏牌面）
			snapshot["pending"] = {"card_id": str(state.pending_draw.card_id), "hidden": true}
	return snapshot

## 条件暂停：INITIAL_PEEK 需全员 ready（任一离线即暂停）；其余阶段仅当前行动者离线时暂停。
static func _suspended(state: Node) -> bool:
	if int(state.phase) == GameState.Phase.INITIAL_PEEK:
		for seat in state.turn_order:
			if bool(state.players[seat].get("offline", false)):
				return true
		return false
	var cp := int(state.current_player_id)
	return state.players.has(cp) and bool(state.players[cp].get("offline", false))

## 离线座位列表（seat_id）。
static func _offline_players(state: Node) -> Array:
	var arr: Array = []
	for seat in state.turn_order:
		if bool(state.players[seat].get("offline", false)):
			arr.append(int(seat))
	return arr

## 贴牌比拼快照：候选人、扫动时长、服务器截止时刻、目标位置（公开）。
static func _slap_duel_snapshot(state: Node) -> Dictionary:
	var duel: Dictionary = state.slap_duel
	return {
		"contestants": duel.get("correct", {}).keys(),
		"duration_ms": int(duel.get("duration_ms", 0)),
		"deadline_server_ms": int(duel.get("start_ms", 0)) + int(duel.get("duration_ms", 0)),
		"target": float(duel.get("target", 0.5)),
	}

## Joker 增强选牌快照：只公开队列进度与等待者，不公开已选牌面。
static func _effect_pass_snapshot(state: Node) -> Dictionary:
	var pass_data: Dictionary = state.effect_pass
	var queue: Array = pass_data.get("queue", [])
	var index := int(pass_data.get("index", 0))
	return {
		"queue": queue.duplicate(),
		"index": index,
		"await_seat": int(queue[index]) if index < queue.size() else -1,
		"initiator": int(pass_data.get("initiator", -1)),
		"clockwise": bool(pass_data.get("clockwise", true)),
	}

## 单玩家投影：玩家自己的牌按 peek_slots 揭示；他人牌只给令牌。
## seat: 被投影玩家的 seat_id；viewer_id: 接收者 seat_id。槽位固定为 HAND_SIZE（初始布局），缺失槽位为空；超出部分横向追加。
static func _player_snapshot(state: Node, seat: int, reveal_all: bool, viewer_id: int, peek_slots: Array[int]) -> Dictionary:
	var player: Dictionary = state.players[seat]
	var slot_count: int = maxi(KongRules.HAND_SIZE, player.cards.size())
	var slots: Array = []
	for index in slot_count:
		var slot := {"card_id": ""}
		if index < player.cards.size():
			var card_id: String = player.cards[index]
			if not card_id.is_empty():
				slot["card_id"] = card_id
				if reveal_all or (seat == viewer_id and peek_slots.has(index)):
					slot["card"] = public_card(state, card_id)
					slot["card"]["value"] = state._relic_card_value(seat, card_id)
		slot["protected"] = int(player.get("protected_slot", -1)) == index
		# 炸弹标记公开（不泄露牌面）：2D/3D 在卡背/牌面右上角显示炸弹图标。
		slot["bomb"] = not str(slot.get("card_id", "")).is_empty() and state.cards.has(str(slot["card_id"])) \
			and bool(state.cards[str(slot["card_id"])].get("bomb", false))
		slots.append(slot)
	var non_empty := 0
	for cid in player.cards:
		if not str(cid).is_empty():
			non_empty += 1
	var inventory: Array = state.run_state.get("relic_inventories", {}).get(seat, [])
	var relics: Array = []
	for i in 3:
		relics.append(str(inventory[i]) if i < inventory.size() else "")
	return {"id": seat, "name": player.name, "count": non_empty, "health": player.health,
		"reduction": int(state.player_reduction.get(seat, 0)),
		"color": str(player.get("color", "")),
		# 淘汰延后一局生效：出局当局仍视为正常参与者（本局正常结算），下一局起才标观战
		"eliminated": int(player.get("health", 0)) <= 0 and int(state.match_number) > int(player.get("eliminated_match", -1)),
		"currency": int(player.currency),
		"relics": relics,
		"ready": state.initial_confirmed.has(seat), "slots": slots}

## 卡牌公共表示（不含身份敏感信息之外的内容，仅用于展示/能力提示）。
static func public_card(state: Node, card_id: String) -> Dictionary:
	var card: Dictionary = state.cards[card_id]
	return {"id": card.id, "rank": card.rank, "suit": card.suit, "value": card.value, "label": KongRules.display_name(card),
		"bomb": bool(card.get("bomb", false))}

## 弃牌历史投影：每张曾进入弃牌堆的牌的公开发布（按时间顺序）。
static func _discard_history_snapshot(state: Node) -> Array:
	var out: Array = []
	for cid in state.discard_history:
		var key := str(cid)
		if state.cards.has(key):
			out.append(public_card(state, key))
	return out

## Q 决策公开进度：操作者/目标槽位（与 peek_highlight 一致）+ 是否已查看自己的一张牌（不含牌面）。
static func _q_decision_snapshot(state: Node) -> Dictionary:
	var q: Dictionary = state.q_context
	return {"actor": int(q.get("actor", -1)), "target": int(q.get("target", -1)),
		"target_slot": int(q.get("target_slot", -1)), "own_viewed": bool(q.get("own_viewed", false))}

## run 公开投影：隐藏服务器内部的商店锁（别人看不到你的锁定选择）。
static func _run_snapshot(state: Node) -> Dictionary:
	var run: Dictionary = state.run_state.duplicate(true)
	run.erase("shop_locks")
	run.erase("item_inventories")
	run.erase("item_locks")
	return run

## 商店快照（按 viewer 投影）：只下发 viewer 自己的 2 个货位；done 为全员完成名单。
static func _shop_snapshot(state: Node, viewer_id: int) -> Dictionary:
	var seat_data: Dictionary = state.shop.get("seats", {}).get(viewer_id, {})
	var offers: Array = []
	for offer in seat_data.get("offers", []):
		var o: Dictionary = offer
		if o.is_empty():
			continue
		offers.append({"index": int(o.get("index", offers.size())), "id": str(o.get("relic_id", "")),
			"name": str(o.get("name", "")), "price": int(o.get("price", 0)),
			"locked": bool(o.get("locked", false))})
	var card_offers: Array = []
	for offer in seat_data.get("card_offers", []):
		var c: Dictionary = offer
		if c.is_empty():
			continue
		card_offers.append({"index": int(c.get("index", card_offers.size())),
			"id": str(c.get("item_id", "")), "name": str(c.get("name", "")),
			"desc": str(c.get("desc", "")), "price": int(c.get("price", 0)),
			"target_mode": str(c.get("target_mode", ItemCards.TARGET_NONE)),
			"locked": bool(c.get("locked", false))})
	var done: Array = []
	for seat in state.shop.get("done", {}):
		done.append(int(seat))
	return {"offers": offers, "card_offers": card_offers, "done": done,
		"refresh_cost": state._shop_refresh_cost(viewer_id),
		"card_refresh_cost": state._shop_card_refresh_cost(viewer_id),
		"can_refresh": state._shop_can_refresh(viewer_id),
		"card_can_refresh": state._shop_card_can_refresh(viewer_id),
		"relic_bought": bool(seat_data.get("relic_bought", false)),
		"card_bought": bool(seat_data.get("card_bought", false))}

static func _phase_name(phase: int) -> String:
	match phase:
		GameState.Phase.LOBBY: return "大厅"
		GameState.Phase.INITIAL_PEEK: return "开局记忆"
		GameState.Phase.TURN_DRAW: return "抽牌"
		GameState.Phase.TURN_DECISION: return "处理抽到的牌"
		GameState.Phase.Q_DECISION: return "Q：决定交换"
		GameState.Phase.SLAP_WINDOW: return "贴牌抢答"
		GameState.Phase.SLAP_EXCHANGE: return "贴中他人：交出一张牌"
		GameState.Phase.SLAP_DUEL: return "贴牌比拼"
		GameState.Phase.GAME_OVER: return "结算"
		GameState.Phase.BET: return "押注"
		GameState.Phase.SHOP: return "商店"
		GameState.Phase.EFFECT_PASS: return "随机增强：传递卡牌"
		GameState.Phase.EFFECT_REVEAL: return "查看本局特效"
	return ""
