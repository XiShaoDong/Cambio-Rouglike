extends Node
## headless 单元测试：减分计纯逻辑 + 服务器累加 + 快照 + 按铃门槛 + ActionModel。

var failures := 0
var checks := 0

func _ready() -> void:
	GameState.turn_effect_rules_enabled = false
	GameState.reduction_gate_enabled = true
	_test_pure()
	_test_server()
	_test_snapshot()
	_test_action_model()
	var status: String = " (FAILURES!)" if failures > 0 else ""
	print("=== REDUCTION RESULT: %d/%d passed%s ===" % [checks - failures, checks, status])
	get_tree().quit(1 if failures > 0 else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _open3() -> void:
	GameState._reset_match()
	GameState._add_player(1, "A")
	GameState._add_player(2, "B")
	GameState._add_player(3, "C")
	GameState._server_start_match(0)
	GameState._server_initial_ready(0)
	GameState._server_initial_ready(1)
	GameState._server_initial_ready(2)

func _test_pure() -> void:
	_check("阈值=8", ReductionSystem.THRESHOLD == 8)
	_check("自贴=3", ReductionSystem.slap_points(true) == 3)
	_check("贴他人=6", ReductionSystem.slap_points(false) == 6)
	_check("换牌10→7 降分3", ReductionSystem.replace_points(10, 7) == 3)
	_check("换牌7→10 更差0", ReductionSystem.replace_points(7, 10) == 0)
	_check("换牌10→10 平0", ReductionSystem.replace_points(10, 10) == 0)
	_check("换牌K(-1)→0 降分1", ReductionSystem.replace_points(-1, 0) == 0)
	_check("门槛7不可", not ReductionSystem.can_ring(7))
	_check("门槛8可", ReductionSystem.can_ring(8))
	_check("进度4/8=0.5", is_equal_approx(ReductionSystem.fraction(4), 0.5))
	_check("24段满=24", ReductionSystem.dashes_lit(8, 24) == 24)
	_check("24段4/8=12", ReductionSystem.dashes_lit(4, 24) == 12)
	var incs := ReductionSystem.increases({0: 2, 1: 5}, [
		{"id": 0, "reduction": 5}, {"id": 1, "reduction": 5}, {"id": 2, "reduction": 3}])
	var got := {}
	for inc in incs:
		got[int(inc.seat)] = int(inc.amount)
	_check("增量检测(seat0+3, seat2+3)", got.size() == 2 and int(got.get(0, 0)) == 3 and int(got.get(2, 0)) == 3)

func _test_server() -> void:
	_open3()
	GameState.player_reduction.clear()
	GameState._add_reduction(0, 4)
	_check("累加减分=4", int(GameState.player_reduction.get(0, 0)) == 4)
	GameState._add_reduction(0, 0)
	_check("加0不变", int(GameState.player_reduction.get(0, 0)) == 4)
	GameState._award_slap_reduction(0, 0)
	_check("自贴+3→7", int(GameState.player_reduction.get(0, 0)) == 7)
	GameState._award_slap_reduction(1, 0)
	_check("贴他人+6→6", int(GameState.player_reduction.get(1, 0)) == 6)
	var out_cid := "r_out_10"; GameState.cards[out_cid] = {"id": out_cid, "rank": "10", "suit": "♠", "value": 10}
	var in_cid := "r_in_7"; GameState.cards[in_cid] = {"id": in_cid, "rank": "7", "suit": "♠", "value": 7}
	GameState._award_replace_reduction(1, out_cid, in_cid)
	_check("换牌10→7 加3 (6→9)", int(GameState.player_reduction.get(1, 0)) == 9)
	var out2 := "r_out_5"; GameState.cards[out2] = {"id": out2, "rank": "5", "suit": "♠", "value": 5}
	var in2 := "r_in_9"; GameState.cards[in2] = {"id": in2, "rank": "9", "suit": "♠", "value": 9}
	GameState._award_replace_reduction(1, out2, in2)
	_check("换更差(5→9)不加分", int(GameState.player_reduction.get(1, 0)) == 9)

	# 每局重置
	GameState.player_reduction[0] = 5
	GameState._reset_match()
	_check("重置对局清空减分", int(GameState.player_reduction.get(0, 0)) == 0)

	# 按铃门槛（服务器权威）
	_open3()
	GameState.player_reduction.clear()
	GameState.kong_caller = -1
	GameState.player_reduction[0] = 7
	GameState.kongbaya.declare(0, "")
	_check("减分7不能按铃", GameState.kong_caller == -1)
	GameState.kong_caller = -1
	GameState.player_reduction[0] = 8
	GameState.kongbaya.declare(0, "")
	_check("减分8可按铃（kong_caller=0）", GameState.kong_caller == 0)

func _test_snapshot() -> void:
	_open3()
	GameState.player_reduction.clear()
	GameState.player_reduction[0] = 5
	var snap: Dictionary = GameState._snapshot_for(0)
	_check("快照含门槛=8", int(snap.get("reduction_threshold", 0)) == 8)
	var red_ok := false
	for p in snap.players:
		if int(p.get("id", -1)) == 0:
			red_ok = int(p.get("reduction", -1)) == 5
	_check("快照玩家含减分=5", red_ok)

func _test_action_model() -> void:
	_check("无门槛字段→不门控", ActionModel.kongbaya_available({"phase": 2, "viewer_id": 0, "current_player": 0}))
	var gated := {"phase": 2, "viewer_id": 0, "current_player": 0, "kong_caller": -1,
		"reduction_threshold": 8, "players": [{"id": 0, "reduction": 5}]}
	_check("减分5→不可按铃", not ActionModel.kongbaya_available(gated))
	_check("进度5/8=0.625", is_equal_approx(ActionModel.bell_ring_progress(gated), 0.625))
	gated["players"][0]["reduction"] = 8
	_check("减分8→可按铃", ActionModel.kongbaya_available(gated))
	_check("进度满=1.0", is_equal_approx(ActionModel.bell_ring_progress(gated), 1.0))
