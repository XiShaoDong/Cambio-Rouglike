# net：网络、隐私与部署

> 字段/错误码/幂等的**权威**见 `docs/网络协议_V1.md`；部署排障见 `docs/联机部署手册.md`。本文件是 Agent 的结构地图。

## 连接模型

- 房主 `Network.host_game`（ENet peer ID = 1）；客户端 `Network.join_game` + 注册昵称。默认 UDP 端口 `7007`。
- 命令进入 server `server_*` RPC → 私有 `_server_*` 验证；失败回 `receive_toast` / 错误码。
- 身份是 `seat`，不是 `peer_id`。掉线重连后 `peer_id` 变、`seat` 不变；所有 RPC 入口用 `_peer_to_seat(sender)`。

## 关键约束：版本必须一致

Godot 4 MultiplayerAPI 按节点方法集做 RPC checksum。客户端与专用服务器**两侧代码必须完全同版本**；`/root/GameState` 方法集不一致会整体拒 RPC（日志 `rpc node checksum failed`），表现为“网络通但进不了房/无响应”。

- 修复：把当前分支推到 VPS 并重启 `kong-server`。
- 拆分 `game_state.gd` 时，**RPC 入口必须留在 `game_state.gd`**，只做转发，否则 checksum 变化会让新旧端互不兼容。

## 消息与隐私

- 状态消息：`receive_lobby` / `receive_state` / `receive_reveal` / `receive_toast` / `receive_peek_highlight`。
- 牌面只允许出现在：弃牌顶、行动者的待处理抽牌、结算牌、定向 `receive_reveal`。
- `discard_history`（曾进入弃牌堆、当时已公开）+ `discard_count` 供 3D 弃牌堆与 Stats 面板；不含隐藏牌面。
- `peek_highlight` 只含 `{player_id, slot}`，**不含牌面**；非当前玩家看到的大牌为背面（`pending.hidden=true`）。
- 3D 看牌：被看的牌翻到“黑底闭眼”占位面（`assets/Cards/peek_hidden.svg`）+ 蓝光；Q 的两张看牌带 `hold`，保持到本次决策结束。
- 交换动画：`card_exchange_animated`（kind: `replace` / `swap` / `discard` / `slap_penalty` / `slap_resolved` / `slap_gift` / `effect_pass`），各客户端用自己视角的 `_card_slots` 定位。`slap_gift` / `slap_penalty` 不含牌面。
- 注视 `look`（纯表现层，不入快照）：约 12Hz `server_look(target, zoom)` → 服务器转发 `receive_look(seat, target, zoom)`。
- Mark / Emote：`server_mark` / `receive_mark`、`server_emote` / `receive_emote`，纯表现层，不入快照。

## 请求入口

| RPC | 阶段/条件 |
|---|---|
| `slap` | `TURN_DRAW` 且 `slap_open` |
| `slap_exchange` | `SLAP_EXCHANGE` |
| `slap_duel_stop` | `SLAP_DUEL`，仅候选人 |
| `request_use_ability` / `request_discard_draw` | 当前玩家决策阶段 |
| `request_reconnect` | 凭 `player_token` 认领座位 |
| `request_kick_offline(seat)` / `request_abort_match` / `request_close_room` | 房主 |
| `set_effect_mode` / `set_shop_enabled` / `set_match_options` | LOBBY + 房主 + `action_id` |

## 断线重连（实现落点）

| 文件 | 内容 |
|---|---|
| `scripts/core/game_state.gd` | seat 身份重构；`_peer_to_seat` / `_seat_by_token`；离线标记 + `_is_suspended` / `_guard_suspended`；`request_reconnect` + `_send_resume_hand`；房主踢出/中止/解散；`MATCH_SUSPENDED` / `INVALID_TOKEN` |
| `scripts/core/hidden_info.gd` | 快照 seat 语义；`suspended` / `offline_players` |
| `scripts/core/peek_system.gd` | `send_reveal` 按 seat 路由 |
| `scripts/ui/main.gd` | token 持久化（`user://identity.cfg`）、重连入口、`_on_resume_hand`、窗口关闭拦截 |
| `scripts/ui/game_view.gd` | 暂停时的房主操作按钮；`_resume_hand_map` 恢复本人手牌 |
| `scripts/ui/lobby_view.gd` | 解散/退出按钮、`reset_lobby()` |
| `tests/verify_reconnect.gd` | 断线/重连/踢出/解散/token/手牌恢复 |

## 房间池 / 目录服务

- VPS 常驻 4 个 dedicated 实例（UDP 7007–7010）；目录服务维护 `idle/reserved/in_use` 与 `POST /allocate_room`。
- 池满 `NO_ROOM`；`reserved` 30s 超时回 idle；`in_use` 且心跳 `players=0` 持续 120s 回 idle。
- 大厅快照 `room_code` 由服务器权威下发；`scripts/net/pool_registrar.gd` 登记；`deploy/kong-room@.service` 部署模板。
- 测试：`server/directory/test_directory.py`、`verify_directory_client`、`verify_pool_registrar`、`verify_room_pool_e2e`（双进程）。

## 测试

- 双实例：`verify_net`（host + client 各跑一次）。
- 网络条件注入：`verify_proxy`（`ProxyRelay` UDP 中继，7011 → 7007），场景 `baseline` / `latency` / `loss` / `jitter`，重连模式 `-mode reconnect`。
- 命令与分组见 `docs/testing.md`。
