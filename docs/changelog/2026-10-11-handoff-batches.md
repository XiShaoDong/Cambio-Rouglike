> **已归档（2026-12）**：本文件是旧版交接说明，内容已拆到根目录 `AGENTS.md`、`docs/modules/*.md`、`docs/testing.md`。默认不要读全文；只在查历史批次/旧实现细节时检索。
>
> 旧入口仍在 `docs/AI_AGENT_交接说明.md`（仅为跳转存根）。

# KONG：AI Agent 交接说明（历史全文 · 2026-10）

> **本文档职责**：只给 **AI Agent**。用于让下一个 Agent 快速理解当前工程，在不重构既有基础的前提下继续开发。开始任何改动前，按第 1 节文档地图顺序阅读对应文档。规则/协议/测试权威见各文档，本文件不重复，只给"工程现状、架构不变量、工作方式、验证命令、关键 bug 档案入口"。

---

## 1. 文档地图（每个文档职责 + 给谁看）

| 文档 | 职责 | 给谁看 |
| --- | --- | --- |
| `AI_AGENT_交接说明.md`（本文件） | 工程现状、架构不变量、工作方式、验证命令、文档地图 | Agent 必读 |
| `BUG档案.md` | 已解决 bug + 根因/修复/诊断方法（防复发） | Agent + 开发者 |
| `KONG_开发文档.md` | 规则/产品/架构**权威**主规格（R-01~R-12 等） | 权威 |
| `网络协议_V1.md` | RPC/快照字段、错误码、隐私/幂等契约 | 权威 |
| `验收与测试计划.md` | T/P0-N 用例、验证闸门 | 权威 |
| `功能实现文档.md` | 文件树 + 16 Feature 映射 + 待开发清单 | Agent + 开发者 |
| `3D角色与场景说明.md` | 3D 对局场景布局/文件地图 + Robot 角色系统（模型嵌入/眼动）+ 三阶段路线图（Robot→眼部追踪→手部动作） | Agent + 开发者 |
| `UI主题规范.md` | 主题令牌（dark/light） | 开发者 |
| `问题档案.md` | 未决/待确认问题登记 | Agent + 开发者 |
| `未解决的BUG.md` | **未复现/原因未确认**的 bug（含代码路径分析与排查建议；确认根因后迁入 BUG 档案） | Agent + 开发者 |
| `遗物设计卡模板.md` | Roguelike 设计卡填写模板 | 开发者 |
| `修改日志.md` | **开发者个人**追踪（request→实现→反馈，gitignore，不纳入版本） | 开发者，非 Agent |

> 开发者用途文档（修改日志、UI主题、遗物模板）对 Agent 只需知道"存在 + 各自职责"，不强制读全文。

---

## 2. 当前基线

- **2026-10-25/26 批次总览（按功能，详见 `功能实现文档.md` §〇 与 `3D角色与场景说明.md` §4.15）**：① 扑克桌模型定稿（blend 入库 `assets/3Dmodels/`、删旧方桌节点、腿贴地压扁、按面名上色）；② 卡牌整体 2/3 缩放 + 标签字号缩 1/3（96→64 / 64→43）；③ 中央区定稿 ±0.45/-1.2、**世界固定朝向（不逐 viewer billboard）**；④ 大牌朝**当前行动者座位** + **厚度侧壁**（0.06 双竖条/正面发丝线）；⑤ 饰品篮贴手牌（x=0.9、z -0.12/0.38/0.88）；⑥ 重开按钮移桌面内右下 (2.9, 2.2)；⑦ 铃铛状态圆环（绿=可点/红=不可点，`ActionModel.bell_ring_state`）+ hover 铃铛信息框；⑧ 卡牌 hover **双框**（能力框下"点击弃牌堆以触发能力"）；⑨ **放大=按住鼠标右键**（KeyHintPanel 鼠标形状图标；键盘 kb_zoom/Alt 保留）；⑩ 常驻提示板**取消自动对准准星**；⑪ HintHud 提示区下移（SEP 22）。本批全为纯客户端展示层；quick 全量 **52/52**。

- **本分支 `agent/feature-avatarAnimation` 新增总览（纯客户端展示层；已 `merge origin/main`，PR #13，未改规则/快照）**：① 设置项 **`鼻子点击`（`Settings.gameplay.nose_click`）** 选"标记指针风格"（关=波纹 / 开=鼻子）；② **`Esc` 只开关设置界面**、**`V`/`F10` 开关 3D**；③ **Robot 鼻子**（`scripts/ui/nose_avatar.gd`，鼻根由 Eyes AABB 推出、随头摆动）；④ **Mark v2 桌面标记**（按住 **D** 出四扇区轮盘：眼/问/数/叹；波纹或鼻子指针 + 玩家色；3s；`server_mark`）；⑤ **Emote 表情系统**（按住 **Y** 出六扇区轮盘；头顶数字占位；2.5s；**网络接口 `server_emote` 已预留**）。新增表现层 RPC：`server_mark`/`receive_mark`、`server_emote`/`receive_emote`（不入快照）；`look.nose` 保留但停用。详见本节下列各条与 `3D角色与场景说明.md` §4.9–§4.11。
- **大厅/房间/弹窗 UI 统一重设计（2026-10-21，纯客户端展示层，规则/协议/快照零改动）**：① **默认主题改为 `dark-1`**（`settings.gd` 默认值 + `main.gd` 兜底读取；`user://settings.cfg` 中存过 theme 的用户值仍会覆盖默认）。② 移除全屏均匀暗层 `lobby_bg_dim`（中间透出背景图，仅顶部/文字自带对比）。③ 宽屏主菜单：header 改 `icon.svg` + "KONG · LAN / MVP" 单行品牌 + 分割线；"加入现有房间"包进 `JoinCard` 卡片；LineEdit 统一 `_style_input`（半透明深蓝底 + 1px 边框 + 聚焦 accent 边框，wide/compact 输入框均套）；房间码输入启用 `clear_button_enabled`；加入按钮 accent 化"⇥ 加入房间"；创建房间按钮两行式；头像加外环；footer 文字右侧接贯穿横线。④ 宽屏房间重排（`_build_room_wide`）：顶栏圆形卡背 logo + 品牌 + 绿点状态 + 分割线；左列透明（"房间玩家 1/4" + 席位卡流）；中央舞台卡（`ROOM 01` + `_stage_title`（"准备开始"，全员 ready → "全员已就绪"）+ 卡牌视觉 + 内嵌房间码卡（"⧉"复制按钮））；右列透明（"对局设置" + 系列赛局数卡（−/＋ + "房主可修改对局参数"提示）+ "▶ 开始对局" accent + 邀请好友 + 解散房间）。`_apply_danger_style` 改 outline（红字红边半透明红底）。⑤ 席位卡（`lobby_seat_card.gd`）：去席位编号/"（你）"后缀/行尾"房主"；空席标题"席位 N"+"等待加入"，**虚线即边框**——`LobbyDashedBorder` 重写为"四直边 + 四段虚线圆弧"（支持 `corner_radius`，dash 3.0/gap 2.6），占席 solid（房主 accent 2px），头像 28×28 方框随占/空切换实/虚线。⑥ **弹窗统一**：`lobby_view._make_modal()`（全屏遮罩 + 居中卡片 + accent 标题 + 主题化按钮）取代昵称编辑/解散房间两处原生 `ConfirmationDialog`（支持回车提交/点遮罩关闭/打开自动聚焦全选）；`settings_menu.gd` 面板圆角 14/alpha 0.98、"目录地址"输入框与"关闭"按钮套大厅同款样式。⑦ `verify_lobby` 60/60（"顶部房间码"断言改为"中央房间码卡"）。
- **联机版本偏差（排障警示）**：客户端与专用服务器**两侧代码必须完全同版本**——Godot 4 MultiplayerAPI 按节点方法集做 checksum 校验，`/root/GameState` 两侧方法集不一致会整体拒 RPC（日志 `rpc node checksum failed`），表现为"网络通但进不了房/无响应"。VPS 上若还跑旧 `agent/feature-online` 而客户端带 `server_mark`/`server_emote`/`server_look` 等新 RPC 即此症状；修复=推送当前分支到 VPS 并重启 `kong-server`；排障表见 `联机部署手册.md` §8。
- **等待房间玩法选择（R-16，2026-10-22，服务器权威 + 客户端展示）**：`run_state` 系列赛级新键 `effect_mode`(normal/random/fixed，默认 normal)/`fixed_effect`/`shop_enabled`(默认 true)；lobby 快照下发 `effect_mode/fixed_effect/shop_enabled`；新 RPC `set_effect_mode(mode, effect_id, action_id)`（fixed 仅 six_swap/plus_one/bomb，none==普通）/ `set_shop_enabled(on, action_id)`（仅 LOBBY + 房主 + action_id，复制 set_match_limit 三件套；非法 mode/effect → 新错误码 `INVALID_SETTING`）。效果执行：`_roll_turn_effect` 按模式抽取（fixed=整系列同特效；normal=none；random=沿用排除上局随机）；**EFFECT_REVEAL 门改为 `turn_effect_id != "none"`**（normal/抽到 none 不再空展示 5s，server_initial_ready 直开首回合）；`shop_enabled=false` → `_on_series_auto_advance` 非把末直接 `_deal_next_match()` 跳过 SHOP。客户端（`lobby_view.gd` 宽屏房间）：中央舞台 stage title 下加**模式分段 slider（普通/随机/指定）+ 指定特效 OptionButton 下拉**（数据源 `TurnEffect.all()` 去掉 none）；右列系列赛卡下加**商店 开/关 卡**；`update_lobby` 读快照刷新（非房主控件 disabled）；中央三张卡背 self_modulate 按模式着色（原色/淡绿/淡金）。本地乐观更新 + 服务器广播收敛。测试：`verify_lobby` 78/78（effect_mode/shop_enabled/快照/模式阶段流/商店闸）、`verify_turn_effect`(35/35)、`verify_turn_effect_rules`(79/79) 均已按新语义更新（随机段测试固定 mode=random / fixed 以保证确定性）。compact 房间布局暂未加玩法控件（仅宽屏）。
- **对局详情 + 刷新价曲线（R-17，2026-10-22）**：等待房间右列商店卡下「对局详情」按钮（`_make_modal` 弹窗：玩家血量/初始金钱/商店价格三行 ± steppers，非房主 disabled）→ `set_match_options(start_health, start_currency, shop_price, action_id)`（LOBBY+房主，clamp 1-10 / 0-9999 / 5-500；`INVALID_SETTING` 供非法 mode 复用），lobby 快照 `start_health/start_currency/shop_price` 只读下发。生效：`_add_player` 入座即用 + `_server_start_match(match_number==1)` 给存活者重置经济（**不复活已淘汰**）+ `_rebuild_to_lobby` 沿用。商店价格：`_offer_from_relic/_offer_from_item_card` 读 `run_state.shop_price`（遗物/道具卡同价）。**刷新递增价**：`_refresh_price_curve(n) = 5*(tri(n)+2)` → 10/15/25/40/60…（n=本店已刷次数，`shop.refresh_counts/card_refresh_counts` 每店重置）；`_shop_refresh_cost/_shop_card_refresh_cost` 按人计价，支付判定（`_shop_can_refresh`/`currency` 检查）与快照 `refresh_cost/card_refresh_cost` 全部动态（`hidden_info` 调 `state._shop_*_refresh_cost`）。测试 `verify_lobby` 97/97、`verify_series` 41/41（重置不复活淘汰者）、`verify_relic_ui` 18/18（刷新按钮入行）、`verify_shop` 43/43。
- **系列赛把末 → 全体回到等待房间（R-16 收尾，2026-10-22，不重新连接）**：结算页房主按钮改"回到等待房间"（原"返回大厅=abort 断线"保留在房间内"解散房间"）：`GameState.request_back_to_lobby` → `_rebuild_to_lobby()` 保留座位/peer/token/颜色/房主，清空对局与系列赛数据（wins/currency/health 重置），`match_limit/effect_mode/fixed_effect/shop_enabled` 沿用；先广播 `room_reset`（`Game_state.room_reset` 信号 → main `_on_room_reset`：`last_seen_revision=-1`、收起结算/商店弹层、回房间 UI），再广播 lobby 快照。非 LOBBY 不会再因 revision 重启丢快照。测试 `verify_lobby` 86/86。
- **房间池（2026-10-25，分支 `agent/feature-room-pool`，跨网络建房）**：VPS 常驻 4 个 dedicated 实例（UDP 7007-7010）；目录服务新增池状态 `idle/reserved/in_use` 与 `POST /allocate_room`（池满 `NO_ROOM`；`reserved` 30s 超时回 idle；`in_use` 且心跳 `players=0` 持续 120s 回 idle 复用；`idle` 不可 join）。**大厅快照新增 `room_code`**（服务器权威下发）：重连/后来加入/换码后客户端都能显示真实房间码，不再回退成 IP；心跳 `players>0` 时把 `idle` 提升为 `in_use`（直连重连占房）。`server_main.gd --pool` 经 `scripts/net/pool_registrar.gd` 以 idle 登记；`GameState.room_ended` 信号 → 解散/中止后 `close_room` + 重新登记换新码回池。客户端创建房间改"在线房间 / 局域网房间"二选一（`main.create_online_room()`：allocate → join_room → 直连，首个连入者即房主）；加入者也会记住房间码。部署模板 `deploy/kong-room@.service`；测试 `test_directory.py`(33/33)/`verify_directory_client`(13/13)/`verify_pool_registrar`(9/9)/`verify_room_pool_e2e`（双进程）。设计/计划 `docs/superpowers/{specs,plans}/2026-10-25-room-pool*`。
- 项目：Godot 4.6，KONG（Cambio + 轻度 Roguelike）LAN MVP。
- **飞行相机辅助工具（2026-10-22，开发用，仅 3D；绑定 T 测试模式）**：`scripts/ui/camera_fly_tool.gd`（`CameraFlyTool` RefCounted 纯逻辑）+ `main._fly_tool`。**G 键开/关**（RUNING 仅在 `table3d_active` 生效）：WASD 平移（前向=相机视线水平投影，随鼠标环视转向）、**U 上升 / J 下降**（`SPEED=5`、`VERTICAL=3`）。开启时 `_input` 顶部吞掉全部非鼠标环视输入（防误触轮盘/手牌/牌序/比拼停止等），`Table3dCamera.framing_enabled=false` 让 `render` 不再按座位重取景（`Table3dView.set_fly_mode`）；关闭/退出 3D（`_set_table3d(false)`）自动恢复取景并回到本机座位基准位。`main._process` 每帧 `step()` 推进全局位移。**R = 回默认视角**（飞行中：`Table3dView.reset_fly_camera_to_default` 取景一开一关、飞行继续；非飞行=正常取景回默认），**F = 存「自由视角 1」**（`save_view` 记全局 transform）；**T 面板「摄像机视角」区**：`默认视角（R）` / `自由视角 1（…）`（未保存 disabled；点击默认→`_fly_camera_set_default`、自由→`_fly_camera_set_saved`，非飞行应用会 `set_fly_mode(true)` 暂停取景以保持姿态，test-mode 关闭时飞行一并停）。**飞行开启 gate：`GameState.dev_test_mode` 为 ON**（关闭 toast 提示先开 T 测试模式）。测试 `verify_camera_fly`（18/18，pure；已注册 run_all_tests）。
- 当前目标：系列赛框架、名次奖励经济（R-12）、商店固定价购买、**遗物效果 v1** 已完成（见下）；基础模式（无遗物）始终可独立运行。
- 联网：ENet/UDP，房主权威，默认端口 `7007`。
- 状态：大厅、对局界面、服务器权威状态机、规则、动效系统均已实现；已有自动化验证（见第 8 节）。
- 当前工作分支：`agent/feature-game-rule`（从最新 `main` 拉出）。本分支按功能完成：**随机增强玩法**（6/+1/炸弹）、**商店独立货架 + 刷新/锁定 + 14 件饰品（含 12 件新效果）**、**道具卡系统**（私有库存、空格手持扇形、Q/E 切卡、目标锁定、使用提示、测试模式开局 3 张）、**大厅/房间宽屏与紧凑双布局 + 背景图 + dark-1 主题 + 房间局数同步**。历史分支细节不再逐条记录；以本节功能条目和对应设计文档为准。
- **本分支 `agent/feature-game-rule` 功能总览（服务器权威 + 客户端表现）**：① **每局随机增强**（`none`/`six_swap`/`plus_one`/`bomb`）：开局发牌后抽一次、整局保持；全员 Ready 后先进入 `EFFECT_REVEAL` 展示 5s（禁止操作），再开始第一个玩家回合。② **6**：打出 6 / 红 Joker 使用能力时触发一次顺时针整桌传递（`EFFECT_PASS` + 选牌 RPC + 多段 `CardFly`），右侧复用成功 UI 展示触发牌。③ **+1**：每名玩家自己的回合只加自己的 `slot 2`；服务器确认数值变化后广播 `plus_one`，客户端飘 `+1`。④ **炸弹**：开局标记抽牌堆最多 4 张、持有者 3 个自己的回合后爆炸移除；广播 `bomb_explode`（含公开牌面），槽位爆炸贴图 + 右侧成功 UI。⑤ **测试模式**：T 面板（左上角、可滚动、开启/选效果自动重开）强制效果并准备对应牌局（+1 手牌 A / 6 抽牌堆全 6 / 炸弹抽牌堆全炸弹）。以上规则/牌堆/手牌/阶段均由服务器（房主 `GameState`）执行，客户端只发 `request_*`、读快照/事件与播动画。测试：`verify_turn_effect`（35/35）、`verify_turn_effect_rules`（79/79）、`verify_table3d_exchange`（94/94）、`verify_slap_burst`（22/22）、`verify_shop`（43/43）、`verify_relic_ui`（18/18）、`verify_relic_rules`（28/28）、`verify_item_cards`（31/31）、`verify_item_hand`（29/29）。
- **贴牌系统（已重做动画）**：固定 2.5s 窗口 → `slap_open` 标志（弃牌/用技能后开启，下一玩家抽牌关闭）；同一窗口**不限次数**尝试（贴错每次罚牌，贴对先到者胜）；多人同时贴中 → 400ms 收集 → `SLAP_DUEL` 比拼 bar（随机加粗区中心红心，服务器到达时间判最近者）；调试开关 **O 键**切换 `debug_duel`（不判正确性 + 双贴即比拼）。
- **贴牌动画事件（`card_exchange_animated` 新 kind）**：`slap_penalty`（罚牌 fly 抽牌堆→手牌）、`slap_resolved`（赢家被贴的牌 fly→弃牌堆，弃牌堆延迟显示）、`slap_gift`（交换时行动者的牌 fly→对方槽，不带牌面防泄漏）。贴牌 reveal target 带 `correct` 标记 → 客户端打**绿（对）/红（错）炫光**；正确贴牌**绿光 hold**（v2，不翻回）等结算后 fly，比拼输家翻回。
- **手牌超限规则（R-07）**：任一玩家手牌总数 `> MAX_HAND_CARDS(6)` 时对局立即结束（GAME_OVER），该玩家判定失败并扣 1 生命，其余玩家按各自手牌点数结算排名（失败者不参与排名）。触发点：贴错罚抽后 `game_state._check_over_hand(seat)`。
- **结算页（同步轮记分，R-08）**：GAME_OVER 后弹出居中浮动排名窗口（`scenes/ui/settlement_page.tscn` 场景实体 + `settlement_page.gd`，不遮挡棋盘卡牌区）；**棋盘卡牌结算时初始为背面**，由算分动画**逐张联动翻面**（`_on_settlement_flip` → `CardView.flip_reveal`，与行内记分同一时刻，每张间隔 `FLIP_STEP`；**3D 同款**（2026-10-22 补齐）：`Table3dView` GAME_OVER 时手槽强制背面渲染，逐张 `reveal_slot_settle`（hold 式持久翻面，跨 render 重放），离开结算时 `_clear_settlement_board()` 清翻转+2D 残留）；行内累计分滚动累加，每轮后排名表整行上移/下移实时重排（数据来自 `settlement_model.gd` 纯计算 `layout_order`/`rounds`/`ranking`）；全部翻完冠军行名字金色脉冲光环 + ★ 徽章，胜利音效（Winner01-04 随机）**延迟到冠军时刻**播放（`main._pending_winner_sfx`）；房主可「再来一局」（`request_next_match`，GAME_OVER 后直接开新局，`match_number` 递增）/「返回大厅」（**已改为"回到等待房间"**：`back_to_lobby` 保留连接，见 R-16 收尾），客户端显示等待提示。reason-only 结算（无 ranking）不弹结算页。
- **结算页输入约定（B23）**：结算页根节点 `mouse_filter=STOP` 且**直挂 main 末尾 + z100**（不可挂 overlay/IGNORE，否则 4.6 picking 判不可点）；对局进入 GAME_OVER 时先 `_clear_settlement_anim_state()` 清残留动画再渲染；动画完成回调一律走 `_render_game_if_active()`（GAME_OVER 时跳过，防在途揭示延迟重渲染把翻开的牌翻回，见 B26）。
- **J 盲换 = 与 Q 同款确认流程**：用能力（点弃牌堆）后出现「J：不交换」「J：交换」（`ActionModel.conditional_actions(state, ctx)`，`ctx` 来自本地 `interaction`）；先选对方牌再选自己牌（`jack_target`→`jack_own`→`jack_ready`），**两张都选齐前「交换」禁用**、选齐后**不自动交换**，需点「交换」(`jack_swap_now` → `request_use_ability`) 或「不交换」(`jack_cancel` → `request_discard_draw`，弃掉抽到的 J)，仍可点卡改选；hint 提示选两张牌。与 Q 的唯一区别是 J 需玩家各选一张（Q 是服务器先给看牌再出按钮）。
- **Kongbaya 最终轮**：一场对局只允许喊一次（`kong_caller != -1` 后任何玩家再喊均拒绝）；喊出者不再行动，其余玩家按顺时针各执行一轮最终行动后统一结算。`kong_caller` 哨兵值为 **-1**（不能用 0，房主座位是 0）。**结算贴牌窗口**：末位最终行动后若 `slap_open`，不立即结算，进入 `SLAP_SETTLE_SECONDS=3s` 窗口（保持 `slap_open`+`TURN_DRAW`、仅可贴牌、普通操作经 `_guard_final_settle` 被拒），deadline 到时或贴牌判定结束后经 `SLAP_SETTLE_GRACE_SECONDS` 收尾再结算（让 peek 翻回/J·Q 换位/罚牌/赠牌在途动画放完）。快照 `settle_deadline_server_ms` 暴露 deadline；`settle_timer`/`final_settle_pending`/`_deferred_settle` 为服务器状态。**手牌超限（R-07）同款延迟**：罚牌先飞到超限玩家手牌（`SETTLE_OVERFLOW_PENALTY_DELAY=0.9s`，期间 `slap_open=false`、deadline=0），随后开 3s 贴牌窗口（`slap_open=true`），到期按超限结算——不再立即 GAME_OVER。**倒计时一经开始不再重置**（`_begin_overflow_settle` 在 `final_settle_pending` 时直接返回，窗口内再次超限只广播状态、不重制）。
- **系列赛框架（已完成）**：房主开局设定 `match_limit` X（2-10 默认 5）把单局扩展为多局系列赛。`_server_start_match(match_limit)` 存 `run.match_limit`；每局 GAME_OVER 非把末由服务器 Timer 自动开下一局、把末（`_series_finished()`）不启动；`health==0` 者出局观战（`eliminated==true`，保留座位、仅公开信息、不可操作，`_guard_spectator()` 接入全部动作 RPC）；把末总排名 `series_ranking.gd` `SeriesRanking.final_ranking()`（存活者胜场降序→同胜场货币降序，淘汰不入榜），`result.series` 只在把末存在。测试 `verify_series.gd`。
- **名次奖励经济（R-12，已完成）**：取消开局押注阶段（`Phase.BET`（值 9）**保留为弃用值**，任何流程不再进入），开局记忆全员确认后直接进入 `TURN_DRAW`。起始 **100 货币 + 2 生命**（`health` 默认 2）。每局结算 `_settle_rewards` 按名次由系统发钱：第一 +40、中间 +10、垫底 0（并列组按区间奖励平分，全员同分各 +10、无人扣血）；**垫底（含并列）扣 1 生命**，`health==0` 出局观战；手牌超限（R-07）与首回合 Kongbaya 失败者按垫底处理（0 金钱、−1 生命）；货币不扣、下限 0，出局者保留货币参与把末排名。快照移除 `bet_ready`，`result.economy` 改为 `result.rewards = {SeatId: {money, life_lost}}`，`result.penalized` 为扣血者。局内货币/生命 HUD 在每玩家区域手牌右侧（`coin_icon`/`life_icon`/`stat_hud`），名字标签不再显示货币。测试 `verify_economy.gd`（29/29）。
- **商店独立货架 / 刷新 / 锁定（Phase 1，2026-10-20）**：系列赛非把末结算后进入 `Phase.SHOP`（值 10）；每名存活玩家**独立 2 个饰品位**，他人不可见/不可买；每人每店限购 1 件，同种饰品不同玩家可重复持有、同一玩家不可重复，遗物栏 3 格。`shop_refresh` 每次扣 10，只重掷未锁货位；`shop_lock` 免费，锁存 `run_state.shop_locks[seat][slot]`，跨刷新/跳过/商店结束/下一局商店保留，解锁或买走才清除。购买只从自己货位取，成功后进 `run_state.relic_inventories[seat]`、清该槽锁；点「结束商店」才标记整体完成，全员结束开下一局。饰品池 14 件（现有 2 + 新增 12；Phase 1 UI，Phase 2 已接入效果：结算减分/视野/加分，一次性触发每名持有者每局一次）。快照 `shop.offers` 逐 viewer（`{index,id,name,price,locked}`）+ `done`/`refresh_cost`/`can_refresh`；`players[].relics` 固定 3 格。落点：`game_state.gd`（`_start_shop`/`_build_shop_offers`/`_reroll_unlocked_offers`/`_shop_can_refresh`、`request_shop_refresh`/`request_shop_lock`）；`hidden_info.gd`；`shop_panel.gd` + `shop_panel.tscn`（3 张真实道具卡 + 2 格遗物、两区锁定/刷新 $10、结束商店）；`main.gd`（`_on_shop_refresh`/`_on_shop_lock`）；`relic_bar.gd` + `relic_basket.gd`（2D 3 格占位字符；3D 每席手牌左侧 3 篮 + hover 说明）。规则见 `KONG_开发文档.md` §3.8 R-13；测试 `verify_shop`（43/43）、`verify_relic_ui`（18/18）、`verify_relic_rules`（28/28）、`verify_table3d_relics`（10/10）。
- **道具卡 / 手持扇形 / 目标锁定（Phase 1，2026-10-20）**：商店 CARDS 区为每人独立 3 张真实道具卡（$50/张、每店限购 1 张）；卡牌区 $10 刷新、锁跨商店；「结束商店」= 跳过剩余遗物+卡牌。每人最多 3 张、跨局保留，库存私有（快照只给本人 `item_cards`）。空格展开屏幕下方中央手部扇形（**空手也可用 Space 打开**：只显示圆手 + 「没有道具可以使用」提示，2026-10-22；此前无卡直接 toast），**A/D 切卡、Enter 使用、Space 放下**（Enter 进目标模式后切换视角也用 **A/D** 切对手；Q/E 不再参与道具，2026-10-22 让给手册切页）；目标模式 A/D 切 3 名对手、Enter 确认、Esc 取消；扇形**两端 PS 式 A/D 提示 chip**（`Cards/ADHintLeft="A ◀"`、`ADHintRight="▶ D"`，随卡层显示、目标模式隐藏）；3D 相机转向目标 avatar + FOV 58，2D 玩家区域金色边框。仅自己回合 `TURN_DRAW/TURN_DECISION` 使用，免费动作、每回合 1 张，使用后消耗并广播 `item_card_used`（所有客户端复用贴牌成功弹层，展示卡名/卡面/使用者/说明+目标）。可替换手部：`ItemHandArt` + `ItemHandOverlay.hand_art_scene`，当前 `HandSilhouette2D` = **哆啦A梦式圆手**（大圆掌不画指缝 + 独立拇指胶囊，2026-10-22 重做）；卡面用独立 `ItemCardView`。落点：`item_cards.gd`、`game_state.gd`、`hidden_info.gd`、`item_hand_*.gd`、`hand_silhouette_2d.gd`、`table3d_camera.gd`/`table3d_view.gd`、`game_view.gd`、`slap_success_burst.gd`。测试模式（T 面板）开启后每名存活玩家开局带齐 3 张道具卡。规则 §3.10 R-15；测试 `verify_item_cards`（31/31）、`verify_item_hand`（29/29）。
- **遗物效果 v1（已完成）**：`Joker 变换`（持有者在抽牌阶段抽到 Joker——抽牌堆或弃牌堆顶——可选变换为任意牌；未变换时其手中 JOKER 分值 +2，`_relic_card_value` 统一结算与揭示）与 `防守护盾`（购买后**下一局开局**随机护盾持有者一格并消耗，该格免疫其他玩家贴牌与 J/Q 交换，看牌/自操作不受影响，一局后失效）。钩子落点：`_apply_match_start_relics`（局开始消耗护盾）/`_server_joker_transform`（Joker 变换 RPC）/`_relic_card_value`（结算统一计分）/`_is_protected`/`_is_relic_owner`（持有者判定，`run_state.relic_inventories[seat]`）；`RejectCode.PROTECTED`；护盾格快照 `protected`；`ScoreSystem.calculate_ranking` 加 `joker_bonus` 参数。客户端 `JokerTransformPanel`（`scenes/ui/joker_transform_panel.tscn`）+ "变换 Joker" 按钮；**遗物 UI**：护盾受保护格常驻紫色描边光晕 + ◈ 紫角标（`game_view._render_card_slot`），每玩家区域左侧遗物物品栏（`RelicBar`：固定 3 槽 + `n/3` + 程序化盾/星/占位字符 `RelicIcon` + Hover Tooltip 名称/描述/状态，数据来自快照 `players[].relics`，纯展示）。规则见 `KONG_开发文档.md` §3.7 R-11；测试 `verify_relics.gd`（19/19）。
- **新饰品效果 v1（Phase 2，2026-10-20）**：12 件新饰品的服务器效果已接入。结算类：手牌税（>4 张每张 -1、最低 0、负分不受影响）、四花色（♠♥♣♦ 每张 -2）、奇数手牌 -6、重复 ÷1.5、三张 ÷2（可叠乘）；顺序=每张→求和→-6→除法→向下取整。视野类：7/8 被看牌自动 -1、9/10 被看牌自动 +1、视野互换（7/8↔9/10 目标）、奇数/偶数视野（抽牌堆无能力 A/3/5/K 或 2/4/6 获得可选查看，快照 `pending.granted_ability`）。加分：贴他人给牌 +3、J 交换给牌 +2。一次性触发类**每名持有者每局各一次**（`relic_used`，开局清空）。落点 `score_system.gd`/`effect_system.gd`/`slap_system.gd`/`game_state.gd`；测试 `verify_relic_rules`（28/28）。
- **卡牌皮肤 / TypeCards 图集（已完成，客户端展示层）**：卡牌正/背面**默认使用原始素材**（`assets/Cards/*.png` + `back07.png`），保持既有观感。开发者面板（`T` 开发者模式 · 房主对局中）新增"卡牌皮肤"全局单选：**原始 / 普通 / 石头 / 纸牌 / 玻璃**，后四者来自 4× 高清图集 `assets/TypeCards/opersze-cards-full-clear-4x.png`（3080×4928，每格 220×308；14 列 × 16 行，4 行一组 normal/stone/paper/glass，组内行 ♥♠♦♣，列 c0..c12=2..A，c13=组首行卡背 / 组第 3 行红 Joker / 组第 4 行黑 Joker；stone/paper 无黑 Joker → 回退红 Joker）。落点：`scripts/ui/card_atlas.gd`（`CardAtlas`：`face/back/joker` → 带缓存 `AtlasTexture`；`ORIGINAL/TYPES/SKINS` 常量；`static var preview_type` 默认 `original`）；`card_view.gd`（`type==original` 走旧素材，其余走图集，图集缺失回退旧素材；`card_data["type"]` 可显式覆盖预览）；`dev_tools.gd`（3 列网格皮肤按钮）。卡牌显示尺寸统一为图集原生比例 5:7（`CARD_SELF_SIZE` 64×90 / `CARD_PILE_SIZE` 76×107 / `CARD_BIG_SIZE` 110×154 / `player_area.card_size` 64×90 / 商店卡位 94×132）。**不改**服务器/协议/快照——`card_data["type"]` 为预留字段，未来接入玩法零改渲染层。测试 `verify_card_skin.gd`（35/35）；设计见 `docs/superpowers/specs/2026-09-16-card-template-design.md`。
- **卡牌交互动效系统（沙盒 + 3D 接入，分支 `feature/card-animation`，纯客户端展示层，规则/协议/快照零改动）**：
  - ① **独立 3D 沙盒**：`scripts/ui/card_animation_config.gd`（参数集中 + `validate`）/`card_animation_math.gd`（纯函数：状态机/缓动/高度/阴影/`compose`）/`card_animation.gd`（控制器）+ `card_animation_sandbox.gd` + `scenes/ui/card_animation_sandbox.tscn`。架构 = **分层 Offset 合成 + 标量进度 + 纯函数**：Tween 只驱动 `hover/press/flip/land` 标量，唯一写 transform 处是每帧 `CardAnimationMath.compose()`（`visual_pos`/`visual_rot_deg`/`flip_deg`/`visual_scale`/阴影），解决多个 Tween 争抢同一属性；状态机 `IDLE/HOVER/PRESS/FLIP/LAND`；**离桌补偿**（倾斜时抬高中心，近边始终留 `hover_clearance` 缝隙）；blob 阴影（`shadow_enabled` 默认关）；相机环视 + 屏幕中心准星拾取自身槽的 pick pose。测试 `verify_card_animation`（68/68）。
  - ② **3D 桌面 hover 抬起/倾斜**：`CardBlock` 加 `_visual` 视觉 pivot（`Mesh`/`Glow*`/`Label` 挂其下，**拾取 `Area3D` 留在根、不随动画移动** → 不抖）+ `set_hover_pose(on, ray_local, immediate)`；`table3d_view` 记 `_viewer`/`_hover_slot`/`_hover_ray_local`，只对 **viewer 自己手牌**启用，`render()` 重建后**即时重放**（不弹跳），`clear_hover` 复位。`table3d_picker.pick_hit` 返回值增加命中点 `"position"`。
  - ③ **揭示真实 3D 翻转**：`CardBlock` 改**双面几何**（`_front` + 预旋 180° 绕卡长轴的 `_back`，翻面后正向**不镜像**）；`reveal/restore` 从 `scale.x` 压扁换成**抬起 + 朝玩家倾斜 + 绕长轴 0→180°**（标量 `_reveal_p` + `_flip` pivot，`FLIP_DURATION=0.5s` 整段）；访问器按"朝上可见面"（`_display_material`）。
  - 设计/计划：`docs/superpowers/specs|plans/2026-09-25-card-animation-sandbox-design.md`、`…-table3d-hover-animation-design.md`、`…-cardblock-3d-reveal-flip-design.md` 及对应 plans。
  - **实验分支 `feature/hover-curve`（未合并）**：hover 顶点弯曲——`CardBlock.set_bend(height)` + `set_bend_profile(start, exponent)`（起点比例 0=整段/0.5=从中心、曲度指数 1=直线/2=抛物线），**CPU 顶点形变无 shader**（细分平面重建顶点，远端贴桌、近端上翘）；`CardAnimation.hover_bend*` + 沙盒根同名 `@export` 面板可调。该分支 `verify_card_animation` 73/73。
- **3D 桌面只读预览（Milestone 1，分支 `feature/3d-table`）**：对局中按 `F10`（**macOS 上 F1-F12 默认是媒体键，F10 会被系统截走收不到；备用键 `V` 同样切换**）在 2D 界面与 3D 桌面间切换；3D 用方块 + `Label3D` 渲染公开快照（座位手牌、抽牌堆数量、弃牌顶、中央 pending、名字/张数/货币/生命），鼠标环视（pitch ±60°、yaw 基准 ±90°、灵敏度 0.5 度/像素，鼠标右移=向右转）；**按住 Command/Alt 拉近视场（放大，`Table3dCamera.set_zoom` FOV→`ZOOM_FOV`），松开恢复，退出 3D `reset_zoom`**。纯客户端展示层：`scripts/ui/table3d_layout.gd`（纯函数布局）/`card_block.gd`/`table3d_camera.gd`/`table3d_view.gd` + `scenes/ui/table3d.tscn`。**不改**规则/协议/快照/现有测试。测试 `verify_table3d_layout`（19/19）、`verify_table3d`（39/39）、`verify_table3d_mouse`（10/10）。环视输入走 `main._input`（避免 GUI 吞事件）。不做点击交互与动画（Milestone 2+）。
- **3D 桌面对局（Milestone 2，分支 `feature/3d-table`）**：3D 预览内用**屏幕中心准星**点击（默认俯角对准桌心，准星起始落在牌堆；悬停可点目标时准星变金 + 目标 3D 高亮 `table3d_view.update_hover`）（`Area3D` 拾取层 2 + `Table3dPicker` 射线）→ 分发到既有 `GameInteraction.on_card_pressed` / `request_take` / `_on_pending_action`；**条件动作按钮（Q 交换/不交换、变换 Joker）与 Ready 均在常驻提示板（`hint3d`）提示文本下方**（与 2D `HintArea/HintActions` 一致）；3D 桌面 HUD（`Table3dHud`）不再承载按钮（Kongbaya 由 3D 铃铛负责）；可操作/悬停/护盾/揭示均走**卡牌边缘发光**（多层半透明外扩平面，不整牌染色，与 2D 同策略）；**揭示走水平翻转**（`scale.x` 1→0 换面→0→1，与 2D `flip_to_face` 同策略；`reveal_slot` 记录在 `_reveals`，**`render` 重建卡牌后重新应用**，否则状态广播会冲掉翻牌；`flash_slot` 传色）。2D 模态（结算/商店/Joker/比拼/重连）打开时自动释放鼠标、关闭后恢复准星环视。**角色**：每席 `Avatar`(椭圆头 `SphereMesh` + 方体身 `BoxMesh`，身体在头心正下方)；**角色放在眼位**——径向外移 `CAMERA_BACK`、头心抬到 `EYE_HEIGHT`（场景实例 `EYE_HEIGHT=3.5`、`CAMERA_BACK=1.5`、`MOUSE_SENSITIVITY=0.35`，可在检视面板调），`table3d_view._apply_avatar` 按相机参数摆位，故相机即在 viewer 头心；**viewer 自己那席整个角色隐藏（头+身体都不出现）**；出局/离线加暗 overlay（**不再按回合染色**）。**回合标识**：当前行动者（且非自己那席）名字面板上方挂**红色倒三角 `TurnMarker`**（程序化 `ArrayMesh` 3 顶点 + **黑色空心边环**（18 顶点，不遮红心）；顶部「看牌」`Label3D`（白色）；均 billboard + `no_depth_test` + emission；无动画；紧贴名字面板上方；LOBBY/GAME_OVER/SHOP 不显示）。角色不挂拾取层，不影响准星。**动作判定统一走 `ActionModel`；玩家状态 UI 自己=屏幕右下、他人=头顶 SubViewport 面板；Kongbaya=3D 金铃铛；大牌（Pending）竖立悬浮于桌心正上方（两堆中点）、**朝向==(世界固定)当前行动者座位方向==**（`table3d_view.update_facing(actor_seat)` + `CardBlock.set_upright()`；行动者看正面、对面看背面、两侧看薄边；2026-10-22 由"朝向本机相机"改为全房一致的"朝行动者"）**。规则/协议/快照零改动。测试 `verify_table3d_interaction`（76/76）。不做飞牌过渡与 3D 菜单/3D 商店结算/遗物栏（揭示翻转已有）；**3D 下不播 2D 换牌/贴牌 fly**（`card_exchange_animated`/罚牌在 3D 直接跳过，避免 2D 副本浮在 3D 画面上）。
- **3D 饰品篮（Phase 1，纯客户端展示层）**：每席 `Seats/SeatN/RelicBaskets` 下 3 个 `RelicBasket`，放在该玩家视角左手边（本地 +X，**x=0.9** 靠近手牌两列外缘（2026-10-22 由 1.15 内收）；z=**-0.12/+0.38/+0.88**（整组上移：第一颗顶边 0.88+0.16=1.04 与手牌顶排上边缘齐平，间距 0.5，2026-10-22）；桌面高度），显示 `players[].relics` 的占位字符；空槽显示 `·`；`Area3D` 拾取 meta `{kind:"relic",seat,slot}`；准星 hover 高亮并弹 `CardTooltip` 名称+说明；点击不触发动作（**卡牌 hover 双框**：能力框正下方第二框"点击弃牌堆以触发能力"——仅 hover 者=current_player、pending.source=="draw"、有 granted 或 KongRules.has_ability(rank) 时显示，判据同服务端 _server_use_ability；`CardTooltip.show_with_note()`，`verify_card_tooltip` 25/25）。测试 `verify_table3d_relics`（10/10）。
- **3D 静态骨架已入场景（场景+代码混合，分支 `feature/3d-table`）**：环境/相机 rig/**桌面（2026-10-22 已删除旧方桌 `Table`/`TableEdge` 节点与对应 sub_resource，只剩 `PokerTable`（poker_table.blend 模型））**/4 座位(HandAnchor + **Avatar(Body+Head)** + 头顶 `StatPanel` Sprite3D)/Center(Deck·DeckCount·DiscardTop·Pending·KongBell 金铃铛)/Hud 全部在 `scenes/ui/table3d.tscn`（可在编辑器拖拽调位置）。**卡牌平铺桌面**：`Table3dLayout.BLOCK_SIZE = (0.7, 0.04, 1.0) * BLOCK_SCALE(2/3)`（2026-10-22 卡牌整体缩 2/3；`BLOCK_GAP` 同比例；两列网格 `(0.5-列)` 天然对称居中——四手牌组中心不动，deck/discard 堆以场景节点 ±0.45 定位、各自为中心缩放不受影响；`PENDING_Y=0.95×2/3=0.633`）（X 宽×Y 厚×Z 深），**座位角度按 2D 箱位对齐**（`seat_angles` = `[0,270,90,180]`：viewer 近侧、其余依次对应 2D 左/右/上箱，**不再沿圆均分**），**槽位主牌 2×2 行优先（0/1 上、2/3 下，与 2D 同；开局揭示的 2/3 即下排），罚牌向右追新列、每列先上（远）后下（近）**（`slot_grid_pos`：`slot<4`→`(slot%2,slot/2)`、`slot>=4`→`(2+(slot-4)/2,(slot-4)%2)`；`table3d_view._slot_local` 取本地 `(0.5-列)`×X（主牌两列以列中点居中于座位 x 中轴，故两列落在 ±半个列距）与 `(1-行)`×Z，故新槽位向持有者右手侧追加），`HandAnchor` 贴近桌面（y≈0.03），`DiscardTop`/`Deck` 平铺贴桌（两堆沿 X 关于桌心对称：Deck/DeckCount 在 -0.45、DiscardTop 在 +0.45，KongBell 在 -1.2；`Pending` 竖立悬浮于两堆中点，见 Milestone 2 段）；**未知牌用现有卡背贴图** `assets/Cards/back07.png`，**已知牌用真实牌面**（`original` 皮肤读旧素材 `assets/Cards/{suit}_{rank}.png`，其余皮肤走 `CardAtlas.face`；贴图缺失回退分类色）；**卡面用 `PlaneMesh(FACE_Y)`** —— 注意 `BoxMesh` 的 UV 是十字展开会裁掉贴图，不能用。点数标签 billboard 悬于卡上方（**字号缩 1/3**：96→64，2026-10-22 与卡牌 2/3 缩放配套；`DeckCount`（45/54）字号 64→43）。**相机**：`Table3dCamera` 的 `EYE_HEIGHT/CAMERA_BACK/MOUSE_SENSITIVITY` 为 `@export`（场景实例 3.5/1.5/0.35，可在检视面板调）；`frame_for_seat` 默认俯角 `aim_pitch_deg()` **对准桌心**（准星起始落在牌堆，否则点不到东西）。**节点名/路径是契约**，`Table3dView._bind()` 按固定路径解析、缺节点 `push_error` 不静默；`Table3dCamera` 不自建 `PitchPivot/Camera3D`（由场景提供）。**代码仍负责**：每槽 `CardBlock`（动态）、HUD 按钮内容、染色/揭示/高亮、座位位置与朝向、相机取景、HUD 跟随 viewer、角色可见性/状态 overlay、`_card_blocks`、`pick_center`。**布局数学仍在 `table3d_layout.gd`**。约定：该 `.tscn` 由开发者拥有视觉调整，Agent 改其结构前先 `git diff`/重读；动态对象（卡/按钮）不得搬进场景。
- **3D 换牌动画（沙盒 + 已接入对局；分支 `feature/card-animation`，纯客户端展示层，规则/协议/快照零改动）**：独立 3D 沙盒原型 `scripts/ui/card_fly_sandbox.gd` + `scenes/ui/card_fly_sandbox.tscn`（复刻对局布局：4 座位手牌区 + 中央 `Deck`/`DiscardTop`/`Pending`），顶部 6 按钮分别演示 `card_exchange_animated` 的 6 种 kind（replace/swap/discard/slap_penalty/slap_resolved/slap_gift）。四层架构：`card_fly_math.gd`（纯函数：**恒定速度** `dist/speed` / 路径缓动 / `sin(p*PI)` 弧线 / 翻面窗口 / `compose` 变换合成）+ `card_fly_config.gd`（参数 + 校验；`speed=3.0`、`duration_min=0.15`）+ `card_fly.gd`（单张飞牌控制器：Tween 只驱动标量 `p`，每帧 `compose` 唯一写 transform；复用 `CardBlock` 双面几何绕卡长轴翻面，飞牌本身不改 `card_block.gd`；结束发 `finished` 并 `queue_free`）。**已接入对局 3D**：`main.gd` 在 `card_exchange_animated` 处理器加 3D 分支 → `table3d_view.animate_exchange(data)`；编排放 `table3d_view` 内（`_anim_slots` 跨 render 隐藏在途槽位、`_discard_hold` 延迟弃牌顶、`slot_xform` 布局兜底支持未渲染新槽、`CardFly.finished` 落地后用 `_last_state` 重渲染），6 kind 与 2D 面/隐私策略逐条对齐。**抽牌飞牌**（新增）：快照检测 `pending` 由空→非空即播「抽牌堆/弃牌堆 → 竖立大牌」飞牌（**所有人可见**；行动者飞行中翻正面、他人背面）；来源判定用「弃牌顶是否变化」区分抽/取弃牌顶（**不改协议/快照**）；`_pending_hold` 飞行期间隐藏大牌、落地显示；进入 3D 首帧不触发（`_pending_seen`）；`main._on_deck_pressed` 仅在非 3D 置 `_draw_flip_pending`（避免 2D 抽牌副本浮在 3D 上）。**2D 逻辑零改动**。测试 `verify_card_fly`（40/40）+ `verify_table3d_exchange`（54/54）；设计见 `docs/superpowers/specs/2026-09-30-3d-exchange-animation-integration-design.md`。
- **3D 全息看板（悬浮 UI 宿主，分支 `feature/3d-hologram-board`，纯客户端展示层，规则/协议/快照零改动）**：3D 下把所有 2D 模态（结算/商店/Joker/比拼/重连）从"贴相机的全屏 2D 层"改为**牌桌中央的悬浮看板**；交互走**屏幕中心准星**、**相机不再锁死**（恒定捕获 + 自由环视）。**双宿主**：`board3d`（模态大板，**仅模态出现**）+ `hint3d`（**常驻小提示板**，显示 `_hint_for` 文本；下方内嵌 **Ready 按钮**（开局记忆阶段，`260×66`、字号 26、hover 变亮白边）与**条件动作按钮**（Q/J 交换·不交换、变换 Joker，`VBox/HintActions`，用 `main._decision_button` 大尺寸+明显 accent hover），Ready 与条件动作均已从 3D HUD 移除）。**注意**：提示板**默认抬高**（`BOARD_LIFT`/`HINT_RISE`）以不挡牌桌；**2026-10-22 已取消常驻提示板自动对准准星**（`_auto_aim_board` 仅保留模态板打开时对准一次；Ready/Q/J/提示板保持自由环视不再贴准星，按钮靠放宽拾取盒 `PICK_PAD=0.5` 使命中更容易）；`Board3d._pick_box` 另外扩 `PICK_PAD`(0.18) 降低命中难度。`scripts/ui/board3d.gd`（`Board3d`）：`SubViewport` 承载现有 `Control` → 半透明 `QuadMesh`，**按内容 wrap**（视口=内容最小尺寸+内边距、quad=视口×`PIXEL_SCALE`）、**完全竖直（仅绕世界 Y 朝相机）**、自身拾取消歧、`push_input` 合成鼠标/键事件；`scripts/ui/board_input.gd`（`BoardInput`）纯坐标换算。`main.gd`：`_mount_modal`/`_unmount_modal`（关模态先卸下）、`_click_route`（`board`/`blocked`/`table`，常驻提示板不吞牌桌点击）、`_place_boards`（相机→桌心连线上放置 + `BOARD_LIFT` 抬高）、`_refresh_hint_panel`/`_board_hit`/`_update_board_hover`；F10/V 切回 2D 时把看板面板重挂回 `main`。`shop_panel`/`duel_bar` 的 `setup(...,dim)` 在 3D 去全屏黑底。参数 `BOARD_DIST=3.0`/`BOARD_LIFT=0.8`/`HINT_RISE=0.5`/`PIXEL_SCALE=0.0022`/`PICK_PAD=0.18`（2026-11-11 追加：`BOARD_FLOAT_H=1.8`、`BOARD_FORWARD=0.35`）。测试 `verify_board3d`（当前 72/72）；设计/计划 `docs/superpowers/specs|plans/2026-09-30-3d-hologram-board*`。
- **3D 左下角按键提示 + Tab 手册（纯客户端展示层，3D only，规则/协议/快照零改动）**：`KeyHintPanel`（`scripts/ui/key_hint_panel.gd`）在 3D 激活时于**左下角**显示四行「说明（纯白无边框）+ 按键 chip（圆角半透明底+细边框）」：`道具 Space`、`标记 D`、**放大=鼠标右键图标**（2026-10-22 由"Cmd" chip 换成程序化鼠标形状 icon：椭圆轮廓 + 中部水平线 + 上半左右分格 + **右上半填充黑块**（表示右击）；键盘 kb_zoom/Alt 仍可用）、`手册 Tab`（content-fit，2026-10-22 增两行并把 Command 缩写为 Cmd）；**右上角**另有同款 chip 回合徽标 **`回合 N/M`**（实时；字号 `ROUND_FONT_SIZE=21` = chip 两倍再缩小 1/3；左右内边距 `ROUND_H_PAD=18` 更宽，`_update_round_badge`）。chip 共用 `KeyHintPanel.make_chip`/`chip_style_box`（`make_chip(text, font_size, h_pad)` 可覆盖左右内边距）。**四角 HUD 统一**：到屏幕边缘目标 **75 屏幕像素**（`main.CORNER_MARGIN=75`，经 `_corner_margin()` 除以 canvas_items 拉伸比例换算成设计坐标，避免窗口大于 1280×760 时被放大）；三个角 = 左下按键提示 / 右上回合徽标 / 右下自身面板；**dark mode** 下这三个角落 UI 背景统一**纯白**（保留各自原透明度：chip 0.45 / 自身面板 0.22）+ 字体纯白（`KeyHintPanel.chip_bg/chip_text_color`、`PlayerStatPanel.set_corner_style`；light 与其它 UI、头顶座位面板不受影响）。Tab 开/关**手册**（`manual_panel.tscn`+`manual_panel.gd`，`_mount_modal` 走 `board3d` 全息看板弹在面前）；**手册打开时 Q/E 左右切页**（手册→Stats→按键→循环，`main._cycle_manual_tab`，2026-10-22；Q/E 因此让给手册，道具改 A/D）——tab 行**两端 PS 式提示 chip**：`TabHintLeft="Q ◀"`、`TabHintRight="E ▶"`（复用 `KeyHintPanel.make_chip`，纯展示不拦截点击、不带 `board_interactive` meta；页签由左右 spacer 保持居中），底部 hint 文案补 `Q·E 切页`：透明毛玻璃、三列 **牌 / 能力 / 分数**，数据来自纯函数 `ManualModel.rows()`（顺序 A,2…10,J,Q,K,Joker；分数取 `KongRules.card_value`，K=-1/Joker=0；能力 7/8 看自己、9/10 看别人、J 盲换、Q 看后决定换，其余 —）。输入：`main._input` 3D 分支监听 `KEY_TAB`（开/关手册）；**`V`/`F10` 退出 3D**（退出时关闭手册并隐藏提示）；**`Esc` 不再由 3D 处理，全局只开关设置界面**（`_unhandled_input`；3D 下打开设置释放鼠标、关闭恢复准星）。测试 `verify_manual`（41/41）。
- **3D 大牌竖立 + 两堆对称 + 手牌两列居中（分支 `feature/3d-hologram-board`，纯客户端展示层，规则/协议/快照零改动）**：`Center/Pending` 大牌由平铺改为**竖立悬浮**——位置取抽牌堆/弃牌堆**中点**（两堆沿 X 关于桌心对称：`Deck`/`DeckCount` `-0.45`、`DiscardTop` `+0.45`，`KongBell` 移到 `-1.2`，中点即桌心），中心 `table3d_view.PENDING_Y=0.95`；`table3d_view.update_facing(actor_seat)` 把根节点重写为**绕世界 Y 朝向当前行动者座位**（本地 +Y→水平指向行动者、本地 +Z→世界上方，保持竖直、不镜像；不用含俯仰的完全 billboard），正/反面沿用快照（行动者正面、其他人背面），**侧壁边条** `table3d_view.PENDING_THICKNESS=0.06`（`CardBlock.set_thickness()` 贴±X 边缘的两条竖 slab，X 向极窄 `EDGE_SLIM_X=0.006`——侧看 t 宽薄边、正面只露发丝线，避免卡面两侧出现深色加宽竖带；普通卡牌仍是无侧壁双 plane，仅大牌有），`CardBlock.set_upright(true)` 把点数标签从法线方向(+Y)移到牌顶(+Z)。飞牌/拾取沿用同一节点（`center_xform("pending")`）→ 换牌/弃牌飞牌**零改动兼容**（从竖立姿态起飞、落到平铺槽位）；**抽牌飞牌**也以该竖立节点为终点（从抽牌堆/弃牌堆平铺起飞、飞向竖直朝相机的大牌位）。**手牌居中**：`table3d_view._slot_local` 列坐标由 `-列×列距` 改为 `(0.5-列)×列距`，主牌两列关于座位 x 中轴居中（罚牌仍向右追列、主牌不位移）。**默认准星**仍对准桌心（两堆挪开后桌心无牌堆，抽牌需瞄左侧）。测试 `verify_table3d`（39/39）+ `verify_table3d_interaction`（76/76）；设计/计划 `docs/superpowers/specs|plans/2026-09-30-pending-upright-billboard*`。
- **3D 堆可点 + 光晕（弃牌堆按上下文 / 抽牌堆轮到自己）（分支 `feature/3d-discard-pile-action`，纯客户端展示层，规则/协议/快照零改动）**：① **弃牌/use power 改点弃牌堆**——`main._table3d_click` 的 `"discard"` 分支按上下文路由（`ActionModel.pending_discard_available` → `_on_pending_action()` 弃大牌/用能力；否则 `_on_discard_pressed()` 取弃牌顶）；**大牌本身不再可点**（`_pending_block.set_pick_enabled(false)`）。弃牌堆可点（取弃牌顶 ∨ 弃大牌）时**金色光晕** + 可拾取（`ActionModel.discard_pile_actionable`）。② **抽牌堆**在轮到自己抽牌时（`ActionModel.draw_available` = TURN_DRAW ∧ 当前）**金色光晕**（`_deck_block.set_actionable`，不改拾取）。新增纯函数在 `action_model.gd`（2D/3D 共用；`kongbaya_available` 现复用 `draw_available`）。**悬停确认**：`CardBlock._paint_glow` 优先级调为 `flash > reveal > protected > hover > actionable` —— 可点堆不悬停显金色、**悬停改显浅蓝**（确认准星对准），揭示红绿光仍最高（不冲突）。测试 `verify_actions`（30/30）、`verify_table3d_exchange`（54/54）。
- **3D action hint 屏幕空间化 + 回合倒计时（分支 `agent/feature-uiboard`，纯客户端展示层，规则/协议/快照零改动）**：3D 提示文本从世界空间看板 `hint3d` 改为**屏幕空间顶部居中面板** `HintHud`（`scripts/ui/hint_hud.gd`）：上方**椭圆胶囊倒计时**（默认 30 递减、可为负、边框、左右留白；>10 白 / 1..10 琥珀 / ≤0 红），下方 **hint 文本**。换 hint 播「旧片上移淡出 + 新片掉落回弹」；每回合（进入可行动阶段且 `match_number:current_player` 变化）重置并重播「胶囊先落、hint 后落」；ready/`INITIAL_PEEK` 阶段不显示胶囊、不计时（全员 ready 进入首回合才开始）。文案集中到 `HintText`（`scripts/ui/hint_text.gd`，英文不变，`main._hint_for` 委托），计时为 `TurnTimer` 纯模型（`scripts/ui/turn_timer.gd`，本地纯展示，未来换服务器 deadline 只改数据源）。2D 与 Ready/条件按钮不动；`hint3d` 只保留按钮。测试 `verify_hint_hud`（59/59）。另新增 **SLAP 状态行 + 装饰进度条**：hint 文本下方独立一行（绿 `SLAP OPEN` / 成功贴牌后红 `SLAP CLOSE`，仅 3D），其下满→空的进度条（时长=**真实窗口长度** `SLAP_SETTLE_SECONDS`，2026-10-22 由 `set_slap_state(state, window)` 从 main 喂入）（纯视觉、不对应真实窗口时长）；走空即整行消失；`HintText` 的 TURN_DRAW 后缀已移除。状态由 `main._update_hint_hud` 依 `slap_open`/`phase` 喂入 `HintHud.set_slap_state`。
- **3D 看板/交互打磨（分支 `agent/feature-uiboard`，纯客户端展示层；除 `slap_resolved` 补 `actor` 外规则/协议/快照零改动）**：① 点数标签抬高 + 深色投影（`CardBlock` `LABEL_LIFT`/`LABEL_SHADOW_*`，悬浮感）。② `CardFly` 按可见面门控牌面/标签（私人交换/罚牌背面不泄漏，B45）；抽牌堆 `DeckCount` 改 `剩余/总数`（`KongRules.DECK_SIZE=54`）。③ peek：他人视角把被看牌翻到"黑底闭眼"占位面（`assets/Cards/peek_hidden.svg`）+蓝光（`CardBlock.reveal_hidden`/`Table3dView.reveal_hidden_slot`），Q 两张 `hold` 到决策结束（`peek_highlight` 加 `hold`）。④ 贴牌成功爆炸弹层 `SlapSuccessBurst`（`assets/ui/slap_burst.svg` 齿状红底黑边 + 卡面 + 可配置标题（默认「贴牌成功」）+ 玩家名；屏幕横向 3/4、垂直居中；`slap_resolved` 补 `actor`）。⑤ 看板重定位：模态板与 Ready/按钮板统一锚到本机座位→桌心 `BOARD_DEPTH=0.2` 深度、悬浮 `BOARD_FLOAT_H=2.1`（`Table3dLayout.board_depth_pos`/`main._board_anchor_world`）；`hint3d` 去双层边框、无按钮隐藏；**隐藏看板禁用拾取盒（B46）**；内容尺寸变化自动 `wrap_to_content`；`main._auto_aim_board` 有模态/按钮时对准看板（结算 GAME_OVER 期间不对准、模态板只在打开时对准一次）。⑥ R-07 超限结束补自动推进（B47）。测试 `verify_hint_hud`(59/59)/`verify_slap_burst`(17/17)/`verify_board3d`(62/62)/`verify_table3d_exchange`(86/86)/`verify_table3d`(42/42)/`verify_shop`(28/28)。
- **Robot 3D 角色（已完成，纯客户端展示层）**：对局 3D 每个座位 `Avatar` 下挂 `RobotAvatar`（`scripts/ui/robot_avatar.gd`）——实例化 `assets/characters/source/Robot.blend`、剔除模型自带 Camera/Light、把 T-pose 手臂放下为待机姿势（`set_bone_global_pose_override`）、递归 `material_overlay` 仅做**出局/离线变暗**（**不再按回合染色**）；旧占位 `Body/Head` 隐藏（保留节点供 tuner/测试）。**眼部追踪**：`RobotAvatarMath.eye_look_weights`（纯函数）把朝向映射到 ARKit 眼球 blendshape，`Table3dView.update_avatars(cam, remote_looks, remote_zoom, local_zoom)` 每帧让每席机器人用其“主人”同步来的世界注视点（客户端 ~12Hz 上报 `GameState.server_look` → 服务器 `receive_look` 写入 `remote_looks`，不入快照；无则**稳定看向本机相机**，不套用本机瞄准点；且眼睛/嘴保持中立，**不继承本机 zoom/talk**（B49）），含自动眨眼。**眼动采用 VRM 1.0 LookAt 语义（head-relative）**：`set_gaze_target_world(target)` 先做 **Head Tracking**（头 clamp 到 `HEAD_YAW_MAX_DEG`/`HEAD_PITCH_MAX_DEG` 跟随注视点）再做**相对头**的眼残余（`HEAD_*`/`EYE_*`；头/眼独立不叠加）；`set_eye_direction`/`set_eye_look` 为仅眼低层 API。头无需额外同步（世界统一，可由 gaze target 确定性推出）。模型脸朝 +Z、眼球中心 y≈2.038、20 骨骼（手部动画 Phase 3 预留）。**座位角度改为按 seat_id 固定**（`Table3dLayout.seat_angle()`：seat0=0°/1=270°/2=90°/3=180°，所有客户端共享同一世界坐标，修复"注视方向镜像"；`seat_angles` 仅留沙盒等按序取角度用）。另修 `Crosshair` 居中（原 `set_anchors_preset` 未设偏移→停在左上角，改 `set_anchors_and_offsets_preset(PRESET_CENTER)`）。**机体颜色每玩家随机**（进入游戏从 `KongRules.PLAYER_COLORS`(8 色) 随机取未占用色写入 `players[seat].color` 随快照下发；`RobotAvatar.set_body_color` 用逐实例 `set_surface_override_material` 上色，不改共享材质；默认 `#496AFE`）；**按住 Command/Alt 放大时眼睛变小**（`Tiny_Eyes` 形状键，且随注视同步 `GameState.remote_zoom` → `update_avatars(..., remote_zoom, local_zoom, remote_talk, local_talk)`）；**按 M 说话**（`set_talking` 驱动下巴 `jawOpen`，`RobotAvatarMath.talk_jaw` 多正弦开合 + 慢包络；状态随 `remote_talk` 同步）；3D 场景新增 `KeyLight`(DirectionalLight3D)+环境 `Sky` 反射（原场景无灯光→发平）。详见 `docs/3D角色与场景说明.md` §2.1/§4.2/§4.5/§4.6/§4.7/§4.8；协议见 `网络协议_V1.md` §4.8；测试 `verify_robot_avatar`（86/86）。
- **Robot 鼻子（Mark 的 nose 指针风格，已完成，纯客户端展示层）**：`scripts/ui/nose_avatar.gd`（`NoseAvatar`）程序化圆锥（底在原点、沿 +Z、单位长度；`IDLE/EXTENDING/EXTENDED/RETRACTING`）。鼻根由 `Eyes` 网格 AABB 推出（两眼中间、**眼球下方**、脸前；回退 `NOSE_BASE_MODEL`）；远程席鼻子由 `RobotAvatar` 建在其 `Skeleton3D` 下、每帧按 `Head` 姿势算鼻根并把鼻子**定向到目标点**（`set_nose_target_world`，随头摆、鼻尖钉在目标）；本机第一人称鼻子挂相机（`Table3dView._ensure_local_nose()` / `LOCAL_NOSE_POS`）。**归并到 Mark v2**（见下条）：不再有独立触发键（原 D/中键已移除），改为**由 nose 风格的 mark 驱动**（`Table3dView.show_mark`→`_set_seat_nose_target`；mark `finished` 时缩回）。`look.nose`/`GameState.remote_nose`/`Table3dView.update_noses` 保留但 `main` 不再使用（停用）。**不改**规则/快照/`Robot.blend`/`table3d.tscn`。详见 `docs/3D角色与场景说明.md` §4.9；测试 `verify_nose`（31/31）。
- **桌面标记 Mark v2（按住 D 出轮盘，已完成，纯客户端展示层）**：3D **按住 D** 冻结准星落点、释放鼠标、在落点显示四扇区轮盘（`scripts/ui/mark_wheel.gd` `MarkWheel`：上眼/右问/下数/左叹，中心中空；数字扇区=`latest_state.discard.rank`，空→`-1`），拖到扇区松 D 放置、**单点不放置**（`main._open_mark_wheel`/`_finish_mark_wheel`；命中 `Mark3dMath.sector_for`）。mark=`{seat,pos,style,icon,text}`；`style∈{ripple,nose}`（放置者设置 `Settings.gameplay.nose_click`：关→波纹、开→鼻子），`icon∈{eye,question,number,exclaim}`。渲染 `scripts/ui/mark3d.gd`（`setup(owner_dir,icon,text,show_pointer)`）：ripple=两层圆形 `TorusMesh` 声呐 + "∧"箭头（顶点在圆心，朝向=标记者→圆心）+ 中心 icon；nose=**驱动该席鼻子伸向落点** + 仅 icon（`Table3dView.show_mark`→`_set_seat_nose_target`）；icon=`Sprite3D`(眼) 或 `Label3D`(?/!/数字)；颜色=玩家机体色 `players[].color`（`_mark_color_for`，无则默认红）；`LIFETIME=3.0s`。落点=`Table3dPicker.ray_plane_y` 与桌面平面交点、`Mark3dMath.on_table` 桌内判定；`Table3dView.show_mark(seat,pos,style,icon,text)`/`clear_marks`（同席替换、退出清空+复位鼻子）。同步：表现层事件 RPC `server_mark(pos,style,icon,text)`→`receive_mark`→`GameState.mark_placed` 信号（不入快照）。**鼻子不再独立触发**（`look.nose` 停用；鼻子由 mark 驱动）。**不改**规则/快照/`table3d.tscn`。详见 `docs/3D角色与场景说明.md` §4.9/§4.10、`网络协议_V1.md` §4.9；测试 `verify_mark`（43/43）。
- **表情系统 Emote（按住 Y 出轮盘，已完成，纯客户端展示层，网络接口已预留）**：3D **按住 Y** → 屏幕中心出 **6 扇区轮盘**（`scripts/ui/emote_wheel.gd` `EmoteWheel`：数字 `1`–`6`，中心中空、虚线分界），拖到扇区**松 Y** 播放、**单点不播放**（`main._open_emote_wheel`/`_finish_wheel`，与 D 标记轮盘共用 `_wheel_open`/`_wheel_kind` 框架；命中 `Mark3dMath.sector_index_for`）。表现占位：该席角色**头顶数字 billboard**（`scripts/ui/emote_display.gd` `EmoteDisplay`，`DURATION=2.5s` 后淡出；`Table3dView.show_emote(seat,index)`，viewer 席忽略、同席替换、退出 3D 清空）。**网络接口预留**：表现层事件 RPC `server_emote(index)` → `receive_emote(seat,index)` → `GameState.emote_played(seat,index)` 信号 → `main._on_emote_played`（**不入快照**）；后续 `index` → avatar 真实动作（抬手/指人等）只改 `show_emote`/`EmoteDisplay`，协议不变。**不改**规则/快照/`table3d.tscn`。详见 `docs/3D角色与场景说明.md` §4.11、`网络协议_V1.md` §4.10；测试 `verify_emote`（19/19）。
- **开局发牌动画 + 重开按钮（已完成；表现层 + 一个 RPC）**：① **发牌动画（3D）**：客户端检测快照 `match_id` 变化 → `Table3dView.play_deal(state)`：目标槽标"在途"（复用 `_anim_slots`）→ 逐张 `CardFly`（卡背）从 `center_xform("deck")` 飞到 `slot_xform(seat,slot)`（按座位轮转，`DEAL_INTERVAL=0.15s`），落地撤销标记 + `_refresh()` 露出；**按住空格 `set_deal_speed(2.0)` 2 倍速**。② **重开按钮（仅房主）**：圆形 `↻`——3D `Table3dView._ensure_restart_button()`（**位置 2026-10-22 改到桌面内右下方 `(2.9, +0.03, 2.2)`**（旧位 `(R*0.8,R*0.8)` 悬在桌外角落），拾取 `kind:"hud",action:"restart"`，`render` 按 `Network.is_host`/非 LOBBY·GAME_OVER 显隐）、2D `game_view` 右侧；点击 → `main._request_restart_confirm()` → 提示板（`hint3d`/`HintActions`，`main._current_hint_actions()`）「是否重开本局？[确认][取消]」→ 确认 `GameState.request_restart_match()` → 服务器 `_server_restart_match`（仅房主/非 LOBBY/人数≥MIN）→ `_deal_new_match()`（新 `match_id`、重发手牌、回 INITIAL_PEEK；**保留** `match_number`/货币/生命/系列赛/`run_state`）。**不改**规则判定/快照结构/`table3d.tscn`。详见 `docs/3D角色与场景说明.md` §4.12、`网络协议_V1.md` §4.11；测试 `verify_restart`（9/9）。
- **Kong 铃铛模型（纯客户端展示层）**：`Center/KongBell` 下隐藏旧占位 `Base/Dome/Knob`，挂 `BellModel`（`scripts/ui/bell_model.gd`）实例化 `assets/3Dmodels/call-bell.glb` + `assets/shaders/bell_metal.gdshader`（按模型局部 Y 三段：`y<0.26` 黑底座 / `0.26..1.10` 金钟体 / `y>1.10` 银顶钮，各段 metallic/rough 不同 + `ambient_lift`/`fresnel_lift` 提亮）；`set_glow(on)` 由 `_update_bell` 依 `ActionModel.kongbaya_available` 切换金光；`SCALE=0.37`。**2026-10-22 铃铛状态圆环**：`table3d_view._bell_ring*`（贴桌面虚线圆，半径 0.26 / 24 段 dash，节点 `KongBell/DashRing`），状态走 `ActionModel.bell_ring_state(state)`（0=隐藏(大厅/结算/商店)、1=绿(可点)、2=红(不可点)——红面：已抽牌 / 别人回合 / 已有人喊 Kongbaya / 非抽牌阶段 / 结算贴牌窗口）；`kongbaya_available` 加 `kong_caller==-1` 判据（一局一次）。**hover 铃铛信息框**：`main._update_card_tooltip` 的 `kind=="hud"`+`action=="kongbaya"` 分支 → 「点击跳过摸牌，直接进入决胜回合」（复用 CardTooltip 单框、无第二框）。拾取仍用场景 `KongBell/PickArea`。模型无材质包（无贴图）。
- **3D 牌堆堆叠（纯客户端展示层）**：`scripts/ui/deck_pile.gd`（`DeckPile`）把 N 张卡边薄盒叠成一摞（`CARD_THICKNESS`/`JITTER`），`with_back` 区分抽牌堆（顶面贴合 `back07` 卡背）与弃牌堆（只画卡边、正面朝上）。`table3d_view._bind` 建 `Center/DeckPile`（最上张仍由 `Center/Deck` CardBlock 充当）与 `Center/DiscardPile`（最上张仍由 `Center/DiscardTop` 充当）；`render` 按快照 `draw_count`/`discard_count` 设张数、把顶牌抬到堆顶。**弃牌顶变换（贴牌/替换/弃牌）期间保留显示"上一张"**（`_begin_discard_hold` 记 `_prev_discard`）避免下方为空。
- **Stats 面板（弃牌堆统计，纯客户端展示层）**：快照新增 `discard_count`/`discard_history`（曾进入弃牌堆的牌，均当时公开过）；`scripts/ui/stats_board.gd`（`StatsBoard`）去重后按 4 行花色扇形展开（固定槽位 A..K + Joker）。`ManualPanel` 顶部加页签（手册 / Stats）：**Tab 开手册页、S 开 Stats 页**（同一面板）。**打开时对点击透明**（`main._manual_transparent` → `_board_has_panel` 返回 false、`_board_hit` 跳过 board3d），仍可点卡牌；页签改用键切换。
- **最终轮/超限结算贴牌窗口（服务器规则）**：Kongbaya 末位行动后或手牌超限（R-07）罚牌落地后，不立即结算，进入 `SLAP_SETTLE_SECONDS=3` 结算贴牌窗口（`slap_open`+`TURN_DRAW`、仅可贴牌）；到期或贴牌判定结束后经 `SLAP_SETTLE_GRACE_SECONDS` 收尾再结算；**倒计时一经开始不再重置**。快照 `settle_deadline_server_ms`。详见 §3/§5/§6 与 `KONG_开发文档.md §3.6`。
- **卡牌贴图分辨率坑（防复发）**：图集 1× 源图 `opersze-cards-full.png` 每卡仅 **55×77 像素**，在游戏里是**放大**显示（手牌 ≈1.16×、大牌 2×，HiDPI/窗口缩放再 ×2）→ 糊；旧素材 352×512 是缩小显示故清晰。**运行时必须用 4× 高清版**（每卡 220×308，显示尺寸小于格子 → 缩小采样、清晰）。`TextureRect` 一直是 `KEEP_ASPECT_CENTERED`（等比、无变形），故糊的原因是像素不足而非拉伸变形。
- **卡牌视图重建约定**：`game_view._clear_area` 一律先 `remove_child` 立即移出网格、再 `queue_free` 延迟释放（**不要直接 `free()`**——卡牌点击触发重建时被点击的卡正被信号锁定，free 会报 "Object is locked"）。
- **罚牌附加卡布局**：前 4 张主网格固定 2 列永不位移；第 5+ 张在 `ExtraLayer` 按**槽号固定绝对定位**（统一向上增长、行列固定，加新罚牌已存在卡不移动）。
- **大厅改造 L1（进行中，分支 `agent/feature-online`，纯大厅/少量表现层）**：两态大厅（主菜单/房间）+ 固定槽位 + 每人 Ready + 房主控制（开始/踢在线/局数可见/解散）+ 复制直连信息。**动态房主 `host_seat`**（创建者=首进入者，LOBBY 离开转移；所有房主校验读 `host_seat`、去写死 0）。服务器权威 Ready（`players[].ready`、`request_set_ready`）；在线踢人 `request_kick`；`_lobby_snapshot` 逐 peer 带 `your_id`/`room_host`/`match_limit`；对局快照增只读 `room_host`。客户端房主判定统一 `main.is_room_host()`（`Network.is_host` 仅表"本进程是 ENet server"）。L1 的"必须全员 ready"为 UI 侧强制（服务器闸留 P2）。**修复**：重开本局复位客户端 Ready 点击态；重开保留护盾保护格。设计与计划见 `docs/superpowers/specs/2026-10-10-lobby-redesign.md`、`docs/superpowers/plans/2026-10-10-lobby-redesign-L1.md`、`docs/superpowers/plans/2026-10-10-feature-online-p1-dedicated-server.md`；测试 `verify_lobby.gd`/`verify_restart.gd`。规则/状态机/对局快照牌面投影/HiddenInfo 零改动。
- **大厅视觉重构（2026-10-20）**：`lobby_view.gd` 主菜单改为居中固定宽面板（`main.lobby_root` → CenterContainer → 480px PanelContainer，`LobbyView._update_panel_size()` 按窗口 90% 夹取）；从上到下：标题/连接状态 → 当前玩家信息卡（44px 头像 + 昵称 + ✎ 编辑）→ 加入房间（房间码 + 加入）→ 大号创建房间 → 弹性空白 → 可折叠高级连接 → 底部重连入口。昵称编辑走 `ConfirmationDialog`，保存到 `Settings.profile.nickname` 并同步隐藏的 `name_input`，只影响之后建房/加入，不改当前网络身份。`test_lobby` 53/53。
- **房间大厅重构（2026-10-20）**：房间态改为居中 680px 面板 + 可滚动内容；房间码/邀请地址独立卡（复制）、固定 `SEAT 01–04` 2×2 网格（`LobbySeatCard`：占用/空席同高、空席虚线、房主徽章、踢出、准备状态色）、系列赛局数 `− 数值 +`（房主可改，`request_set_match_limit` 服务器同步；其他玩家只读）、开始对局主按钮、邀请/解散（确认弹窗）或离开次级操作。窄窗口席位自动 1 列。新增主题 `dark-1`（深板岩 + 皇家靛蓝，`UITheme` token；设置主题选项第 2 项），不覆盖既有 dark/light。测试 `verify_lobby`（53/53）。
- **房间宽屏模式（2026-10-20）**：房间态支持 `display.lobby_layout` = `auto`/`wide`/`compact`（ESC 设置 → 房间布局；自动在 ≥1100px 用宽屏，否则紧凑）。宽屏为三列：左 4 席纵向列表、中 KONG/卡背视觉 + 房间码/复制、右局数/开始/邀请/解散或离开；紧凑为原居中卡片。两套共用同一批控件/信号，切换时重建房间布局并保留 `latest_lobby`；无 ScrollContainer。测试 `verify_lobby`（60/60）。
- **大厅宽屏主菜单（2026-10-20）**：`display.lobby_layout` 的宽屏模式下，主菜单改为 header（卡背 logo + KONG 标题 + 连接状态/设置）+ 左侧控制面板（玩家资料 56px 头像/昵称编辑、房间码+加入、创建房间主按钮、折叠高级连接、底部重连）+ 右侧游戏视觉水印 + footer；背景使用 `assets/background/card-bg.jpg`（`main.lobby_bg`，全屏 `KEEP_ASPECT_COVERED` + 暗色叠层，`mouse_filter=IGNORE`），仅大厅显示、进对局/3D 自动隐藏。紧凑模式保留原居中卡片。测试 `verify_lobby`（60/60）。
- **在线 P1：中立专用服务器（进行中，分支 `agent/feature-online`）**：`Network` 增 `host_is_player`/`dedicated` + `host_game(profile,port,as_player)`/`max_clients()`/`start_dedicated(port)`；`GameState._on_host_started` dedicated 下不占座（首个客户端=seat0=房主）；headless 入口 `scripts/server_main.gd`+`scenes/server.tscn`（`-- --port`）；abort/close 的 dedicated 语义已补（`_end_room`：玩家-host 关闭连接 / dedicated 保留进程；`server_abort_match`/`server_close_room` 加房主校验）；测试 `verify_dedicated.gd`。计划 `docs/superpowers/plans/2026-10-10-feature-online-p1-dedicated-server.md`。
- **在线 P2：中心房间服务 + 随机短码（进行中，分支 `agent/feature-online`）**：目录服务（方案 A，独立 HTTP/JSON，`server/directory/directory.py`，Python 零依赖；6 位 Crockford base32、码 TTL 30min、心跳超时 30s、IP 限速；房间地址=请求方公网源 IP）。客户端 `scripts/net/directory_client.gd`（Godot `HTTPRequest`）+ 设置项 `Settings.network.directory_url`；大厅"加入房间"输码→查地址→连接（含 `.`/`:` 视为 IP 直连）；建房登记→显码+复制+10s 心跳，解散/中止 `_close_directory_room()`；dedicated `server_main.gd` 启动即登记。测试 `server/directory/test_directory.py`(13/13) + `tests/verify_directory_client.gd`(9/9，含本地 Python 目录集成)。协议见 `网络协议_V1.md` §8；设计/计划 `docs/superpowers/{specs,plans}/2026-10-13-p2-room-directory*`。（空房回收/多房 P2d 后置。）
- **在线 P3a：账号 / 身份（进行中，分支 `agent/feature-online`）**：账号服务（方案 A，独立 HTTP/JSON，`server/account/account.py`，Python 零依赖；`register_device/login/set_name/get_profile`，JSON 落盘，`stats{wins,matches}`，IP 限速）。客户端 `scripts/net/account_client.gd` + 本地身份 `user://account.cfg` + 设置项 `Settings.network.account_url`；连接握手 `request_register_player(...,account_id)` → `players[].account_id`（内部用、不下发快照）。测试 `server/account/test_account.py`(16/16) + `tests/verify_account_client.gd`(6/6)。协议见 `网络协议_V1.md` §9；设计/计划 `docs/superpowers/{specs,plans}/2026-10-13-p3-account*`。**P3b Steam 认证 / P3c 好友邀请待 Steamworks 资源，不能 headless 自测。**
- **在线 P3b/P3c：Steam 认证 + 好友/邀请（桩先行，进行中，分支 `agent/feature-online`）**：`server/account/steam.py`（`SteamVerifier` 抽象 + `MockVerifier` + `SteamWebApiVerifier`）+ 账号服务 `/steam_auth`（按 `--steam-webapi-key` 选真/Mock）→ `bind_steam`；客户端 `scripts/net/steam_bridge.gd`（`SteamBridge`，`available()` 检测 GodotSteam，未装走桩）+ `AccountClient.steam_auth` + `main._try_steam_bind()` + 房间态"邀请好友"按钮。测试 `test_account.py`(21/21) + `verify_steam_stub.gd`(7/7)。协议 §10。**真机联调待 Steamworks 资源，只换实现。**
- Git：仓库 `git@github.com:XiShaoDong/Cambio-Rouglike.git`，分支 `main`。
- 项目路径：`~/dev/gameDev/cambio-rouglike/`。
- **卡牌炫光呼吸闪烁 + hover 外延虚线边框（分支 `agent/feature-uiboard`，纯客户端展示层，规则/协议/快照零改动）**：3D 卡牌 `CardBlock` ① **炫光加呼吸式正弦闪烁**（`GLOW_FLICKER_AMP=0.35`/`GLOW_FLICKER_SPEED=4.0`；所有炫光态 黄/红/绿/紫 都闪；`glow_color()` 仍返回基色，`_process` 在炫光开启时持续每帧重放 alpha）；② **hover 反馈由炫光改为卡外一圈虚线边框**（程序化 `ImmediateMesh`，`BORDER_GAP=0.14`/线粗 0.02/dash 0.06 亮·0.05 空，铺在桌面平面、挂根节点）——**颜色白/绿/红**：无选择上下文（`interaction.action_mode==""`）=白、有上下文且该目标可操作=绿、不可操作=红（`table3d_view.update_hover(selection_active)` + `_hover_border_color`，`main` 传 `action_mode != ""`）；炫光优先级去掉 hover → `flash > reveal > protected > actionable`。测试 `verify_table3d`/`verify_table3d_interaction`/`verify_table3d_exchange`。
- **按键映射页签 + 手册页部分穿透（分支 `agent/feature-uiboard`，纯客户端展示层，规则/协议/快照零改动）**：手册面板新增第三页签「按键」（默认 **K** 打开），列出界面/展示类按键（Tab 手册 / S Stats / K 按键映射 / M 说话 / Command·Alt 放大 / V 切 3D）并可重绑——点键行进入捕获、按新键即改（冲突**自动交换**、**保留键**（空格/Enter/Esc/F10/Alt）拒绝），底部「保存」经**页内确认浮层**后落盘 `user://keybinds.cfg`（仅本机用户，预留 `profile` 供未来账户绑定）。键处理抽到纯函数 `KeybindModel`（`scripts/core/keybind_model.gd`）+ 薄壳 `KeybindStore`（`scripts/core/keybind_store.gd`，可注入路径）；页内容 `KeymapBoard`（`scripts/ui/keymap_board.gd`）。**手册/Stats/按键页打开时不再完全接管点击**：`Board3d.interactive_at` 只让带 `meta("board_interactive")` 的控件（页签/按钮/键行）接管，`main._board_hit` 对非交互处穿透到牌桌——可一边看手册一边点卡牌。测试 `verify_keybind`（新增）。
- **每局随机增强（UI + 玩法已实现，分支 `agent/feature/game-rule`）**：4 种效果（无效果 / 6 / 左下角 +1 / 炸弹）。**服务器**在**每局开局发牌后**（`_deal_new_match`）从 `TURN_EFFECT_IDS` 抽一个（**不与上一局重复**）写入 `turn_effect_id` 并**保持整局不变**；下一局结算/商店后重新抽取。**全员 Ready 后先进入 `EFFECT_REVEAL`（5s，禁止操作）**；到时 `_start_turn` 才开始第一个玩家的回合。每回合 `_start_turn` 只推进 `turn_index`、结算炸弹倒计时并触发本局效果（不重抽）。**6**：只有当任意花色的 6 被打出（弃置手牌中的 6 / 弃掉抽到的 6）或抽到红 Joker 选择「使用能力」时触发一次；进入 `Phase.EFFECT_PASS`（值 11），从打出者开始顺时针依次让每名有手牌玩家选一张自己的牌（`request_effect_pass`，快照 `effect_pass.await_seat`），全部选完后一次性传给下家（放入自己交出的槽位）；离线玩家自动随机选。红 Joker 能力按钮走 `request_effect_power`。**左下角 +1**：**每名玩家自己的回合开始**，仅该玩家的 `slot 2` 在 A→Q 循环 +1（K/Joker 不变）；按槽位生效，换牌后新牌在下个自己的回合继续 +1；触发时服务器广播 `card_exchange_animated`（kind `plus_one`，只含 seat/slot），客户端在左下角卡牌上方飘 `+1`（1s 上升 + 1s 淡出，总 2s）；K/Joker/空槽不广播也不飘。**炸弹**：开局从抽牌堆随机标记最多 4 张（只标记一次、不进开局手牌）；持有者每回合开始倒计时，3 回合后移出对局（不进弃牌堆）；爆炸时服务器广播 `card_exchange_animated`（kind `bomb_explode`，含 seat/slots + 公开牌面 `cards`），客户端隐藏槽位、播放槽位爆炸贴图（0.6s），并在屏幕右侧复用 `SlapSuccessBurst` 展示爆炸的那张牌（标题「炸弹爆炸」）。**6 触发**时同样复用该 UI 展示打出的 6 / 红 Joker（标题「6 效果触发」）。快照公开 `turn_index`/`turn_effect`/`effect_pass`/`slots[].bomb`（不泄露牌面）。客户端 `TurnEffect` + `TurnEffectPanel`（**全员 Ready 后**中央放大 → 5s → 缩小移到右上角）+ `main._maybe_new_turn_effect()`（依 `match_id` 每局播放一次；播放期间 hint=「查看本局特效」、倒计时 5s，结束后才开始第一个玩家 30s 倒计时）；2D `CardView`/3D `CardBlock` 右上角炸弹角标（`BombIcon.texture()`）。**测试模式**：T 面板开启后强制本局效果并准备对应牌局（`plus_one` 全员手牌 A；`six_swap` 抽牌堆全 6 保留 Joker；`bomb` 抽牌堆全部带炸弹），仅在房主测试模式生效，带「重开本局（应用测试）」。旧测试用 `GameState.turn_effect_rules_enabled=false` 关闭规则应用。测试 `verify_turn_effect` + `verify_turn_effect_rules`（79/79）。

### 2.10 2026-10-30 视觉/手感批次（当前工作区，纯表现层）

- **2D 伪 3D 卡牌（只给 pending 大牌）**：`CardTiltMath` / `CardTiltView` / `card_tilt.gdshader`；沙盒 `card_tilt_sandbox`；调参存 `assets/config/card_tilt_preset.cfg`（`CardTiltPreset`，读不到回退 `user://`）。`CardView` 默认不挂材质，`game_view._rebuild_pending_card()` 才 `set_tilt_enabled(true)`；普通 2D 卡不变。
- **3D 卡面光影**：`CardBlock` 全部改用 `card_face_3d.gdshader`（`unshaded`；**EMISSION 在 unshaded 下不参与输出，高光/反光必须并进 ALBEDO**；随相机 gaze 的柔和反光 + 源 UV 边缘光）。标签 `render_priority=21`（阴影 20）、细描边 + 低透明软投影；`_sync_label_visibility()` 保证翻面 <0.5 不显示点数（卡背不露数字）；抽牌堆计数跟随堆顶 `top+0.18`。
- **3D 材质/角色**：`table_surface.gdshader` 给牌桌 5 面做磨砂（金属度 0、roughness 0.86–0.98、细颗粒）；`bell_metal` 加同光向 Blinn；`avatar_body` 给机器人金属 PBR + 眼神高光/轮廓。三处强度都取同一份沙盒存档。
- **手部**：`RobotAvatar` 右手在道具手牌打开时下放到桌面高度（世界 y≈1.08），手腕放平；原模型小臂无蒙皮权重，`_rerig_right_elbow` 在运行时把 Arms 远端重绑到 `lower_arm.R`，末端挂 `AvatarHand`（`avatar_hand.gd`）。同步复用注视 RPC：`server_look/receive_look/_apply_look` 新增 `arm_up` → `GameState.remote_arm` → `update_avatars`；`main._item_hand_open()` 决定本地状态。
- **道具弹层手部**：`ItemHandOverlay.hand_art_scene` 默认 `scene/ui/item_arm_hand_3d.tscn`（`ItemArmHand3D`：透明 SubViewport + 俯视正交相机，程序化大臂/小臂 + `AvatarHand`；掌心朝相机，玩家色）；旧 `HandSilhouette2D` 仍可替换。
- **冠军皇冠**：`champion_crown.glb`（FBX→GLB，Brass 贴图）+ `crown_gold.gdshader`；`run.prev_winners` 在结算时写入，快照随 `run` 下发；`Table3dView.crown_ready` 由 `AudioManager.play_winner()` 返回的音频时长门控，结算音结束后 `_refresh_table3d()` 放上皇冠（不等商店结束）；皇冠缩 2/3、自转 + 上下轻浮；与离线光环共存时光环抬高。
- **交互修复**：`Table3dView.render(..., ability_pending)` 在发起用能力后立即熄灭弃牌堆橙光；3D 中心准星改为常驻单点（不放大也显示）。
- **验证**：`verify_card_tilt_math` 46/46、`verify_robot_avatar` 84/84、`verify_table3d` 62/62、`verify_table3d_interaction` 99/99、`verify_item_hand` 43/43、`verify_manual` 73/73；`tools/run_all_tests.sh --quick` **53/53**。
- **文档**：本批设计/验收见 `docs/superpowers/specs/2026-10-30-card-tilt-2d-fake3d-design.md`；功能清单见 `docs/功能实现文档.md` 的 2026-10-30 批次。
- **新手教程（2026-11-08，纯客户端本地时间线）**：主菜单「新手教程」→ `scenes/tutorial/tutorial_3d.tscn`（2 人桌、本地时间线）；`TutorialProgress` 持久化 `user://tutorial.cfg`；首局 5 条一次性轻提示。V2（正式准星/比赛/贴别人牌）见 §2.12。
- **能力牌使用视觉（2026-11-08，3D + 表现层 RPC）**：点弃牌堆进入用能力后，`server_ability_start`/`receive_ability_start(seat)`（表现层 RPC，不入快照）让所有 3D 客户端立刻把 pending 大牌飞到弃牌堆并播落牌音：行动者看牌面、其他人看 `peek_hidden` 眼睛占位；`Table3dView.begin_ability_discard/clear_ability_discard` 覆盖 `render`（服务器 pending 仍在时不显示悬空大牌）。能力解析完成进入 slap（`slap_open`/pending 清空）时清除覆盖，弃牌顶显示真实牌面。只改 3D；规则/快照/2D 不变。测试 `verify_table3d`（70/70）、`verify_protocol`（53/53）。
- **结算倒计时 + Sounds2 音效（2026-11-08，纯客户端展示层）**：普通/结算贴牌窗口都显示 3/2/1 倒计时（3 绿 `#87d9a1` / 2 黄 `#ffc857` / 1 红 `#ff6b6b`，条同色；普通窗口走空后保留 `SLAP OPEN`、只做视觉倒计时不播 countdown，结算文案 `SLAP SETTLE` 且播 countdown；正确贴牌后（含自贴，无 SLAP_EXCHANGE）短暂显示 `SLAP CLOSE` 1.5s），由 `settle_deadline_server_ms > 0` 判定（`HintHud.set_slap_state(state, window, settle)`）；`AudioManager` 新增 `card_place/card_slide(用 card-slide-8)/click(用 tech-click)/countdown/notification/slap_fail/slap_success/deal(用 card-shuffle，只播 1.8s)`（`assets/Sounds2/`，每事件 `GAIN_DB` 增益、池 6→10、countdown 独立播放器）；`main._sync_sfx_state` 接抽牌/倒计时/新局发牌 shuffle；Ready（2D/3D）、商店按钮、Q/J 交换·不交换等条件动作（`_on_action` 入口）接 `play_select`（tech-click），`card_exchange_animated` 接弃牌，`_show_private_reveal` 接贴牌成功失败（3D 看牌另补 `play_flip`），effect/bomb 接触发提示。**卡牌点击不再播 click 音**（`GameInteraction._play_select` 为空实现；UI 按钮仍保留）。不改规则/协议/快照；测试 `verify_audio_sfx`（28/28）、`verify_hint_hud`（79/79）。

### 2.11 2026-11-11 3D HUD / Hover / 商店 / 投影看板批次（当前工作区）

- **令牌/样式**：新增 `scripts/ui/ui_style.gd`（UIStyle 工厂）；`ui_theme.gd` 增 `hud_surface`/`board_surface`/`hud_text_muted`/`currency`/`danger_text`/`danger_soft`/`hud_shadow` 与 `hover_neutral/slap/action/valid/invalid/warning`（dark/dark-1/light）。3D HUD/看板/商店/结算/手册统一从这里取样式；2D 棋盘未改。
- **3D HUD**：`HintHud` 倒计时纯秒数（24/9/0）+ 三态；`KeyHintPanel` 去外框、顺序 **放大/标记/手册/道具**；`CardOrderPanel` 叠放浅色小牌、无花色、JK 红字；`PlayerStatPanel`/回合徽标玻璃化；`TurnEffectPanel` 名称/多行；`CardTooltip` 360 宽状态气泡；`Crosshair` 圆环+点；Ready/条件按钮统一 `UIStyle` 主/次 + 阴影。
- **3D 看板投影**：`Board3d` 屏幕改 24×16 细分 `PlaneMesh` + 顶点弧度；新增 `assets/shaders/board_holo.gdshader`（圆角 SDF 发光边 + 轻微色差；2026-11-11 追加外发光壳/屏幕空间扫描线/周期扫描带）；`set_frame_enabled` 控制发光边（提示板关）。光锥/漂浮/尘埃已于 2026-11-11 追加回归（仅模态板）；真正 3D Tab 仍未做。
- **Hover**：新增 `scripts/ui/hover_state.gd`（neutral/slap/action/valid/invalid/warning）；`Table3dView.set_hover_state` 改虚线框色；`main` 每帧 `HoverState.resolve`；`CardTooltip.show_state`。覆盖贴牌、7/8、9/10、Q 两阶段、replace、抽牌阶弃牌、取自弃牌堆 warning、抽/弃牌堆门控与只读弃牌顶。
- **商店**：`shop_panel.gd`/`shop_panel.tscn` 玻璃 board、1000 宽、标题「商店」/副标题「SHOP · 道具与遗物」居中；3 卡槽 + 2 遗物槽；购买 primary、锁定/刷新 secondary；价格 `currency`；仅底部货币。
- **规则**：取自弃牌堆的 pending 可再次弃掉（`game_state._server_discard_draw` 放行 `source=discard`；仍禁止牌面能力；Joker 变换遗物按 R-11 保留）；`ActionModel.pending_discard_available` 两种来源 true；`main._on_pending_action` 仅 draw 进能力；弃掉后回弃牌顶、开贴牌窗口并换人。新增 `verify_discard_take_discard`。
- **测试/设计**：`verify_hover_state` 24/24、`verify_card_tooltip` 30/30、`verify_board3d` 72/72、`verify_manual` 74/74、`verify_keybind` 37/37、`verify_settlement` 40/40（上次全量 `--quick` 58/58）；SVG `docs/superpowers/specs/2026-11-10-hud-unify-mockup-v2.svg`（F 商店 / G 默认卡牌 Info / H 投影看板 H1–H4）。
- **看板全息增强（2026-11-11 追加）**：`board3d.gd` 增 `Visual` 视觉层——背板投影、交叉光锥（`board_beam.gdshader`）、地面辉光、四角支架、18 粒尘埃、漂浮（只动 `Visual`，根节点锚点/拾取不变）；`board_holo.gdshader` 增外发光壳、屏幕空间扫描线、周期扫描带；`set_frame_enabled(false)` 关闭全部增强层（常驻提示板只留按钮）；`set_ground_drop` 对齐桌面；准星坐标换算用 `_screen.global_transform`。
- **看板 hover 修复（2026-11-11 追加）**：`Table3dView._apply_hover` 跳过 `pick.kind=="board"`（不再给看板整块叠灰/描边，连光锥/地面一起被盖住）；`Board3d.hit_viewport_coord` 把边缘命中的视口坐标夹到板内，不掉回牌桌触发 hover。
- **看板尺寸/锚点/排版（2026-11-11 追加）**：`BOARD_FLOAT_H 2.1→1.8`（Y -0.30m）、新增 `BOARD_FORWARD 0→0.35`（沿桌心→座位外推；seat0 Z +2.28→+2.63）；手册板最小 1000×795 与商店一致；Stats 牌面 64×90；按键行高 64、列 90/90/430/170、行内左右 14px；结算面板 840、行 760×58、内边距 28、行内左右 16px，标题/名次/名字/总分 26/22/20/22。详见 `UI开发.md` §9.9。
- **未完成**：面板内部真实景深（分层 SubViewport/3D 按钮）、真正 3D Tab、Web 客户端。

### 2.12 2026-11-11 教程 V2（当前工作区，纯客户端）

- **定位**：`scenes/tutorial/tutorial_3d.tscn` + `TutorialView`；本地时间线，不接网络/`GameState`。正式对局同款**鼠标捕获 + 屏幕中心准星**，自由环视；不强制转镜头，目标用金色 glow + `TutorialPointer` 红色箭头。开局/重新开局用**可见鼠标 + Ready 按钮**（没翻牌点 Ready 会加大红字警告）。
- **教程流程**：① 欢迎文案 + 点击翻开下排两张 + Ready；② 规则演示：抽 9 → 讲解替换/弃牌两个选择 → A—Q=1—12、K=-1、Joker=0 + Shift 牌序 → Tab 手册/瞄准卡牌看能力；③「重新开始」重发同样的牌，再翻开 + Ready；④ 正式局先手抽 A，提示「你好像有一张 10」并替换；⑤ 阿岚抽 Q/换牌均至少等 1s，只说明换牌与弃牌（此步不提 slap）；⑥ 接回第二次抽 9/弃牌 → 贴牌比赛 → 阿岚贴错示范 → 贴别人牌/交牌 → 7 张结算。
- **牌序/状态**：玩家初始 `K K / 2 10`，正式局 10 换 A；阿岚 `Q Q Q Q`，贴牌比赛起多一张 2；最终按 `gift_slot` 动态结算。
- **交互/UI**：`TutorialOverlay` 增加 Ready 按钮、红字警告、任务条更新；`tutorial_pointer.gd` 屏幕空间红箭头；`CardTooltip` 悬停显示已知牌能力；Tab 打开 `ManualPanel`（只留手册页，隐藏 Stats/按键页签）；Shift 开关 `CardOrderPanel` 牌序。教程卡牌 hover 恢复完整幅度（`hover_amp=1.0`）。
- **表现层修复**：教程 Table3D 相机 `make_current()`；主对局进 3D 也 `make_current()`（B50）；`RobotAvatar` 的 `jawOpen` 只驱动 `Face+Eyes`，`Arms/Legs/Body` 不驱动（B51）。
- **测试**：`verify_tutorial` 154/154、`verify_robot_avatar` 87/87、`verify_table3d_interaction` 101/101。规则/协议/快照/服务器零改动。

### 2.13 2026-11-12 资产瘦身与性能基准

- **扫描/计划**：`tools/scan_unused_assets.py` → `docs/资源未使用扫描.md`；执行计划 `docs/游戏瘦身计划.md`。
- **已执行**：Batch 1 删零引用小资源约 0.68 MB（SmallCards 51 张、多余卡背、1× TypeCards、旧音效、`lobby_stage_art.gd`、MCP 备份）；A2 删 dev-only 抽牌堆模型/沙盒约 33.5 MB；A3 删重复 `scenes/poker_table.blend` 1.78 MB。扫描当前零引用/重复/缺失均为 0；皇冠 albedo 是 GLB 导入依赖，保留。
- **性能基准**：`tests/bench_server.tscn`（4 人、5000×4 快照）：单次快照约 41 µs、4 人广播约 164 µs、约 2.7 KB/人 JSON、占 60fps 帧预算约 0.99%。事件驱动下 10 次操作/秒约 0.16% 单核；当前服务器性能 A，客户端/教程重构的服务器收益约 0。
- **测试**：`tools/run_all_tests.sh --quick` **57/57**（已移除 `deck_back` 用例）。

### 2.13 2026-11-12 Avatar 手部 / 持牌动作（分支 avtart-hand-dpseek，按最终 SVG）

- **手部模型**：分段圆润手（掌 + 4 指×3 节带指甲 + 拇指 2 节）；`set_curl/set_thumb/snap`、`card_anchor`；拇指朝掌面收拢压牌。
- **姿态/状态机**：`hand_pose.gd` + `hand_pose_machine.gd`（draw/peek/place 链，纯逻辑）。
- **3P**：`robot_avatar.gd` 真 FK（肩→肘→腕按骨长累加，修复手停 T-pose/插身体）；手模型按骨骼 scale 反向补偿；`table3d_view._follow_held_card` 用 `hand_world_transform()` 让大牌跟手（朝向仍走 update_facing）；`_update_hand_choreo` 由 pending 驱动，`play_peer_peek` 接 peek 事件。
- **1P**：`viewmodel_hands.gd` 挂相机（只露右手 + 短小臂）；四指水平、拇指内扣留缝（curl .62 / thumb .55）；HOLD 手在牌下缘右侧、PEEK 抬到视线下方；**不画代理牌**，直接复用原大牌由 `_follow_held_card` 摆到相机前（`_own_hold`）。
- **测试**：`verify_hand_pose` 29/29、robot 87/87、item_hand 43/43、table3d 77/77、interaction 101/101、exchange 95/95。详见 `UI开发.md` §12。

## 3. 架构不变量（禁止无理由重构）

1. `GameState` 保存完整 `deck`/`discard_pile`/`cards`/各玩家手牌；客户端不保存权威牌面。
2. 客户端只能调 `request_*` 意图方法；服务器收到 RPC 后再校验调用者、阶段、目标。
3. `HiddenInfo._snapshot_for(viewer_id)` 按接收者生成状态；结算前普通手牌槽位不含 `rank/suit/value`。
4. 看牌走 `receive_reveal` 定向消息，一次性展示；不要把已知牌写入公共状态。
5. 贴牌窗口无固定时长：弃牌/用技能后 `slap_open=true` 并推进回合，**下一玩家抽牌时关闭**；同一窗口内可**多次**尝试，正确且先到者立即关窗，贴错每次罚牌，判定翻牌期间客户端锁点击（`_slap_reveal_lock` 计数）。多人同时贴中 → 400ms 收集 → `SLAP_DUEL` 比拼（`slap_system.resolve_duel`，服务器到达时间判最近红心）。
   - 贴牌动画走 `card_exchange_animated` 事件（`slap_penalty`/`slap_resolved`/`slap_gift`），服务器在 `_broadcast_state` **之前**广播，客户端用旧布局定位。正确贴牌客户端绿光 hold（`reveal_controller._held_slap`）等结算事件；结算事件缺失会锁死牌堆（见 `未解决的BUG.md` U1）。
   - 贴他人时规则微调：进 `SLAP_EXCHANGE` 之际即把被贴的牌清出槽位并弃牌（动画与状态一致），交换阶段只把行动者的牌补进空槽；`slap_gift` 事件**不含牌面**（防泄漏，他人看背面）。
6. 规则层不依赖 IP/UI 节点/房主画面；未来 Headless VPS 复用 `GameState`。
7. `run_state`/`RunModifier` 是扩展缝，默认不启用。
8. **身份与连接解耦**：玩家身份为 `seat_id`（0..N-1，注册顺序分配），`players`/`turn_order`/`current_player_id`/快照玩家字段一律用 seat；`peer_id`（ENet 连接 id）只是当前连接，存于 `players[seat].peer_id`，掉线重连会变化而 seat 不变。所有 RPC 入口用 `_peer_to_seat(sender)` 转换。此为未来 VPS/跨网络重连的基础（VPS 上 peer id 同样是瞬态连接 id）。
9. **断线 = 标记离线 + 条件暂停，可重连恢复**：非当前行动者掉线游戏继续；当前行动者（或开局记忆阶段任一玩家）离线时 `suspended=true` 暂停并拒绝所有操作（`MATCH_SUSPENDED`）。注册时服务器发 `player_token`，客户端持久化到 `user://identity.cfg`；断线玩家凭 token 调 `request_reconnect` 认领原座位（更新 peer_id、置回在线、定向补发本人手牌面 + 待处理牌并广播快照）。房主可 `request_kick_offline(seat)` 踢出继续 / `request_abort_match` 中止（销毁房间回初始界面）/ `request_close_room` 解散房间。**踢出后剩余人数 < MIN_PLAYERS 自动中止回大厅**。
10. **遗物效果只对持有者生效（`run_state.relic_inventories` 每人独立遗物栏，最多 3 件）**：未持遗物一律 no-op（基础模式零影响）。护盾保护的是**槽位**（不随卡移动），局开始 `_apply_match_start_relics` 随机选格并消耗；他人贴牌/J·Q 交换指定受护盾格 → `RejectCode.PROTECTED` 拒绝（看牌/自操作不受影响）。Joker +2 只作用于**牌面仍是 JOKER 且持有者存活**的结算/揭示分值（`_relic_card_value` 与 `ScoreSystem.calculate_ranking(joker_bonus)` 一致）；变换后不再是 JOKER 按新点数计。

## 3.5 断线重连功能修改摘要（当前分支已完成）

> 目的：为下一个 Agent 快速定位"断线重连"涉及哪些文件/改了什么。详细协议见 `网络协议_V1.md`，bug 根因见 `BUG档案.md`（B14/B15/B16），实现拆解见 `功能实现文档.md`。

| 涉及文件 | 修改内容 |
| --- | --- |
| `scripts/core/game_state.gd` | ① **seat 身份重构**：`players` 以 `seat_id` 为 key（0..N-1），内部存 `{seat, peer_id, token, name, cards, offline, health}`；`turn_order`/`current_player_id` 全改 seat；新增 `_peer_to_seat()`/`_seat_by_token()`；所有 RPC 入口 `_server_*` 的 sender 经 `_peer_to_seat` 转换；`_reject`/广播/`_send_reveal`/动画事件按 `players[seat].peer_id` 路由，离线（peer=0）跳过。② **离线标记 + 条件暂停**：`_on_peer_left` 非 LOBBY 改为 `offline=true`（保留 token），`_is_suspended()` 动态判断，`_guard_suspended()` 统一拦截。③ **重连**：`request_reconnect`/`server_reconnect`/`_server_reconnect` 按 token 认领座位 + `_send_resume_hand` 补回手牌；`_add_player` 生成 token 并经 `receive_registered` 定向发回。④ **房主操作**：`request_kick_offline` / `request_abort_match`（中止=销毁房间） / `request_close_room`（解散关服务器）。⑤ 新错误码 `MATCH_SUSPENDED`/`INVALID_TOKEN`；`last_seen_revision` 在中止时重置（修复 B16） |
| `scripts/core/hidden_info.gd` | 快照输出 seat 语义（`viewer_id`/`current_player`/`player.id`）；新增 `suspended`/`offline_players` 字段；`_player_snapshot` 参数改 seat |
| `scripts/core/peek_system.gd` | `send_reveal` 由 peer 改为 seat，经 `players[seat].peer_id` 路由 |
| `scripts/ui/main.gd` | token 持久化（`user://identity.cfg`）、断线重连入口（"重连上次对局"）、`_on_joined_server_for_reconnect` 连接后凭 token 尝试重连、`_on_resume_hand` 刷新界面、窗口关闭拦截（`NOTIFICATION_WM_CLOSE_REQUEST`：房间中回大厅、初始大厅才退出） |
| `scripts/ui/game_view.gd` | 暂停时房主"踢出离线者并继续 / 中止并回大厅 / 解散房间"按钮；本人手牌渲染支持 `_resume_hand_map` 恢复牌面 |
| `scripts/ui/lobby_view.gd` | 大厅房主"解散房间"按钮、客户端"退出房间"按钮（保留 token 供重连）；`reset_lobby()` 复位 |
| `tests/verify_reconnect.gd`/`.tscn` | 新增：seat 身份 / 非当前回合掉线继续 / 轮到离线者暂停 / 房主踢出 / 踢出后剩 1 人中止 / 解散房间 / token 认领 / 手牌恢复（41/41） |
| `tests/verify_protocol.gd` | 翻成 seat 语义；断线断言改为"标记离线不中止" |
| `tests/verify_duel.gd` | 翻成 seat 语义（peer1→seat0, peer2→seat1） |

**验证命令**（新增）：`--headless --path . res://tests/verify_reconnect.tscn`（41/41）。全量回归基准见第 8 节。

## 4. 服务器权威子系统（16 Feature 已拆分）

核心逻辑已按 16 Feature 拆成独立类（详见 `功能实现文档.md` 二节）：

| 文件 | 职责 |
| --- | --- |
| `game_state.gd` | 状态机 + RPC 端点 + 命令校验（唯一权威） |
| `hidden_info.gd` | 快照投影（server 完整 → viewer 视角） |
| `score_system.gd` | 结算/排名 |
| `turn_system.gd` | 回合推进决策 |
| `effect_system.gd` | 卡牌能力执行（7/8/9/10/J/Q） |
| `peek_system.gd` | 看牌揭示 |
| `swap_system.gd` | J/Q 交换 |
| `slap_system.gd` | 贴牌窗口（`slap_open`）+ 400ms 收集 + 比拼（`SLAP_DUEL` 裁决）+ 动画事件广播（slap_penalty/resolved/gift）+ `add_penalty` 返回槽号 |
| `kongbaya_system.gd` | Kongbaya 最终轮 |
| `network.gd` | ENet 连接/大厅/断线 |

UI 层已拆分（main.gd 是组合根）：

| 文件 | 职责 |
| --- | --- |
| `main.gd` | 组合根：App 生命周期 + signal 转发 + 工具 |
| `game_interaction.gd` | 交互状态机（action_mode/selected）；J 盲换 = 选对方牌→选自己牌→`jack_ready` 确认（`jack_swap_now`/`jack_cancel`），**不再选齐即自动交换** |
| `lobby_view.gd` | 大厅构建/建房/加入/双开 |
| `game_view.gd` | 对局构建 + 状态投影渲染（前 4 张固定 2 列网格 + 第 5+ 张 `ExtraLayer` 按槽号固定定位） |
| `reveal_controller.gd` | 看牌/贴牌翻转动画（`_play_flip_at`/`_play_slap_flip`，贴牌绿/红炫光 + 正确 hold `_held_slap`） |
| `card_animator.gd` | 卡牌移动/交换/落位动画 + 贴牌事件（slap_penalty/resolved/gift）处理（副本 + 隐藏源卡 + 占位） |
| `dev_tools.gd` | T 开发者面板（抢牌调试 / 卡牌皮肤 / 测试模式 / 强制本局效果 / 重开本局 / 判出局；内容超屏时滚动）/ F12 布局调试 |
| `duel_bar.gd` | 比拼 bar（全屏遮罩+居中弹窗；随机加粗区+中心红心+扫动标记+STOP；空格停止由 main 转发） |
| `coin_icon.gd` / `life_icon.gd` / `stat_hud.gd` | 每玩家区域手牌右侧金钱/生命 HUD（程序化铜钱/心形图标 + 数字，纯展示读快照公开字段 `players[].currency`/`health`） |
| `settlement_model.gd` | 结算纯计算（同步轮记分：`layout_order`/`rounds`/`ranking`，headless 可测） |
| `settlement_page.gd` + `scenes/ui/settlement_page.tscn` | 结算弹层（居中排名窗口场景实体；逐张翻牌/实时重排/冠军特效；回调解耦 main） |
| `card_view.gd` / `card_factory.gd` | 卡牌视图节点 / 构建 |
| `card_atlas.gd` | TypeCards 4× 图集查表（`CardAtlas`：卡牌皮肤；默认 `original` 走旧素材，其余 type 走图集） |
| `dashed_border.gd` | 虚线边框占位（当前对局空槽已改透明占位，不用虚线） |
| `scenes/ui/game_board.tscn` | 对局棋盘静态骨架（锚点+容器，布局可在编辑器拖拽）：TitleBar/HintArea/4×PlayerArea/MiddleRow·PileArea/Corner |
| `scenes/ui/player_area.tscn` + `scripts/ui/player_area.gd` | 玩家区域模板，`@export var card_size`（默认 62×90），名字在卡牌正下方；GameBoard 直接子节点，运行时复用填充 |
| `action_model.gd` | **纯函数**：2D/3D 共用动作与可用性判定（`conditional_actions(state, ctx)` 含 Q/J 确认按钮（J 需 ctx 记的两张已选）/ `kongbaya_available` / `ready_text` / `ready_enabled` / `discard_take_available` / `pending_discard_available` / `discard_pile_actionable`） |
| `table3d_layout.gd` | **纯函数**：3D 布局数学（座位角度/槽位网格/分类色/拾取层与盒高/高亮色；`seat_angle()` 按 seat_id 固定；`TABLE_HEIGHT=1.0` 桌面腰高） |
| `table3d_view.gd` | 3D 视图：`_bind()` 按固定路径解析场景骨架；按快照填每槽 `CardBlock`、头顶状态面板、铃铛发光、角色可见性与状态 overlay；`pick_center`/`update_hover`/`reveal_slot`/`flash_slot`；换牌/抽牌飞牌编排与堆光晕（见下） |
| `robot_avatar.gd` | Robot 角色包装（每席 `Avatar` 下）：实例化 `assets/characters/source/Robot.blend`、剔除自带 Camera/Light、待机放下手臂（T-pose→idle，`set_bone_global_pose_override`）、递归 `set_overlay` 染色、`set_eye_look`/`reset_eyes` 眼动 + 自动眨眼；常量 `SCALE`/`MODEL_EYE`/`MODEL_HEAD_TOP`/`ARM_DOWN_DEG`/`EYE_*` |
| `robot_avatar_math.gd` | **纯函数**：眼球朝向（本地 +X 左/+Y 上/+Z 前）→ ARKit 眼球 blendshape 权重（`eye_look_weights`/`blink_weights`），headless 可测 |
| `card_block.gd` | 3D 单卡方块：`PlaneMesh(FACE_Y)` 面 + 卡背/真实牌面贴图 + **边缘发光**（多层外扩平面；优先级 `flash > reveal > protected > hover > actionable`）+ **真实 3D 揭示翻转**（揭示（看牌/贴牌）双面几何、抬起+倾斜，不镜像；`setup`/`reveal`/`restore` 走 `_reveal_p`，`FLIP_DURATION`）+ 拾取 `Area3D` + `set_pick/set_pick_enabled/set_actionable/set_hover/reveal/restore/flash` |
| `table3d_camera.gd` | 3D 相机 rig：`frame_for_seat`（含 `aim_pitch_deg` 对准桌心）+ `look`（yaw/pitch 夹取）；`PitchPivot/Camera3D` 由场景提供 |
| `table3d_picker.gd` | 屏幕中心射线拾取（`pick_hit` 返回 `{pick, collider}` / `pick` 只取 meta） |
| `table3d_hud.gd` | 3D 操作面板按钮组（通用；当前条件动作/Ready 已移到常驻提示板 `hint3d` 下方，HUD 传空；Kongbaya 由 3D 铃铛负责） |
| `crosshair.gd` | 屏幕中心准星（悬停可点目标时变金放大） |
| `player_stat_panel.gd` / `card_count_icon.gd` | 玩家状态面板（名字在框上方、放大 2×；框内透明白灰底+黑边框，**框宽自适应内容**，生命/金钱/卡牌数）+ 程序化卡牌图标；`set_corner_style(true)` 用于 3D 右下角自身面板（dark 下 #FEF0E4 底 + 白字） |
| `scenes/ui/table3d.tscn` | 3D 对局静态骨架（环境/相机/方桌+边框/4 座位+角色/中央牌堆+金铃铛/Hud）；**归开发者所有**，节点名路径是契约 |
| `card_animation_config.gd` / `card_animation_math.gd` / `card_animation.gd` / `card_animation_sandbox.gd` | 卡牌交互动效沙盒：参数集中配置 + 纯函数（状态机/缓动/高度/阴影/compose）+ 控制器（标量进度驱动）+ 沙盒（5 卡/准星/左键翻牌） |
| `card_block.gd`（hover pose）/ `table3d_view.gd`（_hover_slot） | 3D 桌面 hover 抬起/倾斜：仅 viewer 自己手牌；`_visual` 视觉 pivot 保证拾取盒不随动画移动；`_hover_slot` 跨 `render()` 重建即时重放 |
| `card_fly_config.gd` | 3D 换牌飞牌参数（`speed`/`duration_min`/`arc_height`/翻面窗口）+ 校验 |
| `card_fly_math.gd` | **纯函数**：3D 换牌飞牌时长（恒定速度）/缓动/弧线/翻面/变换合成 |
| `card_fly.gd` | 3D 单张飞牌控制器（标量 `p` + 每帧 compose 写 transform + `finished`） |
| `card_fly_sandbox.gd` + `scenes/ui/card_fly_sandbox.tscn` | 3D 换牌动画沙盒（复刻对局布局 + 6 kind 按钮；接入前的手感原型） |
| `table3d_view.gd`（换牌/抽牌飞牌段 + 堆光晕） | 对局 3D 飞牌编排：`animate_exchange(data)` + `slot_xform`/`center_xform`/`slot_face_up`/`slot_card` + `_anim_slots`/`_discard_hold`/`_flyers` 跨 render 管理（`main.gd` 3D 分支调用）；**抽牌飞牌** `_detect_draw`/`_anim_draw`（快照 pending 空→非空，所有人可见）；抽牌堆/弃牌堆可点**金色光晕**（`ActionModel.draw_available`/`discard_pile_actionable`） |
| `board_input.gd` | 3D 全息看板坐标纯函数（`local↔uv↔viewport`） |
| `board3d.gd` | 3D 全息看板宿主：`SubViewport`→半透明 billboard quad（按内容 wrap / 竖直仅绕 Y 朝相机 / 自身拾取消歧 / `push_input` 合成鼠标·键事件）；`main` 建 `board3d`（模态）+ `hint3d`（常驻提示+Ready）两实例。**`set_shown(on)`** 显隐同时同步拾取盒（B48）；`panel_count()` 供"只读面板点击穿透"判定 |
| `key_hint_panel.gd` | 3D 左下角按键提示（说明纯白无边框 + 按键 chip 圆角半透明灰底+边框黑字，content-fit）：`放大 【Command】`/`手册 【Tab】` |
| `turn_effect.gd` / `turn_effect_panel.gd` | **随机增强展示**：`TurnEffect`（id→name/desc/card/bomb 纯数据）+ `TurnEffectPanel`（标题「本局效果」+ 小牌 + 说明；中央放大→5s→右上角，无背景无边框）。**不应用效果**；接入点已标 `[随机增强接入点]` |
| `bomb_icon.gd` | 程序化炸弹图标（黑圆身+引线+火花）+ `texture()` 生成 3D 贴图；效果面板预览与卡牌右上角角标共用 |
| `card_order_panel.gd` | 3D 左下角「牌序」面板：牌序 + SHIFT（Shift 键切换）；下方黑桃小牌一排（缩小 1/3、堆叠）+ 细右箭头 |
| `manual_model.gd` | **纯函数**：手册数据 `rows()`（牌序 A..K/Joker + 能力文案 + `KongRules.card_value` 分数），headless 可测 |
| `manual_panel.gd` + `scenes/ui/manual_panel.tscn` | 手册/Stats 面板（3D 全息看板弹在面前）：透明毛玻璃 + 顶部页签（**① 手册** 三列 牌/能力/分数，**② Stats** 灰牌堆统计）；`set_tab`/`setup_stats`；Tab 开手册页、S 开 Stats 页 |
| `keybind_model.gd` / `keybind_store.gd` | **纯函数/薄壳**：界面按键动作表 + `resolve`/`rebind`（自动交换/保留键拒绝）/`from_dict` 回退；`user://keybinds.cfg` 读写（可注入路径，`scripts/core/`） |
| `keymap_board.gd` | 按键映射页内容（`KeymapBoard`：键行 + 捕获态 + 保存按钮；可交互控件带 `board_interactive` 标记） |
| `bell_model.gd` | Kong 铃铛模型包装：实例化 `assets/3Dmodels/call-bell.glb` + `bell_metal.gdshader`（按局部 Y 三段：黑底座/金钟体/银顶钮），`set_glow` 可用性金光；`table3d_view._bind` 挂载并隐藏旧占位 Base/Dome/Knob |
| `deck_pile.gd`（`DeckPile`） | 牌堆视觉：把 N 张卡边薄盒叠成一摞；`with_back=true`（抽牌堆，顶面贴合卡背）/`false`（弃牌堆，只画卡边，正面朝上）；`set_count` 仅在变化时重建 |
| `stats_board.gd`（`StatsBoard`） | **Stats 面板内容**：把 `discard_history` 去重后按 4 行花色（♠♥♣♦，红 Joker→♥/黑 Joker→♠、A..K **固定槽位**）扇形展开（沿 X 叠 `STEP_FRAC`、微弧 `ARC` + 倾角 `TILT_DEG`），复用 `CardFactory`/`CardView` |
| `assets/shaders/bell_metal.gdshader` | 铃铛金属（Y 分段）；纯展示着色器 |

## 5. 状态机（`GameState.Phase` 数值不可随意变更，需同步 UI 与测试）

| 值 | 名称 | 允许主要动作 |
| ---: | --- | --- |
| 0 | LOBBY | 注册、房主开始 |
| 1 | INITIAL_PEEK | 玩家确认记住开局两张牌 |
| 2 | TURN_DRAW | 当前玩家抽牌/取弃牌顶/喊 Kongbaya；`slap_open` 时也允许所有人贴牌 |
| 3 | TURN_DECISION | 替换、弃抽到的牌、发动技能 |
| 4 | Q_DECISION | Q 操作者决定不换或交换 |
| 5 | SLAP_WINDOW | 已弃用（不再进入）；贴牌窗口改为 `slap_open` 标志 |
| 6 | SLAP_EXCHANGE | 贴中他人者交出一个槽位 |
| 7 | GAME_OVER | 公开所有牌并显示结果 |
| 8 | SLAP_DUEL | 多人同时贴中 → 比拼 bar，比谁最接近随机加粗区中心红心 |
| 9 | BET | 已弃用（R-12 取消押注阶段，任何流程不再进入，仅保留枚举值以保证 `Phase.SHOP`=10 稳定） |
| 10 | SHOP | 系列赛非把末结算后进入商店：存活玩家限购 1 件固定价遗物（`shop_buy`）或跳过（`shop_skip`），全员完成后开下一局；把末不进商店 |
| 11 | EFFECT_PASS | 6 随机增强：打出 6 / 红 Joker 使用能力时从打出者开始顺时针依次选牌传给下家（`request_effect_pass`）；完成后回 `TURN_DRAW` 并继续原回合流程 |
| 12 | EFFECT_REVEAL | 全员 Ready 后的第一环节：服务器展示本局效果 5s（`effect_reveal_deadline_server_ms`），期间禁止操作；到时进入第一个玩家的 `TURN_DRAW` |

## 6. 网络与隐私契约（详见 `网络协议_V1.md`）

- 房主 `Network.host_game`（ENet peer ID = 1）；客户端 `Network.join_game` + 注册昵称。
- 命令进入 server `server_*` RPC → 私有 `_server_*` 验证。
- 状态消息：`receive_lobby`/`receive_state`/`receive_reveal`/`receive_toast`/`receive_peek_highlight`，牌面仅允许在弃牌顶、行动者的待处理抽牌、结算牌中出现。快照 `discard_history`（曾进入弃牌堆的牌，均当时公开过）+ `discard_count` 供 3D 弃牌堆堆叠与 Stats 面板；不含隐藏牌面。
- 请求方向：`slap`（`TURN_DRAW` 且 `slap_open`）、`slap_exchange`（`SLAP_EXCHANGE`）、`slap_duel_stop`（`SLAP_DUEL`，仅候选人）。快照 `slap_duel` 仅在 `SLAP_DUEL` 存在（`contestants`/`duration_ms`/`deadline_server_ms`/`target`，均公开）。
- 查看高亮 `peek_highlight`：仅含 `{player_id, slot}` 位置、**不含牌面**（详见 `网络协议_V1.md` 4.6）。非当前玩家看到的大牌为**背面**（`pending.hidden=true`，Feature0）。**3D 表现**：收到 `peek_highlight`（7/8/9/10/Q 看牌）时，被看的牌**翻到"黑底闭眼"占位面**（`assets/Cards/peek_hidden.svg`）+ 蓝光（`main._on_peek_highlight` → `Table3dView.reveal_hidden_slot` → `CardBlock.reveal_hidden`），到时翻回；**Q 的两张看牌带 `hold`**，他人视角保持到本次决策结束（离开 `Q_DECISION` 时 `Table3dView.release_hidden_reveals` 释放）。发牌者本人不受影响（仍收私有真实牌面）。
- 交换动画：server 广播 `card_exchange_animated` 事件（kind: `replace`/`swap`/`discard`/`slap_penalty`/`slap_resolved`/`slap_gift`/`effect_pass`），各 client 用**自己视角的 `_card_slots`** 定位播放。`slap_gift`/`slap_penalty` **不含牌面**（防泄漏）；`slap_resolved` 含 `card`（被贴的牌已通过贴牌 reveal 公开）且含 `actor`（贴中者 seat）。**3D 贴牌成功**：收到 `slap_resolved` 且 3D 时弹出屏幕空间**齿状爆炸弹层** `SlapSuccessBurst`（红底黑边 + 卡面 + 「贴牌成功」大字 + 贴中者名字；屏幕右侧垂直居中、弹出后自动淡出；`main._show_slap_success`）。
- 贴牌 reveal target 携带 `correct: Boolean`（客户端据此打绿/红炫光）。
- 注视点 `look`（纯表现层，**不入快照**）：客户端 3D 下按 ~12Hz `server_look(target, zoom)` → 服务器校验发送者后 `receive_look(seat, target, zoom)` 转发给其他客户端，写 `GameState.remote_looks`（世界注视点）；用于每席机器人眼睛跟随其"主人"自己的鼠标/相机（详见 `网络协议_V1.md` §4.8）。

## 7. 关键 bug 档案（已解决，复现时按诊断方法修复）

> 完整档案见 `BUG档案.md`。核心三条，容易因后续需求复发：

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

## 8. 验证命令（headless 单元测试，不启动 GUI）

> **一键全量回归**：`tools/run_all_tests.sh`（编译检查 + 全部单进程/双实例/网络注入测试，汇总 PASS/FAIL；`--quick` 只跑单进程核心；`--include-hint` 连已知失败的 hint 一起跑；`GODOT=/path` 覆盖引擎路径）。

> **2026-10-30 视觉批次**：`--quick` 全量 **53/53**；本批新增/更新的关键用例：`card_tilt` 46/46、`robot_avatar` 84/84、`table3d` 62/62、`table3d_interaction` 99/99、`item_hand` 43/43、`manual` 73/73。
>
> **2026-11-12 服务器性能基准**：`tests/bench_server.tscn`（4 人、5000×4 快照）：单次快照约 41 µs、4 人广播约 164 µs、约 2.7 KB/人 JSON、占 60fps 帧预算约 0.99%；事件驱动下 10 次操作/秒约 0.16% 单核。当前规模无需为服务器性能重构。
>
> **2026-11-11 教程 V2**：`verify_tutorial` 154/154（欢迎 peek/Ready 警告/规则 9/正式 A/悬停手册/Shift 牌序/1.5s 贴牌比赛及重试/阿岚自动贴错/贴别人 Q/SLAP_EXCHANGE 交牌/动态结算/教程相机接管）；`verify_robot_avatar` 87/87（jawOpen 仅 Face+Eyes）；`verify_table3d_interaction` 101/101。

```bash
# 编译检查
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 5
# 协议测试（38/38）
... --headless --path . res://tests/verify_protocol.tscn
# 交换动画测试（10/10）
... --headless --path . res://tests/verify_swap.tscn
# 贴牌比拼测试（33/33：单正确/双正确比拼/超时/无人 STOP/调试模式/错误码/超限罚牌落地→贴牌窗口→结算）
... --headless --path . res://tests/verify_duel.tscn
# 断线重连测试（41/41：seat 身份/离线标记/条件暂停/踢出/中止/解散/token 认领/手牌恢复）
... --headless --path . res://tests/verify_reconnect.tscn
# Kongbaya 最终轮测试（37/37：正常最终轮结算/重复喊叫被拒/首·非首回合标记/结算贴牌窗口：末位不立即结算·仅可贴牌·到期或贴牌判定后结算/超限罚牌落地→贴牌窗口→结算·倒计时不重制/弃牌历史）
... --headless --path . res://tests/verify_kongbaya.tscn
# 结算模型 + 再来一局 + 结算页/棋盘联动 + 回归（38/38）
... --headless --path . res://tests/verify_settlement.tscn
# 系列赛框架（41/41：多局/把末判定/出局观战/把末总排名）
... --headless --path . res://tests/verify_series.tscn
# 名次奖励经济（29/29：首名+40/中间+10/垫底0且−1命/并列平分/全员同分不扣血/2命垫底两次出局/超限与首回合Kong按垫底/result.rewards）
... --headless --path . res://tests/verify_economy.tscn
# 商店固定价购买（遗物定义/流程进店/购买扣款入库/售出先到先得/钱不够拒绝/限购1件/全员完成后下一局）
... --headless --path . res://tests/verify_shop.tscn
# 遗物效果 v1（19/19：护盾局开始生效并消耗/贴牌与J·Q交换免疫(PROTECTED)/快照护盾标记/无遗物no-op/Joker变换/未变换+2/已变换清除加成）
... --headless --path . res://tests/verify_relics.tscn
... --headless --path . res://tests/verify_relic_ui.tscn
... --headless --path . res://tests/verify_relic_rules.tscn
... --headless --path . res://tests/verify_item_cards.tscn
... --headless --path . res://tests/verify_item_hand.tscn
# 卡牌皮肤（35/35：4× 图集 region 映射/默认 original 走旧素材/类型切换重绘/显式 type 覆盖）
... --headless --path . res://tests/verify_card_skin.tscn
# 3D 布局纯函数（19/19：座位角度/槽位网格/分类色/拾取层）
... --headless --path . res://tests/verify_table3d_layout.tscn
# 3D 渲染（51/51：CardBlock 贴图/护盾/相机取景/HUD/面板 data/空槽不渲染/场景契约/大牌桌心正上方/两堆对称/手牌两列居中/抽牌堆张数=draw_count-1/顶牌卡背/弃牌堆 DiscardPile 张数=discard_count-1）
... --headless --path . res://tests/verify_table3d.tscn
# 3D 环视与相机（10/10：事件可达/相机为当前/取景/朝向/按住 Command·Alt 放大 FOV/松开恢复/reset）
... --headless --path . res://tests/verify_table3d_mouse.tscn
# Robot 角色（62/62：眼动权重/头部 follow/VRM LookAt head-relative/说话 jawOpen/随机配色/逐实例材质/共享世界/远程同步）
... --headless --path . res://tests/verify_robot_avatar.tscn
# Robot 鼻子（31/31：NoseAvatar 状态机/鼻根眼球下方/随头/本机相机鼻/鼻子由 mark 驱动）
... --headless --path . res://tests/verify_nose.tscn
# 桌面标记 Mark v2（43/43：纯函数/轮盘 sector_for/标记节点多图标/视图/同步/拾取）
... --headless --path . res://tests/verify_mark.tscn
# 表情系统（19/19：sector_index_for/6 扇区轮盘/头顶数字/视图/同步）
... --headless --path . res://tests/verify_emote.tscn
# 重开本局 + 发牌动画（9/9：重开保留经济/系列赛、新 match_id、重发手牌；发牌在途/落地）
... --headless --path . res://tests/verify_restart.tscn
# 3D 交互（88/88：拾取/高亮/揭示真实 3D 翻转/翻牌跨render保持/双面几何/own 槽 hover 抬起且拾取盒不动/HUD/铃铛（BellModel+金属材质接入）/悬停/回合标识/默认准星指向牌堆/大牌竖立朝向）
... --headless --path . res://tests/verify_table3d_interaction.tscn
# 3D 全息看板（65/65：坐标换算 / 挂载+wrap / 竖直朝向 / 输入合成 / 拾取消歧（含 set_shown 显隐同步拾取盒，B48）/ 双宿主+Ready（加大+hover）/ Q 按钮在提示板下方（更大+有 hover）/ main 路由）
... --headless --path . res://tests/verify_board3d.tscn
# 手册 + 左下角按键提示 + Stats（47/47：牌序/分数/能力、chip 样式、3D 提示两行、Tab 开/关手册、S 开 Stats 页（复用同面板·页签）、StatsBoard 固定槽位分组去重、打开时看板点击穿透、退出清理）
... --headless --path . res://tests/verify_manual.tscn
# 动作模型（35/35：Q/J 确认按钮（J 未选齐禁用）、Joker 条件、铃铛/抽牌可用、Ready 文案与可用、弃牌堆取/弃可用性）
... --headless --path . res://tests/verify_actions.tscn
# J 盲换确认流程（11/11：用能力出现交换/不交换、未选齐禁用、选两张后可交换、不自动交换、hint）
... --headless --path . res://tests/verify_j_swap.tscn
# 玩家状态面板（7/7：data/名字显隐/黑边框/透明白灰底/名字在框外/字号放大）
... --headless --path . res://tests/verify_stat_panel.tscn
# hint 生成测试（8/8）
... --headless --path . res://tests/verify_hint.tscn
# 随机增强展示（35/35）+ 玩法（77/77：每局效果保持/plus_one 循环/打出 6·红 Joker 能力触发传递/离线自动选/炸弹/炸弹角标）
... --headless --path . res://tests/verify_turn_effect.tscn
... --headless --path . res://tests/verify_turn_effect_rules.tscn
# 卡牌交互动效沙盒（68/68：配置/状态机/缓动/高度/阴影/compose/控制器/沙盒；feature/hover-curve 上含弯曲为 73/73）
... --headless --path . res://tests/verify_card_animation.tscn
# 3D 换牌动画沙盒（40/40：配置/纯数学/控制器/沙盒；复刻布局 + 6 种 kind 演示）
... --headless --path . res://tests/verify_card_fly.tscn
# 3D 换牌动画接入对局（94/94：跨 render 标记/6 kind 落地恢复/隐私/未渲染槽/揭示重放不重播/炫光优先级/抽牌飞牌/弃牌堆可点/抽牌堆光晕/Q hold 释放翻回动画/peek 蓝光跨 render 保持/弃牌顶变换保留上一张）
... --headless --path . res://tests/verify_table3d_exchange.tscn
# Q 看牌 hold（12/12：2D hold 登记/交换 consume 返回牌面与撤标记/不交换翻回动画后清理）
... --headless --path . res://tests/verify_q_hold.tscn
# 抽牌堆模型卡背投影沙盒（48/48：DeckBackConfig/分层 hash/投影 XZ/侧面 AO/着色器 uniform/沙盒 apply_config·set_param）
# 双实例网络回归（host + client 各跑，均 exit 0）
... --headless --path . res://tests/verify_net.tscn -- -role host
... --headless --path . res://tests/verify_net.tscn -- -role client
```

### 8.1 网络条件注入测试（`verify_proxy`，ProxyRelay UDP 中继）

> **作用**：在本地确定性复现公网问题。host 进程内挂 `scripts/net/proxy_relay.gd`（监听 7011 → 转发到真实服务器 7007），客户端连 7011。中继在**数据报层**注入条件，会真实影响 ENet 自身的 keepalive/ACK/重传——比"引擎内包一层 peer"更接近真实链路。
> **语义注意**：丢包/乱序/重复发生在数据报层会被 ENet 可靠通道吸收（重传/排序/去重），所以中继验证的是"链路物理特性（延迟/丢包/抖动/中断）下的健壮性"；RPC 层重复请求幂等由 `verify_protocol` 的拒绝校验覆盖。启动参数可覆盖：`-latency X -loss X -jitter X -seed N`。
> 场景与"人话"解释（每个场景启动时会打印本行，失败时打印对应排查提示）：

| 命令（host / client 各一行，成对跑） | 人话：在测什么 | 失败时大概率说明什么 |
| --- | --- | --- |
| `... -role host -scenario baseline` / `... -role client -scenario baseline` | 基准无注入：链路与测试脚本自检（等价 verify_net） | 测试链路本身有问题，先查 verify_net |
| `... -scenario latency` | 固定 200ms 延迟：回合制在公网级延迟下能否正常推进 | 某流程在等即时响应，或 ENet 超时过紧（可放宽 set_timeout） |
| `... -scenario loss` | 20% 丢包：ENet 重发后状态是否最终一致、对局不卡死 | ENet 未按时收敛，超时太紧或 RPC 依赖瞬时到达 |
| `... -scenario jitter` | 0~150ms 抖动：延迟波动下回合推进/快照是否正常 | 存在基于固定延时的逻辑 |
| `... -scenario baseline -mode reconnect` | 中继"拔网线"（黑障 3s~11s）→ ENet 超时掉线 → 服务器标记离线 → 客户端凭 token 重连 → 手牌恢复 → 对局继续 | 离线标记 / token 认领 / 手牌恢复某环断裂 |

```bash
# 每个场景跑两遍（host 与 client 分别），例如：
... --headless --path . res://tests/verify_proxy.tscn -- -role host -scenario latency
... --headless --path . res://tests/verify_proxy.tscn -- -role client -scenario latency
# 断线重连（relay 黑障模拟拔网线）：
... --headless --path . res://tests/verify_proxy.tscn -- -role host -scenario baseline -mode reconnect
... --headless --path . res://tests/verify_proxy.tscn -- -role client -scenario baseline -mode reconnect
```

> **开发约定**：按用户的指示**不启动 GUI**，用上述 unit test 验证后总结。每次改动后跑 `verify_protocol` + `verify_swap` + `verify_duel` + `verify_reconnect` + `verify_kongbaya` + `verify_economy` + `verify_shop` + `verify_relics` + `verify_card_skin` + **3D/UI：`verify_table3d_layout` + `verify_table3d` + `verify_table3d_mouse` + `verify_table3d_interaction` + `verify_actions` + `verify_stat_panel` + `verify_card_animation` + `verify_card_fly` + `verify_table3d_exchange` + `verify_q_hold` + `verify_j_swap` + `verify_board3d` + `verify_manual` + `verify_robot_avatar` + `verify_nose` + `verify_mark` + `verify_emote` + `verify_restart`** + 双实例 `verify_net`。3D hover 由 `verify_table3d_interaction` 覆盖。揭示翻转由 `verify_table3d_interaction` 覆盖。3D 换牌飞牌（沙盒 + 接入）由 `verify_card_fly` + `verify_table3d_exchange` 覆盖。3D 全息看板由 `verify_board3d` 覆盖。

## 9. 给后续 Agent 的工作方式

1. 先说明改哪个模块、为何不破坏第 3 节不变量。
2. 改动规则前更新 `KONG_开发文档.md`；改协议前更新 `网络协议_V1.md`。
3. 一次只解决一个可验证问题；保留文件名/RPC 名/状态机，除非迁移计划写清楚。
4. 每次提交按 **功能/修复/文档** 分类（`feat/fix/doc`），并 `git push origin main`。
5. 若用户只要求文档/设计，**不得顺手重构或补写游戏代码**。
6. 未决/歧义项入 `docs/问题档案.md`；系统级/冻结规则问题暂停等待确认。
7. **用户每次 request 结束，向 `docs/修改日志.md`（开发者个人追踪）追加记录**，但不提交（该文件 gitignore）。

建议接手的首句：

> 请先阅读 `docs/AI_AGENT_交接说明.md`（本文件）、`docs/BUG档案.md`、`docs/KONG_开发文档.md`、`docs/功能实现文档.md`。保持 `GameState` 服务器权威与私有快照架构不变；先验证，再只修复已复现问题。
