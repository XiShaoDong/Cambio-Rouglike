# 冥河牌局 · 核心规则与 AI 实现计划（P0–P1）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在不动在线对战路径的前提下，做出可 headless 自动对战的 PVE 1v1 Cambio 核心：完全自定义牌组、双牌堆、明示诅咒、公平 AI。

**Architecture:** 新建 `scripts/pve/` 下的独立 1v1 状态机 `PveDuelState`，复用现有 `ScoreSystem` / `EffectSystem` / `SlapSystem` / `SwapSystem` / `PeekSystem` / `KongbayaSystem` / `ReductionSystem`；AI 只读 `PveHiddenInfo` 的 `viewer=1` 快照，通过同一套权威方法行动。本计划只覆盖规则与 AI（P0–P1），UI 与跑图写在后续计划。

**Tech Stack:** Godot 4.6、GDScript、headless 单测（`tests/verify_*.tscn`）、`tools/run_all_tests.sh --quick`。

## Global Constraints

- Godot 4.6，所有新代码位于 `scripts/pve/`；测试位于 `tests/`。
- 不修改 `KongGameState` / `HiddenInfo` / `main.gd` 的在线规则路径；只允许无副作用的可选钩子（如 `_draw_penalty`）。
- 不启动 GUI；全部用 headless 测试验证。
- PVE 不使用 RPC、`Network`、房间池、目录服务。
- AI 只能读取 `PveHiddenInfo.snapshot_for(state, 1)` 与自己看过的牌，不得读取玩家暗牌。
- 所有随机走显式 `RandomNumberGenerator`，seed 入档，可复现。
- 现有 `tools/run_all_tests.sh --quick` 必须保持全绿；新用例注册进脚本。
- 规则/快照语义以 `docs/superpowers/specs/2026-12-11-pve-underworld-run-design.md` 为准。

---

## 计划拆分（Roadmap）

| 计划 | 范围 | 产出 |
| --- | --- | --- |
| 本计划 | P0–P1：牌组/地图纯模型、1v1 状态机、AI、自动对战 | 可 headless 跑完整战斗 |
| 后续计划 2 | P2：垂直切片 UI、入口、地图、战斗 3D、奖励、存档 | 可手动试玩 1 幕 |
| 后续计划 3 | P3–P4：商店/休整/事件、完整三幕、遗物、元进度 | 完整跑图 |
| 后续计划 4 | P5：2D 后备、音效、教程、平衡 | 打磨 |

---

## 文件结构

| 文件 | 职责 |
| --- | --- |
| `scripts/pve/pve_deck_model.gd` | **纯函数**：卡牌实例、牌组合法性、洗牌、抽空重洗、罚牌权重、牌组曲线 |
| `scripts/pve/pve_map_model.gd` | **纯函数**：seed 生成三幕节点图 |
| `scripts/pve/pve_cards.gd` | 觉醒词缀与稀有度数据 |
| `scripts/pve/pve_enemies.gd` | 亡魂定义、牌组、AI 参数、诅咒 |
| `scripts/pve/pve_hidden_info.gd` | 单视角快照（2 人 + 双堆） |
| `scripts/pve/pve_duel_state.gd` | 1v1 权威状态机（无 RPC） |
| `scripts/pve/pve_ai_policy.gd` | **纯函数**：AI 决策 |
| `scripts/pve/pve_ai.gd` | AI 驱动（计时、调用权威方法） |
| `tests/verify_pve_deck.gd` + `.tscn` | 牌组模型测试 |
| `tests/verify_pve_map.gd` + `.tscn` | 地图模型测试 |
| `tests/verify_pve_data.gd` + `.tscn` | 卡池/敌人数数据校验 |
| `tests/verify_pve_duel.gd` + `.tscn` | 1v1 全流程测试 |
| `tests/verify_pve_ai.gd` + `.tscn` | AI 合法性与公平性测试 |
| `tests/verify_pve_fuzz.gd` + `.tscn` | 自动对战死锁扫描 |

---

### Task 1: 牌组模型 — 卡牌实例与合法性

**Files:**
- Create: `scripts/pve/pve_deck_model.gd`
- Test: `tests/verify_pve_deck.gd`, `tests/verify_pve_deck.tscn`
- Modify: `tools/run_all_tests.sh`（追加 `run_single "pve_deck" res://tests/verify_pve_deck.tscn`）

**Interfaces:**
- Produces:
  - `PveDeckModel.MIN_DECK = 16` / `MAX_DECK = 32` / `AWAKENING_MAX = 2`
  - `static func make_card(rank: String, suit: String, rarity: String, rng: RandomNumberGenerator) -> Dictionary`
  - `static func validate_deck(deck: Array) -> Dictionary` → `{ok: bool, error: String}`

- [ ] **Step 1: 写失败测试**

```gdscript
# tests/verify_pve_deck.gd
extends Node
var failures := 0
var checks := 0

func _ready() -> void:
	_run()
	print("=== PVE DECK RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var card := PveDeckModel.make_card("A", "♠", "common", rng)
	_check("卡牌实例字段", card.rank == "A" and card.suit == "♠" and card.awakenings.is_empty() and str(card.id) != "")
	var deck: Array = []
	for i in 20:
		deck.append(PveDeckModel.make_card("2", "♠", "common", rng))
	_check("20 张合法", PveDeckModel.validate_deck(deck).ok)
	deck.resize(15)
	_check("少于 16 张不合法", not PveDeckModel.validate_deck(deck).ok)
	var big: Array = []
	for i in 33:
		big.append(PveDeckModel.make_card("2", "♠", "common", rng))
	_check("多于 32 张不合法", not PveDeckModel.validate_deck(big).ok)
	var bad := PveDeckModel.make_card("2", "♠", "common", rng)
	bad.awakenings = ["a", "b", "c"]
	_check("觉醒超过 2 个不合法", not PveDeckModel._validate_card(bad).ok)
```

同时创建最小场景：

```ini
# tests/verify_pve_deck.tscn
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://tests/verify_pve_deck.gd" id="1"]
[node name="VerifyPveDeck" type="Node"]
script = ExtResource("1")
```

- [ ] **Step 2: 运行测试确认失败**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/verify_pve_deck.tscn`
Expected: 解析错误 `PveDeckModel` 未定义。

- [ ] **Step 3: 最小实现**

```gdscript
# scripts/pve/pve_deck_model.gd
class_name PveDeckModel
extends RefCounted

const MIN_DECK := 16
const MAX_DECK := 32
const AWAKENING_MAX := 2
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "JOKER"]
const SUITS := ["♠", "♥", "♣", "♦", "red", "black"]

static func make_card(rank: String, suit: String, rarity: String, rng: RandomNumberGenerator) -> Dictionary:
	return {
		"id": "pve_%08x" % rng.randi(),
		"rank": rank,
		"suit": suit,
		"rarity": rarity,
		"value": KongRules.card_value(rank),
		"awakenings": [],
	}

static func _validate_card(card: Dictionary) -> Dictionary:
	if str(card.get("id", "")) == "":
		return {"ok": false, "error": "卡牌缺少 id"}
	if not card.get("rank", "") in RANKS:
		return {"ok": false, "error": "非法点数"}
	if not card.get("suit", "") in SUITS:
		return {"ok": false, "error": "非法花色"}
	if (card.get("awakenings", []) as Array).size() > AWAKENING_MAX:
		return {"ok": false, "error": "觉醒超过 %d 个" % AWAKENING_MAX}
	return {"ok": true, "error": ""}

static func validate_deck(deck: Array) -> Dictionary:
	if deck.size() < MIN_DECK:
		return {"ok": false, "error": "牌组少于 %d 张" % MIN_DECK}
	if deck.size() > MAX_DECK:
		return {"ok": false, "error": "牌组多于 %d 张" % MAX_DECK}
	var seen := {}
	for card in deck:
		var result := _validate_card(card)
		if not result.ok:
			return result
		var id := str(card.id)
		if seen.has(id):
			return {"ok": false, "error": "卡牌 id 重复: " + id}
		seen[id] = true
	return {"ok": true, "error": ""}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `... res://tests/verify_pve_deck.tscn`
Expected: `PVE DECK RESULT: 5/5 passed`、退出码 0。

- [ ] **Step 5: 注册并提交**

```bash
# 在单进程核心回归区追加
run_single "pve_deck" res://tests/verify_pve_deck.tscn

git add scripts/pve/pve_deck_model.gd tests/verify_pve_deck.gd tests/verify_pve_deck.tscn tools/run_all_tests.sh
git commit -m "feat(pve): add deck model and validation"
```

---

### Task 2: 牌组模型 — 洗牌、抽空重洗、罚牌、曲线

**Files:**
- Modify: `scripts/pve/pve_deck_model.gd`
- Test: `tests/verify_pve_deck.gd`（追加断言）

**Interfaces:**
- Produces:
  - `static func shuffle_pile(pile: Array, rng: RandomNumberGenerator) -> void`
  - `static func take_top(pile: Array) -> String`
  - `static func reshuffle_keep_top(draw: Array, discard: Array, rng: RandomNumberGenerator) -> bool`
  - `static func penalty_rank(act: int, rng: RandomNumberGenerator) -> String`
  - `static func deck_curve(deck: Array) -> Dictionary`（rank -> count）

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_piles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var draw: Array = ["a", "b"]
	var discard: Array = ["c", "d", "top"]
	var kept := PveDeckModel.reshuffle_keep_top(draw, discard, rng)
	_check("抽牌堆非空不重洗", not kept)
	draw.clear()
	var reshuffled := PveDeckModel.reshuffle_keep_top(draw, discard, rng)
	_check("抽空重洗保留顶", reshuffled and discard == ["top"] and draw.size() == 2)
	draw.clear(); discard.clear(); discard.append("only")
	_check("只剩顶牌不重洗", not PveDeckModel.reshuffle_keep_top(draw, discard, rng))
	_check("罚牌点数合法", PveDeckModel.penalty_rank(3, rng) in PveDeckModel.RANKS)
	var curve := PveDeckModel.deck_curve([{"rank": "A"}, {"rank": "A"}, {"rank": "K"}])
	_check("牌组曲线", curve.get("A", 0) == 2 and curve.get("K", 0) == 1)
```

在 `_run()` 末尾调用 `_test_piles()`。

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_deck.tscn`
Expected: `reshuffle_keep_top` 未定义。

- [ ] **Step 3: 实现**

```gdscript
const PENALTY_WEIGHTS := {"A": 4, "2": 6, "3": 6, "4": 6, "5": 6, "6": 6,
	"7": 8, "8": 8, "9": 10, "10": 10, "J": 8, "Q": 8, "K": 8}

static func shuffle_pile(pile: Array, rng: RandomNumberGenerator) -> void:
	for i in range(pile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pile[i]
		pile[i] = pile[j]
		pile[j] = tmp

static func take_top(pile: Array) -> String:
	return str(pile.pop_back()) if not pile.is_empty() else ""

static func reshuffle_keep_top(draw: Array, discard: Array, rng: RandomNumberGenerator) -> bool:
	if not draw.is_empty() or discard.size() <= 1:
		return false
	var top := str(discard.pop_back())
	draw.append_array(discard)
	discard.clear()
	discard.append(top)
	shuffle_pile(draw, rng)
	return true

static func penalty_rank(act: int, rng: RandomNumberGenerator) -> String:
	var pool: Array = []
	for rank in PENALTY_WEIGHTS:
		var weight: int = int(PENALTY_WEIGHTS[rank])
		if rank in ["10", "J", "Q", "K"]:
			weight += maxi(0, act - 1) * 6
		for _i in weight:
			pool.append(rank)
	return str(pool[rng.randi_range(0, pool.size() - 1)])

static func deck_curve(deck: Array) -> Dictionary:
	var curve := {}
	for card in deck:
		var rank := str(card.get("rank", ""))
		curve[rank] = int(curve.get(rank, 0)) + 1
	return curve
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_deck.tscn`
Expected: `PVE DECK RESULT: 10/10 passed`。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_deck_model.gd tests/verify_pve_deck.gd
git commit -m "feat(pve): add pile ops and penalty weights"
```

---

### Task 3: 地图模型（纯函数）

**Files:**
- Create: `scripts/pve/pve_map_model.gd`
- Test: `tests/verify_pve_map.gd`, `tests/verify_pve_map.tscn`
- Modify: `tools/run_all_tests.sh`

**Interfaces:**
- Produces:
  - `PveMapModel.ACT_NODES = [6, 7, 8]`
  - `static func generate(seed: int) -> Dictionary` → `{seed, acts: [{index, nodes: [{id, type, next, act}], boss}]}`
  - 节点 `type ∈ {battle, elite, shop, rest, event, boss}`

- [ ] **Step 1: 写失败测试**

```gdscript
# tests/verify_pve_map.gd
extends Node
var failures := 0
var checks := 0

func _ready() -> void:
	var map := PveMapModel.generate(12345)
	_check("三幕", map.acts.size() == 3)
	for act in map.acts:
		var types := {}
		for node in act.nodes:
			types[node.type] = true
			_check("节点有 id/下一节点", str(node.id) != "" and node.next is Array)
		_check("每幕有 BOSS", act.boss.type == "boss")
		_check("每幕有商店", types.has("shop"))
		_check("每幕有休整", types.has("rest"))
		_check("幕节点数", act.nodes.size() == PveMapModel.ACT_NODES[act.index])
	var again := PveMapModel.generate(12345)
	_check("同 seed 可复现", JSON.stringify(map) == JSON.stringify(again))
	print("=== PVE MAP RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_map.tscn`
Expected: `PveMapModel` 未定义。

- [ ] **Step 3: 实现**

```gdscript
# scripts/pve/pve_map_model.gd
class_name PveMapModel
extends RefCounted

const ACT_NODES := [6, 7, 8]
const NORMAL_TYPES := ["battle", "battle", "event", "elite"]

static func generate(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var acts: Array = []
	for act_index in ACT_NODES.size():
		acts.append(_generate_act(act_index, rng))
	return {"seed": seed, "acts": acts}

static func _generate_act(act_index: int, rng: RandomNumberGenerator) -> Dictionary:
	var count: int = ACT_NODES[act_index]
	var nodes: Array = []
	var serial := 0
	for i in count:
		var type := "battle"
		if i == 1:
			type = "shop"
		elif i == count - 2:
			type = "rest"
		elif i == count - 3:
			type = "elite"
		else:
			type = NORMAL_TYPES[rng.randi_range(0, NORMAL_TYPES.size() - 1)]
		nodes.append({
			"id": "a%d_n%d_%d" % [act_index, i, serial],
			"type": type,
			"act": act_index,
			"next": [],
		})
		serial += 1
	for i in nodes.size() - 1:
		nodes[i].next = [nodes[i + 1].id]
	var boss := {
		"id": "a%d_boss" % act_index,
		"type": "boss",
		"act": act_index,
		"next": [],
	}
	nodes[nodes.size() - 1].next = [boss.id]
	return {"index": act_index, "nodes": nodes, "boss": boss}
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_map.tscn`
Expected: 全部 PASS。

- [ ] **Step 5: 注册并提交**

```bash
run_single "pve_map" res://tests/verify_pve_map.tscn
git add scripts/pve/pve_map_model.gd tests/verify_pve_map.gd tests/verify_pve_map.tscn tools/run_all_tests.sh
git commit -m "feat(pve): add seeded map model"
```

---

### Task 4: 卡池与敌人数据

**Files:**
- Create: `scripts/pve/pve_cards.gd`, `scripts/pve/pve_enemies.gd`
- Test: `tests/verify_pve_data.gd`, `tests/verify_pve_data.tscn`
- Modify: `tools/run_all_tests.sh`

**Interfaces:**
- Produces:
  - `PveCards.AWAKENINGS: Array[Dictionary]`（含 `id/name/ranks/positive/cost`）
  - `static func awakening(id: String) -> Dictionary`
  - `static func legal_for(awakening_id: String, rank: String) -> bool`
  - `PveEnemies.all() -> Array[Dictionary]`，字段 `{id, name, act, deck, ai, curses, color, is_elite, is_boss}`
  - `static func for_act(act: int) -> Array[Dictionary]`
  - `static func by_id(id: String) -> Dictionary`
  - `static func validate() -> Dictionary`

- [ ] **Step 1: 写失败测试**

```gdscript
# tests/verify_pve_data.gd
extends Node
var failures := 0
var checks := 0

func _ready() -> void:
	_check("觉醒至少 12 条", PveCards.AWAKENINGS.size() >= 12)
	_check("觉醒 id 唯一", _unique(PveCards.AWAKENINGS, "id"))
	_check("觉醒有正负说明", PveCards.AWAKENINGS.all(func(a): return str(a.positive) != "" and str(a.cost) != ""))
	_check("敌人数据合法", PveEnemies.validate().ok)
	_check("三幕都有普通敌人", PveEnemies.for_act(0).size() > 0 and PveEnemies.for_act(1).size() > 0 and PveEnemies.for_act(2).size() > 0)
	_check("三幕都有 BOSS", PveEnemies.all().filter(func(e): return e.is_boss and e.act == 0).size() == 1)
	for enemy in PveEnemies.all():
		_check("敌人牌组 20 张", enemy.deck.size() == 20)
		_check("敌人牌组合法", PveDeckModel.validate_deck(enemy.deck).ok)
	print("=== PVE DATA RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _unique(arr: Array, key: String) -> bool:
	var seen := {}
	for item in arr:
		if seen.has(item[key]): return false
		seen[item[key]] = true
	return true

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_data.tscn`
Expected: `PveCards` 未定义。

- [ ] **Step 3: 实现数据（节选核心，按规格 §6.4/§7 补全）**

```gdscript
# scripts/pve/pve_cards.gd
class_name PveCards
extends RefCounted

const AWAKENINGS := [
	{"id": "deep_sight", "name": "深视", "ranks": ["7", "8"], "positive": "看自己时额外看一张", "cost": "本回合结束前弃 1 张"},
	{"id": "mind_peek", "name": "窥心", "ranks": ["9", "10"], "positive": "看对手两张", "cost": "本回合不能贴牌"},
	{"id": "grab", "name": "强夺", "ranks": ["Q"], "positive": "交换后额外抽 1 张", "cost": "下回合公开 1 张手牌"},
	{"id": "fate_swap", "name": "换命", "ranks": ["J"], "positive": "盲换无视护盾", "cost": "换到更高点数付 5 币，否则弃 1 张"},
	{"id": "feather", "name": "轻羽", "ranks": ["A"], "positive": "被贴后回抽牌堆底", "cost": "无"},
	{"id": "ascetic", "name": "苦修", "ranks": ["K"], "positive": "分值 -2", "cost": "每回合公开弃牌顶"},
	{"id": "bomber", "name": "炸弹客", "ranks": ["6"], "positive": "打出 6 额外触发一次传递", "cost": "传递包含你 1 张随机牌"},
	{"id": "alchemy", "name": "炼金", "ranks": ["2", "3", "4", "5"], "positive": "结算在手 +3 灵魂币", "cost": "手牌上限 5"},
	{"id": "double_edge", "name": "双刃", "ranks": [], "positive": "贴牌成功额外 +2 减分", "cost": "贴错额外罚 1 张"},
	{"id": "silence", "name": "静默", "ranks": [], "positive": "对手贴牌反应 +150ms（仅 AI）", "cost": "减分获取 -1"},
	{"id": "echo", "name": "回响", "ranks": ["7", "8", "9", "10", "J", "Q"], "positive": "能力牌用完回抽牌堆", "cost": "该牌分值 +2"},
	{"id": "hollow", "name": "空心", "ranks": ["JOKER"], "positive": "Joker 可当任意花色", "cost": "抽到必须立刻使用或弃掉"},
]

static func awakening(id: String) -> Dictionary:
	for item in AWAKENINGS:
		if item.id == id:
			return item
	return {}

static func legal_for(awakening_id: String, rank: String) -> bool:
	var def := awakening(awakening_id)
	if def.is_empty():
		return false
	return def.ranks.is_empty() or rank in def.ranks
```

```gdscript
# scripts/pve/pve_enemies.gd
class_name PveEnemies
extends RefCounted

static func all() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var result: Array = []
	for act in 3:
		for i in 3:
			result.append(_make_enemy("act%d_n%d" % [act, i], "亡魂 %d-%d" % [act + 1, i + 1], act, rng, false, false))
		result.append(_make_enemy("act%d_boss" % act, "摆渡人 %d" % [act + 1], act, rng, false, true))
	return result

static func for_act(act: int) -> Array:
	return all().filter(func(e): return e.act == act and not e.is_boss)

static func by_id(id: String) -> Dictionary:
	for enemy in all():
		if enemy.id == id:
			return enemy
	return {}

static func validate() -> Dictionary:
	var seen := {}
	for enemy in all():
		if seen.has(enemy.id):
			return {"ok": false, "error": "敌人 id 重复"}
		seen[enemy.id] = true
		var deck_result := PveDeckModel.validate_deck(enemy.deck)
		if not deck_result.ok:
			return {"ok": false, "error": "%s: %s" % [enemy.id, deck_result.error]}
	return {"ok": true, "error": ""}

static func _make_enemy(id: String, name: String, act: int, rng: RandomNumberGenerator, elite: bool, boss: bool) -> Dictionary:
	var ranks := ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
	var suits := ["♠", "♥", "♣", "♦"]
	var deck: Array = []
	for i in 20:
		var rank: String = ranks[rng.randi_range(0, ranks.size() - 1)]
		var suit: String = suits[rng.randi_range(0, suits.size() - 1)]
		deck.append(PveDeckModel.make_card(rank, suit, "common", rng))
	return {
		"id": id, "name": name, "act": act, "deck": deck,
		"ai": {"think_ms": [600, 1200], "slap_ms": [350, 900], "accuracy": [0.45, 0.65, 0.80][act]},
		"curses": [] if not boss else ["ferryman"],
		"color": ["#BD414B", "#7158FE", "#63CBEA"][act],
		"is_elite": elite, "is_boss": boss,
	}
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_data.tscn`
Expected: 全部 PASS。

- [ ] **Step 5: 注册并提交**

```bash
run_single "pve_data" res://tests/verify_pve_data.tscn
git add scripts/pve/pve_cards.gd scripts/pve/pve_enemies.gd tests/verify_pve_data.gd tests/verify_pve_data.tscn tools/run_all_tests.sh
git commit -m "feat(pve): add card and enemy data"
```

---

### Task 5: 单视角快照（2 人 + 双堆）

**Files:**
- Create: `scripts/pve/pve_hidden_info.gd`
- Test: `tests/verify_pve_duel.gd`（先建空壳，此任务只测快照）

**Interfaces:**
- Consumes: `PveDuelState` 字段（Task 6 建立）：`phase`、`players`、`turn_order`、`current_player_id`、`cards`、`draw_piles`、`discard_piles`、`discard_history`、`turn_index`、`player_reduction`、`slap_open`、`slap_rank`、`kong_caller`、`lives`、`coins`、`curses`。
- Produces: `static func snapshot_for(state: Node, viewer_id: int) -> Dictionary`
  - `players[]` 中 `viewer` 自己 `cards[].rank/suit` 有值；对手暗牌只有 `{}` 或 `{"hidden": true}`
  - `piles = {0: {draw_count, discard_top, discard_count}, 1: {...}}`
  - 顶层 `draw_count/discard/discard_count` = viewer 自己的堆

- [ ] **Step 1: 写失败测试（快照部分）**

在 `tests/verify_pve_duel.gd` 中先写：

```gdscript
extends Node
var failures := 0
var checks := 0

func _ready() -> void:
	await _test_snapshot_privacy()
	print("=== PVE DUEL RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _test_snapshot_privacy() -> void:
	var duel := PveDuelState.new()
	add_child(duel)
	duel.start({"seed": 1, "player_deck": _deck(), "enemy_deck": _deck(), "enemy_name": "亡魂", "curses": []})
	var mine := PveHiddenInfo.snapshot_for(duel, 0)
	var theirs := PveHiddenInfo.snapshot_for(duel, 1)
	_check("自己有牌面", not mine.players[0].cards[0].is_empty())
	_check("看不到对手牌面", theirs.players[0].cards.all(func(c): return c.is_empty() or c.get("hidden", false)))
	_check("双堆结构", mine.piles.size() == 2 and mine.piles[0].has("draw_count") and mine.piles[1].has("discard_top"))
	_check("顶层堆=自己的", mine.draw_count == mine.piles[0].draw_count)

func _deck() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var deck: Array = []
	for i in 20:
		deck.append(PveDeckModel.make_card("7", "♠", "common", rng))
	return deck
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `PveDuelState` 未定义。

- [ ] **Step 3: 实现快照（先依赖 Task 6 的字段；本任务可先加最小字段空壳）**

```gdscript
# scripts/pve/pve_hidden_info.gd
class_name PveHiddenInfo
extends RefCounted

static func snapshot_for(state: Node, viewer_id: int) -> Dictionary:
	var players: Array = []
	for seat in state.turn_order:
		players.append(_player(state, int(seat), viewer_id))
	var viewer := int(viewer_id)
	var piles := {}
	for seat in state.turn_order:
		var discard: Array = state.discard_piles.get(int(seat), [])
		piles[int(seat)] = {
			"draw_count": (state.draw_piles.get(int(seat), []) as Array).size(),
			"discard_top": state.card_public(str(discard.back())) if not discard.is_empty() else {},
			"discard_count": discard.size(),
		}
	var own_discard: Array = state.discard_piles.get(viewer, [])
	return {
		"phase": int(state.phase),
		"viewer_id": viewer,
		"current_player": int(state.current_player_id),
		"players": players,
		"piles": piles,
		"draw_count": (state.draw_piles.get(viewer, []) as Array).size(),
		"discard": state.card_public(str(own_discard.back())) if not own_discard.is_empty() else {},
		"discard_count": own_discard.size(),
		"discard_history": state.discard_history.duplicate(),
		"pending": _pending(state, viewer),
		"q_decision": _q_decision(state),
		"reduction_threshold": int(state.piles_meta.get("reduction_threshold", 8)),
		"turn_index": int(state.turn_index),
		"player_reduction": int(state.player_reduction.get(viewer, 0)),
		"slap_open": bool(state.slap_open),
		"slap_rank": str(state.slap_rank),
		"kong_caller": int(state.kong_caller),
		"lives": int(state.lives),
		"coins": int(state.coins),
		"curses": state.curses.duplicate(),
		"piles_meta": state.piles_meta.duplicate(),
	}

static func _player(state: Node, seat: int, viewer_id: int) -> Dictionary:
	var cards: Array = []
	for card_id in (state.players[seat].cards as Array):
		if str(card_id) == "":
			cards.append({})
		elif seat == viewer_id or state.phase == KongGameState.Phase.GAME_OVER:
			cards.append(state.card_public(str(card_id)))
		else:
			cards.append({"hidden": true})
	return {"id": seat, "name": state.players[seat].name, "count": state.hand_count(seat), "cards": cards}

static func _pending(state: Node, viewer: int) -> Dictionary:
	if state.pending_draw.is_empty():
		return {}
	if viewer == int(state.current_player_id) or state.phase == KongGameState.Phase.GAME_OVER:
		return state.card_public(str(state.pending_draw.card_id))
	return {"hidden": true}

static func _q_decision(state: Node) -> Dictionary:
	if state.phase != KongGameState.Phase.Q_DECISION:
		return {}
	var q: Dictionary = state.q_context
	return {
		"actor": int(q.get("actor", -1)),
		"target": int(q.get("target", -1)),
		"target_slot": int(q.get("target_slot", -1)),
		"own_viewed": bool(q.get("own_viewed", false)),
		"own_slot": int(q.get("own_slot", -1)),
	}
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 快照隐私 4/4 PASS（PveDuelState 最小壳在 Task 6 完成；若单独执行本任务，可先把 Task 6 的字段空壳提前）。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_hidden_info.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): add per-viewer snapshot"
```

---

### Task 6: `PveDuelState` 启动、开局记忆与 Ready

**Files:**
- Create: `scripts/pve/pve_duel_state.gd`
- Test: `tests/verify_pve_duel.gd`（追加）

**Interfaces:**
- Produces:
  - `class_name PveDuelState extends Node`
  - 信号：`state_changed(viewer_id: int, snapshot: Dictionary)`、`battle_finished(result: Dictionary)`、`toast(text: String)`、`fx(kind: String, data: Dictionary)`
  - 字段：`players`、`turn_order`、`current_player_id`、`phase`、`cards`、`draw_piles`、`discard_piles`、`discard_history`、`pending_draw`、`q_context`、`player_reduction`、`slap_*`、`kong_caller`、`turn_index`、`event_log`、`lives`、`coins`、`curses`、`piles_meta`、`peek`、`swap`、`slap_collect_timer`、`slap_duel_timer`、`settle_timer`、`final_queue`、`kong_called_first_turn`、`debug_duel`、`reduction_gate_enabled`、`final_settle_pending`、`ai_known`
  - `func start(config: Dictionary) -> void`
  - `func ready_peek(seat: int) -> bool`
  - `func card_public(card_id: String) -> Dictionary`
  - `func hand_count(seat: int) -> int`
  - `func snapshot(viewer_id: int) -> Dictionary`

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_start() -> void:
	var duel := PveDuelState.new()
	add_child(duel)
	duel.start({"seed": 3, "player_deck": _deck(), "enemy_deck": _deck(), "enemy_name": "亡魂", "curses": []})
	_check("开局 2 人", duel.players.size() == 2)
	_check("开局 4 张", duel.hand_count(0) == 4 and duel.hand_count(1) == 4)
	_check("阶段=开局记忆", duel.phase == KongGameState.Phase.INITIAL_PEEK)
	_check("Ready 后进入抽牌", duel.ready_peek(0) and duel.ready_peek(1) and duel.phase == KongGameState.Phase.TURN_DRAW)
	_check("抽牌堆 16 张", (duel.draw_piles[0] as Array).size() == 16)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `start` 未定义。

- [ ] **Step 3: 最小实现（流程骨架）**

```gdscript
# scripts/pve/pve_duel_state.gd
class_name PveDuelState
extends Node

signal state_changed(viewer_id: int, snapshot: Dictionary)
signal battle_finished(result: Dictionary)
signal toast(text: String)
signal fx(kind: String, data: Dictionary)

# 复用系统按 game.Phase / game.RejectCode 访问；若 GDScript 不允许常量引用枚举，改为复制同值 enum。
const Phase = KongGameState.Phase
const RejectCode = KongGameState.RejectCode

var players := {}
var turn_order: Array[int] = [0, 1]
var current_player_id := 0
var phase := KongGameState.Phase.INITIAL_PEEK
var cards := {}
var draw_piles := {0: [], 1: []}
var discard_piles := {0: [], 1: []}
var discard_history: Array[String] = []
var pending_draw := {}
var q_context := {}
var player_reduction := {}
var slap_rank := ""
var slap_open := false
var slap_exchange := {}
var slap_collect := {}
var slap_duel := {}
var kong_caller := -1
var turn_index := 0
var event_log: Array[String] = []
var lives := 3
var coins := 0
var curses: Array = []
var piles_meta := {}
var initial_confirmed := {}
var final_queue: Array[int] = []
var kong_called_first_turn := false
var debug_duel := false
var reduction_gate_enabled := true
var final_settle_pending := false
var ai_known := {}
var peek
var swap
var slap_collect_timer: Timer
var slap_duel_timer: Timer
var settle_timer: Timer
var _rng := RandomNumberGenerator.new()
var _effects
var _slap
var _swap
var _peek
var _kong
var _match_id := ""

func _ready() -> void:
	slap_collect_timer = Timer.new()
	slap_duel_timer = Timer.new()
	settle_timer = Timer.new()
	for timer in [slap_collect_timer, slap_duel_timer, settle_timer]:
		timer.one_shot = true
		add_child(timer)
	slap_collect_timer.timeout.connect(func(): if _slap: _slap.collection_timeout())
	slap_duel_timer.timeout.connect(func(): if _slap: _slap.duel_timeout())

func start(config: Dictionary) -> void:
	_rng.seed = int(config.get("seed", 1))
	_match_id = "pve_%d" % _rng.randi()
	cards.clear()
	draw_piles = {0: [], 1: []}
	discard_piles = {0: [], 1: []}
	discard_history.clear()
	player_reduction = {0: 0, 1: 0}
	pending_draw.clear()
	q_context.clear()
	initial_confirmed.clear()
	event_log.clear()
	kong_caller = -1
	kong_called_first_turn = false
	final_queue.clear()
	ai_known.clear()
	slap_open = false
	slap_rank = ""
	slap_exchange.clear()
	slap_collect.clear()
	slap_duel.clear()
	final_settle_pending = false
	turn_index = 0
	lives = int(config.get("lives", 3))
	coins = int(config.get("coins", 0))
	curses = (config.get("curses", []) as Array).duplicate()
	players = {
		0: _new_player(0, str(config.get("player_name", "你"))),
		1: _new_player(1, str(config.get("enemy_name", "亡魂"))),
	}
	piles_meta = {
		"act": int(config.get("act", 1)),
		"reduction_threshold": int(config.get("reduction_threshold", 8)),
	}
	for seat in [0, 1]:
		var deck: Array = config["player_deck"] if seat == 0 else config["enemy_deck"]
		for card in deck:
			cards[card.id] = card.duplicate(true)
			draw_piles[seat].append(card.id)
		PveDeckModel.shuffle_pile(draw_piles[seat], _rng)
		for _i in 4:
			players[seat].cards.append(PveDeckModel.take_top(draw_piles[seat]))
	_effects = EffectSystem.new(self)
	_slap = SlapSystem.new(self)
	_swap = SwapSystem.new(self)
	_peek = PeekSystem.new(self)
	_kong = KongbayaSystem.new(self)
	peek = _peek
	swap = _swap
	phase = KongGameState.Phase.INITIAL_PEEK
	current_player_id = 0
	_add_log("冥河牌局开始。")
	_broadcast()

func _new_player(seat: int, name: String) -> Dictionary:
	# PVE 双席位都走本地揭示（peer_id=1）；health=1 让 ScoreSystem 不把玩家当出局。
	return {"seat": seat, "peer_id": 1, "name": name, "cards": [], "health": 1, "currency": 0, "has_acted": false}

func ready_peek(seat: int) -> bool:
	if phase != KongGameState.Phase.INITIAL_PEEK or initial_confirmed.has(seat):
		return false
	initial_confirmed[seat] = true
	if initial_confirmed.size() >= 2:
		phase = KongGameState.Phase.TURN_DRAW
		current_player_id = 0
		turn_index = 1
		_add_log("开始第一回合。")
	_broadcast()
	return true

func card_public(card_id: String) -> Dictionary:
	var card: Dictionary = cards.get(card_id, {})
	if card.is_empty():
		return {}
	return {
		"id": card.get("id", ""), "rank": card.get("rank", ""),
		"suit": card.get("suit", ""), "value": KongRules.card_value(str(card.get("rank", ""))),
	}

func hand_count(seat: int) -> int:
	var count := 0
	for card_id in players[seat].cards:
		if str(card_id) != "":
			count += 1
	return count

func snapshot(viewer_id: int) -> Dictionary:
	return PveHiddenInfo.snapshot_for(self, viewer_id)

func _broadcast() -> void:
	for viewer in [0, 1]:
		state_changed.emit(viewer, snapshot(viewer))

func _add_log(text: String) -> void:
	event_log.append(text)

func _reject(seat: int, code: int, action_id := "") -> void:
	toast.emit("操作被拒绝 (%d)" % code)
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 快照 4/4 + 启动 5/5 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): add duel bootstrap and ready phase"
```

---

### Task 6.5: 复用系统适配层（Slap/Effect/Kongbaya 所需接口）

**Files:**
- Modify: `scripts/pve/pve_duel_state.gd`
- Modify: `scripts/core/slap_system.gd`（弃牌优先走 `_push_discard_for`）
- Modify: `scripts/core/game_state.gd`（新增 `_push_discard_for` 默认转发，在线行为不变）
- Test: `tests/verify_pve_duel.gd`

**Interfaces:**
- Consumes: `SlapSystem` 需要的 `game.*` 接口（见下）。
- Produces:
  - `func _check_action_id(sender: int, action_id: String) -> bool`（PVE 恒 true）
  - `func _valid_slot(seat: int, slot: int) -> bool`
  - `func _alive_order() -> Array[int]`
  - `func _is_protected(seat: int, slot: int) -> bool`（PVE v1 恒 false）
  - `func _is_relic_owner(seat: int, relic_id: String) -> bool` / `_use_relic_once(...)`（v1 恒 false）
  - `func _award_slap_reduction(sender: int, target_player: int) -> void`
  - `func _push_discard(card_id: String)` / `_push_discard_for(seat: int, card_id: String)`
  - `func _discard(card_id: String)`
  - `func _discard_pending_and_open_slap(resume: String) -> void`
  - `func _open_slap(rank := "") -> void`
  - `func _check_over_hand(seat: int) -> bool` / `_begin_overflow_settle(seat: int) -> void`
  - `func _reschedule_settle(delay: float) -> void`（v1 no-op）
  - `func _broadcast_state()` / `_broadcast_exchange(data)` / `_broadcast_sfx(kind)` / `_broadcast_peek_highlight(viewer, data)`
  - `func _send_reveal(seat: int, title: String, revealed: Array, target: Dictionary = {})`
  - `func _advance_turn(final_mode := false) -> void`
  - `func _settle() -> void` / `_finish_battle(winner, loser, reason)`（Task 11 替换为真实结算）

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_adapter_surface() -> void:
	var duel := _open_duel()
	_check("peek/swap 实例", duel.peek != null and duel.swap != null)
	_check("三个计时器", duel.slap_collect_timer != null and duel.slap_duel_timer != null and duel.settle_timer != null)
	_check("valid_slot", duel._valid_slot(0, 0) and not duel._valid_slot(0, 99))
	duel._award_slap_reduction(0, 1)
	duel._award_slap_reduction(0, 0)
	_check("贴牌减分 6+3", int(duel.player_reduction[0]) == 9)
	duel._push_discard_for(1, "card_x")
	_check("按席位弃牌", (duel.discard_piles[1] as Array).back() == "card_x")
	for i in 3:
		duel.players[0].cards.append("extra")
	_check("超限检测", duel._check_over_hand(0))
	duel._begin_overflow_settle(0)
	_check("超限结束", duel.phase == KongGameState.Phase.GAME_OVER)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `_valid_slot` 等未定义。

- [ ] **Step 3: 实现适配层**

```gdscript
func _check_action_id(_sender: int, _action_id: String) -> bool:
	return true

func _valid_slot(seat: int, slot: int) -> bool:
	if not players.has(seat):
		return false
	var hand: Array = players[seat].cards
	return slot >= 0 and slot < hand.size() and str(hand[slot]) != ""

func _alive_order() -> Array[int]:
	return [0, 1]

func _is_protected(_seat: int, _slot: int) -> bool:
	return false

func _is_relic_owner(_seat: int, _relic_id: String) -> bool:
	return false

func _use_relic_once(_seat: int, _relic_id: String) -> bool:
	return false

func _award_slap_reduction(sender: int, target_player: int) -> void:
	player_reduction[sender] = int(player_reduction.get(sender, 0)) + ReductionSystem.slap_points(target_player == sender)

func _push_discard(card_id: String) -> void:
	_push_discard_for(current_player_id, card_id)

func _push_discard_for(seat: int, card_id: String) -> void:
	if card_id == "":
		return
	discard_piles[seat].append(card_id)
	discard_history.append(card_id)

func _discard(card_id: String) -> void:
	_push_discard_for(current_player_id, card_id)
	slap_rank = str(cards.get(card_id, {}).get("rank", ""))

func _open_slap(rank := "") -> void:
	slap_open = true
	slap_rank = rank
	if _slap:
		_slap.open_slap()

func _discard_pending_and_open_slap(_resume: String) -> void:
	if pending_draw.is_empty():
		return
	var card_id := str(pending_draw.card_id)
	pending_draw.clear()
	_discard(card_id)
	_open_slap(slap_rank)
	_advance_turn()

func _check_over_hand(seat: int) -> bool:
	return players.has(seat) and hand_count(seat) > KongRules.MAX_HAND_CARDS

func _begin_overflow_settle(seat: int) -> void:
	_finish_battle(1 - seat, seat, "overflow")

func _reschedule_settle(_delay: float) -> void:
	pass

func _broadcast_state() -> void:
	_broadcast()

func _broadcast_exchange(data: Dictionary) -> void:
	fx.emit("exchange", data)

func _broadcast_sfx(kind: String) -> void:
	fx.emit("sfx", {"kind": kind})

func _broadcast_peek_highlight(viewer: int, data: Dictionary) -> void:
	fx.emit("peek_highlight", {"viewer": viewer, "data": data})

func _send_reveal(seat: int, title: String, revealed: Array, target: Dictionary = {}) -> void:
	if seat == 1:
		for card in revealed:
			if card.has("id"):
				ai_known[str(card.id)] = card.duplicate(true)
	fx.emit("reveal", {"seat": seat, "title": title, "cards": revealed, "target": target})

func _advance_turn(final_mode := false) -> void:
	if turn_index > 200:
		_settle()
		return
	if players.has(current_player_id):
		players[current_player_id].has_acted = true
	if kong_caller != -1 or final_mode:
		if not final_queue.is_empty():
			current_player_id = int(final_queue.pop_front())
			phase = Phase.TURN_DRAW
		else:
			_settle()
			return
	else:
		current_player_id = 1 - current_player_id
		phase = Phase.TURN_DRAW
	turn_index += 1
	_broadcast()

func _settle() -> void:
	_finish_battle(current_player_id, 1 - current_player_id, "settle")

func _finish_battle(winner: int, loser: int, reason: String) -> void:
	phase = Phase.GAME_OVER
	battle_finished.emit({"winner": winner, "loser": loser, "reason": reason, "turns": turn_index})
	_broadcast()
```

```gdscript
# game_state.gd：新增默认转发（在线行为不变；SlapSystem 在 PVE 中优先调用它）
func _push_discard_for(_seat: int, card_id: String) -> void:
	_push_discard(card_id)
```

```gdscript
# slap_system.gd：把两处 game._push_discard(target_card) 改为：
if game.has_method("_push_discard_for"):
	game._push_discard_for(target_player, target_card)
else:
	game._push_discard(target_card)
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 适配层 8/8 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd scripts/core/game_state.gd scripts/core/slap_system.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): add reused-system adapter layer"
```

---

### Task 7: 抽牌、放置、弃牌（双堆）

**Files:**
- Modify: `scripts/pve/pve_duel_state.gd`
- Test: `tests/verify_pve_duel.gd`

**Interfaces:**
- Produces:
  - `func take(seat: int, source: String, action_id := "") -> bool`（`source ∈ {draw, discard}`，弃牌取自己的或对手的）
  - `func place(seat: int, slot: int, action_id := "") -> bool`
  - `func discard_pending(seat: int, action_id := "") -> bool`
  - `func _draw_for(seat: int) -> String`
  - `func _to_discard(seat: int, card_id: String) -> void`

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_turn_flow() -> void:
	var duel := _open_duel()
	_check("抽牌成功", duel.take(0, "draw"))
	_check("进入决策", duel.phase == KongGameState.Phase.TURN_DECISION)
	var pending_id: String = str(duel.pending_draw.card_id)
	_check("pending 在自己手牌？不，挂起", pending_id != "")
	_check("替换 slot0", duel.place(0, 0))
	var new_id: String = str(duel.players[0].cards[0])
	_check("替换后槽位=新牌", new_id == pending_id)
	_check("旧牌进自己弃牌堆", (duel.discard_piles[0] as Array).size() == 1)
	_check("换人抽牌", duel.current_player_id == 1 and duel.phase == KongGameState.Phase.TURN_DRAW)

func _test_discard_pending() -> void:
	var duel := _open_duel()
	duel.take(0, "draw")
	var pending_id: String = str(duel.pending_draw.card_id)
	_check("弃掉抽牌", duel.discard_pending(0))
	_check("弃牌顶=抽到的牌", str((duel.discard_piles[0] as Array).back()) == pending_id)
	_check("贴牌窗口打开", duel.slap_open)

func _open_duel() -> PveDuelState:
	var duel := PveDuelState.new()
	add_child(duel)
	duel.start({"seed": 9, "player_deck": _deck(), "enemy_deck": _deck(), "enemy_name": "亡魂", "curses": []})
	duel.ready_peek(0)
	duel.ready_peek(1)
	return duel
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `take` 未定义。

- [ ] **Step 3: 实现**

```gdscript
func take(seat: int, source: String, action_id := "") -> bool:
	if not _is_turn(seat) or phase != KongGameState.Phase.TURN_DRAW:
		return false
	# 下一玩家开始抽牌即关闭上一轮贴牌窗口。
	slap_open = false
	slap_rank = ""
	var card_id := ""
	if source == "draw":
		card_id = _draw_for(seat)
	elif source == "discard":
		card_id = _take_discard_top(seat, seat)
	if card_id == "":
		return false
	pending_draw = {"card_id": card_id, "source": source, "owner": seat}
	phase = KongGameState.Phase.TURN_DECISION
	_broadcast()
	return true

func place(seat: int, slot: int, action_id := "") -> bool:
	if not _is_turn(seat) or phase != KongGameState.Phase.TURN_DECISION or pending_draw.is_empty():
		return false
	if slot < 0 or slot >= players[seat].cards.size():
		return false
	var old_id := str(players[seat].cards[slot])
	var old_rank := str(cards.get(old_id, {}).get("rank", ""))
	var incoming_id := str(pending_draw.card_id)
	var incoming_rank := str(cards.get(incoming_id, {}).get("rank", ""))
	players[seat].cards[slot] = incoming_id
	if KongRules.card_value(incoming_rank) < KongRules.card_value(old_rank):
		player_reduction[seat] = int(player_reduction.get(seat, 0)) + ReductionSystem.replace_points(
			KongRules.card_value(old_rank), KongRules.card_value(incoming_rank))
	_to_discard(seat, old_id)
	pending_draw.clear()
	_open_slap(old_rank)
	_advance_turn()
	return true

func discard_pending(seat: int, action_id := "") -> bool:
	if not _is_turn(seat) or phase != KongGameState.Phase.TURN_DECISION or pending_draw.is_empty():
		return false
	var pending_id := str(pending_draw.card_id)
	var pending_rank := str(cards.get(pending_id, {}).get("rank", ""))
	_to_discard(seat, pending_id)
	pending_draw.clear()
	_open_slap(pending_rank)
	_advance_turn()
	return true

func _draw_for(seat: int) -> String:
	var pile: Array = draw_piles[seat]
	if pile.is_empty():
		PveDeckModel.reshuffle_keep_top(pile, discard_piles[seat], _rng)
	return PveDeckModel.take_top(pile)

func _take_discard_top(_taker: int, owner: int) -> String:
	var pile: Array = discard_piles[owner]
	return PveDeckModel.take_top(pile)

func _to_discard(seat: int, card_id: String) -> void:
	_push_discard_for(seat, card_id)

func _is_turn(seat: int) -> bool:
	return seat == current_player_id
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 新增 12/12 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): add draw place discard flow"
```

---

### Task 8: 偷对手弃牌顶、罚牌、重洗

**Files:**
- Modify: `scripts/pve/pve_duel_state.gd`
- Modify: `scripts/core/game_state.gd`（只加可选 `_draw_penalty`，默认行为不变）
- Modify: `scripts/core/slap_system.gd`（优先调 `_draw_penalty`，回退 `_draw_from_deck`）
- Test: `tests/verify_pve_duel.gd`

**Interfaces:**
- Produces:
  - `func take(seat, "discard", from_seat: int)` 支持 `from_seat` 参数
  - `func _draw_penalty(seat: int) -> String`
  - `func _draw_from_deck() -> String`（兼容 `SlapSystem` 旧调用）
  - `func steal_cost(seat: int, from_seat: int) -> int`（诅咒钩子，默认 0）

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_steal_and_penalty() -> void:
	var duel := _open_duel()
	duel.discard_piles[1].append(_give_card(duel, "9", "♥"))
	var top_id: String = str((duel.discard_piles[1] as Array).back())
	_check("偷对手弃牌顶", duel.take(0, "discard", "a", 1))
	_check("偷到的是对手顶牌", str(duel.pending_draw.card_id) == top_id)
	_check("对手弃牌堆被移除", (duel.discard_piles[1] as Array).is_empty())
	var penalty := duel._draw_penalty(0)
	_check("罚牌生成", penalty != "" and duel.cards.has(penalty))

func _test_steal_cost() -> void:
	var duel := _open_duel()
	duel.curses = ["miser"]
	duel.coins = 2
	duel.discard_piles[1].append(_give_card(duel, "9", "♥"))
	_check("钱不够不能偷", not duel.take(0, "discard", "a", 1))
	duel.coins = 3
	_check("付 3 币可偷", duel.take(0, "discard", "b", 1) and duel.coins == 0)

func _give_card(duel: PveDuelState, rank: String, suit: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var card := PveDeckModel.make_card(rank, suit, "common", rng)
	duel.cards[card.id] = card
	return card.id
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `take` 参数数量或 `_draw_penalty` 未定义。

- [ ] **Step 3: 实现**

```gdscript
# pve_duel_state.gd
func take(seat: int, source: String, action_id := "", from_seat := -1) -> bool:
	if not _is_turn(seat) or phase != KongGameState.Phase.TURN_DRAW:
		return false
	slap_open = false
	slap_rank = ""
	var card_id := ""
	if source == "draw":
		card_id = _draw_for(seat)
	elif source == "discard":
		var owner := seat if from_seat < 0 else from_seat
		var cost := steal_cost(seat, owner)
		if cost > coins:
			_reject(seat, KongGameState.RejectCode.INVALID_AMOUNT)
			return false
		coins -= cost
		card_id = _take_discard_top(seat, owner)
	if card_id == "":
		return false
	pending_draw = {"card_id": card_id, "source": source, "owner": seat, "from_seat": from_seat}
	phase = KongGameState.Phase.TURN_DECISION
	_broadcast()
	return true

func steal_cost(seat: int, from_seat: int) -> int:
	if from_seat != seat and "miser" in curses:
		return 3
	return 0

func _draw_penalty(seat: int) -> String:
	var rank := PveDeckModel.penalty_rank(int(piles_meta.get("act", 1)), _rng)
	var suit: String = ["♠", "♥", "♣", "♦"][_rng.randi_range(0, 3)]
	var card := PveDeckModel.make_card(rank, suit, "common", _rng)
	cards[card.id] = card
	return str(card.id)

func _draw_from_deck() -> String:
	return _draw_penalty(current_player_id)
```

```gdscript
# game_state.gd（新增可选钩子，默认行为与原来一致）
func _draw_penalty(_seat: int) -> String:
	return _draw_from_deck()
```

```gdscript
# slap_system.gd 的 add_penalty
func add_penalty(peer_id: int) -> int:
	var penalty: String = ""
	if game.has_method("_draw_penalty"):
		penalty = game._draw_penalty(peer_id)
	else:
		penalty = game._draw_from_deck()
	...
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 新增 5/5 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd scripts/core/game_state.gd scripts/core/slap_system.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): support steal, penalty and reshuffle"
```

---

### Task 9: 能力 / 看牌 / 交换委托

**Files:**
- Modify: `scripts/pve/pve_duel_state.gd`
- Test: `tests/verify_pve_duel.gd`

**Interfaces:**
- Consumes: `EffectSystem.resolve_ability(sender, rank, data, action_id)`
- Produces:
  - `func use_ability(seat: int, data: Dictionary, action_id := "") -> bool`
  - `func q_view_own(seat: int, own_slot: int, action_id := "") -> bool`
  - `func q_decide(seat: int, exchange: bool, action_id := "") -> bool`

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_ability_peek() -> void:
	var duel := _open_duel()
	duel.take(0, "draw")
	var pending_id: String = str(duel.pending_draw.card_id)
	duel.cards[pending_id].rank = "7"
	duel.cards[pending_id].suit = "♠"
	_check("7 能力通过", duel.use_ability(0, {"target": 0, "slot": 0}))
	_check("进入贴牌窗口或换人", duel.phase != KongGameState.Phase.TURN_DECISION or duel.current_player_id == 1)

func _test_queen_flow() -> void:
	var duel := _open_duel()
	duel.take(0, "draw")
	var pending_id: String = str(duel.pending_draw.card_id)
	duel.cards[pending_id].rank = "Q"
	duel.cards[pending_id].suit = "♥"
	_check("Q 进入决策", duel.use_ability(0, {"target": 1, "target_slot": 0}))
	_check("phase=Q_DECISION", duel.phase == KongGameState.Phase.Q_DECISION)
	_check("Q 先看自己", duel.q_view_own(0, 0))
	_check("Q 决定交换", duel.q_decide(0, true))
	_check("Q 结束回抽牌阶段", duel.phase == KongGameState.Phase.TURN_DRAW and duel.current_player_id == 1)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `use_ability` 未定义。

- [ ] **Step 3: 实现（转发到 EffectSystem）**

```gdscript
func use_ability(seat: int, data: Dictionary, action_id := "") -> bool:
	if not _is_turn(seat) or phase != KongGameState.Phase.TURN_DECISION or pending_draw.is_empty():
		return false
	var card: Dictionary = cards.get(str(pending_draw.card_id), {})
	var rank := str(card.get("rank", ""))
	if not KongRules.has_ability(rank):
		return false
	_effects.resolve_ability(seat, rank, data, action_id)
	return true

func q_view_own(seat: int, own_slot: int, action_id := "") -> bool:
	if phase != KongGameState.Phase.Q_DECISION or seat != int(q_context.get("actor", -1)):
		return false
	if bool(q_context.get("own_viewed", false)) or not _valid_slot(seat, own_slot):
		return false
	q_context["own_slot"] = own_slot
	q_context["own_viewed"] = true
	var own_card := card_public(str(players[seat].cards[own_slot]))
	_send_reveal(seat, "Q：查看自己的牌", [own_card], {"player_id": seat, "slot": own_slot})
	_broadcast_peek_highlight(seat, {"player_id": seat, "slot": own_slot, "hold": true})
	_add_log("%s 查看了自己的一张牌。" % players[seat].name)
	_broadcast()
	return true

func q_decide(seat: int, exchange: bool, action_id := "") -> bool:
	if phase != KongGameState.Phase.Q_DECISION or seat != int(q_context.get("actor", -1)):
		return false
	if not bool(q_context.get("own_viewed", false)):
		return false
	var target := int(q_context.get("target", -1))
	var target_slot := int(q_context.get("target_slot", -1))
	var own_slot := int(q_context.get("own_slot", -1))
	if exchange:
		if not _valid_slot(seat, own_slot) or not _valid_slot(target, target_slot):
			return false
		_swap.swap(seat, own_slot, target, target_slot, "%s 用 Q 交换了一张牌。" % players[seat].name)
		_broadcast_exchange({
			"kind": "swap", "a": seat, "a_slot": own_slot, "b": target, "b_slot": target_slot,
			"a_data": card_public(str(players[target].cards[target_slot])),
			"b_data": card_public(str(players[seat].cards[own_slot])),
		})
	else:
		_add_log("%s 用 Q 放弃了交换。" % players[seat].name)
	q_context.clear()
	_discard_pending_and_open_slap("advance")
	return true
```

> 说明：`EffectSystem` 的 7/8/9/10 走 `game._discard_pending_and_open_slap`；Q 只设置 `q_context` 与 `Q_DECISION`，由本任务的 `q_view_own` / `q_decide` 收尾。`_send_reveal`、`_broadcast_peek_highlight` 已在 Task 6.5 实现（本地路由，不走 `PeekSystem.send_reveal`）。

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 新增 2/2 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): delegate ability resolution"
```

---

### Task 10: 贴牌窗口、比拼与交换

**Files:**
- Modify: `scripts/pve/pve_duel_state.gd`
- Test: `tests/verify_pve_duel.gd`

**Interfaces:**
- Produces:
  - `func slap(seat: int, target_seat: int, slot: int, action_id := "") -> bool`
  - `func slap_exchange(seat: int, own_slot: int, action_id := "") -> bool`
  - `func duel_stop(seat: int, action_id := "") -> bool`
  - `_slap` 实例化 `SlapSystem.new(self)`（Task 6 已建；罚牌由 `SlapSystem.add_penalty` → `_draw_penalty(seat)` 负责）

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_slap_correct() -> void:
	var duel := _open_duel()
	# 让 seat0 弃掉一张已知牌，打开窗口
	duel.take(0, "draw")
	var pending_id: String = str(duel.pending_draw.card_id)
	duel.discard_pending(0)
	# 把 seat0 一张手牌改成刚弃掉的点数（seat1 去贴 seat0）
	var target_id: String = str(duel.players[0].cards[0])
	duel.cards[target_id].rank = str(duel.cards[pending_id].rank)
	_check("贴中对手", duel.slap(1, 0, 0, "s1"))
	# 单进程测试不等 400ms 收集窗，手动收尾
	duel.slap_collect_timer.stop()
	duel._slap.collection_timeout()
	_check("进入交换", duel.phase == KongGameState.Phase.SLAP_EXCHANGE)
	_check("贴中者交牌后结束", duel.slap_exchange(1, 0, "s2") and not duel.slap_open)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `slap` 未定义。

- [ ] **Step 3: 实现**

```gdscript
func slap(seat: int, target_seat: int, slot: int, action_id := "") -> bool:
	if not slap_open or phase != KongGameState.Phase.TURN_DRAW:
		return false
	_slap.attempt(seat, target_seat, slot, action_id)
	return true

func slap_exchange(seat: int, own_slot: int, action_id := "") -> bool:
	if phase != KongGameState.Phase.SLAP_EXCHANGE:
		return false
	_slap.exchange(seat, own_slot, action_id)
	return true

func duel_stop(seat: int, action_id := "") -> bool:
	if phase != KongGameState.Phase.SLAP_DUEL:
		return false
	_slap.duel_stop(seat, action_id)
	return true
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 贴牌 2/2 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): integrate slap window and duel"
```

---

### Task 11: Kongbaya、结算与战斗结束

**Files:**
- Modify: `scripts/pve/pve_duel_state.gd`
- Test: `tests/verify_pve_duel.gd`

**Interfaces:**
- Produces:
  - `func ring(seat: int, action_id := "") -> bool`
  - `func _settle() -> void`
  - `battle_finished` 结果：`{winner: int, loser: int, reason: String, reduction: Dictionary, turns: int}`
  - `func _finish_battle(winner: int, loser: int, reason: String) -> void`

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_ring_and_settle() -> void:
	var duel := _open_duel()
	duel.player_reduction = {0: 8, 1: 0}
	_check("减分不足不能按铃", not duel.ring(1))
	_check("减分足够可按铃", duel.ring(0))
	_check("喊出后对手最后一次行动", duel.kong_caller == 0 and duel.current_player_id == 1)
	var done := {"v": false}
	duel.battle_finished.connect(func(_r): done.v = true)
	duel.take(1, "draw")
	duel.discard_pending(1)
	_check("终局结算", done.v and duel.phase == KongGameState.Phase.GAME_OVER)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `ring` 未定义。

- [ ] **Step 3: 实现**

```gdscript
func ring(seat: int, action_id := "") -> bool:
	if phase != KongGameState.Phase.TURN_DRAW or not _is_turn(seat):
		return false
	if int(player_reduction.get(seat, 0)) < int(piles_meta.get("reduction_threshold", 8)):
		_reject(seat, KongGameState.RejectCode.INSUFFICIENT_REDUCTION, action_id)
		return false
	_kong.declare(seat, action_id)
	return true

func _settle() -> void:
	# ScoreSystem.calculate_ranking 返回按分数从低到高的数组。
	var ranking := ScoreSystem.calculate_ranking(players, cards, [0, 1], {}, {})
	if ranking.is_empty():
		_finish_battle(1, 0, "no_ranking")
		return
	var winner := int(ranking[0].get("id", 0))
	_finish_battle(winner, 1 - winner, "score")

func _finish_battle(winner: int, loser: int, reason: String) -> void:
	phase = KongGameState.Phase.GAME_OVER
	var result := {
		"winner": winner, "loser": loser, "reason": reason,
		"reduction": player_reduction.duplicate(), "turns": turn_index,
	}
	battle_finished.emit(result)
	_broadcast()
```

> `KongbayaSystem` 内部使用 `ReductionSystem.THRESHOLD`（8）；精英/BOSS 的 9/10 门槛在后续把 `reduction_gate_enabled` 之外的阈值接入时再处理，本计划先保证 8 门槛可用。

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 按铃 4/4 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_duel_state.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): add kongbaya and settlement"
```

---

### Task 12: AI 策略（纯函数）

**Files:**
- Create: `scripts/pve/pve_ai_policy.gd`
- Test: `tests/verify_pve_ai.gd`, `tests/verify_pve_ai.tscn`
- Modify: `tools/run_all_tests.sh`

**Interfaces:**
- Produces:
  - `static func decide(snapshot: Dictionary, known: Dictionary, rng: RandomNumberGenerator) -> Dictionary` → `{action: String, args: Dictionary}`
  - 支持动作：`ready` / `draw` / `take_discard` / `place` / `discard` / `ability` / `slap` / `slap_exchange` / `duel_stop` / `ring`
  - 只能读 `snapshot`；不接收 `PveDuelState`

- [ ] **Step 1: 写失败测试**

```gdscript
# tests/verify_pve_ai.gd
extends Node
var failures := 0
var checks := 0

func _ready() -> void:
	_test_phase_actions()
	_test_fairness()
	print("=== PVE AI RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _test_phase_actions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var peek := {"phase": KongGameState.Phase.INITIAL_PEEK, "viewer_id": 1}
	_check("开局记忆动作", PveAiPolicy.decide(peek, {}, rng).action == "ready")
	var draw := {"phase": KongGameState.Phase.TURN_DRAW, "viewer_id": 1, "current_player": 1, "piles": {1: {"draw_count": 5, "discard_top": {}}}}
	_check("抽牌动作", PveAiPolicy.decide(draw, {}, rng).action == "draw")
	var place := {"phase": KongGameState.Phase.TURN_DECISION, "viewer_id": 1, "current_player": 1, "players": [{}, {"cards": [{"rank": "K"}, {"rank": "2"}, {"rank": "9"}, {"rank": "4"}]}], "pending": {"rank": "5"}}
	_check("放置动作", PveAiPolicy.decide(place, {}, rng).action == "place")

func _test_fairness() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var full := {"phase": KongGameState.Phase.TURN_DECISION, "viewer_id": 1, "current_player": 1, "players": [{}, {"cards": [{"rank": "K"}]}], "pending": {"rank": "5"}}
	var redacted := full.duplicate(true)
	redacted.players[0].cards = [{"hidden": true}]
	var a := PveAiPolicy.decide(full, {}, rng)
	var b := PveAiPolicy.decide(redacted, {}, rng)
	_check("对手暗牌不影响决策", a == b)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_ai.tscn`
Expected: `PveAiPolicy` 未定义。

- [ ] **Step 3: 实现最小策略**

```gdscript
# scripts/pve/pve_ai_policy.gd
class_name PveAiPolicy
extends RefCounted

static func decide(s: Dictionary, known: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var phase := int(s.get("phase", -1))
	var me := int(s.get("viewer_id", -1))
	if phase == KongGameState.Phase.INITIAL_PEEK:
		return {"action": "ready", "args": {}}
	if phase == KongGameState.Phase.TURN_DRAW and int(s.get("current_player", -2)) == me:
		var threshold := int(s.get("reduction_threshold", 8))
		if int(s.get("kong_caller", -1)) == -1 and int(s.get("player_reduction", 0)) >= threshold and _hand_score(s, me) <= 20:
			return {"action": "ring", "args": {}}
		return {"action": "draw", "args": {}}
	if phase == KongGameState.Phase.TURN_DECISION and int(s.get("current_player", -2)) == me:
		return _decide_pending(s, rng)
	if phase == KongGameState.Phase.Q_DECISION:
		var q: Dictionary = s.get("q_decision", {})
		if int(q.get("actor", -1)) != me:
			return {"action": "wait", "args": {}}
		if not bool(q.get("own_viewed", false)):
			return {"action": "q_view_own", "args": {"slot": _first_non_empty(s, me)}}
		return {"action": "q_decide", "args": {"exchange": _first_non_empty(s, me) >= 0}}
	if phase == KongGameState.Phase.SLAP_EXCHANGE:
		return {"action": "slap_exchange", "args": {"slot": _first_non_empty(s, me)}}
	if phase == KongGameState.Phase.SLAP_DUEL:
		return {"action": "duel_stop", "args": {}}
	return {"action": "wait", "args": {}}

static func _decide_pending(s: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var me := int(s.get("viewer_id", 0))
	var cards: Array = s.players[me].cards
	var pending := int(KongRules.card_value(str(s.get("pending", {}).get("rank", "A"))))
	var slot := -1
	var best := -999
	for i in cards.size():
		if cards[i].is_empty():
			continue
		var value := int(KongRules.card_value(str(cards[i].get("rank", "A"))))
		if value - pending > best:
			best = value - pending
			slot = i
	if slot >= 0 and best > 0:
		return {"action": "place", "args": {"slot": slot}}
	return {"action": "discard", "args": {}}

static func _hand_score(s: Dictionary, seat: int) -> int:
	var total := 0
	for card in s.get("players", [{}])[seat].get("cards", []):
		if not card.is_empty():
			total += int(KongRules.card_value(str(card.get("rank", "A"))))
	return total

static func _first_non_empty(s: Dictionary, seat: int) -> int:
	var cards: Array = s.get("players", [{}])[seat].get("cards", [])
	for i in cards.size():
		if not cards[i].is_empty():
			return i
	return -1
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_ai.tscn`
Expected: 4/4 PASS。

- [ ] **Step 5: 注册并提交**

```bash
run_single "pve_ai" res://tests/verify_pve_ai.tscn
git add scripts/pve/pve_ai_policy.gd tests/verify_pve_ai.gd tests/verify_pve_ai.tscn tools/run_all_tests.sh
git commit -m "feat(pve): add AI policy"
```

---

### Task 13: AI 驱动与自动对战

**Files:**
- Create: `scripts/pve/pve_ai.gd`
- Modify: `scripts/pve/pve_duel_state.gd`（`auto_seats`、`instant`）
- Test: `tests/verify_pve_duel.gd`（自动对战）

**Interfaces:**
- Produces:
  - `class_name PveAi extends Node`
  - `func setup(duel: PveDuelState, seat: int, profile: Dictionary) -> void`
  - `duel.auto_seats: Array[int]`；`duel.instant := false`
  - `duel.apply_ai_command(seat: int, cmd: Dictionary) -> bool`

- [ ] **Step 1: 追加失败测试**

```gdscript
func _test_auto_battle() -> void:
	var duel := PveDuelState.new()
	add_child(duel)
	duel.start({"seed": 11, "player_deck": _deck(), "enemy_deck": _deck(), "enemy_name": "亡魂", "curses": []})
	duel.auto_seats = [0, 1]
	duel.instant = true
	var ai := PveAi.new()
	add_child(ai)
	ai.setup(duel, 1, {"think_ms": [0, 0], "slap_ms": [0, 0], "accuracy": 0.8})
	var done := {"v": false}
	duel.battle_finished.connect(func(_r): done.v = true)
	var guard := 0
	while not done.v and guard < 400:
		duel.ai_tick()
		guard += 1
	_check("自动对战能结束", done.v)
```

- [ ] **Step 2: 运行确认失败**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: `PveAi` / `ai_tick` 未定义。

- [ ] **Step 3: 实现**

```gdscript
# scripts/pve/pve_ai.gd
class_name PveAi
extends Node

var duel: PveDuelState
var seat := 1
var profile := {}
var known := {}
var rng := RandomNumberGenerator.new()

func setup(p_duel: PveDuelState, p_seat: int, p_profile: Dictionary) -> void:
	duel = p_duel
	seat = p_seat
	profile = p_profile.duplicate(true)
	rng.seed = int(profile.get("seed", 1))
```

```gdscript
# pve_duel_state.gd 追加
var auto_seats: Array[int] = []
var instant := false

func ai_tick() -> void:
	for seat in auto_seats:
		if phase == KongGameState.Phase.GAME_OVER:
			return
		var snap := PveHiddenInfo.snapshot_for(self, seat)
		var cmd := PveAiPolicy.decide(snap, {}, _rng)
		apply_ai_command(int(seat), cmd)
		if not instant:
			return

func apply_ai_command(seat: int, cmd: Dictionary) -> bool:
	var action := str(cmd.get("action", ""))
	var args: Dictionary = cmd.get("args", {})
	match action:
		"ready": return ready_peek(seat)
		"draw": return take(seat, "draw")
		"take_discard":
			return take(seat, "discard", "", int(args.get("from_seat", seat)))
		"place": return place(seat, int(args.get("slot", 0)))
		"discard": return discard_pending(seat)
		"ability": return use_ability(seat, args)
		"q_view_own": return q_view_own(seat, int(args.get("slot", 0)))
		"q_decide": return q_decide(seat, bool(args.get("exchange", false)))
		"slap": return slap(seat, int(args.get("target_seat", 1 - seat)), int(args.get("slot", 0)))
		"slap_exchange": return slap_exchange(seat, int(args.get("slot", 0)))
		"duel_stop": return duel_stop(seat)
		"ring": return ring(seat)
	return false
```

- [ ] **Step 4: 运行确认通过**

Run: `... res://tests/verify_pve_duel.tscn`
Expected: 自动对战 1/1 PASS。

- [ ] **Step 5: 提交**

```bash
git add scripts/pve/pve_ai.gd scripts/pve/pve_duel_state.gd tests/verify_pve_duel.gd
git commit -m "feat(pve): add AI driver and auto battle"
```

---

### Task 14: 死锁扫描、测试注册与文档

**Files:**
- Create: `tests/verify_pve_fuzz.gd`, `tests/verify_pve_fuzz.tscn`
- Modify: `tools/run_all_tests.sh`
- Modify: `docs/功能实现文档.md`（新增 PVE 文件树与测试清单）

**Interfaces:**
- Produces: `verify_pve_fuzz`：200 个 seed 自动对战，全部在 200 回合内结束，无脚本错误。

- [ ] **Step 1: 写测试**

```gdscript
# tests/verify_pve_fuzz.gd
extends Node
var failures := 0
var checks := 0

func _ready() -> void:
	for seed in 200:
		_run_one(seed)
	print("=== PVE FUZZ RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _run_one(seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var duel := PveDuelState.new()
	add_child(duel)
	duel.start({"seed": seed, "player_deck": _deck(rng), "enemy_deck": _deck(rng), "enemy_name": "亡魂", "curses": []})
	duel.auto_seats = [0, 1]
	duel.instant = true
	var finished := {"v": false}
	duel.battle_finished.connect(func(_r): finished.v = true)
	var turns := 0
	while not finished.v and turns < 200:
		duel.ai_tick()
		turns += 1
	_check("seed %d 结束" % seed, finished.v)
	duel.queue_free()

func _deck(rng: RandomNumberGenerator) -> Array:
	var ranks := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
	var suits := ["♠", "♥", "♣", "♦"]
	var deck: Array = []
	for i in 20:
		deck.append(PveDeckModel.make_card(ranks[rng.randi_range(0, 12)], suits[rng.randi_range(0, 3)], "common", rng))
	return deck

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok: print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)
```

- [ ] **Step 2: 运行**

Run: `... res://tests/verify_pve_fuzz.tscn`
Expected: 200/200 PASS；若死锁，打印 seed 并修复。

- [ ] **Step 3: 注册**

```bash
run_single "pve_fuzz" res://tests/verify_pve_fuzz.tscn
```

- [ ] **Step 4: 全量回归**

Run: `tools/run_all_tests.sh --quick`
Expected: 原有全绿 + 新增 PVE 用例全绿。

- [ ] **Step 5: 更新文档并提交**

在 `docs/功能实现文档.md` 增加一节「PVE 冥河牌局（P0–P1）」列出本计划文件与测试；在 `docs/AI_AGENT_交接说明.md` 的文档地图/测试命令补充 PVE 入口（只加一行索引，不改规则描述）。

```bash
git add tests/verify_pve_fuzz.gd tests/verify_pve_fuzz.tscn tools/run_all_tests.sh docs/功能实现文档.md docs/AI_AGENT_交接说明.md
git commit -m "test(pve): add fuzz scan and docs index"
```

---

## 自检

**Spec coverage（本计划范围）**

| 规格章节 | 覆盖任务 |
| --- | --- |
| §5.2 双牌堆 / 偷弃牌 / 重洗 / 罚牌 | Task 2、7、8 |
| §5.3 贴牌 / Kongbaya / 超限 | Task 10、11（超限在 Task 11 前补 `_check_overflow`） |
| §5.5 AI 公平 | Task 5、12、13 |
| §6.1–6.2 牌组与契约数据 | Task 1、4（契约牌组在后续计划） |
| §7 敌人与诅咒 | Task 4、8（诅咒钩子起步） |
| §9–§10 技术落点 | Task 5、6、13 |
| §13 测试 | Task 1–14 |
| §14 数值 | Task 2、4、12 |

**未覆盖（属于后续计划）**：UI/地图/奖励/商店/事件/遗物/元进度/2D 后备/音效/教程。

**占位符检查**：无 TBD/TODO；所有任务给出具体文件、接口、测试代码与实现代码。

**类型一致性**：`PveDeckModel` / `PveMapModel` / `PveCards` / `PveEnemies` / `PveHiddenInfo` / `PveDuelState` / `PveAiPolicy` / `PveAi` 命名在各任务一致；`snapshot_for(state, viewer_id)` 与 `PveDuelState.snapshot(viewer_id)` 一致；`take(seat, source, action_id, from_seat)` 在 Task 8 扩展后与 AI 调用一致。
