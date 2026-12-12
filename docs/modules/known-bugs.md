# known-bugs：易复发的已解决 bug（诊断速查）

> 完整档案见 `docs/BUG档案.md`（含每条的复现/根因/修复/诊断）。这里只保留最容易因后续需求复发的高频条目；按现象查根因。

> 新增：确认根因后写进 `BUG档案.md`；未复现放 `未解决的BUG.md`。



- **B1 大牌位移**：`Control.scale`+`pivot_offset`+`global_position` 组合位置漂移 → 用**实际尺寸定位**，不用 scale。
- **B2 槽位永久虚线**：GDScript lambda 捕获 int 计数器不累积 → 用**字典计数器 + bind**。
- **B3/B4 hint 问题**：RichTextLabel 不显示 → 回退 Label；每字一行 → 设固定宽度。
- **B6 大牌被裁剪 / “看得见点不到”**：大牌在容器内被裁剪、点击被上层拦截 → 大牌挂 **GameBoard 顶层**（`pending_overlay = board`），board `mouse_filter=PASS`、大牌卡 `IGNORE`。
- **B7 贴牌揭示露默认背面**：翻牌期间底层原卡暴露 → 揭示期间 `mark_anim_slot` + 隐藏原卡，结束后恢复。
- **B8 比拼无人 STOP 崩溃**：`resolve_duel` 里 `best` 初值 0，全员未按 STOP 时访问 `slap_duel.correct[0]` 报错 → 结算后 `best==0` 时兜底选第一个候选人。
- **B9 DuelBar 弹窗不可见**：弹层加进 `overlay` 时自身尺寸为 0（默认锚点），内部全屏遮罩/居中容器随之 0 尺寸 → `_build_ui` 开头 `set_anchors_and_offsets_preset(PRESET_FULL_RECT)`。
- **B10-B13（贴牌动画）**：贴错无红光/罚牌无 fly（reveal 按"是否贴牌"分发 + 罚牌槽挂起补飞）、罚牌 fly 位置错/提前落位（同步定位 + 先标记动画槽）、罚牌附加卡随卡数重排（按槽号固定绝对定位）、罚牌持久正面（已回退为背面 fly）。详见 `BUG档案.md`。
- **B18-B22（本次会话新增）**：重连后手牌永久正面（移除 `_resume_hand_map` 渲染）、replace 落位后闪烁（每段 fly 各自落位刷新 `_replace_landed`）、discard-replace 后所有手牌两行 gap + J 能力 locked 报错（`_clear_area` 改为 remove_child + queue_free）、Kongbaya 不结算/可重复喊叫（`kong_caller` 哨兵 0→-1 + declare 拦截）。详见 `BUG档案.md`。
- **B23-B26（结算页相关，本次会话新增）**：结算页按钮点不到（根 STOP + 直挂 main 末尾 + z100）；再来一局泄漏旧卡 id 致 public_card 错（`_deal_new_match` 补按局清理）；`_card_slots` 残留已释放节点致贴牌 freed instance（渲染前清空）；结算时被 peek 的牌翻回背面（`_render_game_if_active` 守卫 + 结算渲染前清动画残留）。详见 `BUG档案.md`。
- **B28-B32（3D 视图相关，本次会话新增）**：3D 环视在捕获态收不到 `_unhandled_input` 的 motion + 重复取景复位视角（改走 `main._input` + 同座位不复位，B28）；`BoxMesh` 十字 UV 裁掉卡背（卡面改 `PlaneMesh(FACE_Y)`，B29）；隐藏的 pending 卡 `Area3D` 仍参与射线命中（`visible=false` 不关碰撞 → `CardBlock.set_pick_enabled`，B30）；默认取景俯角指向桌外致「点不到任何东西」（默认对准桌心，B31）；悬停对象被 render 释放后传带类型 `Object` 形参报错并中断 `clear_hover`（形参去类型 + `is_instance_valid`，B32）。详见 `BUG档案.md`。
- **B33（3D 座位/手牌镜像，本次会话新增）**：3D 座位左右/前后与 2D 相反（`seat_angles` 均分递增 → 改按 2D 箱位 `[0,270,90,180]`；`slot_grid_pos` 改按列向右、每列先上后下 + `_render_seat` 取本地 `-列`/`(1-行)`）。详见 `BUG档案.md`。
- **B34（hover 边缘抖动，本次会话新增）**：hover 动画移动卡牌使挂在卡上的拾取盒跟随移动 → 边缘"命中→抬起→打不中→落下"来回抖。修复：**拾取盒固定在基准位不随动画移动**（沙盒用 `CardAnimation` 根上的静态 `PickArea`；3D 用 `CardBlock._visual` 视觉 pivot，`Area3D` 留根）。详见 `BUG档案.md`。
- **B35（翻牌途中离开卡在 hover 态，本次会话新增）**：揭示/翻牌途中移开准星时 `exit_hover()` 提前 return，`hover_p` 停在 1 → 卡永久抬起、再进入才重置。修复：`_on_land_done` 按 `hovering` 回正 `hover_p`。详见 `BUG档案.md`。
- **B36（揭示翻快了一倍，本次会话新增）**：旧揭示 = 两段各 `FLIP_DURATION(0.25)`（共 0.5s）；改 3D 翻转后用单段 `FLIP_DURATION` → 只有 0.25s 显得快。修复：`FLIP_DURATION := 0.5`（整段时长），并同步测试等待时长。详见 `BUG档案.md`。
- **B37（3D 揭示翻完又显示一次正面 + 重新打炫光，本次会话新增）**：`render()` 重放 `_reveals` 时 `CardBlock.reveal()` 每次从 0 重播翻转（非保持正面）；换牌飞牌接入的落地 `_refresh()` 在揭示窗口内触发 render，使这次重播可见（"翻完又翻 + red 光晕"）。修复：`reveal(card,color,from_p:=0)` 支持续播/直接呈现（`_reveal_from`）+ `table3d_view.reveal_slot` 记 `start_ms`、`_apply_reveal` 按已过时间算进度。详见 `BUG档案.md`。
- **B38（发光优先级：揭示炫光 > hover > actionable，设计缺陷，本次会话新增）**：原 `_paint_glow()` 缺"揭示色"档且 hover 低于 actionable——① 贴牌揭示绿/红被 hover/重绘覆盖；② 抽牌/弃牌堆金色"可点"高亮盖住准星悬停浅蓝、无法确认选中。修复：揭示色提为 `_reveal_color` 一等状态，优先级定为 **`flash > reveal > protected > hover > actionable`**（`setup`/`restore` 清空 `_reveal_color`）；揭示炫光最高、hover 用于确认选中、不悬停时才显可点金色。详见 `BUG档案.md`。
- **B39（常驻提示板吞掉牌桌点击，本次会话新增）**：3D 全息看板引入常驻提示板 `hint3d` 后，`hint3d.visible` 恒真，`_table3d_click` 里 `if _board_has_panel() or hint3d.visible:` 恒成立且未命中板时也 `return` → 卡牌完全点不了。修复：引入显式点击路由 `_click_route(board_hit)` → `board`/`blocked`/`table`。详见 `BUG档案.md`。
- **B40（退出 3D 时对已释放模态面板崩溃，本次会话新增）**：模态（如 Joker）在 3D 中被状态变化 `queue_free` 后仍留在 `Board3d._panels`，退出 3D 时 `detach_all()` 把已释放对象传给类型化参数 `unmount_panel(control: Control)` → "argument 1 (previously freed)" 报错。修复：`Board3d._prune_panels()` 清理失效条目 + `main._unmount_modal()` 关模态前先卸下。详见 `BUG档案.md`。
- **B41（3D 行动提示/高亮不随本地交互更新）**：`interaction.action_mode` 为本地状态（用能力/J 两段交换只调 `_render_game()`），而 3D 渲染+提示板只在 `_on_state_updated` 刷新 → 3D 提示/高亮停留旧态，切 2D→3D 才更新。修复：`main._refresh_table3d()` 在 `_render_game()` 末尾统一刷新 3D（`_on_state_updated` 去重）。详见 `BUG档案.md`。
- **B43（3D peek 蓝光看不到）**：其他玩家看不到当前玩家 peek 的蓝色光晕——3D `Table3dView.flash_slot` 只临时染色、不登记，紧随的 `_broadcast_state` 重建卡牌即冲掉。修复：增 `_flashes`（`"seat_slot" -> {color, until_ms}`）登记，`render` 重建后按剩余时间重放（同 `_reveals` 模式），过期清除。详见 `BUG档案.md`。
- **B42（Q 看牌不保持正面 + 释放动画/交换飞牌衔接）**：Q 的两张揭示 **hold** 到玩家确认交换/不交换：2D `RevealController._held_peek`/`release_held_peeks`，3D `Table3dView.reveal_slot_held`/`release_held_reveals`；`main` 用本地标志 `_hold_next_reveal`（`game_interaction` 在 `queen_target`/`q_view_own` 置位）。**不交换**：`release_held_peeks(true)` 播翻回动画（2D overlay / 3D `releasing` 跨 render 续播 `CardBlock.reveal_from_to`）后才清理，不再瞬切。**交换**：`q_exchange` 不预释放，保留正面由交换飞牌 `consume_held`/`take_held_reveal` 取牌面 → 从正面起飞、背面落地。纯展示层。详见 `BUG档案.md`。
- **B44（3D 罚牌飞牌飞到一半消失后瞬间出现在手牌）**：`Table3dView.slot_xform` 对**未渲染槽**（罚牌追加的第 5/6 张、或回填空槽）用**座位根节点**（`y=0` 地面）而非 `HandAnchor`（`y≈1.03`）计算，罚牌飞牌朝桌面下方扎、穿桌消失，随后槽位才在正确高度出现。修复：登记 `_hand_node_by_id`，`slot_xform` 未渲染分支改用 `HandAnchor.global_transform * _slot_local(slot)`。详见 `BUG档案.md`。
- **B45（3D 交换飞牌泄漏牌面）**：`swap` 事件把两张牌面广播给所有客户端，3D `CardFly` 又无条件 `body.setup({card})`——点数标签是 billboard，翻到背面仍显示 → 私人交换泄漏。修复：`CardFly` 按"当前可见面"（起/终面 + 翻转中点）刷新 `body.setup({card}/{})`，起终面都非正面时全程不显牌面/标签（与 2D 一致，零协议改动）。另：抽牌堆 `DeckCount` 改为 `剩余/总数`（`draw_count/KongRules.DECK_SIZE`）。详见 `BUG档案.md`。
- **B46（3D 看板隐藏后仍抢射线命中）**：`Board3d` 拾取盒不随隐藏禁用，`board3d`/`hint3d` 同锚点时隐藏块的拾取盒抢走射线 → 可见看板 `hit_viewport_coord` 返回 (-1,-1) → 该区域按钮 hover/点击失效（Ready 中间、商店遗物按钮点不了而 skip 能点）。修复：`_sync_visible()` 里 `_pick_shape.disabled = not visible`。另修：`Board3d._process` 内容尺寸变化时自动 `wrap_to_content()`（结算逐轮变高不再被裁）；有模态/按钮时 `main._auto_aim_board()` 自动把视线对准看板（高位看板可点）。详见 `BUG档案.md`。
- **B47（R-07 超限结束卡结算、进不了商店）**：`GAME_OVER` 两入口中 `_finish_game_over_hand` 漏调 `_start_series_timer()`（及把末 `series` 总结/胜场累加），从超限路径结束的局永久停在结算页。修复：补齐。另：自动对准已改为**结算(GAME_OVER)期间不对准**、模态板**只在打开时对准一次**、提示板按钮变化时才重对准。详见 `BUG档案.md`。
- **B48（商店点不中商品 / 隐藏看板拾取盒挡射线）**：`board3d`/`hint3d` 拾取盒同在 `PICK_MASK(2)` 层；`_refresh_hint_panel` 隐藏提示板时**直接改 `visible`**、没走 `_sync_visible` → 隐藏后 `_pick_shape.disabled` 仍为 false（启用），同锚点抢走射线 → `board3d` 的 `hit_viewport_coord` 命中错 collider 返回 -1 → `_click_route` 落 "blocked" → 商店点不中（按 Tab 开关手册偶发修复）。修复：`Board3d.set_shown(on)`（显隐同步拾取盒）替代直接改 `visible`；`_ensure_board` 创建提示板后默认 `set_shown(false)`。详见 `BUG档案.md`。
- **B49（按 Cmd 放大时其他玩家眼睛也变小）**：`Table3dView.update_avatars` 对**无注视同步数据**的席位（2D 玩家/旧客户端/尚未发 look）走回退分支时误用 `local_zoom`/`local_talk` → 本机放大套用到别人身上。修复：回退分支改为 `set_eye_zoom(false)`/`set_talking(false)`（仍看向本机相机）；有同步数据时继续用各自的 `remote_zoom`/`remote_talk`。纯客户端表现层，无协议改动。详见 `BUG档案.md`；测试 `verify_robot_avatar`（86/86，含「无同步席位不继承本机放大」）。
