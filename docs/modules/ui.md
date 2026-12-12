# ui：2D 界面与展示层

> 主题令牌见 `docs/UI主题规范.md`；手部/姿态见 `docs/UI开发.md`；3D 见 `docs/modules/table3d.md`。
>
> 组合根是 `scripts/ui/main.gd`：App 生命周期 + signal 转发 + 工具。**不要**在规则层依赖任何 UI 节点。

## 文件地图

| 文件 | 职责 |
|---|---|
| `main.gd` | 组合根：生命周期、signal 转发、输入路由、2D/3D 切换、相机工具 |
| `game_interaction.gd` | 交互状态机（`action_mode` / `selected`）；J 盲换 = 选对方牌→选自己牌→`jack_ready`，不自动交换 |
| `game_view.gd` | 对局构建 + 状态投影渲染（前 4 张固定 2 列网格 + 第 5+ 张 `ExtraLayer` 按槽号定位） |
| `lobby_view.gd` | 大厅构建/建房/加入/双开（见 `docs/modules/lobby.md`） |
| `reveal_controller.gd` | 看牌/贴牌翻转动画；贴牌绿/红炫光 + 正确 `hold`（`_held_slap`）；Q 看牌 `_held_peek` |
| `card_animator.gd` | 卡牌移动/交换/落位动画 + 贴牌事件（`slap_penalty` / `resolved` / `gift`）处理（副本 + 隐藏源卡 + 占位） |
| `dev_tools.gd` | T 开发者面板（抢牌调试/卡牌皮肤/测试模式/强制效果/重开/判出局，内容超屏可滚动）；F12 布局调试 |
| `duel_bar.gd` | 比拼 bar（全屏遮罩 + 居中弹窗；随机加粗区 + 中心红心 + STOP） |
| `coin_icon.gd` / `life_icon.gd` / `stat_hud.gd` | 每玩家区域金钱/生命 HUD（程序化图标，读快照公开字段） |
| `settlement_model.gd` | 结算纯计算（`layout_order` / `rounds` / `ranking`），headless 可测 |
| `settlement_page.gd` + `scenes/ui/settlement_page.tscn` | 结算弹层：逐张翻牌/实时重排/冠军特效 |
| `card_view.gd` / `card_factory.gd` | 卡牌视图节点 / 构建 |
| `card_atlas.gd` | TypeCards 4× 图集查表（皮肤；默认 `original` 走旧素材） |
| `dashed_border.gd` | 虚线边框占位（当前对局空槽已改透明占位） |
| `scenes/ui/game_board.tscn` | 对局棋盘静态骨架（锚点 + 容器，可在编辑器拖拽） |
| `scenes/ui/player_area.tscn` + `player_area.gd` | 玩家区域模板，`@export var card_size`（默认 62×90） |
| `action_model.gd` | **纯函数**：2D/3D 共用动作与可用性判定（`conditional_actions` / `kongbaya_available` / `ready_text` / `ready_enabled` / `discard_*`） |

## 关键界面约定

- **结算页输入（B23）**：根节点 `mouse_filter=STOP`，直挂 `main` 末尾 + z100；进入 `GAME_OVER` 先清残留动画；动画完成回调走 `_render_game_if_active()`，避免在途揭示把翻开的牌翻回。
- **大牌**：`Control.scale` + `pivot_offset` 容易位置漂移，用实际尺寸定位；大牌挂 GameBoard 顶层（`pending_overlay`），board `mouse_filter=PASS`、大牌卡 `IGNORE`。
- **hint**：RichTextLabel 兼容问题 → 回退 Label；固定宽度避免每字一行。
- **Q/J 交换**：Q 由服务器先给看牌再出按钮；J 需玩家各选一张。两张都选齐前「交换」禁用，选齐后不自动交换。
- **贴牌**：正确贴牌绿光 hold 到结算事件；事件缺失会锁死牌堆（见 `未解决的BUG.md` U1）。
- **道具卡扇形**：空格打开；A/D 切卡、Enter 使用/确认、Space 放下；仅自己回合 `TURN_DRAW` / `TURN_DECISION` 可用，每回合 1 张。
- **大厅/主题**：默认 `dark-1`；宽屏/紧凑双布局；详情见 `docs/modules/lobby.md`。

## 测试

2D/交互/渲染相关：`verify_actions`、`verify_swap`、`verify_j_swap`、`verify_q_hold`、`verify_card_animation`、`verify_card_fly`、`verify_card_skin`、`verify_settlement`、`verify_stat_panel`、`verify_hint`、`verify_hint_hud`、`verify_manual`、`verify_tutorial`、`verify_lobby`。命令见 `docs/testing.md`。
