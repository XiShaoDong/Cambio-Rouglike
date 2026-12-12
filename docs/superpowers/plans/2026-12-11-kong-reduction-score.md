# KONG 减分计 + 按铃门槛 实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development (recommended) or superpowers:executing-plans。步骤用 `- [ ]` 勾选跟踪。

**Goal:** 新增公开的"减分"指标（自贴+3/贴他人+6/换牌+旧牌分），按铃门槛改为此指标 ≥8，并在 3D/2D 表现层显示（铃铛环、头顶面板、右下角记分器、+N 飞入）。

**Architecture:** 纯逻辑放 `ReductionSystem`（静态函数，可 headless 测）；服务器权威在 `GameState` 累加（每局重置），经 `HiddenInfo` 公开下发 `players[].reduction` + `reduction_threshold`；`ActionModel` 增加门槛与进度纯函数；UI 只读快照。

**Tech Stack:** Godot 4.6 / GDScript；headless 测试（`--headless --path . res://tests/xxx.tscn`）。

## Global Constraints
- 不改 `Phase` 枚举值、既有 `request_*` 语义、隐私快照（未知牌永不进公开字段）。
- 减分**只增不减、每局重置、公开**；不参与贴牌先后裁决。
- 换牌计分（v1 简化）：计**被换掉的旧牌**公开分值（`max(value,0)`），**不追踪"是否看过"**（旧牌进弃牌堆即公开，零泄漏；后续可升级为记忆追踪）。
- 门槛阈值 `8`；无 `reduction_threshold` 字段的旧/测试快照**不门控**（保 `verify_actions` 兼容）。
- 每次改动跑 `verify_reduction` + 相关既有测试；不启动 GUI。

---

### Task 1: 纯逻辑 `ReductionSystem`

**Files:**
- Create: `scripts/core/reduction_system.gd`
- Test: `tests/verify_reduction.gd`, `tests/verify_reduction.tscn`

**Interfaces (Produces):**
- `ReductionSystem.THRESHOLD: int = 8`
- `ReductionSystem.slap_points(target_is_self: bool) -> int`
- `ReductionSystem.replace_points(outgoing_value: int) -> int`
- `ReductionSystem.can_ring(reduction: int) -> bool`
- `ReductionSystem.fraction(reduction: int) -> float`
- `ReductionSystem.dashes_lit(reduction: int, total: int) -> int`

- [ ] **Step 1: 写失败测试** `tests/verify_reduction.gd`（片段）

```gdscript
extends Node
var failures := 0
var checks := 0
func _ready() -> void:
	_test_pure()
	_test_server()
	print("=== REDUCTION RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)
func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else: failures += 1; printerr("[FAIL] " + name)

func _test_pure() -> void:
	_check("阈值=8", ReductionSystem.THRESHOLD == 8)
	_check("自贴=3", ReductionSystem.slap_points(true) == 3)
	_check("贴他人=6", ReductionSystem.slap_points(false) == 6)
	_check("换牌旧牌10→10", ReductionSystem.replace_points(10) == 10)
	_check("换牌K(-1)→0", ReductionSystem.replace_points(-1) == 0)
	_check("门槛7不可", not ReductionSystem.can_ring(7))
	_check("门槛8可", ReductionSystem.can_ring(8))
	_check("进度4/8=0.5", is_equal_approx(ReductionSystem.fraction(4), 0.5))
	_check("24段满=24", ReductionSystem.dashes_lit(8, 24) == 24)
	_check("4/8 24段=12", ReductionSystem.dashes_lit(4, 24) == 12)
```

- [ ] **Step 2: 跑测试确认失败**：`... --headless --path . res://tests/verify_reduction.tscn` → 报 `ReductionSystem` 未定义。
- [ ] **Step 3: 实现** `scripts/core/reduction_system.gd`

```gdscript
class_name ReductionSystem
extends RefCounted
## 「减分」纯逻辑：操作驱动的公开计分（每局重置）+ 按铃门槛。

const THRESHOLD := 8
const SELF_SLAP_POINTS := 3
const OTHER_SLAP_POINTS := 6

static func slap_points(target_is_self: bool) -> int:
	return SELF_SLAP_POINTS if target_is_self else OTHER_SLAP_POINTS

static func replace_points(outgoing_value: int) -> int:
	return maxi(outgoing_value, 0)

static func can_ring(reduction: int) -> bool:
	return reduction >= THRESHOLD

static func fraction(reduction: int) -> float:
	return clampf(float(reduction) / float(THRESHOLD), 0.0, 1.0)

static func dashes_lit(reduction: int, total_dashes: int) -> int:
	return int(round(float(total_dashes) * fraction(reduction)))
```

- [ ] **Step 4: 跑测试通过**（`_test_server` 暂空或后续 Task 补）。
- [ ] **Step 5: 提交**（`feat: add reduction score pure logic`）。

---

### Task 2: 服务器权威累加 + 按铃门槛

**Files:**
- Modify: `scripts/core/game_state.gd`（新增 `player_reduction` 变量、重置、`_add_reduction`/`_award_*`、`_server_replace` 接线、`RejectCode.INSUFFICIENT_REDUCTION`）
- Modify: `scripts/core/slap_system.gd`（`_resolve_correct_slap` 记分）
- Modify: `scripts/core/kongbaya_system.gd`（`declare` 加门槛）
- Test: `tests/verify_reduction.gd`（`_test_server`）

**Interfaces (Produces):** `GameState.player_reduction: Dictionary`（seat→int）；`GameState._add_reduction(seat:int, amount:int)`；`KongbayaSystem.declare` 在减分不足时 `RejectCode.INSUFFICIENT_REDUCTION`。

- [ ] **Step 1: 测试片段**（追加 `_test_server`）

```gdscript
func _test_server() -> void:
	GameState._reset_match()
	GameState._add_player(1, "A")
	GameState._add_player(2, "B")
	GameState.player_reduction.clear()
	GameState._add_reduction(0, 4)
	_check("累加减分", int(GameState.player_reduction.get(0, 0)) == 4)
	GameState._add_reduction(0, 0)
	_check("加0不变", int(GameState.player_reduction.get(0, 0)) == 4)
	GameState._award_slap_reduction(0, 0)
	_check("自贴记分+3", int(GameState.player_reduction.get(0, 0)) == 7)
	GameState._award_slap_reduction(1, 0)
	_check("贴他人记分+6", int(GameState.player_reduction.get(1, 0)) == 6)
	# 换牌：旧牌公开值
	var cid := "r_test_10"
	GameState.cards[cid] = {"id": cid, "rank": "10", "suit": "♠", "value": 10}
	GameState._award_replace_reduction(1, cid)
	_check("换牌旧牌10→+10", int(GameState.player_reduction.get(1, 0)) == 16)
	# 门槛：不足不可按，达到可按
	GameState._reset_match()
	GameState._add_player(1, "A"); GameState._add_player(2, "B")
	GameState.player_reduction.clear()
	GameState.phase = GameState.Phase.TURN_DRAW
	GameState.current_player_id = 0
	GameState.kong_caller = -1
	GameState.player_reduction[0] = 7
	GameState.kongbaya.declare(0, "")
	_check("减分7不能按铃", GameState.kong_caller == -1)
	GameState.kong_caller = -1
	GameState.player_reduction[0] = 8
	GameState.kongbaya.declare(0, "")
	_check("减分8可按铃", GameState.kong_caller == 0)
```

- [ ] **Step 2: 跑测试确认失败**（`player_reduction` 未定义）。
- [ ] **Step 3: 实现**
  - `game_state.gd` 变量（放 `var kong_caller` 附近）：`var player_reduction := {}  # seat -> int（本局减分，公开；每局重置）`
  - `_deal_new_match()` 清理段加 `player_reduction.clear()`。
  - 新增（放 `_add_log` 附近）：
```gdscript
func _add_reduction(seat: int, amount: int) -> void:
	if amount <= 0:
		return
	player_reduction[seat] = int(player_reduction.get(seat, 0)) + amount

func _award_slap_reduction(sender: int, target_player: int) -> void:
	_add_reduction(sender, ReductionSystem.slap_points(target_player == sender))

func _award_replace_reduction(sender: int, outgoing_card_id: String) -> void:
	if not cards.has(outgoing_card_id):
		return
	_add_reduction(sender, ReductionSystem.replace_points(int(cards[outgoing_card_id].get("value", 0))))
```
  - `_server_replace`：在 `var outgoing: String = players[sender].cards[slot]` 之后、`_discard(outgoing)` 之前插入 `_award_replace_reduction(sender, outgoing)`。
  - `RejectCode` 末尾加 `INSUFFICIENT_REDUCTION,`（不位移既有值）。
  - `slap_system.gd` `_resolve_correct_slap` 开头加 `game._award_slap_reduction(sender, target_player)`。
  - `kongbaya_system.gd` `declare` 在 `_check_action_id` 通过后、`game.kong_caller = sender` 前加：
```gdscript
	if int(game.player_reduction.get(sender, 0)) < ReductionSystem.THRESHOLD:
		game._reject(sender, game.RejectCode.INSUFFICIENT_REDUCTION, action_id)
		return
```
- [ ] **Step 4: 跑测试通过**。
- [ ] **Step 5: 提交**（`feat: server-authoritative reduction + bell gate`）。

---

### Task 3: 快照 + ActionModel 门槛/进度

**Files:**
- Modify: `scripts/core/hidden_info.gd`（`_player_snapshot` 返回加 `reduction`；顶层加 `reduction_threshold`）
- Modify: `scripts/ui/action_model.gd`（`kongbaya_available` 门控；新增 `bell_ring_progress`、`_viewer_reduction`、`can_ring_reduction`）
- Test: `tests/verify_reduction.gd` 末尾加断言

- [ ] **Step 1: 测试片段**
```gdscript
	# 快照公开减分与阈值
	GameState._reset_match()
	GameState._add_player(1, "A")
	GameState.player_reduction[0] = 5
	var snap: Dictionary = GameState._snapshot_for(0)
	_check("快照含门槛=8", int(snap.get("reduction_threshold", 0)) == 8)
	var red_ok := false
	for p in snap.players:
		if int(p.id) == 0: red_ok = int(p.get("reduction", -1)) == 5
	_check("快照玩家含减分", red_ok)
	# ActionModel
	_check("无门槛字段→不门控", ActionModel.kongbaya_available({"phase": 2, "viewer_id": 0, "current_player": 0}))
	var gated := {"phase": 2, "viewer_id": 0, "current_player": 0, "kong_caller": -1, "reduction_threshold": 8,
		"players": [{"id": 0, "reduction": 5}]}
	_check("减分5→不可按铃", not ActionModel.kongbaya_available(gated))
	gated.players[0].reduction = 8
	_check("减分8→可按铃", ActionModel.kongbaya_available(gated))
	_check("进度5/8=0.625", is_equal_approx(ActionModel.bell_ring_progress(gated), 0.625))
```
- [ ] **Step 2: 跑测试确认失败**。
- [ ] **Step 3: 实现**
  - `hidden_info._player_snapshot` 返回字典加 `"reduction": int(state.player_reduction.get(seat, 0)),`。
  - `hidden_info.snapshot_for` 顶层加 `"reduction_threshold": ReductionSystem.THRESHOLD,`。
  - `action_model.gd`：
```gdscript
static func _viewer_reduction(state: Dictionary) -> int:
	var vid := int(state.get("viewer_id", -1))
	for p in state.get("players", []):
		if int(p.get("id", -1)) == vid:
			return int(p.get("reduction", 0))
	return 0

static func can_ring_reduction(state: Dictionary) -> bool:
	if not state.has("reduction_threshold"):
		return true
	return _viewer_reduction(state) >= int(state.get("reduction_threshold", ReductionSystem.THRESHOLD))

static func bell_ring_progress(state: Dictionary) -> float:
	if not state.has("reduction_threshold"):
		return 1.0
	var th := int(state.get("reduction_threshold", ReductionSystem.THRESHOLD))
	if th <= 0:
		return 1.0
	return clampf(float(_viewer_reduction(state)) / float(th), 0.0, 1.0)
```
  并把 `kongbaya_available` 改为：在 `kong_caller` 判断后加 `if not can_ring_reduction(state): return false`（放在 `return draw_available(state)` 之前）。
- [ ] **Step 4: 跑测试通过 + 跑 `verify_actions` 确认不回归**。
- [ ] **Step 5: 提交**（`feat: expose reduction in snapshot + gate action model`）。

---

### Task 4: 3D 表现（铃铛进度环 + 头顶面板圆环 + 右下角记分器 + +N 飞入）

**Files:**
- Modify: `scripts/ui/table3d_view.gd`（`_bell_ring_refresh` 按 `ActionModel.bell_ring_progress` 分段着色；头顶 StatPanel 传 `reduction`）
- Modify: `scripts/ui/player_stat_panel.gd`（`set_data` 增 `reduction, threshold`；第三格渲染 8 段圆环替代牌数）
- Modify: `scripts/ui/main.gd`（铃铛 hover 文案；`+N` 飞入：在 slap/replace 事件后按快照 delta 飘字到记分位）
- Test: `tests/verify_table3d.gd`（铃铛环点亮段数）、`tests/verify_stat_panel.gd`（面板含减分圆环数据）

**Interfaces (Consumes):** `ActionModel.bell_ring_progress(state)`、快照 `players[].reduction` / `reduction_threshold`。
- [ ] Step 1: 在 `verify_table3d`/`verify_stat_panel` 加断言（环段数、面板 reduction 数据）。
- [ ] Step 2-4: 实现（铃铛 24 段按 progress 分两色；面板圆环 22px；右下角复用 mockup 布局）。
- [ ] Step 5: 跑 `verify_table3d` + `verify_stat_panel` + `verify_actions`。
- [ ] Step 6: 提交（`feat: 3D reduction ring UI`）。

---

### Task 5: 规则文档 R-18

**Files:** Modify `docs/KONG_开发文档.md`（§3.7 表尾加 R-18）。

- [ ] 加 R-18 行：减分（自贴+3/贴他人+6/换牌+旧牌公开值，只增、每局重置、公开）+ 按铃门槛 `reduction>=8` + 主排名不变。
- [ ] 提交（`doc: R-18 reduction score`）。

---

## Self-Review 记录
- 覆盖：纯逻辑(1)/服务器(2)/快照+UI判定(3)/3D UI(4)/规则文档(5) 均对应 spec §2–§8。
- 兼容：`kongbaya_available` 无 `reduction_threshold` 不门控 → `verify_actions` 原用例不变。
- 偏差声明：spec 原写"仅认已看过旧牌"，实现改为"计旧牌公开值（不追踪记忆）"，理由=旧牌进弃牌堆即公开、零泄漏、实现简单；后续可升级。需在 spec 同步此注。
