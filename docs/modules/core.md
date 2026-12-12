# core：服务器权威与规则核心

> 权威规则/产品规格见 `docs/KONG_开发文档.md`；协议/快照字段见 `docs/网络协议_V1.md`。本文件只给 Agent 的**结构地图与不变量**，不重复规则正文。
>
> 核心文件：`scripts/core/game_state.gd`（状态机 + RPC 端点 + 命令校验，唯一权威）。

## 架构不变量（禁止无理由重构）

1. `GameState` 保存完整 `deck` / `discard_pile` / `cards` / 各玩家手牌；客户端不保存权威牌面。
2. 客户端只能调 `request_*` 意图方法；服务器收到 RPC 后再校验调用者、阶段、目标。
3. `HiddenInfo._snapshot_for(viewer_id)` 按接收者生成状态；结算前普通手牌槽位不含 `rank/suit/value`。
4. 看牌走 `receive_reveal` 定向消息，一次性展示；不要把已知牌写入公共状态。
5. 贴牌窗口无固定时长：弃牌/用技能后 `slap_open=true` 并推进回合，**下一玩家抽牌时关闭**；同一窗口内可**多次**尝试，正确且先到者立即关窗，贴错每次罚牌。多人同时贴中 → 400ms 收集 → `SLAP_DUEL` 比拼。
   - 贴牌动画走 `card_exchange_animated` 事件（`slap_penalty` / `slap_resolved` / `slap_gift`），服务器在 `_broadcast_state` **之前**广播，客户端用旧布局定位。
   - `slap_gift` **不含牌面**（防泄漏）；`slap_resolved` 含被贴的牌与 `actor`。
6. 规则层不依赖 IP / UI 节点 / 房主画面；未来 Headless VPS 复用 `GameState`。
7. `run_state` / `RunModifier` 是扩展缝，默认不启用。
8. **身份与连接解耦**：玩家身份为 `seat_id`（0..N-1，注册顺序）；`players` / `turn_order` / `current_player_id` / 快照玩家字段一律用 seat；`peer_id` 只是当前连接，掉线重连会变而 seat 不变。所有 RPC 入口用 `_peer_to_seat(sender)` 转换。
9. **断线 = 标记离线 + 条件暂停，可重连恢复**：非当前行动者掉线游戏继续；当前行动者（或开局记忆阶段任一玩家）离线时 `suspended=true` 并拒绝所有操作（`MATCH_SUSPENDED`）。注册发 `player_token`，客户端持久化到 `user://identity.cfg`；凭 token `request_reconnect` 认领原座位。房主可 `request_kick_offline(seat)` / `request_abort_match` / `request_close_room`。踢出后剩余人数 < `MIN_PLAYERS` 自动中止回大厅。
10. **遗物效果只对持有者生效**（`run_state.relic_inventories`，每人最多 3 件）：未持遗物一律 no-op；护盾保护**槽位**；Joker +2 只作用于仍是 JOKER 且持有者存活的分值。

## 状态机（`GameState.Phase` 数值不可随意变更，需同步 UI 与测试）

| 值 | 名称 | 允许主要动作 |
|---:|---|---|
| 0 | LOBBY | 注册、房主开始 |
| 1 | INITIAL_PEEK | 玩家确认记住开局两张牌 |
| 2 | TURN_DRAW | 当前玩家抽牌/取弃牌顶/喊 Kongbaya；`slap_open` 时所有人可贴牌 |
| 3 | TURN_DECISION | 替换、弃抽到的牌、发动技能 |
| 4 | Q_DECISION | Q 操作者决定不换或交换 |
| 5 | SLAP_WINDOW | 已弃用；贴牌窗口改为 `slap_open` 标志 |
| 6 | SLAP_EXCHANGE | 贴中他人者交出一个槽位 |
| 7 | GAME_OVER | 公开所有牌并显示结果 |
| 8 | SLAP_DUEL | 多人同时贴中 → 比拼 bar |
| 9 | BET | 已弃用（保留枚举值以保证 SHOP=10 稳定） |
| 10 | SHOP | 非把末结算后商店：限购 1 件或跳过，全员完成开下一局 |
| 11 | EFFECT_PASS | 6：打出 6/红 Joker 时顺时针选牌传递 |
| 12 | EFFECT_REVEAL | 全员 Ready 后展示本局效果 5s，期间禁止操作 |

## 服务器子系统（已拆分）

| 文件 | 职责 |
|---|---|
| `game_state.gd` | 状态机 + RPC 端点 + 命令校验（唯一权威） |
| `hidden_info.gd` | 快照投影（server 完整 → viewer 视角）。**快照字段的权威定义处** |
| `score_system.gd` | 结算/排名 |
| `turn_system.gd` | 回合推进决策 |
| `effect_system.gd` | 卡牌能力执行（7/8/9/10/J/Q） |
| `peek_system.gd` | 看牌揭示 |
| `swap_system.gd` | J/Q 交换 |
| `slap_system.gd` | 贴牌窗口 + 400ms 收集 + 比拼裁决 + 动画事件广播 + `add_penalty` |
| `kongbaya_system.gd` | Kongbaya 最终轮 |
| `network.gd` | ENet 连接/大厅/断线 |

规则常量在 `scripts/core/kong_rules.gd`；纯数学/模型尽量独立成 `*_model.gd` / `*_math.gd`，用 headless 测试覆盖。

## 快照与 run_state

- 快照是**裸 Dictionary**，没有类型 schema。字段名以 `scripts/core/hidden_info.gd` 与 `docs/网络协议_V1.md` 为准。
- UI 里大量 `state.get("xxx")`；写错键只会得到 `null`，不会报错。改动快照字段时必须同时改 `hidden_info.gd`、协议文档和消费端。
- `run_state` 也是裸字典（系列赛级状态），键散落在 `game_state.gd`，常见键：
  - 系列赛：`match_limit`、`effect_mode`、`fixed_effect`、`shop_enabled`
  - 经济：`start_health`、`start_currency`、`shop_price`、`prev_winners`
  - 商店：`shop_locks`、`refresh_counts`、`card_refresh_counts`
  - 遗物/道具：`relic_inventories`、`item_inventories`
  - 护盾：`shield_match`、`shield_owner`、`shield_slot`
- 规划中的 `scripts/core/snapshot_schema.gd` 会集中字段名常量与测试期 `validate()`；新代码优先使用常量而非裸字符串。

## 开发/测试开关（混在生产逻辑里，改动前先判断）

`game_state.gd` 内：

- `debug_duel`（O 键）：贴牌不判正确性 + 双贴即比拼。
- `dev_test_mode`（T 面板）：开发者模式总开关；飞行相机也受它 gate。
- `dev_test_effect`：强制本局随机增强。
- `reduction_gate_enabled` / `turn_effect_rules_enabled`：规则闸门。
- `_test_deck_all_sixes()` / `_test_deck_all_bombs()`：测试牌堆。

## 错误码

`GameState.RejectCode`（新增放末尾，避免位移）：

`PROTOCOL_VERSION_MISMATCH`、`ROOM_FULL`、`ROOM_NOT_OPEN`、`NOT_HOST`、`NOT_ENOUGH_PLAYERS`、`MATCH_NOT_ACTIVE`、`INVALID_PHASE`、`NOT_CURRENT_PLAYER`、`INVALID_SLOT`、`INVALID_TARGET`、`INVALID_SOURCE`、`ABILITY_FORBIDDEN`、`DRAW_UNAVAILABLE`、`ALREADY_ATTEMPTED_SLAP`（已弃用但保留）、`DUPLICATE_OR_EXPIRED_ACTION`、`MATCH_ABORTED_PLAYER_LEFT`、`HOST_DISCONNECTED`、`NOT_DUEL_CONTESTANT`、`ALREADY_STOPPED`、`MATCH_SUSPENDED`、`INVALID_TOKEN`、`SPECTATOR`、`INVALID_AMOUNT`、`INVALID_OFFER`、`PROTECTED`。

## 相关文档

- 规则/产品权威：`docs/KONG_开发文档.md`
- 协议/快照字段：`docs/网络协议_V1.md`
- 验收用例：`docs/验收与测试计划.md`
- 功能/文件映射：`docs/功能实现文档.md`
- 已解决 bug 诊断：`docs/BUG档案.md`、本目录 `known-bugs.md`
