# table3d：3D 对局视图

> 场景布局/角色系统见 `docs/3D角色与场景说明.md`；手部/姿态见 `docs/UI开发.md` §12。
>
> `scenes/ui/table3d.tscn` **归开发者所有**，节点名/路径是契约；`Table3dView._bind()` 按固定路径解析骨架。

## 文件地图

| 文件 | 职责 |
|---|---|
| `table3d_view.gd` | 3D 视图：按快照填每槽 `CardBlock`、头顶面板、铃铛发光、角色可见性；`pick_center` / `update_hover` / `reveal_slot` / `flash_slot`；换牌/抽牌飞牌编排与堆光晕 |
| `table3d_layout.gd` | **纯函数**：座位角度/槽位网格/分类色/拾取层与盒高/高亮色；`seat_angle()` 按 seat 固定；`TABLE_HEIGHT=1.0` |
| `table3d_camera.gd` | 相机 rig：`frame_for_seat`（含 `aim_pitch_deg` 对准桌心）+ `look`（yaw/pitch 夹取） |
| `table3d_picker.gd` | 屏幕中心射线拾取（`pick_hit` / `pick`） |
| `table3d_hud.gd` | 3D 操作面板按钮组（通用；条件动作/Ready 已移到 `hint3d` 下方） |
| `crosshair.gd` | 屏幕中心准星（悬停可点目标时变金放大） |
| `card_block.gd` | 3D 单卡方块：`PlaneMesh(FACE_Y)` + 卡背/真实牌面 + 边缘发光（优先级 `flash > reveal > protected > hover > actionable`）+ 真实 3D 揭示翻转 + 拾取 `Area3D` |
| `card_fly_config.gd` / `card_fly_math.gd` / `card_fly.gd` | 飞牌参数 / 纯数学（时长/缓动/弧线/翻面/合成）/ 单张控制器 |
| `card_animation_config.gd` / `card_animation_math.gd` / `card_animation.gd` / `card_animation_sandbox.gd` | 卡牌交互动效沙盒：参数 / 纯函数 / 控制器 / 沙盒 |
| `card_fly_sandbox.gd` + `scenes/ui/card_fly_sandbox.tscn` | 3D 换牌动画沙盒（复刻布局 + 6 kind） |
| `board_input.gd` | 3D 全息看板坐标纯函数（`local ↔ uv ↔ viewport`） |
| `board3d.gd` | 全息看板宿主：`SubViewport` → 半透明 billboard quad（按内容 wrap / 绕 Y 朝相机 / 拾取消歧 / 输入合成）；`set_shown(on)` 显隐时同步拾取盒 |
| `key_hint_panel.gd` | 左下角按键提示（内容自适应；放大 / 手册） |
| `turn_effect.gd` / `turn_effect_panel.gd` | 随机增强展示（纯数据 + 面板）；不应用效果 |
| `bomb_icon.gd` | 程序化炸弹图标 + 3D 贴图 |
| `card_order_panel.gd` | 左下角「牌序」面板（Shift 切换） |
| `manual_model.gd` / `manual_panel.gd` + `scenes/ui/manual_panel.tscn` | 手册/Stats 面板（页签：手册 / Stats） |
| `keybind_model.gd` / `keybind_store.gd` / `keymap_board.gd` | 按键表纯逻辑 / `user://keybinds.cfg` / 映射页 UI |
| `bell_model.gd` | Kong 铃铛模型 + `bell_metal.gdshader`；`set_glow` 可用性金光 |
| `deck_pile.gd` | 牌堆视觉（抽牌堆 `with_back=true` / 弃牌堆只画卡边） |
| `stats_board.gd` | Stats 内容：`discard_history` 去重后按 4 行花色固定槽位扇形展开 |
| `robot_avatar.gd` / `robot_avatar_math.gd` | Robot 角色包装（模型/染色/眼动/待机）/ 眼球权重纯函数 |

## 关键约定

- **座位方向**：`seat_angle()` 按 2D 箱位 `[0,270,90,180]` 固定，不要改回均分递增；`slot_grid_pos` 按列向右、每列先上后下。
- **拾取盒不随动画移动**：hover / 翻牌时移动卡牌会让挂在卡上的 `Area3D` 跟着动，导致边缘“命中→抬起→打不中”抖动。拾取盒固定在基准位；视觉用 `CardBlock._visual` pivot。
- **隐藏即禁用拾取**：`visible=false` 不会关闭碰撞；隐藏的 pending 卡/看板必须 `set_pick_enabled(false)` / `set_shown(false)`，否则抢射线导致点不中。
- **揭示保持**：`render()` 会重建槽位；揭示/蓝光/flash 必须登记（`_reveals` / `_flashes` / `_held_*`）并在 render 后按剩余时间重放。
- **飞牌防泄漏**：`CardFly` 按当前可见面刷新牌面/标签；起终面都非正面时全程不显牌面。
- **3D 刷新时机**：本地交互状态变化也要刷新 3D（`main._refresh_table3d()`），不能只在 `_on_state_updated`。
- **相机**：默认对准桌心；飞行相机受 `dev_test_mode` gate；退出 3D 自动恢复本机座位取景。

## 测试

`verify_table3d_layout`、`verify_table3d`、`verify_table3d_mouse`、`verify_table3d_interaction`、`verify_table3d_exchange`、`verify_table3d_relics`、`verify_table3d_tuner`、`verify_card_fly`、`verify_card_animation`、`verify_board3d`、`verify_manual`、`verify_robot_avatar`、`verify_nose`、`verify_mark`、`verify_emote`、`verify_camera_fly`。命令见 `docs/testing.md`。
