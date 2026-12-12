# lobby：大厅、等待房间与设置

> 主要由 `scripts/ui/lobby_view.gd` 实现；服务端状态在 `game_state.gd` 的 LOBBY 阶段。规则权威见 `KONG_开发文档.md`，协议字段见 `网络协议_V1.md`。

## 结构

- 宽屏与紧凑双布局；默认主题 `dark-1`（`settings.gd` 默认 + `main.gd` 兜底；`user://settings.cfg` 用户值可覆盖）。
- 主菜单：品牌 header、“加入现有房间”卡片、房间码输入（`clear_button_enabled`）、创建/加入按钮、头像。
- 宽屏房间：顶栏房间码/品牌/状态；左列席位卡流；中央舞台卡（标题 + 房间码 + 玩法/系列赛/对局详情控件）；右列开始/邀请/解散。
- 席位卡 `lobby_seat_card.gd`：空席虚线边框，占席 solid（房主 accent）；头像随占/空切换实/虚线。
- 弹窗统一走 `lobby_view._make_modal()`（全屏遮罩 + 居中卡片 + accent 标题 + 主题化按钮），替代原生 `ConfirmationDialog`；支持回车提交、点遮罩关闭、自动聚焦。
- 设置菜单 `settings_menu.gd`：面板圆角 14 / alpha 0.98，输入框与按钮套大厅同款样式。

## 房间设置（服务器权威 + 本地乐观更新）

| 设置 | RPC | 约束 |
|---|---|---|
| 系列赛局数 `match_limit` | `set_match_limit` | 2–10，默认 5，LOBBY + 房主 |
| 随机增强 `effect_mode` / `fixed_effect` | `set_effect_mode` | `normal` / `random` / `fixed`；fixed 仅 `six_swap` / `plus_one` / `bomb` |
| 商店开关 `shop_enabled` | `set_shop_enabled` | LOBBY + 房主 |
| 初始血量/金钱/商店价 | `set_match_options` | 1–10 / 0–9999 / 5–500；LOBBY + 房主 |

- 非法值 → `INVALID_SETTING`（协议字段以 `网络协议_V1.md` 为准）。
- 所有设置走“本地乐观更新 + 服务器广播收敛”；快照只读下发，非房主控件 disabled。

## 房间池 / 在线建房

- 创建房间可选「在线房间 / 局域网房间」：`main.create_online_room()` → `allocate` → `join_room` → 直连，首个连入者即房主。
- VPS 常驻 4 个 dedicated 实例（UDP 7007–7010）；目录服务池状态 `idle/reserved/in_use`。
- 大厅快照 `room_code` 由服务器下发；重连/后来加入/换码后都能显示真实房间码。
- 详见 `docs/modules/net.md`。

## 回大厅 / 解散

- 把末结算页房主按钮“回到等待房间” → `request_back_to_lobby` → `_rebuild_to_lobby()`：保留座位/peer/token/颜色/房主，清空对局与系列赛数据，沿用 `match_limit` / `effect_mode` / `fixed_effect` / `shop_enabled`；先广播 `room_reset` 再广播 lobby 快照。
- “解散房间”走 `request_close_room`；客户端“退出房间”保留 token 供重连。
- 非 LOBBY 不会因为 revision 重启丢快照。

## 测试

`verify_lobby`、`verify_directory_client`、`verify_pool_registrar`、`verify_room_pool_e2e`、`verify_account_client`、`verify_steam_stub`。命令见 `docs/testing.md`。
