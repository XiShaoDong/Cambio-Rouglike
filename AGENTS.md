# AGENTS.md — KONG 工程入口（AI Agent 必读）

> 先读本文件，再按任务读 `docs/modules/` 下对应模块。**规则/协议/验收的权威是下方“权威文档”，本文件不重复正文。**
>
> 项目：Godot **4.6**，KONG（Cambio + 轻度 Roguelike），局域网/联机，房主权威。
> 核心逻辑：`scripts/core/game_state.gd`（唯一权威）+ `hidden_info.gd`（按视角投影快照）。
> UI 组合根：`scripts/ui/main.gd`。3D 视图：`scripts/ui/table3d_view.gd`。

## 必读顺序

1. 本文件（不变量 + 命令 + 文档地图）。
2. 按任务读模块：`docs/modules/core.md` / `net.md` / `ui.md` / `table3d.md` / `lobby.md` / `shop.md`。
3. 改规则读 `docs/KONG_开发文档.md`；改协议/快照读 `docs/网络协议_V1.md`；加/改用例读 `docs/验收与测试计划.md`。
4. 复现旧 bug 读 `docs/modules/known-bugs.md` → `docs/BUG档案.md`。

## 架构不变量（禁止无理由重构）

1. `GameState` 保存权威牌面；客户端不保存权威牌面，只读快照/定向揭示。
2. 客户端只调 `request_*`；服务器 `server_*` RPC 再校验调用者、阶段、目标。
3. `HiddenInfo._snapshot_for(viewer_id)` 按接收者生成；结算前普通手牌槽位不含 `rank/suit/value`。
4. 看牌走 `receive_reveal` 定向消息，不写入公共状态。
5. 贴牌窗口由 `slap_open` 标志控制，无固定时长；下一玩家抽牌时关闭；动画事件先于 `_broadcast_state` 广播。
6. 规则层不依赖 IP / UI 节点 / 房主画面；Headless VPS 复用 `GameState`。
7. `run_state` / `RunModifier` 是扩展缝，默认不启用。
8. 玩家身份是 `seat_id`；`peer_id` 只是连接 id，重连会变。所有 RPC 入口用 `_peer_to_seat`。
9. 掉线 = 标记离线 + 条件暂停；凭 `player_token` 重连认领原座位。
10. 遗物只对持有者生效；护盾保护槽位；Joker +2 只在牌面仍是 JOKER 且持有者存活时结算。

## 状态机

`Phase` 数值不可随意变更，需同步 UI 与测试：0 LOBBY / 1 INITIAL_PEEK / 2 TURN_DRAW / 3 TURN_DECISION / 4 Q_DECISION / 5 SLAP_WINDOW（弃用）/ 6 SLAP_EXCHANGE / 7 GAME_OVER / 8 SLAP_DUEL / 9 BET（弃用）/ 10 SHOP / 11 EFFECT_PASS / 12 EFFECT_REVEAL。详见 `docs/modules/core.md`。

## 常用命令

```bash
# 编译检查
"${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --path . --quit-after 5

# 全量 / 快速 / 按范围
tools/run_all_tests.sh
tools/run_all_tests.sh --quick
tools/run_all_tests.sh --area core     # core | ui | table3d | lobby | net | shop

# 单个测试
"${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --path . res://tests/verify_protocol.tscn
```

- **测试结果以脚本输出为准**；不要相信文档里写死的通过数。
- 不启动 GUI。headless 验证通过后再总结。
- 测试分组与双实例/网络注入命令见 `docs/testing.md`。

## 文档地图

### 权威（与代码冲突时以这些为准）

| 文档 | 职责 |
|---|---|
| `docs/KONG_开发文档.md` | 规则/产品/架构主规格（R-xx） |
| `docs/网络协议_V1.md` | RPC/快照字段、错误码、隐私/幂等契约 |
| `docs/验收与测试计划.md` | 用例与验证闸门 |
| `docs/BUG档案.md` | 已解决 bug 的复现/根因/修复/诊断 |
| `docs/未解决的BUG.md` | 未复现/未确认根因的问题 |

### 模块地图（Agent 日常入口）

| 文档 | 内容 |
|---|---|
| `docs/modules/core.md` | 服务器权威子系统、不变量、状态机、快照/run_state、开发开关、错误码 |
| `docs/modules/net.md` | 连接模型、版本 checksum、消息/隐私、断线重连、房间池 |
| `docs/modules/ui.md` | 2D 界面、交互、结算、卡牌视图、动作模型 |
| `docs/modules/table3d.md` | 3D 视图、布局/相机/拾取/飞牌/看板/角色 |
| `docs/modules/lobby.md` | 大厅、等待房间、房间设置、房间池 |
| `docs/modules/shop.md` | 商店、遗物效果、道具卡 |
| `docs/modules/known-bugs.md` | 易复发 bug 速查 |
| `docs/testing.md` | 测试入口、按范围选测、网络注入 |

### 历史 / 设计档案（按需读，默认不读）

- `docs/changelog/`：历史交接与批次流水账（含已归档的旧 `AI_AGENT_交接说明.md` 全文）。
- `docs/superpowers/specs/`、`docs/superpowers/plans/`：具体功能的设计/计划，只在实现该功能时读。
- `docs/3D角色与场景说明.md`、`docs/UI开发.md`、`docs/功能实现文档.md`、`docs/UI主题规范.md`：模块相关时按需读。
- `docs/修改日志.md`：**开发者个人追踪，gitignore；Agent 不要读，只在每次任务结束时追加**。
- `docs/游戏瘦身计划.md`、`docs/资源未使用扫描.md`、`docs/问题档案.md`、`docs/遗物设计卡模板.md`、`docs/联机部署手册.md`：非日常入口，按具体任务取用；其中扫描/计划类可能已过期。

## 工作方式

1. 先说明改哪个模块、为何不破坏上面 10 条不变量。
2. 一次只解决一个可验证问题；保留文件名/RPC 名/状态机，除非迁移计划写清楚。
3. **用户只要求文档/设计时，不得顺手重构或补写游戏代码。**
4. 改规则前更新 `KONG_开发文档.md`；改协议前更新 `网络协议_V1.md`；改快照时同步 `hidden_info.gd`、协议文档与消费端。
5. 未决/歧义项写 `docs/问题档案.md`；系统级/冻结规则问题暂停并询问。
6. 提交按 `feat/fix/doc` 分类；不要提交 `docs/修改日志.md`。
7. 每次任务结束向 `docs/修改日志.md` 追加一条记录（只追加，不提交）。
8. 拆分 `game_state.gd` 时：**RPC 入口留在原节点只做转发**，否则 Godot RPC checksum 变化会让新旧端不兼容。

## 改代码前的硬门槛

- 先看 `git status`。若有未提交改动，先确认/提交/另开分支，再重构。
- 改完至少跑对应 `--area`；跨模块改动跑 `--quick`；协议/网络改动跑全量。
- 不要新增 TODO/FIXME；需要后续处理的事项写进 `docs/问题档案.md`。
