# testing：验证入口与按范围选测

> **权威结果以脚本输出为准，不要相信文档里的“xx/xx”通过数**——它们会随代码变化而过期。
>
> 一键全量：`tools/run_all_tests.sh`（编译检查 + 单进程 + 双实例 + Python 目录/账号 + 网络注入，汇总 PASS/FAIL，失败 exit 1）。

## 基本用法

```bash
# 全量（较慢）
tools/run_all_tests.sh

# 只跑单进程核心回归（跳过双实例/网络注入）
tools/run_all_tests.sh --quick

# 按范围选测（推荐日常使用）
tools/run_all_tests.sh --area core
tools/run_all_tests.sh --area ui
tools/run_all_tests.sh --area table3d
tools/run_all_tests.sh --area lobby
tools/run_all_tests.sh --area net
tools/run_all_tests.sh --area shop

# 覆盖 Godot 路径
GODOT=/path/to/Godot tools/run_all_tests.sh --quick
```

## 写新测试

新测试继承 `tests/test_base.gd`（`TestBase`），只实现 `_suite_name()` 与 `_run()`；需要异步初始化时覆写 `_setup()`。旧的 `verify_*.gd` 暂保留各自的样板，后续可逐步迁移。

## 单测直接用 Godot

```bash
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

# 编译检查
"$GODOT" --headless --path . --quit-after 5

# 任意单测
"$GODOT" --headless --path . res://tests/verify_protocol.tscn
"$GODOT" --headless --path . res://tests/verify_table3d_interaction.tscn
```

## 双实例 / 网络注入

```bash
# 双实例（host 与 client 各一行，成对跑）
"$GODOT" --headless --path . res://tests/verify_net.tscn -- -role host
"$GODOT" --headless --path . res://tests/verify_net.tscn -- -role client

# 网络条件注入（ProxyRelay 7011 → 7007）
"$GODOT" --headless --path . res://tests/verify_proxy.tscn -- -role host -scenario latency
"$GODOT" --headless --path . res://tests/verify_proxy.tscn -- -role client -scenario latency

# 断线重连（relay 黑障 3s~11s）
"$GODOT" --headless --path . res://tests/verify_proxy.tscn -- -role host -scenario baseline -mode reconnect
"$GODOT" --headless --path . res://tests/verify_proxy.tscn -- -role client -scenario baseline -mode reconnect
```

`verify_proxy` 场景：`baseline` / `latency` / `loss` / `jitter`；参数 `-latency X -loss X -jitter X -seed N`。丢包/乱序发生在数据报层会被 ENet 可靠通道吸收，所以它测的是链路物理特性下的健壮性；RPC 幂等由 `verify_protocol` 覆盖。

## 按范围选测

| area | 主要测试 |
|---|---|
| `core` | protocol / swap / duel / reconnect / kongbaya / settlement / series / economy / shop / relics / relic_rules / relic_ui / item_cards / turn_effect / turn_effect_rules / reduction |
| `ui` | actions / j_swap / q_hold / card_skin / stat_panel / hint / hint_hud / card_animation / card_fly / settlement / tutorial / restart / hand_pose / hover_state / item_hand / keybind / manual |
| `table3d` | table3d_layout / table3d / table3d_mouse / table3d_interaction / table3d_exchange / table3d_relics / table3d_tuner / card_fly / card_animation / board3d / manual / robot_avatar / nose / mark / emote / camera_fly |
| `lobby` | lobby / directory_client / pool_registrar / room_pool_e2e / account_client / steam_stub / dedicated |
| `net` | net（双实例）/ proxy（网络注入）/ protocol / reconnect / dedicated |
| `shop` | shop / relics / relic_rules / relic_ui / table3d_relics / item_cards / item_hand / economy / series |

## 性能基准

`tests/bench_server.tscn`：4 人、5000×4 快照。参考量级：单次快照约几十 µs、4 人广播约 0.16 ms、约 2.7 KB/人 JSON，远低于 60fps 帧预算。当前规模无需为服务器性能重构。
