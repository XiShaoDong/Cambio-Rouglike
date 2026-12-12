# shop：商店、遗物与道具卡

> 规则权威见 `docs/KONG_开发文档.md` §3.7 R-11 / §3.8 R-13 / §3.10 R-15；快照字段见 `docs/网络协议_V1.md`。本文件给实现地图。

## 商店阶段

- 系列赛**非把末**结算后进入 `Phase.SHOP`（值 10）；把末不进商店。
- 每名存活玩家**独立货架**，他人不可见/不可买：
  - 2 个饰品位（遗物），每人每店限购 1 件；同种遗物不同玩家可重复持有，同一玩家不可重复；遗物栏 3 格。
  - 3 张真实道具卡（$50/张），每人每店限购 1 张；库存最多 3 张、跨局保留。
- 刷新：`shop_refresh` 每次扣费，只重掷未锁货位；`shop_lock` 免费，锁存 `run_state.shop_locks[seat][slot]`，跨刷新/跳过/商店结束/下一局保留，解锁或买走才清除。
- **刷新递增价**：`_refresh_price_curve(n) = 5*(tri(n)+2)` → 10 / 15 / 25 / 40 / 60…（`n` = 本店已刷次数；`shop.refresh_counts` / `card_refresh_counts` 每店重置）。价格与快照 `refresh_cost` / `card_refresh_cost` 动态计算，`hidden_info` 调 `state._shop_*_refresh_cost`。
- 购买只从自己货位取；成功后进 `run_state.relic_inventories[seat]`（或 `item_inventories`）、清该槽锁。
- 点“结束商店”才标记整体完成；全员完成后开下一局。
- 商店价格 `run_state.shop_price` 由 `set_match_options` 配置（遗物/道具同价）；刷新价另算。

## 遗物效果 v1

- **Joker 变换**：持有者在抽牌阶段抽到 Joker（抽牌堆或弃牌堆顶）可选变换为任意牌；未变换时手中 JOKER 分值 +2（`_relic_card_value` 统一结算与揭示）。
- **防守护盾**：购买后**下一局开局**随机护盾持有者一格并消耗；该格免疫其他玩家贴牌与 J/Q 交换，看牌/自操作不受影响，一局后失效。
- 结算类：手牌税（>4 张每张 -1，最低 0）、四花色（每张 -2）、奇数手牌 -6、重复 ÷1.5、三张 ÷2（可叠乘）。顺序：每张 → 求和 → -6 → 除法 → 向下取整。
- 视野类：7/8 被看 -1、9/10 被看 +1、视野互换、奇数/偶数视野（抽牌堆无能力 A/3/5/K 或 2/4/6 获得可选查看，快照 `pending.granted_ability`）。
- 加分：贴他人给牌 +3、J 交换给牌 +2。
- 一次性触发类**每名持有者每局各一次**（`relic_used`，开局清空）。
- 钩子：`_apply_match_start_relics` / `_server_joker_transform` / `_relic_card_value` / `_is_protected` / `_is_relic_owner`；拒绝码 `PROTECTED`；护盾格快照 `protected`；`ScoreSystem.calculate_ranking(joker_bonus)`。

## 道具卡

- 私有库存；空格展开屏幕下方中央手部扇形（空手也可打开，只显示提示）。
- A/D 切卡、Enter 使用、Space 放下；Enter 进目标模式后 A/D 切对手、Enter 确认、Esc 取消。
- 仅自己回合 `TURN_DRAW` / `TURN_DECISION`，免费动作、每回合 1 张；使用后消耗并广播 `item_card_used`。
- 3D 相机转向目标 avatar + FOV 58；2D 目标玩家区域金色边框。
- 测试模式（T 面板）开启后每名存活玩家开局带齐 3 张道具卡。

## 实现落点

- 服务端：`game_state.gd`（`_start_shop` / `_build_shop_offers` / `_reroll_unlocked_offers` / `_shop_can_refresh` / `request_shop_refresh` / `request_shop_lock` / `request_shop_buy` / `request_shop_skip`）、`score_system.gd`、`effect_system.gd`、`slap_system.gd`。
- 快照：`hidden_info.gd`（`shop.offers` 逐 viewer：`{index,id,name,price,locked}` + `done` / `refresh_cost` / `can_refresh`；`players[].relics` 固定 3 格）。
- UI：`shop_panel.gd` + `shop_panel.tscn`、`relic_bar.gd`、`relic_basket.gd`、`item_card_view.gd`、`item_hand_*.gd`、`hand_silhouette_2d.gd`。
- 2D/3D：`main.gd` 商店事件转发；`table3d_view` 每席手牌左侧 3 篮 + hover 说明。

## 测试

`verify_shop`、`verify_relics`、`verify_relic_rules`、`verify_relic_ui`、`verify_table3d_relics`、`verify_item_cards`、`verify_item_hand`、`verify_economy`、`verify_series`。命令见 `docs/testing.md`。
