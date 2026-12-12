class_name KongGameState
extends Node

## Server-authoritative Kong match rules. Clients submit only intentions
## ("take draw pile", "use slot 2"); this node validates them and sends a
## different snapshot to every peer so hidden card faces remain hidden.

signal lobby_updated(lobby: Dictionary)
signal state_updated(state: Dictionary)
signal private_reveal_received(title: String, cards: Array, target: Dictionary)
signal toast_received(message: String)
signal command_rejected(code: int, message: String)
signal match_aborted(code: int, message: String)
signal card_exchange_animated(data: Dictionary)
signal item_card_used(data: Dictionary)
signal mark_placed(seat: int, pos: Vector3, style: String, icon: String, text: String)
signal emote_played(seat: int, index: int)
signal ability_start_received(seat: int)  # 表现层：当前玩家已点“用能力”（不改规则/快照）
signal peek_highlighted(data: Dictionary)
signal registered_token_received(token: String)
signal resume_hand_received(hand: Array, pending: Dictionary)
signal sfx_played(kind: String)
signal room_reset  # 服务器把全体拉回等待房间（系列赛把末）：客户端重置快照水位线并回到房间 UI
signal room_ended  # 房间被解散/中止（dedicated 下由 server_main 用于把实例回收进房间池）

enum Phase { LOBBY, INITIAL_PEEK, TURN_DRAW, TURN_DECISION, Q_DECISION, SLAP_WINDOW, SLAP_EXCHANGE, GAME_OVER, SLAP_DUEL, BET, SHOP, EFFECT_PASS, EFFECT_REVEAL }

const PROTOCOL_VERSION := 1 
const MAX_ACTION_HISTORY := 64
## 结算胜利曲目数量（与 AudioManager.winner_sfx 槽位一致）；服务器随机选一个并下发索引 → 全员一致。
const WINNER_SFX_COUNT := 4
## 每回合随机增强（仅展示；id 与 TurnEffect 一致）。服务器抽取并写入快照 → 全员一致。
const TURN_EFFECT_IDS := ["none", "six_swap", "plus_one", "bomb"]

enum RejectCode {
	PROTOCOL_VERSION_MISMATCH,
	ROOM_FULL,
	ROOM_NOT_OPEN,
	NOT_HOST,
	NOT_ENOUGH_PLAYERS,
	MATCH_NOT_ACTIVE,
	INVALID_PHASE,
	NOT_CURRENT_PLAYER,
	INVALID_SLOT,
	INVALID_TARGET,
	INVALID_SOURCE,
	ABILITY_FORBIDDEN,
	DRAW_UNAVAILABLE,
	ALREADY_ATTEMPTED_SLAP,  # 已弃用：贴牌不限次数，不再返回该错误（保留枚举值避免位移）
	DUPLICATE_OR_EXPIRED_ACTION,
	MATCH_ABORTED_PLAYER_LEFT,
	HOST_DISCONNECTED,
	NOT_DUEL_CONTESTANT,
	ALREADY_STOPPED,
	MATCH_SUSPENDED,
	INVALID_TOKEN,
	SPECTATOR,
	INVALID_AMOUNT,
	INVALID_OFFER,
	PROTECTED,
	SHOP_REFRESH_UNAVAILABLE,
	INVALID_SETTING,
	INSUFFICIENT_REDUCTION,  # 减分未达按铃门槛
}

var phase: Phase = Phase.LOBBY
var players: Dictionary = {}  # key: seat_id(0..N-1)；value: {seat, peer_id, token, name, cards, has_acted, offline, health}
var turn_order: Array[int] = []  # seat_id 顺序
var current_player_id := 0  # seat_id
var _next_seat := 0
var host_seat := 0  # 房主座位（房间创建者=首个进入者；L1 起为动态，见 lobby 设计）
var deck: Array[String] = []
var discard_pile: Array[String] = []
## 弃牌历史：所有曾进入弃牌堆的牌 id（按时间顺序；这些牌当时都公开，属公开信息）。
var discard_history: Array[String] = []
var cards: Dictionary = {}
var pending_draw: Dictionary = {}
var q_context: Dictionary = {}
var initial_confirmed: Dictionary = {}
var final_queue: Array[int] = []
var kong_caller := -1  # Kongbaya 喊出者 seat；-1 = 未喊（不能用 0，房主座位是 0）
## 每局「减分」：{seat: int} 操作驱动的公开计分（自贴/贴他人/换牌），只增不减，每局重置。
var player_reduction := {}
var kong_called_first_turn := false
var slap_rank := ""
var slap_open := false
var slap_exchange: Dictionary = {}
var slap_collect: Dictionary = {}
var slap_duel: Dictionary = {}
var debug_duel := false
## 开发测试模式（仅房主 T 面板）：强制本局效果 / 给对应效果准备固定牌堆。
var dev_test_mode := false
var dev_test_effect := ""
## 减分按铃门槛开关（默认开）。旧测试置 false 以聚焦其它逻辑（同 turn_effect_rules_enabled 模式）。
var reduction_gate_enabled := true
var last_result: Dictionary = {}
var event_log: Array[String] = []
var run_state: Dictionary = KongRules.new_default_run()
var match_number := 1
var turn_index := 0              # 本局第几个回合（每次换回合 +1）
var turn_effect_id := ""         # 本局随机增强 id（开局抽取并保持整局；快照全员一致）
## 随机增强玩法开关（旧测试置 false 保持确定性；真实对局默认开启）。
var turn_effect_rules_enabled := true
## 每局遗物一次性效果使用记录：{seat: {relic_id: true}}；每局开局清空。
var relic_used: Dictionary = {}
## 道具卡每回合一次：{seat: turn_index}；开局清空。
var item_used_turn: Dictionary = {}
## Joker 增强选牌阶段：{queue:[seat], picks:{seat:slot}, index:int, clockwise:bool, initiator:int}
var effect_pass: Dictionary = {}
## 本局效果展示阶段 deadline（服务器时钟 ms；0=不在展示）。
var effect_reveal_deadline_ms := 0
var shop: Dictionary = {}        # {offers:[{index,relic_id,name,price}], sold:{offer:seat}, done:{seat:true}}（固定价购买）
var shop_result: Dictionary = {} # 最近一次商店裁决 {offer_index:{relic_id,name,winner,amount}}；公开
var match_id := ""
var state_revision := 0
var action_history: Dictionary = {}
var last_seen_revision := -1
var _registered_token := ""
var room_code := ""  # 当前房间短码（目录分配；由 server_main / 房主写入，随大厅快照下发）
var local_account_id := ""  # P3a：本机持久账号 id（由客户端在注册时带上；空=匿名）
var remote_looks: Dictionary = {}  # {seat: Vector3} 各玩家世界注视点（gaze target，纯表现层，不入快照）
var remote_zoom: Dictionary = {}   # {seat: bool} 各玩家是否处于放大（眼睛小眼），纯表现层
var remote_talk: Dictionary = {}   # {seat: bool} 各玩家是否在说话（嘴开合），纯表现层
var remote_arm: Dictionary = {}    # {seat: bool} 各玩家是否抬起右手看道具牌，纯表现层
var remote_nose: Dictionary = {}   # {seat: Vector3} 各玩家鼻子目标世界坐标（ZERO=未伸出），纯表现层

var peek: PeekSystem
var effects: EffectSystem
var swap: SwapSystem
var slap: SlapSystem
var kongbaya: KongbayaSystem
var slap_collect_timer := Timer.new()
var slap_duel_timer := Timer.new()
var series_timer := Timer.new()
var effect_reveal_timer := Timer.new()  # 全员 Ready 后：展示本局效果 5s
var settle_timer := Timer.new()  # 最终轮结算贴牌窗口 / 结算前收尾宽限
var final_settle_pending := false  # 处于最终轮结算窗口（仅可贴牌）
var final_settle_deadline_ms := 0  # 窗口 deadline（服务器时钟 ms；0=无）
var _deferred_settle := Callable()  # 到时执行的结算回调

func _ready() -> void:
	peek = PeekSystem.new(self)
	effects = EffectSystem.new(self)
	swap = SwapSystem.new(self)
	slap = SlapSystem.new(self)
	kongbaya = KongbayaSystem.new(self)
	slap_collect_timer.one_shot = true
	slap_duel_timer.one_shot = true
	add_child(slap_collect_timer)
	add_child(slap_duel_timer)
	slap_collect_timer.timeout.connect(slap.collection_timeout)
	slap_duel_timer.timeout.connect(slap.duel_timeout)
	series_timer.one_shot = true
	add_child(series_timer)
	series_timer.timeout.connect(_on_series_auto_advance)
	effect_reveal_timer.one_shot = true
	add_child(effect_reveal_timer)
	effect_reveal_timer.timeout.connect(_on_effect_reveal_timeout)
	settle_timer.one_shot = true
	add_child(settle_timer)
	settle_timer.timeout.connect(_on_settle_timeout)
	Network.host_started.connect(_on_host_started)
	Network.joined_server.connect(_on_joined_server)
	Network.peer_left.connect(_on_peer_left)
	Network.connection_status_changed.connect(_on_network_status)

func _on_network_status(message: String) -> void:
	if not Network.is_host and message.contains("断开"):
		toast_received.emit(message)
		_broadcast_abort(RejectCode.HOST_DISCONNECTED)

func _on_host_started(profile: Dictionary) -> void:
	_reset_match()
	# 玩家-host：房主本人占 seat 0；专用服务器（host_is_player=false）：不占座，首个客户端才是 seat 0。
	if Network.host_is_player:
		_add_player(1, str(profile.get("name", "房主")))
	_broadcast_lobby()

func _on_joined_server() -> void:
	request_register_player.rpc_id(1, str(Network.local_profile.get("name", "玩家")), PROTOCOL_VERSION, local_account_id)

func _on_peer_left(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var seat := _peer_to_seat(peer_id)
	if seat < 0:
		return
	var left_name: String = players[seat].get("name", "玩家")
	if phase == Phase.LOBBY:
		_remove_lobby_seat(seat)
		return
	# 阶段一/二：标记离线 + 条件暂停，不中止对局；保留 token 供断线重连认领
	players[seat].offline = true
	players[seat].peer_id = 0
	remote_looks.erase(seat)
	remote_zoom.erase(seat)
	remote_talk.erase(seat)
	remote_arm.erase(seat)
	remote_nose.erase(seat)
	if phase == Phase.EFFECT_PASS:
		# Joker 选牌阶段：离线玩家自动随机选，避免整个对局卡住。
		_effect_pass_advance()
	_add_log("%s 断线，对局暂停等待重连（轮到其回合时冻结）。" % left_name)
	_broadcast_state()

## LOBBY 阶段移除座位（掉线 / 被房主踢出共用）。房主离开 → 转移给下一在线玩家。
func _remove_lobby_seat(seat: int) -> void:
	players.erase(seat)
	turn_order.erase(seat)
	if seat == host_seat and not turn_order.is_empty():
		host_seat = int(turn_order[0])
	_broadcast_lobby()

func _reset_match() -> void:
	phase = Phase.LOBBY
	players.clear()
	turn_order.clear()
	_next_seat = 0
	host_seat = 0
	deck.clear()
	discard_pile.clear()
	discard_history.clear()
	cards.clear()
	pending_draw.clear()
	q_context.clear()
	initial_confirmed.clear()
	final_queue.clear()
	kong_caller = -1
	kong_called_first_turn = false
	player_reduction.clear()
	slap_rank = ""
	slap_open = false
	slap_exchange.clear()
	slap_collect.clear()
	slap_duel.clear()
	slap_collect_timer.stop()
	slap_duel_timer.stop()
	series_timer.stop()
	settle_timer.stop()
	final_settle_pending = false
	final_settle_deadline_ms = 0
	_deferred_settle = Callable()
	effect_reveal_timer.stop()
	effect_reveal_deadline_ms = 0
	last_result.clear()
	event_log.clear()
	shop = {}
	shop_result = {}
	effect_pass.clear()
	relic_used.clear()
	item_used_turn.clear()
	turn_effect_id = ""
	run_state = KongRules.new_default_run()
	match_number = 1
	match_id = ""
	state_revision = 0
	last_seen_revision = -1
	action_history.clear()
	remote_looks.clear()
	remote_zoom.clear()
	remote_talk.clear()
	remote_arm.clear()
	remote_nose.clear()

func _new_match_id() -> String:
	return "m_%08x_%s" % [randi(), Time.get_unix_time_from_system()]

func _reject_code_message(code: int) -> String:
	match code:
		RejectCode.PROTOCOL_VERSION_MISMATCH: return "客户端与服务器版本不兼容。"
		RejectCode.ROOM_FULL: return "房间已满。"
		RejectCode.ROOM_NOT_OPEN: return "房间当前不能注册或开局。"
		RejectCode.NOT_HOST: return "只有房主可以开始对局。"
		RejectCode.NOT_ENOUGH_PLAYERS: return "至少需要 %d 位玩家。" % KongRules.MIN_PLAYERS
		RejectCode.MATCH_NOT_ACTIVE: return "当前没有进行中的对局。"
		RejectCode.INVALID_PHASE: return "当前阶段不允许该操作。"
		RejectCode.NOT_CURRENT_PLAYER: return "还没轮到你行动。"
		RejectCode.INVALID_SLOT: return "牌位不存在或不属于你。"
		RejectCode.INVALID_TARGET: return "目标玩家或牌位不合法。"
		RejectCode.INVALID_SOURCE: return "该牌源当前不可用。"
		RejectCode.ABILITY_FORBIDDEN: return "这张牌不能发动能力。"
		RejectCode.DRAW_UNAVAILABLE: return "没有可抽的牌。"
		RejectCode.ALREADY_ATTEMPTED_SLAP: return "本次贴牌窗口你已经尝试过了。"
		RejectCode.DUPLICATE_OR_EXPIRED_ACTION: return "该操作已处理或已过期。"
		RejectCode.MATCH_ABORTED_PLAYER_LEFT: return "其他玩家中途断线，对局已中止。"
		RejectCode.HOST_DISCONNECTED: return "房主已经断开。"
		RejectCode.NOT_DUEL_CONTESTANT: return "你不是比拼候选人。"
		RejectCode.ALREADY_STOPPED: return "你已经在比拼中按过 STOP。"
		RejectCode.MATCH_SUSPENDED: return "对局已暂停（有玩家离线），等待重连或房主处理。"
		RejectCode.INVALID_TOKEN: return "重连凭据无效或座位已被移除。"
		RejectCode.SPECTATOR: return "你已出局，只能观战。"
		RejectCode.INVALID_AMOUNT: return "货币不足或金额不合法。"
		RejectCode.INVALID_OFFER: return "该遗物不在本店货架中，或已拥有/遗物栏已满。"
		RejectCode.PROTECTED: return "该格受防守护盾保护，不能指定。"
		RejectCode.SHOP_REFRESH_UNAVAILABLE: return "当前无法刷新（已锁满、已完成或遗物栏已满）。"
	return "操作被拒绝。"

## 对局是否处于条件暂停（当前行动者离线 / 开局记忆阶段有人离线）。
## 暂停期间拒绝一切玩家操作。
func _is_suspended() -> bool:
	if players.is_empty():
		return false
	if phase == Phase.INITIAL_PEEK or phase == Phase.BET or phase == Phase.SHOP:
		for seat in _alive_order():
			if bool(players[seat].get("offline", false)):
				return true
		return false
	return players.has(current_player_id) and bool(players[current_player_id].get("offline", false))

## 条件暂停期间拒绝玩家操作的统一拦截；返回 true 表示已被拦截。
func _guard_suspended(sender: int, action_id: String) -> bool:
	if _is_suspended():
		_reject(sender, RejectCode.MATCH_SUSPENDED, action_id)
		return true
	return false

func _check_action_id(sender: int, action_id: String) -> bool:
	if action_id.is_empty():
		return true
	var seen: Array = action_history.get(sender, [])
	if action_id in seen:
		return false
	seen.append(action_id)
	if seen.size() > MAX_ACTION_HISTORY:
		seen.pop_front()
	action_history[sender] = seen
	return true

## 减分累加（只增不减，<0 忽略）。
func _add_reduction(seat: int, amount: int) -> void:
	if amount <= 0:
		return
	player_reduction[seat] = int(player_reduction.get(seat, 0)) + amount

## 贴牌成功记分：自贴 +3 / 贴他人 +6。
func _award_slap_reduction(sender: int, target_player: int) -> void:
	_add_reduction(sender, ReductionSystem.slap_points(target_player == sender))

## 换牌记分：仅当新牌比旧牌更小（真正降分）时，加「旧 − 新」。
func _award_replace_reduction(sender: int, outgoing_card_id: String, incoming_card_id: String) -> void:
	if not cards.has(outgoing_card_id) or not cards.has(incoming_card_id):
		return
	var old_v := int(cards[outgoing_card_id].get("value", 0))
	var new_v := int(cards[incoming_card_id].get("value", 0))
	_add_reduction(sender, ReductionSystem.replace_points(old_v, new_v))

func _reject(seat: int, code: int, action_id := "") -> void:
	var message := _reject_code_message(code)
	var peer := int(players.get(seat, {}).get("peer_id", 0))
	if peer <= 0:
		return
	if peer == 1:
		command_rejected.emit(code, message)
	else:
		receive_rejected.rpc_id(peer, code, action_id, message)

func _add_player(peer_id: int, display_name: String, account_id := "") -> void:
	var seat := _next_seat
	_next_seat += 1
	var safe_name := display_name.strip_edges().left(16)
	if safe_name.is_empty():
		safe_name = "玩家 %d" % (seat + 1)
	var used_colors: Array = []
	for s in players:
		used_colors.append(str(players[s].get("color", "")))
	players[seat] = {
		"seat": seat,
		"peer_id": peer_id,
		"token": _new_token(),
		"name": safe_name,
		"color": KongRules.pick_color(used_colors),
		"cards": [],
		"has_acted": false,
		"offline": false,
		"health": int(run_state.get("start_health", KongRules.START_HEALTH)),
		"eliminated_match": -1,
		"currency": int(run_state.get("start_currency", KongRules.START_CURRENCY)),
		"wins": 0,
		"protected_slot": -1,
		"ready": false,
		"account_id": str(account_id),  # P3a 持久账号（内部用，默认不下发快照）
	}
	turn_order.append(seat)
	# 首个进入房间的玩家即房主（房间创建者）
	if turn_order.size() == 1:
		host_seat = seat
	# 注册时把 token 定向发给该玩家，用于断线后重连认领座位
	var token: String = players[seat].token
	if peer_id == 1:
		_receive_registered(token)
	else:
		receive_registered.rpc_id(peer_id, token)

## 生成一次性玩家身份 token（注册时分配，重连时凭它认领原座位）。
func _new_token() -> String:
	return "%08x%08x" % [randi(), randi()]

## 由 token 反查 seat_id；找不到返回 -1。
func _seat_by_token(token: String) -> int:
	if token.is_empty():
		return -1
	for seat in players:
		if str(players[seat].get("token", "")) == token:
			return int(seat)
	return -1

## 由 peer_id 反查 seat_id；未注册/已离线（peer_id 已清 0）返回 -1。
func _peer_to_seat(peer_id: int) -> int:
	for seat in players:
		if int(players[seat].get("peer_id", 0)) == peer_id:
			return int(seat)
	return -1

## 玩家是否存活（health=灵魂币>0；本里程碑沿用现有 health 扣血机制，economy 里程碑再替换）。
func _is_alive(seat: int) -> bool:
	return players.has(seat) and int(players[seat].get("health", 0)) > 0

## 存活座位按 turn_order 顺序。
func _alive_order() -> Array[int]:
	var arr: Array[int] = []
	for seat in turn_order:
		if _is_alive(int(seat)):
			arr.append(int(seat))
	return arr

func _alive_count() -> int:
	return _alive_order().size()

## 局开始遗物效果：防守护盾随机保护持有者一格并消耗（一局后失效）。
func _apply_match_start_relics() -> void:
	for seat in _alive_order():
		players[seat].protected_slot = -1
	var shield_match := int(run_state.get("shield_match", -1))
	# 重开同一局（match_number 未变）：复用已记录的护盾——重开应保留玩家买的道具状态。
	if shield_match == match_number:
		var owner := int(run_state.get("shield_owner", -1))
		if players.has(owner) and _is_alive(owner):
			players[owner].protected_slot = int(run_state.get("shield_slot", -1))
		return
	# 进入更晚的局：上一局的护盾记录作废。
	if shield_match != -1:
		run_state["shield_match"] = -1
		run_state["shield_slot"] = -1
		run_state["shield_owner"] = -1
	# 首次为本局消耗新购护盾：随机选格、记录（供重开复用）、并从 relics 移除。
	for seat in _alive_order():
		if _is_relic_owner(seat, Relics.GUARD_SHIELD_ID):
			var count: int = players[seat].cards.size()
			var slot := randi() % maxi(1, count)
			players[seat].protected_slot = slot
			run_state["shield_match"] = match_number
			run_state["shield_slot"] = slot
			run_state["shield_owner"] = int(seat)
			# 护盾一局消耗：从该玩家遗物栏移除；定义目录保留（其他玩家可能也持有）。
			var inventory: Array = _relic_inventory(int(seat))
			inventory.erase(Relics.GUARD_SHIELD_ID)
			run_state["relic_inventories"][int(seat)] = inventory
			_add_log("%s 的防守护盾随机保护了第 %d 格。" % [players[seat].name, slot])
			return

## seat 的 slot 是否受防守护盾保护。
func _is_protected(seat: int, slot: int) -> bool:
	return players.has(seat) and int(players[seat].get("protected_slot", -1)) == slot

## 某玩家的遗物栏（固定最多 3 件；不同玩家可重复持有同一遗物）。
func _relic_inventory(seat: int) -> Array:
	var all_inventories: Dictionary = run_state.get("relic_inventories", {})
	if not all_inventories.has(seat):
		all_inventories[seat] = []
	return all_inventories[seat]

## 某玩家的道具卡栏（最多 3 张）。
func _item_inventory(seat: int) -> Array:
	var all_inventories: Dictionary = run_state.get("item_inventories", {})
	if not all_inventories.has(seat):
		all_inventories[seat] = []
	return all_inventories[seat]

## 是否持有某遗物（每人独立遗物栏）。
func _is_relic_owner(seat: int, relic_id: String) -> bool:
	return relic_id in _relic_inventory(seat)

## 该遗物本局一次性的触发机会是否还在（每名持有者各自一次）。
func _relic_available(seat: int, relic_id: String) -> bool:
	if not _is_relic_owner(seat, relic_id):
		return false
	return not (relic_used.get(seat, {}) as Dictionary).has(relic_id)

## 消耗该遗物本局的触发机会；成功返回 true。
func _use_relic_once(seat: int, relic_id: String) -> bool:
	if not _relic_available(seat, relic_id):
		return false
	var used: Dictionary = relic_used.get(seat, {})
	used[relic_id] = true
	relic_used[seat] = used
	return true

## 抽到无能力的奇数/偶数牌时，授予一次性的可选 7/8 或 9/10 能力。
func _granted_peek_for(seat: int, card_id: String) -> String:
	if not cards.has(card_id):
		return ""
	var rank := str(cards[card_id].rank)
	if rank == "JOKER" or KongRules.has_ability(rank):
		return ""
	if KongRules.is_odd_rank(rank) and _use_relic_once(seat, Relics.ODD_PEEK_ID):
		return "peek_own"
	if KongRules.is_even_rank(rank) and _use_relic_once(seat, Relics.EVEN_PEEK_ID):
		return "peek_other"
	return ""

## 结算/揭示统一分值：持有 Joker 遗物者的 JOKER 卡 +2（已变换后不再是 JOKER，不适用）。
func _relic_card_value(seat: int, card_id: String) -> int:
	var v: int = int(cards[card_id].value)
	if str(cards[card_id].rank) == "JOKER" and _is_relic_owner(seat, Relics.JOKER_TRANSFORM_ID) and _is_alive(seat):
		v += 2
	return v

## Joker 遗物对每个持有者的结算加分映射（供 ScoreSystem.calculate_ranking）。
func _joker_bonus_map() -> Dictionary:
	var joker_bonus: Dictionary = {}
	for seat in _alive_order():
		if _is_relic_owner(int(seat), Relics.JOKER_TRANSFORM_ID):
			joker_bonus[int(seat)] = true
	return joker_bonus

## 结算类饰品：{seat: {relic_id: true}}（供 ScoreSystem 统一计算）。
func _relic_score_mods() -> Dictionary:
	var out: Dictionary = {}
	for seat in _alive_order():
		var mods: Dictionary = {}
		for id in [Relics.TAX_HAND_ID, Relics.FOUR_SUITS_ID, Relics.ODD_HAND_ID,
				Relics.DUPLICATE_ID, Relics.TRIPLE_ID]:
			if _is_relic_owner(int(seat), str(id)):
				mods[str(id)] = true
		if not mods.is_empty():
			out[int(seat)] = mods
	return out

## 已出局（观战）玩家操作拦截：返回 true 表示已拒绝。
func _guard_spectator(sender: int, action_id: String) -> bool:
	if not _is_alive(sender):
		_reject(sender, RejectCode.SPECTATOR, action_id)
		return true
	return false

@rpc("any_peer", "reliable")
func request_register_player(display_name: String, protocol_version: int = KongGameState.PROTOCOL_VERSION, account_id := "") -> void:
	if not multiplayer.is_server() or phase != Phase.LOBBY:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or _peer_to_seat(sender) >= 0:
		return
	if protocol_version != PROTOCOL_VERSION:
		_reject(sender, RejectCode.PROTOCOL_VERSION_MISMATCH)
		return
	if players.size() >= KongRules.MAX_PLAYERS:
		_reject(sender, RejectCode.ROOM_FULL)
		return
	_add_player(sender, display_name, account_id)
	_add_log("%s 加入了房间。" % players[_peer_to_seat(sender)].name)
	_broadcast_lobby()

## 断线玩家重连：凭 token 认领原座位，恢复对局状态。
## 服务器把该玩家的手牌面 + 当前待处理牌定向发回，并广播最新快照。
func request_reconnect(token: String, display_name: String, protocol_version: int = KongGameState.PROTOCOL_VERSION) -> void:
	if multiplayer.is_server():
		_server_reconnect(_peer_to_seat(1), token, display_name)
	else:
		server_reconnect.rpc_id(1, token, display_name, protocol_version)

@rpc("any_peer", "reliable")
func server_reconnect(token: String, display_name: String, protocol_version: int) -> void:
	if multiplayer.is_server():
		_server_reconnect(_peer_to_seat(multiplayer.get_remote_sender_id()), token, display_name, protocol_version)

func _server_reconnect(sender_seat: int, token: String, display_name: String, protocol_version: int = KongGameState.PROTOCOL_VERSION) -> void:
	var peer := multiplayer.get_remote_sender_id() if multiplayer.get_remote_sender_id() > 0 else 1
	if protocol_version != PROTOCOL_VERSION:
		_reject(sender_seat, RejectCode.PROTOCOL_VERSION_MISMATCH)
		return
	var seat := _seat_by_token(token)
	if seat < 0:
		_reject(sender_seat, RejectCode.INVALID_TOKEN)
		return
	if not players.has(seat) or not bool(players[seat].get("offline", false)):
		_reject(sender_seat, RejectCode.INVALID_TOKEN)
		return
	# 认领座位：绑定新连接，恢复在线
	players[seat].peer_id = peer
	players[seat].offline = false
	var safe_name := display_name.strip_edges().left(16)
	if not safe_name.is_empty():
		players[seat].name = safe_name
	_add_log("%s 重新连接了对局。" % players[seat].name)
	# 定向补发本人手牌面 + 当前待处理牌，再发一帧全量快照
	_send_resume_hand(seat)
	_broadcast_state()

## 重连恢复：把 seat 玩家自己的手牌面 + 待处理抽牌私下发回（只发给本人）。
func _send_resume_hand(seat: int) -> void:
	var hand: Array = []
	for card_id in players[seat].cards:
		if str(card_id).is_empty():
			hand.append({})
		else:
			hand.append(HiddenInfo.public_card(self, str(card_id)))
	var pending: Dictionary = {}
	if (phase == Phase.TURN_DECISION or phase == Phase.Q_DECISION) and not pending_draw.is_empty():
		pending = HiddenInfo.public_card(self, str(pending_draw.card_id))
	var peer := int(players[seat].peer_id)
	if peer == 1:
		_receive_resume_hand(hand, pending)
	else:
		receive_resume_hand.rpc_id(peer, hand, pending)

func request_start_match(match_limit := 0) -> void:
	if multiplayer.is_server():
		# 本地房主仅玩家-host 模式存在；dedicated 下无人占座，开局一律走 RPC 由 seat host_seat 触发。
		if Network.host_is_player:
			_server_start_match(_peer_to_seat(1), match_limit)
	else:
		server_start_match.rpc_id(1, match_limit)

@rpc("any_peer", "reliable")
func server_start_match(match_limit: int) -> void:
	if multiplayer.is_server():
		_server_start_match(_peer_to_seat(multiplayer.get_remote_sender_id()), match_limit)

func _server_start_match(sender: int, match_limit := 0) -> void:
	if phase != Phase.LOBBY:
		_reject(sender, RejectCode.ROOM_NOT_OPEN)
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST)
		return
	if players.size() < KongRules.MIN_PLAYERS:
		_reject(sender, RejectCode.NOT_ENOUGH_PLAYERS)
		return
	var limit: int = match_limit if match_limit >= KongRules.MIN_MATCH_LIMIT else KongRules.DEFAULT_MATCH_LIMIT
	run_state["match_limit"] = clampi(limit, KongRules.MIN_MATCH_LIMIT, KongRules.MAX_MATCH_LIMIT)
	if match_number <= 1:
		# 新一届系列赛开局：按「对局详情」设置重置经济/生命（房主开局前可改）；
		# 不复活已淘汰者（health<=0 保持观战）。
		for seat in players:
			if int(players[seat].get("health", 0)) > 0:
				players[seat].health = int(run_state.get("start_health", KongRules.START_HEALTH))
				players[seat].currency = int(run_state.get("start_currency", KongRules.START_CURRENCY))
	_deal_new_match()

func _deal_new_match() -> void:
	match_id = _new_match_id()
	_create_deck()
	# 清理上一局可能残留的按局状态（弃牌堆/待处理/贴牌/最终轮），
	# 否则快照引用的旧卡牌 id 在新 cards 字典中不存在 → public_card 报错。
	discard_pile.clear()
	discard_history.clear()
	turn_index = 0
	effect_pass.clear()
	relic_used.clear()
	item_used_turn.clear()
	pending_draw.clear()
	q_context.clear()
	final_queue.clear()
	kong_caller = -1
	kong_called_first_turn = false
	player_reduction.clear()
	slap_rank = ""
	slap_open = false
	slap_exchange.clear()
	slap_collect.clear()
	slap_duel.clear()
	slap_collect_timer.stop()
	slap_duel_timer.stop()
	series_timer.stop()
	effect_reveal_timer.stop()
	effect_reveal_deadline_ms = 0
	event_log.clear()
	for seat in turn_order:
		players[seat].cards.clear()
		players[seat].has_acted = false
		players[seat].ready = false
	for seat in _alive_order():
		for _slot in KongRules.HAND_SIZE:
			players[seat].cards.append(_draw_from_deck())
	_apply_match_start_relics()
	# 每局抽一次随机增强并保持到本局结束（下一局在结算/商店后重新抽取）。
	_roll_turn_effect()
	_apply_test_mode_setup()
	_apply_match_start_effect()
	phase = Phase.INITIAL_PEEK
	initial_confirmed.clear()
	# 上一局冠军在"下一局"才戴皇冠；开局时把上一局结算结果搬过来，再清空结算。
	run_state["prev_winners"] = (last_result.get("winners", []) as Array).duplicate()
	last_result.clear()
	_add_log("对局开始：请记住自己下方的两张牌。")
	_broadcast_state()

## 再来一局：GAME_OVER 后房主一键开新局（无需回大厅）。match_number 递增。
func request_next_match(action_id := "") -> void:
	if multiplayer.is_server():
		if Network.host_is_player:
			_server_next_match(_peer_to_seat(1), action_id)
	else:
		server_next_match.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_next_match(action_id: String) -> void:
	if multiplayer.is_server():
		_server_next_match(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_next_match(sender: int, action_id := "") -> void:
	if phase != Phase.GAME_OVER:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _series_finished():
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if players.size() < KongRules.MIN_PLAYERS:
		_reject(sender, RejectCode.NOT_ENOUGH_PLAYERS, action_id)
		return
	_deal_next_match()

## 重开本局（仅房主；保留系列赛/经济/生命/局号，重新发牌）。
func request_restart_match(action_id := "") -> void:
	if multiplayer.is_server():
		_server_restart_match(_peer_to_seat(1), action_id)
	else:
		server_restart_match.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_restart_match(action_id: String) -> void:
	if multiplayer.is_server():
		_server_restart_match(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_restart_match(sender: int, action_id := "") -> void:
	if phase == Phase.LOBBY:
		_reject(sender, RejectCode.ROOM_NOT_OPEN, action_id)
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if players.size() < KongRules.MIN_PLAYERS:
		_reject(sender, RejectCode.NOT_ENOUGH_PLAYERS, action_id)
		return
	_deal_new_match()

## 进入下一局（商店裁决 / 再来一局共用）。match_number 递增并开新局。
func _deal_next_match() -> void:
	match_number += 1
	_deal_new_match()

func _create_deck() -> void:
	deck.clear()
	cards.clear()
	var suits := ["♠", "♥", "♣", "♦"]
	var ranks := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
	var serial := 0
	for suit in suits:
		for rank in ranks:
			_add_card("c_%08x_%03d" % [randi(), serial], rank, suit)
			serial += 1
	_add_card("c_%08x_%03d" % [randi(), serial], "JOKER", "black")
	serial += 1
	_add_card("c_%08x_%03d" % [randi(), serial], "JOKER", "red")
	deck.shuffle()

func _add_card(card_id: String, rank: String, suit: String) -> void:
	cards[card_id] = {"id": card_id, "rank": rank, "suit": suit, "value": KongRules.card_value(rank)}
	deck.append(card_id)

func _draw_from_deck() -> String:
	if deck.is_empty():
		if discard_pile.size() <= 1:
			return ""
		var top: String = discard_pile.pop_back()
		deck = discard_pile.duplicate()
		discard_pile = [top]
		deck.shuffle()
		_add_log("抽牌堆重洗。")
	return deck.pop_back()

func request_initial_ready() -> void:
	if multiplayer.is_server():
		_server_initial_ready(_peer_to_seat(1))
	else:
		server_initial_ready.rpc_id(1)

@rpc("any_peer", "reliable")
func server_initial_ready() -> void:
	if multiplayer.is_server():
		_server_initial_ready(_peer_to_seat(multiplayer.get_remote_sender_id()))

func _server_initial_ready(sender: int) -> void:
	if phase != Phase.INITIAL_PEEK:
		_reject(sender, RejectCode.INVALID_PHASE)
		return
	if _guard_suspended(sender, ""):
		return
	if _guard_spectator(sender, ""):
		return
	if not players.has(sender):
		return
	if initial_confirmed.has(sender):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION)
		return
	initial_confirmed[sender] = true
	if initial_confirmed.size() < _alive_count():
		_broadcast_state()
		return
	# 记忆确认后：先进入「本局效果展示」阶段（5s），再开始第一个玩家的回合。
	current_player_id = _alive_order()[0]
	if turn_effect_id != "none":
		_begin_effect_reveal_phase()
	else:
		_start_turn(current_player_id)
		_add_log("轮到 %s 行动。" % players[current_player_id].name)
	_broadcast_state()

func request_take(source: String, action_id := "") -> void:
	if multiplayer.is_server():
		_server_take(_peer_to_seat(1), source, action_id)
	else:
		server_take.rpc_id(1, source, action_id)

@rpc("any_peer", "reliable")
func server_take(source: String, action_id: String) -> void:
	if multiplayer.is_server():
		_server_take(_peer_to_seat(multiplayer.get_remote_sender_id()), source, action_id)

func _server_take(sender: int, source: String, action_id := "") -> void:
	if _guard_final_settle(sender, action_id):
		return
	if phase != Phase.TURN_DRAW:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var card_id := ""
	if source == "draw":
		card_id = _draw_from_deck()
	elif source == "discard" and not discard_pile.is_empty():
		if players[sender].cards.is_empty():
			_reject(sender, RejectCode.INVALID_SOURCE, action_id)
			return
		card_id = discard_pile.pop_back()
	else:
		_reject(sender, RejectCode.INVALID_SOURCE, action_id)
		return
	if card_id.is_empty():
		_reject(sender, RejectCode.DRAW_UNAVAILABLE, action_id)
		return
	pending_draw = {"card_id": card_id, "source": source}
	if source == "draw":
		var granted := _granted_peek_for(sender, card_id)
		if not granted.is_empty():
			pending_draw["granted_ability"] = granted
	slap_open = false
	phase = Phase.TURN_DECISION
	_add_log("%s 取了一张牌。" % players[sender].name)
	_broadcast_state()

func request_joker_transform(rank: String, suit: String, action_id := "") -> void:
	if multiplayer.is_server():
		_server_joker_transform(_peer_to_seat(1), rank, suit, action_id)
	else:
		server_joker_transform.rpc_id(1, rank, suit, action_id)

@rpc("any_peer", "reliable")
func server_joker_transform(rank: String, suit: String, action_id: String) -> void:
	if multiplayer.is_server():
		_server_joker_transform(_peer_to_seat(multiplayer.get_remote_sender_id()), rank, suit, action_id)

## Joker 变换：持有 Joker 遗物者在抽牌阶段抽到 Joker（抽牌堆或弃牌堆顶），可选变换为任意牌。
func _server_joker_transform(sender: int, rank: String, suit: String, action_id := "") -> void:
	if phase != Phase.TURN_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if pending_draw.is_empty() or not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if not _is_relic_owner(sender, Relics.JOKER_TRANSFORM_ID):
		_reject(sender, RejectCode.ABILITY_FORBIDDEN, action_id)
		return
	var cid: String = str(pending_draw.card_id)
	if str(cards[cid].rank) != "JOKER":
		_reject(sender, RejectCode.ABILITY_FORBIDDEN, action_id)
		return
	var ranks := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
	var suits := ["♠", "♥", "♣", "♦"]
	if not rank in ranks or not suit in suits:
		_reject(sender, RejectCode.INVALID_SOURCE, action_id)
		return
	cards[cid].rank = rank
	cards[cid].suit = suit
	cards[cid].value = KongRules.card_value(rank)
	_add_log("%s 把 Joker 变换为 %s%s。" % [players[sender].name, rank, suit])
	_broadcast_state()

## 6 增强：抽到红 Joker 时选择「使用能力」触发顺时针传递（红 Joker 被弃置）。
func request_effect_power(action_id := "") -> void:
	if multiplayer.is_server():
		_server_effect_power(_peer_to_seat(1), action_id)
	else:
		server_effect_power.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_effect_power(action_id: String) -> void:
	if multiplayer.is_server():
		_server_effect_power(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_effect_power(sender: int, action_id := "") -> void:
	if phase != Phase.TURN_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if not turn_effect_rules_enabled or turn_effect_id != "six_swap" or pending_draw.get("source") != "draw" or pending_draw.is_empty():
		_reject(sender, RejectCode.ABILITY_FORBIDDEN, action_id)
		return
	var cid: String = str(pending_draw.card_id)
	if not cards.has(cid) or str(cards[cid].rank) != "JOKER" or str(cards[cid].suit) != "red":
		_reject(sender, RejectCode.ABILITY_FORBIDDEN, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	pending_draw.clear()
	_discard(cid)
	_broadcast_exchange({"kind": "discard", "actor": sender, "big_data": _card_public(cid)})
	_add_log("%s 使用红 Joker 的能力触发了 6 效果。" % players[sender].name)
	_broadcast_effect_trigger(sender, cid)
	if _begin_effect_pass(sender, true, Callable(self, "_resume_after_effect_play")):
		_broadcast_state()
	else:
		_open_slap("")
		_advance_turn()

## 6 增强：等待选牌的玩家选择一张自己的牌传给下家。
func request_effect_pass(slot: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_effect_pass(_peer_to_seat(1), slot, action_id)
	else:
		server_effect_pass.rpc_id(1, slot, action_id)

@rpc("any_peer", "reliable")
func server_effect_pass(slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_effect_pass(_peer_to_seat(multiplayer.get_remote_sender_id()), slot, action_id)

func _server_effect_pass(sender: int, slot: int, action_id := "") -> void:
	if phase != Phase.EFFECT_PASS:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	var queue: Array = effect_pass.get("queue", [])
	var index := int(effect_pass.get("index", 0))
	var await_seat := int(queue[index]) if index < queue.size() else -1
	if sender != await_seat:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if not _valid_slot(sender, slot) or str(players[sender].cards[slot]).is_empty():
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	effect_pass["picks"][sender] = slot
	effect_pass["index"] = index + 1
	_add_log("%s 选择了一张牌传递给下家。" % players[sender].name)
	_effect_pass_advance()
	_broadcast_state()

func request_replace(slot: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_replace(_peer_to_seat(1), slot, action_id)
	else:
		server_replace.rpc_id(1, slot, action_id)

@rpc("any_peer", "reliable")
func server_replace(slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_replace(_peer_to_seat(multiplayer.get_remote_sender_id()), slot, action_id)

func _server_replace(sender: int, slot: int, action_id := "") -> void:
	if phase != Phase.TURN_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if not _valid_slot(sender, slot):
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var incoming: String = pending_draw.card_id
	var outgoing: String = players[sender].cards[slot]
	_award_replace_reduction(sender, outgoing, incoming)
	players[sender].cards[slot] = incoming
	pending_draw.clear()
	_discard(outgoing)
	_add_log("%s 替换了一张手牌。" % players[sender].name)
	_broadcast_exchange({"kind": "replace", "actor": sender, "slot": slot,
		"old_data": _card_public(outgoing), "big_data": _card_public(incoming)})
	if _should_trigger_six_swap(outgoing):
		_broadcast_effect_trigger(sender, outgoing)
		if _begin_effect_pass(sender, true, Callable(self, "_resume_after_effect_play")):
			_broadcast_state()
			return
	_open_slap("")
	_advance_turn()

func request_discard_draw(action_id := "") -> void:
	if multiplayer.is_server():
		_server_discard_draw(_peer_to_seat(1), action_id)
	else:
		server_discard_draw.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_discard_draw(action_id: String) -> void:
	if multiplayer.is_server():
		_server_discard_draw(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_discard_draw(sender: int, action_id := "") -> void:
	if phase != Phase.TURN_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if pending_draw.is_empty():
		_reject(sender, RejectCode.INVALID_SOURCE, action_id)
		return
	var source := str(pending_draw.get("source", "draw"))
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	_broadcast_exchange({"kind": "discard", "actor": sender, "big_data": _card_public(pending_draw.card_id)})
	_discard_pending_and_open_slap("advance")
	_add_log("%s 弃掉了%s。" % [players[sender].name, "取到的牌" if source == "discard" else "抽到的牌"])

func request_use_ability(data: Dictionary, action_id := "") -> void:
	if multiplayer.is_server():
		_server_use_ability(_peer_to_seat(1), data, action_id)
	else:
		server_use_ability.rpc_id(1, data, action_id)

@rpc("any_peer", "reliable")
func server_use_ability(data: Dictionary, action_id: String) -> void:
	if multiplayer.is_server():
		_server_use_ability(_peer_to_seat(multiplayer.get_remote_sender_id()), data, action_id)

func _server_use_ability(sender: int, data: Dictionary, action_id := "") -> void:
	if phase != Phase.TURN_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if pending_draw.get("source") != "draw":
		_reject(sender, RejectCode.ABILITY_FORBIDDEN, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var rank: String = cards[pending_draw.card_id].rank
	var granted := str(pending_draw.get("granted_ability", ""))
	if granted.is_empty() and not KongRules.has_ability(rank):
		_reject(sender, RejectCode.ABILITY_FORBIDDEN, action_id)
		return
	if not granted.is_empty():
		effects.resolve_granted_peek(sender, granted, data, action_id)
	else:
		effects.resolve_ability(sender, rank, data, action_id)

func request_q_decision(exchange: bool, own_slot := -1, action_id := "") -> void:
	if multiplayer.is_server():
		_server_q_decision(_peer_to_seat(1), exchange, own_slot, action_id)
	else:
		server_q_decision.rpc_id(1, exchange, own_slot, action_id)

@rpc("any_peer", "reliable")
func server_q_decision(exchange: bool, own_slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_q_decision(_peer_to_seat(multiplayer.get_remote_sender_id()), exchange, own_slot, action_id)

func _server_q_decision(sender: int, exchange: bool, own_slot: int, action_id := "") -> void:
	if phase != Phase.Q_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != int(q_context.get("actor", 0)):
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if not bool(q_context.get("own_viewed", false)):
		# Q 流程两步：必须先 q_view_own 查看自己的一张牌，才能做交换/不交换决策
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if exchange:
		var target := int(q_context.target)
		var target_slot := int(q_context.target_slot)
		var own_viewed_slot := int(q_context.get("own_slot", -1))
		if not _valid_slot(sender, own_viewed_slot) or not _valid_slot(target, target_slot):
			_reject(sender, RejectCode.INVALID_SLOT, action_id)
			return
		if _is_protected(target, target_slot):
			_reject(sender, RejectCode.PROTECTED, action_id)
			return
		swap.swap(sender, own_viewed_slot, target, target_slot, "%s 用 Q 交换了一张牌。" % players[sender].name)
		var a_data: Dictionary = _card_public(players[target].cards[target_slot])
		var b_data: Dictionary = _card_public(players[sender].cards[own_viewed_slot])
		_broadcast_exchange({"kind": "swap", "a": sender, "a_slot": own_viewed_slot, "b": target, "b_slot": target_slot, "a_data": a_data, "b_data": b_data})
	else:
		_add_log("%s 用 Q 放弃了交换。" % players[sender].name)
	q_context.clear()
	_discard_pending_and_open_slap("advance")

func request_q_view_own(own_slot: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_q_view_own(_peer_to_seat(1), own_slot, action_id)
	else:
		server_q_view_own.rpc_id(1, own_slot, action_id)

@rpc("any_peer", "reliable")
func server_q_view_own(own_slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_q_view_own(_peer_to_seat(multiplayer.get_remote_sender_id()), own_slot, action_id)

func _server_q_view_own(sender: int, own_slot: int, action_id := "") -> void:
	if phase != Phase.Q_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != int(q_context.get("actor", 0)):
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if bool(q_context.get("own_viewed", false)):
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if not _valid_slot(sender, own_slot):
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	q_context["own_slot"] = own_slot
	q_context["own_viewed"] = true
	_send_reveal(sender, "Q：查看自己的牌", [_card_public(players[sender].cards[own_slot])], {"player_id": sender, "slot": own_slot})
	_broadcast_peek_highlight(sender, {"player_id": sender, "slot": own_slot, "hold": true})
	_add_log("%s 查看了自己的一张牌。" % players[sender].name)
	_broadcast_state()

func request_slap(target_player: int, slot: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_slap(_peer_to_seat(1), target_player, slot, action_id)
	else:
		server_slap.rpc_id(1, target_player, slot, action_id)

@rpc("any_peer", "reliable")
func server_slap(target_player: int, slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_slap(_peer_to_seat(multiplayer.get_remote_sender_id()), target_player, slot, action_id)

func _server_slap(sender: int, target_player: int, slot: int, action_id := "") -> void:
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	slap.attempt(sender, target_player, slot, action_id)

func request_slap_exchange(own_slot: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_slap_exchange(_peer_to_seat(1), own_slot, action_id)
	else:
		server_slap_exchange.rpc_id(1, own_slot, action_id)

@rpc("any_peer", "reliable")
func server_slap_exchange(own_slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_slap_exchange(_peer_to_seat(multiplayer.get_remote_sender_id()), own_slot, action_id)

func _server_slap_exchange(sender: int, own_slot: int, action_id := "") -> void:
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	slap.exchange(sender, own_slot, action_id)

func request_slap_duel_stop(action_id := "") -> void:
	if multiplayer.is_server():
		_server_slap_duel_stop(_peer_to_seat(1), action_id)
	else:
		server_slap_duel_stop.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_slap_duel_stop(action_id: String) -> void:
	if multiplayer.is_server():
		_server_slap_duel_stop(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_slap_duel_stop(sender: int, action_id := "") -> void:
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	slap.duel_stop(sender, action_id)

func request_kongbaya(action_id := "") -> void:
	if multiplayer.is_server():
		_server_kongbaya(_peer_to_seat(1), action_id)
	else:
		server_kongbaya.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_kongbaya(action_id: String) -> void:
	if multiplayer.is_server():
		_server_kongbaya(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_kongbaya(sender: int, action_id := "") -> void:
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	kongbaya.declare(sender, action_id)

## 房主踢出"在线"玩家（仅 LOBBY；仅房主）：移除座位并断开其连接。
func request_kick(target_seat: int) -> void:
	if multiplayer.is_server():
		_server_kick(_peer_to_seat(1), target_seat)
	else:
		server_kick.rpc_id(1, target_seat)

@rpc("any_peer", "reliable")
func server_kick(target_seat: int) -> void:
	if multiplayer.is_server():
		_server_kick(_peer_to_seat(multiplayer.get_remote_sender_id()), target_seat)

func _server_kick(sender: int, target_seat: int) -> void:
	if phase != Phase.LOBBY:
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST)
		return
	if target_seat == host_seat or not players.has(target_seat):
		return
	var peer := int(players[target_seat].peer_id)
	if peer > 1:
		_send_toast(target_seat, "你已被房主移出房间。")
	_remove_lobby_seat(target_seat)
	if peer > 1 and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.disconnect_peer(peer)

## 房主踢出离线玩家并继续对局（仅房主=host_seat）。被踢者若为当前玩家则轮转到下一玩家。
func request_kick_offline(target_seat: int) -> void:
	if multiplayer.is_server():
		if _peer_to_seat(1) == host_seat:
			_kick_offline_seat(target_seat)
	else:
		server_kick_offline.rpc_id(1, target_seat)

@rpc("any_peer", "reliable")
func server_kick_offline(target_seat: int) -> void:
	if multiplayer.is_server():
		if _peer_to_seat(multiplayer.get_remote_sender_id()) == host_seat:
			_kick_offline_seat(target_seat)

func _kick_offline_seat(target_seat: int) -> void:
	if not players.has(target_seat) or not bool(players[target_seat].get("offline", false)):
		return
	var name: String = players[target_seat].name
	players.erase(target_seat)
	turn_order.erase(target_seat)
	initial_confirmed.erase(target_seat)
	final_queue.erase(target_seat)
	if phase == Phase.EFFECT_PASS:
		_effect_pass_remove_seat(target_seat)
	if kong_caller == target_seat:
		kong_caller = -1
	_add_log("%s 已被房主移出对局。" % name)
	# 剩余人数不足以继续对局 → 直接中止回大厅（不可把仅剩 1 人的对局留在空转）
	if players.size() < KongRules.MIN_PLAYERS:
		_server_abort_match()
		return
	if current_player_id == target_seat:
		# 当前行动者被踢：把当前指针退到上一行动者，再 advance 到下一个在线者
		if turn_order.is_empty():
			_finish_game("所有玩家已离开对局。")
			return
		var idx := turn_order.find(current_player_id)
		var prev_idx := (idx - 1) % turn_order.size() if idx >= 0 else 0
		current_player_id = turn_order[prev_idx]
		_advance_turn()
	else:
		_broadcast_state()

## 开发者工具：房主直接判某玩家出局（T 键开发者模式面板）。服务器以"房主身份"为闸。
## 出局走统一淘汰逻辑：_alive_order 跳过、观战守卫拦截其操作、排名排除。
func request_dev_eliminate(target_seat: int) -> void:
	if multiplayer.is_server():
		_server_dev_eliminate(_peer_to_seat(1), target_seat)
	else:
		server_dev_eliminate.rpc_id(1, target_seat)

@rpc("any_peer", "reliable")
func server_dev_eliminate(target_seat: int) -> void:
	if multiplayer.is_server():
		_server_dev_eliminate(_peer_to_seat(multiplayer.get_remote_sender_id()), target_seat)

func _server_dev_eliminate(sender: int, target_seat: int) -> void:
	if phase == Phase.LOBBY:
		_reject(sender, RejectCode.INVALID_PHASE)
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST)
		return
	if not players.has(target_seat) or not _is_alive(target_seat):
		return
	players[target_seat].health = 0
	_add_log("（开发者）%s 已被房主直接判负出局。" % players[target_seat].name)
	if int(target_seat) == current_player_id:
		# 出局的是当前行动者：清残留待处理，回退到上一座位再推进（仿 _kick_offline_seat，
		# 保证 _advance_turn 从存活序中取到有效下家，而非因当前者不在存活序误判 FINISH）。
		pending_draw.clear()
		q_context.clear()
		if turn_order.is_empty():
			_finish_game("所有玩家已出局。")
			return
		var idx := turn_order.find(current_player_id)
		var prev_idx := (idx - 1) % turn_order.size() if idx >= 0 else 0
		current_player_id = turn_order[prev_idx]
		_advance_turn()
	else:
		_broadcast_state()

## 房主中止当前对局并回到初始大厅（仅房主=seat0）。
## 中止后关闭服务器连接：玩家已退出、无法重连（阶段二前），房间不再保留，
## 否则房间会挂起（无法重连也无法销毁）。回到初始界面可重新建房/加入。
## 房主中止对局。玩家-host：本地房主进程发起；dedicated：房主客户端经 RPC 触发（服务器校验 host_seat）。
func request_abort_match() -> void:
	if multiplayer.is_server():
		if Network.host_is_player:
			_server_abort_match()
	else:
		server_abort_match.rpc_id(1)

@rpc("any_peer", "reliable")
func server_abort_match() -> void:
	if not multiplayer.is_server():
		return
	var sender := _peer_to_seat(multiplayer.get_remote_sender_id())
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST)
		return
	_server_abort_match()

func _server_abort_match() -> void:
	_end_room(RejectCode.MATCH_ABORTED_PLAYER_LEFT, "房主中止了对局。")

## 房主解散房间。玩家-host：本地房主进程发起并关闭服务器连接；dedicated：房主客户端经 RPC 触发（校验 host_seat），
## 服务器只终止本房间、保留进程继续接受新连接。
func request_close_room() -> void:
	if multiplayer.is_server():
		if Network.host_is_player:
			_server_close_room()
	else:
		server_close_room.rpc_id(1)

@rpc("any_peer", "reliable")
func server_close_room() -> void:
	if not multiplayer.is_server():
		return
	var sender := _peer_to_seat(multiplayer.get_remote_sender_id())
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST)
		return
	_server_close_room()

func _server_close_room() -> void:
	_end_room(RejectCode.HOST_DISCONNECTED, "房间已被房主解散。")

func request_back_to_lobby(action_id := "") -> void:
	if multiplayer.is_server():
		if Network.host_is_player:
			_server_back_to_lobby(_peer_to_seat(1), action_id)
	else:
		server_back_to_lobby.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_back_to_lobby(action_id: String) -> void:
	if multiplayer.is_server():
		_server_back_to_lobby(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

## 系列赛把末结算后：保留座位/连接全体回到等待房间（新一届系列赛），无需断线重连。
func _server_back_to_lobby(sender: int, action_id := "") -> void:
	if phase != Phase.GAME_OVER:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if not _series_finished():
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	_rebuild_to_lobby()
	_add_log("系列赛结束，全员回到等待房间。")
	_broadcast_room_reset()
	_broadcast_lobby()

## 把末重建：保留玩家身份（姓名/颜色/token/peer/账号）与房主座位，清空对局与系列赛数据；
## 玩法设置（match_limit/effect_mode/fixed_effect/shop_enabled）沿用上一届。
func _rebuild_to_lobby() -> void:
	var roster: Array = []
	for seat in turn_order:
		var p: Dictionary = players[seat]
		roster.append({
			"seat": int(seat),
			"peer_id": int(p.get("peer_id", -1)),
			"token": str(p.get("token", "")),
			"name": str(p.get("name", "")),
			"color": str(p.get("color", "")),
			"account_id": str(p.get("account_id", "")),
		})
	var keep_limit := int(run_state.get("match_limit", KongRules.DEFAULT_MATCH_LIMIT))
	var keep_mode := str(run_state.get("effect_mode", "normal"))
	var keep_fx := str(run_state.get("fixed_effect", ""))
	var keep_shop := bool(run_state.get("shop_enabled", true))
	var keep_health := int(run_state.get("start_health", KongRules.START_HEALTH))
	var keep_currency := int(run_state.get("start_currency", KongRules.START_CURRENCY))
	var keep_shop_price := int(run_state.get("shop_price", Relics.RELIC_PRICE))
	var keep_host := host_seat
	_reset_match()
	host_seat = keep_host
	run_state["match_limit"] = keep_limit
	run_state["effect_mode"] = keep_mode
	run_state["fixed_effect"] = keep_fx
	run_state["shop_enabled"] = keep_shop
	run_state["start_health"] = keep_health
	run_state["start_currency"] = keep_currency
	run_state["shop_price"] = keep_shop_price
	var used_colors: Array = []
	for entry in roster:
		var seat := int(entry["seat"])
		used_colors.append(str(entry["color"]))
	for entry in roster:
		var seat := int(entry["seat"])
		var color := str(entry["color"])
		if color.is_empty():
			color = KongRules.pick_color(used_colors)
			if not used_colors.has(color):
				used_colors.append(color)
		players[seat] = {
			"seat": seat,
			"peer_id": int(entry["peer_id"]),
			"token": str(entry["token"]),
			"name": str(entry["name"]),
			"color": color,
			"cards": [],
			"has_acted": false,
			"offline": false,
			"health": keep_health,
			"eliminated_match": -1,
			"currency": keep_currency,
			"wins": 0,
			"protected_slot": -1,
			"ready": false,
			"account_id": str(entry["account_id"]),
		}
		turn_order.append(seat)
		_next_seat = seat + 1

## 服务器广播“回到等待房间”：客户端重置快照水位线（state_revision 从 1 重新计数）。
func _broadcast_room_reset() -> void:
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue
		if peer == 1:
			_receive_room_reset()
		else:
			receive_room_reset.rpc_id(peer, 0)

func _receive_room_reset(_tag := 0) -> void:
	# 对局中止后 state_revision 从 0 重新计数，客户端必须重置去重水位线，
	# 否则新一届系列赛所有快照会被误判为旧包丢弃。
	last_seen_revision = -1
	room_reset.emit()

@rpc("authority", "call_remote", "reliable")
func receive_room_reset(tag: int) -> void:
	_receive_room_reset(tag)

## 结束本房间：广播中止 → 断开在座客户端 → 重置房间。
## 玩家-host：同时关闭服务器连接（房主进程回初始大厅）。
## dedicated：保留服务器进程（可继续接受新连接）；房间资源被重置（无 zombie）。
func _end_room(code: int, message: String) -> void:
	_broadcast_abort(code, message)
	var client_peers: Array[int] = []
	for seat in players.keys():
		var pid := int(players[seat].peer_id)
		if pid > 1:
			client_peers.append(pid)
	_reset_match()
	if Network.host_is_player:
		Network.disconnect_game(false)
	else:
		var mp := multiplayer.multiplayer_peer
		if mp is ENetMultiplayerPeer:
			for pid in client_peers:
				mp.disconnect_peer(pid)
	room_ended.emit()

func _discard_pending_and_open_slap(_resume: String) -> void:
	var card_id: String = pending_draw.card_id
	pending_draw.clear()
	_discard(card_id)
	if _should_trigger_six_swap(card_id):
		_broadcast_effect_trigger(current_player_id, card_id)
		if _begin_effect_pass(current_player_id, true, Callable(self, "_resume_after_effect_play")):
			_broadcast_state()
			return
	_open_slap("")
	_advance_turn()

func _discard(card_id: String) -> void:
	discard_pile.append(card_id)
	discard_history.append(card_id)
	slap_rank = cards[card_id].rank

## 把一张牌放入弃牌堆，并记录到弃牌历史（供 stats 查看曾出现过的牌）。
func _push_discard(card_id: String) -> void:
	discard_pile.append(card_id)
	discard_history.append(card_id)

func _open_slap(_resume: String) -> void:
	slap_open = true
	slap.open_slap()

func _finish_slap() -> void:
	slap.finish_slap()

func _advance_turn(final_mode := false) -> void:
	if players.has(current_player_id):
		players[current_player_id].has_acted = true
	var decision: Dictionary
	if kong_caller != -1 or final_mode:
		decision = {"type": TurnSystem.Decision.FINAL if not final_queue.is_empty() else TurnSystem.Decision.FINISH,
			"next_player": int(final_queue[0]) if not final_queue.is_empty() else 0}
	else:
		decision = TurnSystem.decide(_alive_order(), current_player_id, kong_caller, [])
	match decision.type:
		TurnSystem.Decision.FINISH:
			# 最终轮末位行动后若贴牌窗口仍开启：不立即结算，进入 10s 结算贴牌窗口
			# （仅可贴牌），到时或贴牌判定结束后再结算。见 _begin_settle_window()。
			if slap_open:
				_begin_settle_window(Callable(self, "_finish_game"),
					"最终轮：贴牌窗口 %.0f 秒后结算。" % KongRules.SLAP_SETTLE_SECONDS)
			else:
				_finish_game()
			return
		TurnSystem.Decision.FINAL:
			current_player_id = decision.next_player
			final_queue.pop_front()
			phase = Phase.TURN_DRAW
			# 最终轮不重新抽取随机增强（避免点铃铛/最终行动时立刻弹出新效果）。
			_add_log("%s 的最终行动。" % players[current_player_id].name)
			_broadcast_state()
			return
		TurnSystem.Decision.NEXT:
			current_player_id = decision.next_player
			_start_turn(current_player_id)
			_add_log("轮到 %s 行动。" % players[current_player_id].name)
			_broadcast_state()

## 换回合时抽取本回合随机增强（当前仅展示；写入快照保证全员一致）。
##
## 每局开局抽取一次（在 `_deal_new_match` 中调用），整局保持；每回合由
## `_start_turn` / `_apply_turn_effect` / `_apply_match_start_effect` 触发生效。
## 新增效果需同步 `TURN_EFFECT_IDS` 与客户端 `TurnEffect` 展示数据。
## 全员 Ready 后：进入本局效果展示阶段（服务器权威 5s），期间不可操作。
func _begin_effect_reveal_phase() -> void:
	phase = Phase.EFFECT_REVEAL
	effect_reveal_deadline_ms = Time.get_ticks_msec() + int(KongRules.EFFECT_REVEAL_SECONDS * 1000.0)
	effect_reveal_timer.start(KongRules.EFFECT_REVEAL_SECONDS)
	_add_log("本局效果展示：%d 秒后开始。" % int(KongRules.EFFECT_REVEAL_SECONDS))

## 效果展示结束：开始第一个玩家的回合（先推进 turn_index / 触发 plus_one 等）。
func _on_effect_reveal_timeout() -> void:
	if phase != Phase.EFFECT_REVEAL:
		return
	effect_reveal_deadline_ms = 0
	var order := _alive_order()
	if order.is_empty():
		_finish_game("所有玩家已离开对局。")
		return
	if not players.has(current_player_id):
		current_player_id = order[0]
	_start_turn(current_player_id)
	_add_log("轮到 %s 行动。" % players[current_player_id].name)
	_broadcast_state()

func _roll_turn_effect() -> void:
	# 测试模式：可强制本局效果（不传/空 = 正常随机）。
	if dev_test_mode and TURN_EFFECT_IDS.has(dev_test_effect):
		turn_effect_id = dev_test_effect
		return
	# 玩法设置（系列赛级）：fixed=整系列同一特效；normal=无特效；random=每局随机。
	match str(run_state.get("effect_mode", "normal")):
		"fixed":
			var fixed := str(run_state.get("fixed_effect", ""))
			turn_effect_id = str(fixed) if TURN_EFFECT_IDS.has(fixed) else "none"
		"random":
			_roll_random_effect()
		_:
			turn_effect_id = "none"

func _roll_random_effect() -> void:
	# 每局只抽一次，保持到本局结束；避免与上一局相同。
	var prev := turn_effect_id
	var pool: Array = []
	for id in TURN_EFFECT_IDS:
		if str(id) != prev:
			pool.append(id)
	if pool.is_empty():
		pool = TURN_EFFECT_IDS.duplicate()
	turn_effect_id = str(pool[randi() % pool.size()])

## 新回合开始：推进回合计数、结算该玩家的炸弹倒计时，并触发本局效果（效果本身不重抽）。
func _start_turn(seat: int) -> void:
	turn_index += 1
	_tick_bomb_cards(seat)
	phase = Phase.TURN_DRAW
	if turn_effect_rules_enabled:
		_apply_turn_effect(seat)

## 测试模式：按本局效果准备固定牌堆/手牌（仅房主 T 面板开启时生效）。
func _apply_test_mode_setup() -> void:
	if not dev_test_mode:
		return
	# 测试模式：每名存活玩家开局带齐 3 张道具卡（下一局/重开后生效）。
	var test_cards: Array = []
	for card in ItemCards.pool():
		test_cards.append(str(card.get("id", "")))
	for seat in _alive_order():
		run_state["item_inventories"][int(seat)] = test_cards.duplicate()
	_add_log("测试模式：所有玩家开局获得 3 张道具卡。")
	match turn_effect_id:
		"plus_one":
			_test_hands_all_aces()
		"six_swap":
			_test_deck_all_sixes()
		"bomb":
			_test_deck_all_bombs()

## 测试 +1：所有存活玩家手牌全部变成 A（含原本的 Joker；花色统一为 ♠）。
func _test_hands_all_aces() -> void:
	for seat in _alive_order():
		for cid in players[seat].cards:
			var key := str(cid)
			if key.is_empty() or not cards.has(key):
				continue
			cards[key].rank = "A"
			cards[key].suit = "♠"
			cards[key].value = KongRules.card_value("A")
	_add_log("测试模式：所有玩家手牌已设为 A。")

## 测试 6：抽牌堆全部变成 6（保留 2 张 Joker 供红 Joker 能力测试）。
func _test_deck_all_sixes() -> void:
	for cid in deck:
		var key := str(cid)
		if not cards.has(key) or str(cards[key].rank) == "JOKER":
			continue
		cards[key].rank = "6"
		cards[key].value = KongRules.card_value("6")
	_add_log("测试模式：抽牌堆已设为 6（保留 Joker）。")

## 测试炸弹：抽牌堆全部带炸弹标记（3 回合倒计时）。
func _test_deck_all_bombs() -> void:
	for cid in deck:
		var key := str(cid)
		if not cards.has(key):
			continue
		cards[key].bomb = true
		cards[key].bomb_turns = 3
	_add_log("测试模式：抽牌堆全部带炸弹标记。")

## 局开始时的一次性效果（炸弹在发牌后标记；plus_one 在每回合开始触发）。
func _apply_match_start_effect() -> void:
	if not turn_effect_rules_enabled:
		return
	if turn_effect_id == "bomb":
		_mark_bomb_cards()

## 每回合开始触发本局效果（six_swap 由打出 6 / 红 Joker 能力触发，不在此处）。
func _apply_turn_effect(initiator: int) -> void:
	if turn_effect_id == "plus_one":
		_apply_plus_one(initiator)

## 左下角 +1：只加**当前回合玩家**的 slot 2（2×2 左下角），
## 即每转一圈回到该玩家时 +1 一次；按槽位生效，不绑定具体牌（换牌后加新牌）。
func _apply_plus_one(seat: int) -> void:
	if not players.has(seat) or not _is_alive(seat):
		return
	var hand: Array = players[seat].cards
	if hand.size() <= 2:
		return
	var cid := str(hand[2])
	if cid.is_empty() or not cards.has(cid):
		return
	var next_rank := KongRules.next_rank_in_cycle(str(cards[cid].rank))
	if next_rank.is_empty():
		return
	cards[cid].rank = next_rank
	cards[cid].value = KongRules.card_value(next_rank)
	_add_log("随机增强：%s 的左下角牌点数 +1。" % players[seat].name)
	# 服务器确认真正 +1 后才广播飘字事件（K/Joker/空槽不加，也不飘）。
	_broadcast_exchange({"kind": "plus_one", "seat": seat, "slot": 2})

## 6 效果传递：从发起者开始按方向依次让每名有手牌的存活玩家选一张牌，
## 全部选完后同时交换（每人收到上家的牌，放入自己刚才交出的槽位）。
## after：交换完成后继续原回合流程（开贴牌窗口 + 推进回合）。起步失败返回 false。
func _begin_effect_pass(initiator: int, clockwise: bool, after := Callable()) -> bool:
	var order: Array[int] = []
	for seat in _alive_order():
		if _hand_count(int(seat)) > 0:
			order.append(int(seat))
	if order.size() < 2:
		_add_log("随机增强：可传递手牌的玩家不足，6 效果跳过。")
		return false
	var start := order.find(initiator)
	if start < 0:
		start = 0
	var n := order.size()
	var queue: Array[int] = []
	for i in n:
		var idx: int = (start + i) % n if clockwise else (((start - i) % n) + n) % n
		queue.append(order[idx])
	effect_pass = {
		"queue": queue,
		"picks": {},
		"index": 0,
		"clockwise": clockwise,
		"initiator": initiator,
		"after": after,
	}
	phase = Phase.EFFECT_PASS
	_effect_pass_advance()
	return true

## 推进 Joker 选牌队列：离线玩家自动随机选，真人则等待其点击。
func _effect_pass_advance() -> void:
	while true:
		var queue: Array = effect_pass.get("queue", [])
		var index := int(effect_pass.get("index", 0))
		if index >= queue.size():
			_apply_effect_pass()
			return
		var seat := int(queue[index])
		if not players.has(seat) or _hand_count(seat) <= 0:
			effect_pass["index"] = index + 1
			continue
		if bool(players[seat].get("offline", false)):
			var auto_slot := _random_hand_slot(seat)
			if auto_slot >= 0:
				effect_pass["picks"][seat] = auto_slot
			effect_pass["index"] = index + 1
			continue
		return

## 选牌完成：一次性交换，保持每人的手牌槽位数不变。
func _apply_effect_pass() -> void:
	var queue: Array = effect_pass.get("queue", [])
	var after: Callable = effect_pass.get("after", Callable())
	if queue.size() < 2:
		effect_pass.clear()
		phase = Phase.TURN_DRAW
		if after.is_valid():
			after.call()
		return
	var picks: Dictionary = effect_pass.get("picks", {})
	var n := queue.size()
	var incoming: Dictionary = {}
	var moves: Array = []
	for i in n:
		var giver := int(queue[i])
		var receiver := int(queue[(i + 1) % n])
		var giver_slot := int(picks.get(giver, -1))
		var receiver_slot := int(picks.get(receiver, -1))
		if giver_slot < 0 or receiver_slot < 0:
			continue
		if not players.has(giver) or giver_slot >= players[giver].cards.size():
			continue
		var cid := str(players[giver].cards[giver_slot])
		if cid.is_empty():
			continue
		incoming[receiver] = {"card": cid, "slot": receiver_slot}
		moves.append({"from_seat": giver, "from_slot": giver_slot,
			"to_seat": receiver, "to_slot": receiver_slot})
	# 飞牌事件先于状态广播（客户端用旧布局定位）；只含位置，不含牌面。
	if not moves.is_empty():
		_broadcast_exchange({"kind": "effect_pass", "moves": moves})
	for receiver in incoming:
		var item: Dictionary = incoming[receiver]
		players[int(receiver)].cards[int(item.slot)] = str(item.card)
	effect_pass.clear()
	phase = Phase.TURN_DRAW
	_add_log("随机增强：每名玩家把一张牌顺时针传给了下家。")
	if after.is_valid():
		after.call()

## 移除 Joker 选牌队列中的座位（踢出离线者时调用），必要时推进。
func _effect_pass_remove_seat(seat: int) -> void:
	if effect_pass.is_empty():
		return
	var queue: Array = effect_pass.get("queue", [])
	var index := int(effect_pass.get("index", 0))
	var pos := queue.find(seat)
	if pos >= 0:
		queue.remove_at(pos)
		if pos < index:
			index -= 1
		effect_pass["queue"] = queue
		effect_pass["index"] = index
	(effect_pass.get("picks", {}) as Dictionary).erase(seat)
	_effect_pass_advance()

## 本局效果为 6 且纸牌点数为 6 时，打出/弃置该牌会触发顺时针传递。
func _should_trigger_six_swap(card_id: String) -> bool:
	return turn_effect_rules_enabled and turn_effect_id == "six_swap" and cards.has(card_id) \
		and str(cards[card_id].rank) == "6"

## 6 效果传递结束后的原回合收尾（开贴牌窗口并推进）。
func _resume_after_effect_play() -> void:
	_open_slap("")
	_advance_turn()

func _random_hand_slot(seat: int) -> int:
	var valid: Array[int] = []
	for i in players[seat].cards.size():
		if not str(players[seat].cards[i]).is_empty():
			valid.append(i)
	if valid.is_empty():
		return -1
	return valid[randi() % valid.size()]

## 炸弹：从抽牌堆随机选最多 4 张（不碰手牌）并标记倒计时。
func _mark_bomb_cards() -> void:
	var candidates: Array[String] = []
	for cid in deck:
		var key := str(cid)
		if not cards.has(key):
			continue
		if bool(cards[key].get("bomb", false)):
			continue
		candidates.append(key)
	candidates.shuffle()
	var count := mini(4, candidates.size())
	for i in count:
		cards[candidates[i]]["bomb"] = true
		cards[candidates[i]]["bomb_turns"] = 3
	if count > 0:
		_add_log("随机增强：%d 张牌被装上了炸弹（在手牌保留 3 回合）。" % count)

## 持有者回合开始：其手牌中的炸弹倒计时 -1；到 0 时移出对局（不进弃牌堆）。
func _tick_bomb_cards(seat: int) -> void:
	if not players.has(seat):
		return
	var exploded_slots: Array[int] = []
	var exploded_cards: Array = []
	for i in players[seat].cards.size():
		var cid := str(players[seat].cards[i])
		if cid.is_empty() or not cards.has(cid):
			continue
		if not bool(cards[cid].get("bomb", false)):
			continue
		cards[cid]["bomb_turns"] = int(cards[cid].get("bomb_turns", 3)) - 1
		if int(cards[cid]["bomb_turns"]) <= 0:
			exploded_cards.append(_card_public(cid))
			players[seat].cards[i] = ""
			cards[cid]["bomb"] = false
			exploded_slots.append(i)
	if exploded_slots.is_empty():
		return
	_add_log("随机增强：%s 的 %d 张炸弹牌爆炸消失。" % [players[seat].name, exploded_slots.size()])
	# 先于状态广播发送爆炸动画（客户端仍能拿到旧槽位布局）。
	# 爆炸后牌已移出对局，这里公开牌面用于右侧爆炸 UI。
	_broadcast_exchange({"kind": "bomb_explode", "seat": seat, "slots": exploded_slots, "cards": exploded_cards})

## 进入结算贴牌窗口：不立即结算，保持 slap_open 与 TURN_DRAW，开一个 SLAP_SETTLE_SECONDS 的
## deadline；期间仅可贴牌（_server_take 守卫），到时执行 finish_callable 结算。
## 用于最终轮末位行动后，以及手牌超限罚牌落地后。
func _begin_settle_window(finish_callable: Callable, log_text: String) -> void:
	final_settle_pending = true
	final_settle_deadline_ms = Time.get_ticks_msec() + int(KongRules.SLAP_SETTLE_SECONDS * 1000.0)
	phase = Phase.TURN_DRAW  # 贴牌 attempt 要求 TURN_DRAW
	slap_open = true
	slap.open_slap()
	_schedule_settle(KongRules.SLAP_SETTLE_SECONDS, finish_callable)
	_add_log(log_text)
	_broadcast_state()

## 手牌超限（R-07）结算：先广播罚牌动画，等罚牌飞到玩家手里后再开贴牌窗口，最后结算。
## 已在结束倒计时中（final_settle_pending）时不重制倒计时。
func _begin_overflow_settle(failed_seat: int) -> void:
	if final_settle_pending:
		_broadcast_state()  # 结束倒计时已在进行：不重制
		return
	final_settle_pending = true  # 罚牌落地期间阻止普通操作；slap_open 关闭（不接受贴牌）
	final_settle_deadline_ms = 0
	slap_open = false
	slap_collect.clear()
	slap_duel.clear()
	slap_collect_timer.stop()
	slap_duel_timer.stop()
	phase = Phase.TURN_DRAW
	_schedule_settle(KongRules.SETTLE_OVERFLOW_PENALTY_DELAY, Callable(self, "_open_overflow_slap_window").bind(failed_seat))
	var failed_name: String = players.get(failed_seat, {}).get("name", "玩家")
	_add_log("%s 手牌超过 %d 张，罚牌后结算。" % [failed_name, KongRules.MAX_HAND_CARDS])
	_broadcast_state()

## 罚牌落地后：开 10s 贴牌窗口，结束后按超限结算。
func _open_overflow_slap_window(failed_seat: int) -> void:
	_begin_settle_window(Callable(self, "_finish_game_over_hand").bind(failed_seat),
		"手牌超限：贴牌窗口 %.0f 秒后结算。" % KongRules.SLAP_SETTLE_SECONDS)

## 安排延迟结算：到 delay 秒后执行 callable（覆盖前一次的安排）。
func _schedule_settle(delay: float, callable: Callable) -> void:
	_deferred_settle = callable
	settle_timer.start(maxf(delay, 0.05))

## 缩短/延长当前延迟结算的剩余时间（保留原 _deferred_settle）。
func _reschedule_settle(delay: float) -> void:
	settle_timer.start(maxf(delay, 0.05))

func _on_settle_timeout() -> void:
	var callable := _deferred_settle
	_deferred_settle = Callable()
	final_settle_pending = false
	final_settle_deadline_ms = 0
	if callable.is_valid():
		callable.call()

## 结算贴牌窗口内禁止普通操作（只能贴牌）。返回 true 表示已拒绝。
func _guard_final_settle(sender: int, action_id := "") -> bool:
	if not final_settle_pending:
		return false
	_reject(sender, RejectCode.INVALID_PHASE, action_id)
	return true

## 系列赛是否已结束：赛满局数 或 存活数<=1。
func _series_finished() -> bool:
	return match_number >= int(run_state.get("match_limit", KongRules.DEFAULT_MATCH_LIMIT)) or _alive_count() <= 1

## 名次奖励结算（R-12）：按名次发钱，给垫底（及 extra_last）扣 1 生命。
## ranking：ScoreSystem 排序结果（索引 0 = 最低分）；extra_last：额外按垫底处理者（超限/首回合 Kong）。
## 返回 {seat: {"money": int, "life_lost": int}}，并已写回 currency/health。
func _settle_rewards(ranking: Array, extra_last: Array = []) -> Dictionary:
	var rewards: Dictionary = {}
	var n := ranking.size()
	var all_tied := n > 1 and _same_score(ranking[0], ranking[n - 1])
	if all_tied:
		for e in ranking:
			rewards[int(e.id)] = {"money": KongRules.RANK_REWARD_MIDDLE, "life_lost": 0}
	else:
		var i := 0
		while i < n:
			var j := i
			while j + 1 < n and _same_score(ranking[j + 1], ranking[i]):
				j += 1
			var total := 0
			# 垫底组（含并列垫底）整体奖励为 0：只有当组不触及末位时才累加名次奖励。
			if j < n - 1:
				for k in range(i, j + 1):
					total += _rank_reward_at(k, n)
			var share := int(floor(float(total) / float(j - i + 1)))
			for k in range(i, j + 1):
				rewards[int(ranking[k].id)] = {"money": share, "life_lost": 0}
			i = j + 1
		# 只有一名玩家参与排名时不算垫底，不扣生命（见 R-12：孤儿玩家不受罚）
		if n > 1:
			for e in ranking:
				if _same_score(e, ranking[n - 1]):
					rewards[int(e.id)].life_lost = 1
	for seat in extra_last:
		var s := int(seat)
		if rewards.has(s):
			rewards[s].money = 0
			rewards[s].life_lost = 1
		else:
			rewards[s] = {"money": 0, "life_lost": 1}
	for seat in rewards:
		var r: Dictionary = rewards[seat]
		players[seat].currency = maxi(0, int(players[seat].currency) + int(r.money))
		if int(r.life_lost) > 0:
			players[seat].health = maxi(0, int(players[seat].health) - int(r.life_lost))
			if int(players[seat].health) <= 0:
				# 淘汰仅从下一局起生效：记录出局局号，本局仍按正常结算展示。
				players[seat].eliminated_match = match_number
	return rewards

func _rank_reward_at(index: int, n: int) -> int:
	if n <= 1:
		return 0
	if index == 0:
		return KongRules.RANK_REWARD_FIRST
	if index == n - 1:
		return 0
	return KongRules.RANK_REWARD_MIDDLE

func _finish_game(reason := "") -> void:
	slap_open = false
	slap_collect.clear()
	slap_duel.clear()
	slap_collect_timer.stop()
	slap_duel_timer.stop()
	settle_timer.stop()
	effect_reveal_timer.stop()
	effect_reveal_deadline_ms = 0
	final_settle_pending = false
	final_settle_deadline_ms = 0
	_deferred_settle = Callable()
	phase = Phase.GAME_OVER
	if not reason.is_empty():
		last_result = {"reason": reason, "ranking": []}
		run_state["prev_winners"] = []
		_broadcast_state()
		return
	var ranking := _calculate_ranking()
	var all_tied := ranking.size() > 1 and _same_score(ranking[0], ranking[ranking.size() - 1])
	var winners: Array[int] = []
	if not ranking.is_empty() and not all_tied:
		for entry in ranking:
			if _same_score(entry, ranking[0]):
				winners.append(int(entry.id))
	var extra_last: Array = []
	if kong_called_first_turn and kong_caller >= 0:
		extra_last.append(kong_caller)
	var rewards: Dictionary = _settle_rewards(ranking, extra_last)
	var penalized: Array = []
	for seat in rewards:
		if int(rewards[seat].life_lost) > 0:
			penalized.append(int(seat))
	last_result = {"ranking": ranking, "winners": winners, "penalized": penalized,
		"first_turn_kong": kong_called_first_turn, "rewards": rewards}
	run_state["prev_winners"] = winners.duplicate()
	_add_log("对局结束，所有手牌已翻开。")
	for entry in winners:
		players[entry].wins = int(players[entry].get("wins", 0)) + 1
	if _series_finished():
		last_result["series"] = {"finished": true, "ranking": SeriesRanking.final_ranking(players, turn_order)}
	_broadcast_sfx("winner:%d" % (randi() % WINNER_SFX_COUNT))
	_broadcast_state()
	if not last_result.get("ranking", []).is_empty() and not _series_finished():
		_start_series_timer()

func _start_series_timer() -> void:
	series_timer.start(KongRules.SERIES_AUTO_ADVANCE_MS / 1000.0)

## 进入商店阶段：每人独立 2 个遗物位 + 3 个道具卡位，锁定货位跨商店保留。
func _start_shop() -> void:
	if _series_finished():
		return
	var seats: Dictionary = {}
	for seat in _alive_order():
		var s := int(seat)
		seats[s] = {
			"offers": _build_shop_offers(s), "relic_bought": false,
			"card_offers": _build_shop_card_offers(s), "card_bought": false,
		}
	shop = {"seats": seats, "done": {}, "refresh_counts": {}, "card_refresh_counts": {}}
	shop_result = {}
	phase = Phase.SHOP
	_add_log("进入商店：遗物 2 件、道具卡 3 张；刷新 %d / %d。" % [Relics.SHOP_REFRESH_COST, ItemCards.REFRESH_COST])
	_broadcast_state()

## 某玩家的遗物锁：{slot: relic_id}。
func _shop_locks_for(seat: int) -> Dictionary:
	var all_locks: Dictionary = run_state.get("shop_locks", {})
	if not all_locks.has(seat):
		all_locks[seat] = {}
	return all_locks[seat]

## 某玩家的道具卡锁：{slot: card_id}。
func _item_locks_for(seat: int) -> Dictionary:
	var all_locks: Dictionary = run_state.get("item_locks", {})
	if not all_locks.has(seat):
		all_locks[seat] = {}
	return all_locks[seat]

## 写入/清除某玩家某货位的锁。
func _shop_set_lock(seat: int, slot: int, relic_id: String, locked: bool) -> void:
	var all_locks: Dictionary = run_state.get("shop_locks", {})
	var locks: Dictionary = all_locks.get(seat, {})
	if locked:
		locks[slot] = relic_id
	else:
		locks.erase(slot)
	if locks.is_empty():
		all_locks.erase(seat)
	else:
		all_locks[seat] = locks
	run_state["shop_locks"] = all_locks

func _item_set_lock(seat: int, slot: int, card_id: String, locked: bool) -> void:
	var all_locks: Dictionary = run_state.get("item_locks", {})
	var locks: Dictionary = all_locks.get(seat, {})
	if locked:
		locks[slot] = card_id
	else:
		locks.erase(slot)
	if locks.is_empty():
		all_locks.erase(seat)
	else:
		all_locks[seat] = locks
	run_state["item_locks"] = all_locks

func _offer_from_relic(slot: int, relic: Dictionary, locked: bool) -> Dictionary:
	return {"index": slot, "relic_id": str(relic.get("id", "")),
		"name": str(relic.get("name", "")),
		"price": int(run_state.get("shop_price", relic.get("price", Relics.RELIC_PRICE))),
		"locked": locked}

func _offer_from_item_card(slot: int, card: Dictionary, locked: bool) -> Dictionary:
	return {"index": slot, "item_id": str(card.get("id", "")),
		"name": str(card.get("name", "")), "desc": str(card.get("desc", "")),
		"price": int(run_state.get("shop_price", card.get("price", ItemCards.PRICE))),
		"target_mode": str(card.get("target_mode", ItemCards.TARGET_NONE)),
		"locked": locked}

## 随机一个未被 excluded 的遗物定义；池取尽返回 {}。
func _random_relic_def(excluded: Dictionary) -> Dictionary:
	var candidates: Array = []
	for relic in Relics.pool():
		if excluded.has(str(relic.get("id", ""))):
			continue
		candidates.append(relic)
	if candidates.is_empty():
		return {}
	return candidates[randi() % candidates.size()]

func _random_item_card_def(excluded: Dictionary) -> Dictionary:
	var candidates: Array = []
	for card in ItemCards.pool():
		if excluded.has(str(card.get("id", ""))):
			continue
		candidates.append(card)
	if candidates.is_empty():
		return {}
	return candidates[randi() % candidates.size()]

## 为一名玩家生成 2 个遗物货位：有效锁优先，其余随机（排除已持有/另一格/已锁）。
func _build_shop_offers(seat: int) -> Array:
	var inventory: Array = _relic_inventory(seat)
	var owned := {}
	for id in inventory:
		owned[str(id)] = true
	var locks: Dictionary = _shop_locks_for(seat)
	var used := {}
	var offers: Array = [null, null]
	var valid_locks := {}
	for slot in 2:
		var locked_id := str(locks.get(slot, ""))
		if locked_id.is_empty() or owned.has(locked_id) or used.has(locked_id):
			continue
		var def := Relics.def_by_id(locked_id)
		if def.is_empty():
			continue
		offers[slot] = _offer_from_relic(slot, def, true)
		used[locked_id] = true
		valid_locks[slot] = locked_id
	for slot in 2:
		if offers[slot] != null:
			continue
		var excluded := owned.duplicate()
		for key in used:
			excluded[key] = true
		var def := _random_relic_def(excluded)
		if def.is_empty():
			continue
		offers[slot] = _offer_from_relic(slot, def, false)
		used[str(def.get("id", ""))] = true
	for slot in 2:
		if offers[slot] == null:
			offers[slot] = {}
	if valid_locks.is_empty():
		var all_locks: Dictionary = run_state.get("shop_locks", {})
		all_locks.erase(seat)
		run_state["shop_locks"] = all_locks
	else:
		var all_locks: Dictionary = run_state.get("shop_locks", {})
		all_locks[seat] = valid_locks
		run_state["shop_locks"] = all_locks
	return offers

## 为一名玩家生成 3 个道具卡货位：有效锁优先，其余随机（排除已持有/另一格/已锁）。
func _build_shop_card_offers(seat: int) -> Array:
	var inventory: Array = _item_inventory(seat)
	var owned := {}
	for id in inventory:
		owned[str(id)] = true
	var locks: Dictionary = _item_locks_for(seat)
	var used := {}
	var offers: Array = [null, null, null]
	var valid_locks := {}
	for slot in ItemCards.SLOT_LIMIT:
		var locked_id := str(locks.get(slot, ""))
		if locked_id.is_empty() or owned.has(locked_id) or used.has(locked_id):
			continue
		var def := ItemCards.def_by_id(locked_id)
		if def.is_empty():
			continue
		offers[slot] = _offer_from_item_card(slot, def, true)
		used[locked_id] = true
		valid_locks[slot] = locked_id
	for slot in ItemCards.SLOT_LIMIT:
		if offers[slot] != null:
			continue
		var excluded := owned.duplicate()
		for key in used:
			excluded[key] = true
		var def := _random_item_card_def(excluded)
		if def.is_empty():
			continue
		offers[slot] = _offer_from_item_card(slot, def, false)
		used[str(def.get("id", ""))] = true
	for slot in ItemCards.SLOT_LIMIT:
		if offers[slot] == null:
			offers[slot] = {}
	if valid_locks.is_empty():
		var all_locks: Dictionary = run_state.get("item_locks", {})
		all_locks.erase(seat)
		run_state["item_locks"] = all_locks
	else:
		var all_locks: Dictionary = run_state.get("item_locks", {})
		all_locks[seat] = valid_locks
		run_state["item_locks"] = all_locks
	return offers

func _shop_seat(seat: int) -> Dictionary:
	return shop.get("seats", {}).get(seat, {})

func _shop_offers_for(seat: int) -> Array:
	return _shop_seat(seat).get("offers", [])

func _shop_card_offers_for(seat: int) -> Array:
	return _shop_seat(seat).get("card_offers", [])

## 刷新价格曲线（R-17）：随本店已刷次数递增，增额线性增长（增 5*n）→
## 10 → 15 → 25 → 40 → 60 → 85…（恒为 5 的倍数；n 为已刷新次数）。
func _refresh_price_curve(n: int) -> int:
	var k := clampi(n, 0, 99)
	return 5 * (k * (k + 1) / 2 + 2)

## 本店下一次遗物刷新价格（含该玩家已刷次数）。
func _shop_refresh_cost(seat: int) -> int:
	return _refresh_price_curve(int(shop.get("refresh_counts", {}).get(seat, 0)))

## 本店下一次道具卡刷新价格。
func _shop_card_refresh_cost(seat: int) -> int:
	return _refresh_price_curve(int(shop.get("card_refresh_counts", {}).get(seat, 0)))

func _shop_can_refresh(seat: int) -> bool:
	if phase != Phase.SHOP or not players.has(seat) or _shop_submitted(seat):
		return false
	if _relic_inventory(seat).size() >= int(run_state.get("relic_slots", 3)):
		return false
	if int(players[seat].currency) < _shop_refresh_cost(seat):
		return false
	for offer in _shop_offers_for(seat):
		if not bool((offer as Dictionary).get("locked", false)):
			return true
	return false

func _shop_card_can_refresh(seat: int) -> bool:
	if phase != Phase.SHOP or not players.has(seat) or _shop_submitted(seat):
		return false
	if _item_inventory(seat).size() >= int(run_state.get("item_slots", ItemCards.SLOT_LIMIT)):
		return false
	if int(players[seat].currency) < _shop_card_refresh_cost(seat):
		return false
	for offer in _shop_card_offers_for(seat):
		if not bool((offer as Dictionary).get("locked", false)):
			return true
	return false

func request_shop_buy(offer: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_buy(_peer_to_seat(1), offer, action_id)
	else:
		server_shop_buy.rpc_id(1, offer, action_id)

@rpc("any_peer", "reliable")
func server_shop_buy(offer: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_buy(_peer_to_seat(multiplayer.get_remote_sender_id()), offer, action_id)

## 固定价购买遗物：只从自己的 2 个货位购买；扣款、入个人遗物栏、清该槽锁。
func _server_shop_buy(sender: int, offer: int, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if bool(_shop_seat(sender).get("relic_bought", false)):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var offers: Array = _shop_offers_for(sender)
	if offer < 0 or offer >= offers.size() or (offers[offer] as Dictionary).is_empty():
		_reject(sender, RejectCode.INVALID_OFFER, action_id)
		return
	var offer_data: Dictionary = offers[offer]
	var relic_id: String = str(offer_data.get("relic_id", ""))
	if relic_id.is_empty() or _is_relic_owner(sender, relic_id) \
			or _relic_inventory(sender).size() >= int(run_state.get("relic_slots", 3)):
		_reject(sender, RejectCode.INVALID_OFFER, action_id)
		return
	var price: int = int(offer_data.get("price", Relics.RELIC_PRICE))
	if price > int(players[sender].currency):
		_reject(sender, RejectCode.INVALID_AMOUNT, action_id)
		return
	players[sender].currency = int(players[sender].currency) - price
	var inventory: Array = _relic_inventory(sender)
	inventory.append(relic_id)
	run_state["relic_inventories"][sender] = inventory
	run_state["relics"][relic_id] = Relics.def_by_id(relic_id)
	_shop_set_lock(sender, offer, relic_id, false)
	offer_data["locked"] = false
	_shop_seat(sender)["relic_bought"] = true
	shop_result["relic_%d_%d" % [sender, offer]] = {"relic_id": relic_id, "name": str(offer_data.get("name", "")),
		"winner": sender, "amount": price, "slot": offer, "kind": "relic"}
	_add_log("%s 以 %d 购买了 %s。" % [players[sender].name, price, offer_data.get("name", "")])
	_broadcast_state()

## 购买道具卡：$50、每人每店 1 张、卡牌栏 3 格、不可重复持有。
func request_shop_buy_card(slot: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_buy_card(_peer_to_seat(1), slot, action_id)
	else:
		server_shop_buy_card.rpc_id(1, slot, action_id)

@rpc("any_peer", "reliable")
func server_shop_buy_card(slot: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_buy_card(_peer_to_seat(multiplayer.get_remote_sender_id()), slot, action_id)

func _server_shop_buy_card(sender: int, slot: int, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if bool(_shop_seat(sender).get("card_bought", false)):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var offers: Array = _shop_card_offers_for(sender)
	if slot < 0 or slot >= offers.size() or (offers[slot] as Dictionary).is_empty():
		_reject(sender, RejectCode.INVALID_OFFER, action_id)
		return
	var offer: Dictionary = offers[slot]
	var card_id := str(offer.get("item_id", ""))
	if card_id.is_empty() or _item_inventory(sender).has(card_id) \
			or _item_inventory(sender).size() >= int(run_state.get("item_slots", ItemCards.SLOT_LIMIT)):
		_reject(sender, RejectCode.INVALID_OFFER, action_id)
		return
	var price := int(offer.get("price", ItemCards.PRICE))
	if price > int(players[sender].currency):
		_reject(sender, RejectCode.INVALID_AMOUNT, action_id)
		return
	players[sender].currency = int(players[sender].currency) - price
	var inventory: Array = _item_inventory(sender)
	inventory.append(card_id)
	run_state["item_inventories"][sender] = inventory
	_item_set_lock(sender, slot, card_id, false)
	offer["locked"] = false
	_shop_seat(sender)["card_bought"] = true
	shop_result["card_%d_%d" % [sender, slot]] = {"card_id": card_id, "name": str(offer.get("name", "")),
		"winner": sender, "amount": price, "slot": slot, "kind": "card"}
	_add_log("%s 以 %d 购买了道具卡 %s。" % [players[sender].name, price, offer.get("name", "")])
	_broadcast_state()

## 刷新遗物：扣 10，只重掷未锁货位。
func request_shop_refresh(action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_refresh(_peer_to_seat(1), action_id)
	else:
		server_shop_refresh.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_shop_refresh(action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_refresh(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_shop_refresh(sender: int, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender) or not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if _relic_inventory(sender).size() >= int(run_state.get("relic_slots", 3)):
		_reject(sender, RejectCode.SHOP_REFRESH_UNAVAILABLE, action_id)
		return
	var cost := _shop_refresh_cost(sender)
	if int(players[sender].currency) < cost:
		_reject(sender, RejectCode.INVALID_AMOUNT, action_id)
		return
	var has_unlocked := false
	for offer in _shop_offers_for(sender):
		if not bool((offer as Dictionary).get("locked", false)):
			has_unlocked = true
			break
	if not has_unlocked:
		_reject(sender, RejectCode.SHOP_REFRESH_UNAVAILABLE, action_id)
		return
	players[sender].currency = int(players[sender].currency) - cost
	var counts: Dictionary = shop.get("refresh_counts", {})
	counts[sender] = int(counts.get(sender, 0)) + 1
	shop["refresh_counts"] = counts
	_reroll_unlocked_offers(sender)
	_add_log("%s 花 %d 刷新了遗物（本店第 %d 次）。" % [players[sender].name, cost, int(counts[sender])])
	_broadcast_state()

## 只替换未锁货位；排除已持有、另一格与已锁饰品。
func _reroll_unlocked_offers(seat: int) -> void:
	var offers: Array = _shop_offers_for(seat)
	var excluded := {}
	for id in _relic_inventory(seat):
		excluded[str(id)] = true
	for offer in offers:
		if bool((offer as Dictionary).get("locked", false)):
			excluded[str((offer as Dictionary).get("relic_id", ""))] = true
	for i in offers.size():
		var offer: Dictionary = offers[i]
		if bool(offer.get("locked", false)):
			continue
		var def := _random_relic_def(excluded)
		if def.is_empty():
			continue
		offers[i] = _offer_from_relic(i, def, false)
		excluded[str(def.get("id", ""))] = true

## 刷新道具卡：扣 10，只重掷未锁卡位。
func request_shop_card_refresh(action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_card_refresh(_peer_to_seat(1), action_id)
	else:
		server_shop_card_refresh.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_shop_card_refresh(action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_card_refresh(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

func _server_shop_card_refresh(sender: int, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender) or not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if _item_inventory(sender).size() >= int(run_state.get("item_slots", ItemCards.SLOT_LIMIT)):
		_reject(sender, RejectCode.SHOP_REFRESH_UNAVAILABLE, action_id)
		return
	var card_cost := _shop_card_refresh_cost(sender)
	if int(players[sender].currency) < card_cost:
		_reject(sender, RejectCode.INVALID_AMOUNT, action_id)
		return
	var has_unlocked := false
	for offer in _shop_card_offers_for(sender):
		if not bool((offer as Dictionary).get("locked", false)):
			has_unlocked = true
			break
	if not has_unlocked:
		_reject(sender, RejectCode.SHOP_REFRESH_UNAVAILABLE, action_id)
		return
	players[sender].currency = int(players[sender].currency) - card_cost
	var card_counts: Dictionary = shop.get("card_refresh_counts", {})
	card_counts[sender] = int(card_counts.get(sender, 0)) + 1
	shop["card_refresh_counts"] = card_counts
	_reroll_unlocked_card_offers(sender)
	_add_log("%s 花 %d 刷新了道具卡（本店第 %d 次）。" % [players[sender].name, card_cost, int(card_counts[sender])])
	_broadcast_state()

func _reroll_unlocked_card_offers(seat: int) -> void:
	var offers: Array = _shop_card_offers_for(seat)
	var excluded := {}
	for id in _item_inventory(seat):
		excluded[str(id)] = true
	for offer in offers:
		if bool((offer as Dictionary).get("locked", false)):
			excluded[str((offer as Dictionary).get("item_id", ""))] = true
	for i in offers.size():
		var offer: Dictionary = offers[i]
		if bool(offer.get("locked", false)):
			continue
		var def := _random_item_card_def(excluded)
		if def.is_empty():
			continue
		offers[i] = _offer_from_item_card(i, def, false)
		excluded[str(def.get("id", ""))] = true

## 锁定/解锁遗物货位。
func request_shop_lock(slot: int, locked: bool, action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_lock(_peer_to_seat(1), slot, locked, action_id)
	else:
		server_shop_lock.rpc_id(1, slot, locked, action_id)

@rpc("any_peer", "reliable")
func server_shop_lock(slot: int, locked: bool, action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_lock(_peer_to_seat(multiplayer.get_remote_sender_id()), slot, locked, action_id)

func _server_shop_lock(sender: int, slot: int, locked: bool, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender) or not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var offers: Array = _shop_offers_for(sender)
	if slot < 0 or slot >= offers.size() or (offers[slot] as Dictionary).is_empty():
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	var offer: Dictionary = offers[slot]
	offer["locked"] = locked
	_shop_set_lock(sender, slot, str(offer.get("relic_id", "")), locked)
	_add_log("%s %s了第 %d 件遗物。" % [players[sender].name, "锁定" if locked else "解锁", slot + 1])
	_broadcast_state()

## 锁定/解锁道具卡货位。
func request_shop_card_lock(slot: int, locked: bool, action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_card_lock(_peer_to_seat(1), slot, locked, action_id)
	else:
		server_shop_card_lock.rpc_id(1, slot, locked, action_id)

@rpc("any_peer", "reliable")
func server_shop_card_lock(slot: int, locked: bool, action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_card_lock(_peer_to_seat(multiplayer.get_remote_sender_id()), slot, locked, action_id)

func _server_shop_card_lock(sender: int, slot: int, locked: bool, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender) or not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var offers: Array = _shop_card_offers_for(sender)
	if slot < 0 or slot >= offers.size() or (offers[slot] as Dictionary).is_empty():
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	var offer: Dictionary = offers[slot]
	offer["locked"] = locked
	_item_set_lock(sender, slot, str(offer.get("item_id", "")), locked)
	_add_log("%s %s了第 %d 张道具卡。" % [players[sender].name, "锁定" if locked else "解锁", slot + 1])
	_broadcast_state()

func request_shop_skip(action_id := "") -> void:
	if multiplayer.is_server():
		_server_shop_skip(_peer_to_seat(1), action_id)
	else:
		server_shop_skip.rpc_id(1, action_id)

@rpc("any_peer", "reliable")
func server_shop_skip(action_id: String) -> void:
	if multiplayer.is_server():
		_server_shop_skip(_peer_to_seat(multiplayer.get_remote_sender_id()), action_id)

## 结束商店（跳过剩余遗物+道具卡）：标记整体完成；不清锁；全员完成 → 开下一局。
func _server_shop_skip(sender: int, action_id := "") -> void:
	if phase != Phase.SHOP:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if not players.has(sender) or _shop_submitted(sender):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	shop["done"][sender] = true
	_add_log("%s 结束了商店。" % players[sender].name)
	if _shop_all_done():
		_deal_next_match()
	else:
		_broadcast_state()

func _shop_submitted(seat: int) -> bool:
	return shop.get("done", {}).has(seat)

func _shop_all_done() -> bool:
	for seat in _alive_order():
		if not _shop_submitted(int(seat)):
			return false
	return true

## 下一位存活玩家（按 turn_order 顺时针）；没有其他存活者返回 -1。
func _next_alive_after(seat: int) -> int:
	var order := _alive_order()
	if order.size() <= 1:
		return -1
	var idx := order.find(seat)
	if idx < 0:
		return int(order[0])
	return int(order[(idx + 1) % order.size()])

## 使用道具卡：自己回合、每回合 1 张、免费动作、使用后消耗。
func request_use_item_card(slot: int, target_seat: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_use_item_card(_peer_to_seat(1), slot, target_seat, action_id)
	else:
		server_use_item_card.rpc_id(1, slot, target_seat, action_id)

@rpc("any_peer", "reliable")
func server_use_item_card(slot: int, target_seat: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_use_item_card(_peer_to_seat(multiplayer.get_remote_sender_id()), slot, target_seat, action_id)

func _server_use_item_card(sender: int, slot: int, target_seat: int, action_id := "") -> void:
	if _guard_final_settle(sender, action_id):
		return
	if phase != Phase.TURN_DRAW and phase != Phase.TURN_DECISION:
		_reject(sender, RejectCode.INVALID_PHASE, action_id)
		return
	if _guard_suspended(sender, action_id):
		return
	if _guard_spectator(sender, action_id):
		return
	if sender != current_player_id:
		_reject(sender, RejectCode.NOT_CURRENT_PLAYER, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	if int(item_used_turn.get(sender, -999)) == turn_index:
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var inventory: Array = _item_inventory(sender)
	if slot < 0 or slot >= inventory.size() or str(inventory[slot]).is_empty():
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	var card_id := str(inventory[slot])
	var def := ItemCards.def_by_id(card_id)
	if def.is_empty():
		_reject(sender, RejectCode.INVALID_SLOT, action_id)
		return
	var target := -1
	match str(def.get("target_mode", ItemCards.TARGET_NONE)):
		ItemCards.TARGET_NEXT:
			target = _next_alive_after(sender)
			if target < 0:
				_reject(sender, RejectCode.INVALID_TARGET, action_id)
				return
		ItemCards.TARGET_SELF:
			target = sender
		ItemCards.TARGET_OPPONENT:
			if target_seat < 0 or target_seat == sender or not players.has(target_seat) or not _is_alive(target_seat):
				_reject(sender, RejectCode.INVALID_TARGET, action_id)
				return
			target = target_seat
	inventory.remove_at(slot)
	run_state["item_inventories"][sender] = inventory
	item_used_turn[sender] = turn_index
	_broadcast_item_card_used({"actor": sender, "card": def, "target": target})
	_add_log("%s 使用了道具卡「%s」。" % [players[sender].name, str(def.get("name", ""))])
	_broadcast_state()

## 局间自动衔接：到点且仍处结算、未把末时进入商店（非把末结算展示后）。
func _on_series_auto_advance() -> void:
	if phase != Phase.GAME_OVER or _series_finished():
		return
	if _alive_count() < KongRules.MIN_PLAYERS:
		return
	if not bool(run_state.get("shop_enabled", true)):
		# 商店关闭：结算展示后直接开下一局。
		_deal_next_match()
		return
	_start_shop()

func _calculate_ranking() -> Array:
	return ScoreSystem.calculate_ranking(players, cards, _alive_order(), _joker_bonus_map(), _relic_score_mods())

func _is_lower_score(a: Dictionary, b: Dictionary) -> bool:
	return ScoreSystem._is_lower_score(a, b)

func _same_score(a: Dictionary, b: Dictionary) -> bool:
	return ScoreSystem.same_score(a, b)

func _valid_slot(seat: int, slot: int) -> bool:
	return players.has(seat) and slot >= 0 and slot < players[seat].cards.size()

func _card_public(card_id: String) -> Dictionary:
	return HiddenInfo.public_card(self, card_id)

## 玩家当前非空手牌数。
func _hand_count(seat: int) -> int:
	var n := 0
	for card_id in players[seat].cards:
		if not str(card_id).is_empty():
			n += 1
	return n

## 手牌超限检查：seat 玩家总牌数超过 MAX_HAND_CARDS → 该玩家失败，立即结算。
## 触发结算后返回 true，调用方应停止后续流程（不再广播普通状态/动画）。
func _check_over_hand(seat: int) -> bool:
	# 纯判断：是否手牌超限（R-07）。结算时机由调用方决定（罚牌落地后再开贴牌窗口，见 _begin_overflow_settle）。
	return players.has(seat) and _hand_count(seat) > KongRules.MAX_HAND_CARDS

## 手牌超限立即结算（R-07）：超限玩家按「最后一名」失去押注（all-in 则出局），
## 其余玩家按各自手牌点数结算排名（最低分者胜），失败玩家不参与排名。
func _finish_game_over_hand(failed_seat: int) -> void:
	slap_open = false
	slap_collect.clear()
	slap_duel.clear()
	slap_collect_timer.stop()
	slap_duel_timer.stop()
	settle_timer.stop()
	effect_reveal_timer.stop()
	effect_reveal_deadline_ms = 0
	final_settle_pending = false
	final_settle_deadline_ms = 0
	_deferred_settle = Callable()
	phase = Phase.GAME_OVER
	var others: Array[int] = []
	for seat in _alive_order():
		if int(seat) != failed_seat:
			others.append(int(seat))
	var joker_bonus: Dictionary = {}
	for seat in others:
		if _is_relic_owner(seat, Relics.JOKER_TRANSFORM_ID):
			joker_bonus[seat] = true
	var ranking := ScoreSystem.calculate_ranking(players, cards, others, joker_bonus, _relic_score_mods())
	var rewards: Dictionary = _settle_rewards(ranking, [failed_seat])
	var winners: Array[int] = []
	if not ranking.is_empty():
		for entry in ranking:
			if _same_score(entry, ranking[0]):
				winners.append(int(entry.id))
	var penalized: Array = [failed_seat]
	var failed_name: String = players.get(failed_seat, {}).get("name", "玩家")
	_add_log("%s 手牌超过 %d 张，判定失败。" % [failed_name, KongRules.MAX_HAND_CARDS])
	run_state["prev_winners"] = winners.duplicate()
	last_result = {
		"reason": "%s 手牌超过 %d 张，判定失败。" % [failed_name, KongRules.MAX_HAND_CARDS],
		"ranking": ranking,
		"winners": winners,
		"penalized": penalized,
		"failed_hand": failed_seat,
		"rewards": rewards,
	}
	for entry in winners:
		players[entry].wins = int(players[entry].get("wins", 0)) + 1
	if _series_finished():
		last_result["series"] = {"finished": true, "ranking": SeriesRanking.final_ranking(players, turn_order)}
	_broadcast_sfx("winner:%d" % (randi() % WINNER_SFX_COUNT))
	_broadcast_state()
	# R-07 超限结束同样要启动"结算→商店"自动推进，否则会卡在结算进不了商店。
	if not last_result.get("ranking", []).is_empty() and not _series_finished():
		_start_series_timer()

func _player_snapshot(seat: int, reveal_all: bool, viewer_id := 0, peek_slots: Array[int] = []) -> Dictionary:
	return HiddenInfo._player_snapshot(self, seat, reveal_all, viewer_id, peek_slots)

func _snapshot_for(viewer_id: int) -> Dictionary:
	return HiddenInfo.snapshot_for(self, viewer_id)

func _phase_name() -> String:
	return HiddenInfo._phase_name(phase)

## 大厅快照。viewer_seat 用于下发"你是几号座位"（your_id）；-1 表示不指定。
func _lobby_snapshot(viewer_seat := -1) -> Dictionary:
	var entries: Array = []
	for seat in turn_order:
		entries.append({
			"id": seat,
			"name": players[seat].name,
			"ready": bool(players[seat].get("ready", false)),
		})
	return {
		"players": entries,
		"host_id": host_seat,
		"room_host": host_seat,
		"your_id": viewer_seat,
		"room_code": room_code,
		"min_players": KongRules.MIN_PLAYERS,
		"max_players": KongRules.MAX_PLAYERS,
		"match_limit": int(run_state.get("match_limit", KongRules.DEFAULT_MATCH_LIMIT)),
		"effect_mode": str(run_state.get("effect_mode", "normal")),
		"fixed_effect": str(run_state.get("fixed_effect", "")),
		"shop_enabled": bool(run_state.get("shop_enabled", true)),
		"start_health": int(run_state.get("start_health", KongRules.START_HEALTH)),
		"start_currency": int(run_state.get("start_currency", KongRules.START_CURRENCY)),
		"shop_price": int(run_state.get("shop_price", Relics.RELIC_PRICE)),
	}

## 逐 peer 下发大厅快照（含各自 your_id）；离线（peer<=0）跳过。
func _broadcast_lobby() -> void:
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue
		var snap := _lobby_snapshot(int(seat))
		if peer == 1:
			_receive_lobby(snap)
		else:
			receive_lobby.rpc_id(peer, snap)

## ===== 大厅：准备（服务器权威）=====
func request_set_ready(on: bool) -> void:
	if multiplayer.is_server():
		_server_set_ready(_peer_to_seat(1), on)
	else:
		server_set_ready.rpc_id(1, on)

@rpc("any_peer", "reliable")
func server_set_ready(on: bool) -> void:
	if multiplayer.is_server():
		_server_set_ready(_peer_to_seat(multiplayer.get_remote_sender_id()), on)

## 仅 LOBBY 生效；写座位 ready 并广播 lobby。
func _server_set_ready(sender: int, on: bool) -> void:
	if phase != Phase.LOBBY or not players.has(sender):
		return
	players[sender].ready = on
	_broadcast_lobby()

## 房主修改系列赛局数（LOBBY 同步；其他客户端通过 lobby 快照看到）。
func request_set_match_limit(limit: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_set_match_limit(_peer_to_seat(1), limit, action_id)
	else:
		server_set_match_limit.rpc_id(1, limit, action_id)

@rpc("any_peer", "reliable")
func server_set_match_limit(limit: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_set_match_limit(_peer_to_seat(multiplayer.get_remote_sender_id()), limit, action_id)

func _server_set_match_limit(sender: int, limit: int, action_id := "") -> void:
	if phase != Phase.LOBBY or not players.has(sender):
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	run_state["match_limit"] = clampi(limit, KongRules.MIN_MATCH_LIMIT, KongRules.MAX_MATCH_LIMIT)
	_broadcast_lobby()

## 房主修改玩法设置：效果模式（normal/random/fixed + fixed 特效 id；系列赛级）。
func request_set_effect_mode(mode: String, effect_id := "", action_id := "") -> void:
	if multiplayer.is_server():
		_server_set_effect_mode(_peer_to_seat(1), mode, effect_id, action_id)
	else:
		server_set_effect_mode.rpc_id(1, mode, effect_id, action_id)

@rpc("any_peer", "reliable")
func server_set_effect_mode(mode: String, effect_id: String, action_id: String) -> void:
	if multiplayer.is_server():
		_server_set_effect_mode(_peer_to_seat(multiplayer.get_remote_sender_id()), mode, effect_id, action_id)

func _server_set_effect_mode(sender: int, mode: String, effect_id: String, action_id := "") -> void:
	if phase != Phase.LOBBY or not players.has(sender):
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	var m := str(mode)
	if m != "normal" and m != "random" and m != "fixed":
		_reject(sender, RejectCode.INVALID_SETTING, action_id)
		return
	if m == "fixed":
		var fx := str(effect_id)
		# 指定特效仅限实际特效之一（none == 普通模式，不作选项）。
		if fx == "none" or not TURN_EFFECT_IDS.has(fx):
			_reject(sender, RejectCode.INVALID_SETTING, action_id)
			return
		run_state["fixed_effect"] = fx
		run_state["effect_mode"] = m
	else:
		run_state["effect_mode"] = m
	_broadcast_lobby()

## 房主开关商店（系列赛级；关闭后非把末结算直接开下一局）。
func request_set_shop_enabled(on: bool, action_id := "") -> void:
	if multiplayer.is_server():
		_server_set_shop_enabled(_peer_to_seat(1), on, action_id)
	else:
		server_set_shop_enabled.rpc_id(1, on, action_id)

@rpc("any_peer", "reliable")
func server_set_shop_enabled(on: bool, action_id: String) -> void:
	if multiplayer.is_server():
		_server_set_shop_enabled(_peer_to_seat(multiplayer.get_remote_sender_id()), on, action_id)

func _server_set_shop_enabled(sender: int, on: bool, action_id := "") -> void:
	if phase != Phase.LOBBY or not players.has(sender):
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	run_state["shop_enabled"] = bool(on)
	_broadcast_lobby()

## 房主修改对局详情（系列赛级）：初始生命/初始金钱/商店基础物价。
func request_set_match_options(start_health: int, start_currency: int, shop_price: int, action_id := "") -> void:
	if multiplayer.is_server():
		_server_set_match_options(_peer_to_seat(1), start_health, start_currency, shop_price, action_id)
	else:
		server_set_match_options.rpc_id(1, start_health, start_currency, shop_price, action_id)

@rpc("any_peer", "reliable")
func server_set_match_options(start_health: int, start_currency: int, shop_price: int, action_id: String) -> void:
	if multiplayer.is_server():
		_server_set_match_options(_peer_to_seat(multiplayer.get_remote_sender_id()), start_health, start_currency, shop_price, action_id)

func _server_set_match_options(sender: int, start_health: int, start_currency: int, shop_price: int, action_id := "") -> void:
	if phase != Phase.LOBBY or not players.has(sender):
		return
	if sender != host_seat:
		_reject(sender, RejectCode.NOT_HOST, action_id)
		return
	if not _check_action_id(sender, action_id):
		_reject(sender, RejectCode.DUPLICATE_OR_EXPIRED_ACTION, action_id)
		return
	run_state["start_health"] = clampi(start_health, 1, 10)
	run_state["start_currency"] = clampi(start_currency, 0, 9999)
	run_state["shop_price"] = clampi(shop_price, 5, 500)
	_broadcast_lobby()

func _broadcast_state() -> void:
	state_revision += 1
	var by_peer: Dictionary = {}
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue  # 离线玩家不广播
		by_peer[peer] = _snapshot_for(int(seat))
	for peer in by_peer:
		if peer == 1:
			_receive_state.call_deferred(by_peer[peer])
		else:
			receive_state.rpc_id(peer, by_peer[peer])

func _broadcast_abort(code: int, message := "") -> void:
	if message.is_empty():
		message = _reject_code_message(code)
	match_aborted.emit(code, message)
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer > 1:
			receive_match_aborted.rpc_id(peer, code, message)

func _send_reveal(seat: int, title: String, revealed_cards: Array, target: Dictionary = {}) -> void:
	if peek != null:
		peek.send_reveal(seat, title, revealed_cards, target)
	else:
		_receive_reveal(title, revealed_cards, target)

## 广播交换动画事件到所有玩家（在 _broadcast_state 之前调用，保证 client 先用旧布局定位）。
func _broadcast_exchange(data: Dictionary) -> void:
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue
		if peer == 1:
			_receive_exchange_animated(data)
		else:
			receive_exchange_animated.rpc_id(peer, data)

## 道具卡使用事件：使用后卡面公开，所有客户端弹出贴牌成功样式提示。
func _broadcast_item_card_used(data: Dictionary) -> void:
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue
		if peer == 1:
			_receive_item_card_used(data)
		else:
			receive_item_card_used.rpc_id(peer, data)

## 6 效果触发：广播触发的牌（6 / 红 Joker）+ 触发者，供右侧成功 UI 展示。
func _broadcast_effect_trigger(actor: int, card_id: String) -> void:
	if not cards.has(card_id):
		return
	_broadcast_exchange({"kind": "effect_trigger", "actor": actor,
		"card": _card_public(card_id), "effect": turn_effect_id})

## 广播音效事件到所有玩家（服务器权威发出，客户端各自在本地播放对应音效）。
## kind 约定：`bell`（Kongbaya 铃铛）/ `winner`（结算胜利声）。不携带具体音频资源，客户端自行映射。
func _broadcast_sfx(kind: String) -> void:
	for seat in players.keys():
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue
		if peer == 1:
			_receive_sfx(kind)
		else:
			receive_play_sfx.rpc_id(peer, kind)

func _receive_sfx(kind: String) -> void:
	sfx_played.emit(kind)

## 广播查看高亮事件给除 viewer 外的所有玩家（不含牌面，仅标记被查看牌的位置）。
func _broadcast_peek_highlight(viewer: int, data: Dictionary) -> void:
	print("[peek_glow] server broadcast viewer=%d -> %s" % [viewer, str(data)])
	for seat in players.keys():
		if int(seat) == viewer:
			continue
		var peer := int(players[seat].peer_id)
		if peer <= 0:
			continue
		if peer == 1:
			_receive_peek_highlight(data)
		else:
			receive_peek_highlight.rpc_id(peer, data)

func _send_toast(seat: int, message: String) -> void:
	var peer := int(players.get(seat, {}).get("peer_id", 0))
	if peer <= 0:
		return
	if peer == 1:
		toast_received.emit(message)
	else:
		receive_toast.rpc_id(peer, message)

func _add_log(message: String) -> void:
	event_log.push_front(message)
	if event_log.size() > 6:
		event_log.pop_back()

func _receive_lobby(lobby: Dictionary) -> void:
	lobby_updated.emit(lobby)

func _receive_state(snapshot: Dictionary) -> void:
	var revision := int(snapshot.get("state_revision", -1))
	if revision <= last_seen_revision:
		return
	last_seen_revision = revision
	state_updated.emit(snapshot)

func _receive_reveal(title: String, revealed_cards: Array, target: Dictionary = {}) -> void:
	private_reveal_received.emit(title, revealed_cards, target)

func _receive_registered(token: String) -> void:
	_registered_token = token
	registered_token_received.emit(token)

func _receive_resume_hand(hand: Array, pending: Dictionary) -> void:
	resume_hand_received.emit(hand, pending)

func _receive_exchange_animated(data: Dictionary) -> void:
	card_exchange_animated.emit(data)

func _receive_peek_highlight(data: Dictionary) -> void:
	peek_highlighted.emit(data)

func _receive_item_card_used(data: Dictionary) -> void:
	item_card_used.emit(data)

@rpc("authority", "call_remote", "reliable")
func receive_lobby(lobby: Dictionary) -> void:
	_receive_lobby(lobby)

@rpc("authority", "call_remote", "reliable")
func receive_state(snapshot: Dictionary) -> void:
	_receive_state(snapshot)

@rpc("authority", "call_remote", "reliable")
func receive_reveal(title: String, revealed_cards: Array, target: Dictionary = {}) -> void:
	_receive_reveal(title, revealed_cards, target)

@rpc("authority", "call_remote", "reliable")
func receive_exchange_animated(data: Dictionary) -> void:
	_receive_exchange_animated(data)

@rpc("authority", "call_remote", "reliable")
func receive_peek_highlight(data: Dictionary) -> void:
	_receive_peek_highlight(data)

@rpc("authority", "call_remote", "reliable")
func receive_item_card_used(data: Dictionary) -> void:
	_receive_item_card_used(data)

@rpc("authority", "call_remote", "reliable")
func receive_toast(message: String) -> void:
	toast_received.emit(message)

## 表现层事件：当前玩家已点“用能力”（尚未选目标）。只用于客户端把大牌飞到弃牌堆并显示眼睛，
## 不改变 pending/规则/快照；非法来源/阶段直接忽略。
func request_ability_start() -> void:
	if multiplayer.is_server():
		_server_ability_start(_peer_to_seat(1))
	else:
		server_ability_start.rpc_id(1)

@rpc("any_peer", "reliable")
func server_ability_start() -> void:
	if multiplayer.is_server():
		_server_ability_start(_peer_to_seat(multiplayer.get_remote_sender_id()))

func _server_ability_start(sender: int) -> void:
	if phase != Phase.TURN_DECISION or sender != current_player_id:
		return
	if pending_draw.is_empty() or str(pending_draw.get("source", "")) != "draw":
		return
	var rank := str(cards.get(str(pending_draw.get("card_id", "")), {}).get("rank", ""))
	if str(pending_draw.get("granted_ability", "")).is_empty() and not KongRules.has_ability(rank):
		return
	_broadcast_ability_start(sender)

func _broadcast_ability_start(seat: int) -> void:
	for pid in players.keys():
		var peer := int(players[pid].peer_id)
		if peer <= 0:
			continue
		if peer == 1:
			_receive_ability_start(seat)
		else:
			receive_ability_start.rpc_id(peer, seat)

func _receive_ability_start(seat: int) -> void:
	ability_start_received.emit(seat)

@rpc("authority", "call_remote", "reliable")
func receive_ability_start(seat: int) -> void:
	ability_start_received.emit(seat)

## 服务器广播的音效事件（kind: bell/winner），客户端据此播放本地音效。
@rpc("authority", "call_remote", "reliable")
func receive_play_sfx(kind: String) -> void:
	sfx_played.emit(kind)

## 服务器把玩家身份 token 发给刚注册的玩家（仅本人），用于断线后重连认领座位。
@rpc("authority", "call_remote", "reliable")
func receive_registered(token: String) -> void:
	_registered_token = token
	registered_token_received.emit(token)

## 服务器重连时把本人手牌面 + 待处理牌定向发回（仅本人）。
@rpc("authority", "call_remote", "reliable")
func receive_resume_hand(hand: Array, pending: Dictionary) -> void:
	resume_hand_received.emit(hand, pending)

@rpc("authority", "call_remote", "reliable")
func receive_rejected(code: int, _action_id: String, message: String) -> void:
	command_rejected.emit(code, message)

@rpc("authority", "call_remote", "reliable")
func receive_match_aborted(code: int, message: String) -> void:
	# 对局中止后 state_revision 从 0 重新计数，客户端必须重置去重水位线，
	# 否则新一局所有快照（revision 从 1 起）都会被误判为旧包丢弃，UI 卡在大厅。
	last_seen_revision = -1
	match_aborted.emit(code, message)

## ===== 注视（纯表现层，不入快照）=====
## 客户端把本机相机的世界注视点（gaze target，相机射线固定距离处）上报服务器；服务器校验
## 发送者后广播给其他客户端，使每席机器人眼睛跟随其“主人”自己的鼠标/相机（而非本机）。
## 低频率、允许丢弃无妨；不参与规则/判定。

@rpc("any_peer", "call_remote", "reliable")
func server_look(target: Vector3, zoom: bool, talking: bool, nose := Vector3.ZERO, arm_up := false) -> void:
	var seat := _peer_to_seat(multiplayer.get_remote_sender_id())
	if seat < 0:
		return
	_apply_look(seat, target, zoom, talking, nose, arm_up)

## 服务器权威应用注视：记录本机 remote_looks/remote_zoom/remote_talk/remote_nose 并转发（房主本人经此路径）。
func _apply_look(seat: int, target: Vector3, zoom := false, talking := false, nose := Vector3.ZERO, arm_up := false) -> void:
	if not target.is_finite():
		return
	var n := nose if nose.is_finite() else Vector3.ZERO
	remote_looks[seat] = target
	remote_zoom[seat] = zoom
	remote_talk[seat] = talking
	remote_arm[seat] = arm_up
	remote_nose[seat] = n
	for s in players.keys():
		var peer := int(players[s].peer_id)
		if peer > 1:
			receive_look.rpc_id(peer, seat, target, zoom, talking, n, arm_up)

@rpc("authority", "call_remote", "reliable")
func receive_look(seat: int, target: Vector3, zoom: bool, talking: bool, nose := Vector3.ZERO, arm_up := false) -> void:
	remote_looks[seat] = target
	remote_zoom[seat] = zoom
	remote_talk[seat] = talking
	remote_arm[seat] = arm_up
	remote_nose[seat] = nose if nose.is_finite() else Vector3.ZERO

## ===== 桌面标记（纯表现层，不入快照）=====
@rpc("any_peer", "call_remote", "reliable")
func server_mark(pos: Vector3, style: String, icon: String, text: String) -> void:
	var seat := _peer_to_seat(multiplayer.get_remote_sender_id())
	if seat < 0:
		return
	_apply_mark(seat, pos, style, icon, text)

## 服务器权威应用标记：本地发信号（房主可见）+ 转发给其他客户端。
func _apply_mark(seat: int, pos: Vector3, style: String, icon: String, text: String) -> void:
	if not pos.is_finite():
		return
	mark_placed.emit(seat, pos, style, icon, text)
	for s in players.keys():
		var peer := int(players[s].peer_id)
		if peer > 1:
			receive_mark.rpc_id(peer, seat, pos, style, icon, text)

@rpc("authority", "call_remote", "reliable")
func receive_mark(seat: int, pos: Vector3, style: String, icon: String, text: String) -> void:
	mark_placed.emit(seat, pos, style, icon, text)

## ===== 表情（纯表现层，不入快照）=====
@rpc("any_peer", "call_remote", "reliable")
func server_emote(index: int) -> void:
	var seat := _peer_to_seat(multiplayer.get_remote_sender_id())
	if seat < 0:
		return
	_apply_emote(seat, index)

## 服务器权威应用表情：本地发信号（房主可见）+ 转发给其他客户端。
func _apply_emote(seat: int, index: int) -> void:
	emote_played.emit(seat, index)
	for s in players.keys():
		var peer := int(players[s].peer_id)
		if peer > 1:
			receive_emote.rpc_id(peer, seat, index)

@rpc("authority", "call_remote", "reliable")
func receive_emote(seat: int, index: int) -> void:
	emote_played.emit(seat, index)
