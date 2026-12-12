extends Node
## headless 单元测试：3D 预览的节点层（CardBlock / 相机 / 快照渲染）。

var failures := 0
var checks := 0

func _ready() -> void:
	await _run()
	print("=== TABLE3D RESULT: %d/%d passed%s ===" % [checks - failures, checks, " (FAILURES!)" if failures else ""])
	get_tree().quit(1 if failures else 0)

func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)

func _run() -> void:
	_test_card_block()
	_test_camera()
	await _test_view_render()
	await _test_discard_glow_ability()
	await _test_ability_discard()
	await _test_flip_label()

func _test_card_block() -> void:
	var known := CardBlock.new()
	add_child(known)
	known.setup({"card": {"rank": "A", "suit": "♥"}})
	_check("CardBlock 已知牌文本 A♥", known.label_text() == "A♥")
	_check("CardBlock 已知牌用正面贴图", known.has_face_texture() and known.block_color() == Color.WHITE and known.albedo_texture() == load("res://assets/Cards/hearts_ace.png"))
	_check("CardBlock 非保护无发光", not known.has_glow())
	var unknown := CardBlock.new()
	add_child(unknown)
	unknown.setup({})
	_check("CardBlock 未知牌无文本", unknown.label_text() == "")
	_check("CardBlock 未知牌颜色", unknown.has_back_texture() and unknown.block_color() == Color.WHITE)
	var prot := CardBlock.new()
	add_child(prot)
	prot.setup({"protected": true, "card": {"rank": "K", "suit": "♠"}})
	_check("CardBlock 护盾发光", prot.has_glow())
	_check("CardBlock 护盾紫色", prot.has_glow() and prot.glow_color() == CardBlock.PROTECTED_COLOR)
	_check("CardBlock 护盾仍显示点数", prot.label_text() == "K♠")
	_check("CardBlock Joker 文本", CardBlock.card_text({"rank": "JOKER", "suit": "red"}) == "JOKER")
	_check("CardBlock 空卡文本", CardBlock.card_text({}) == "")

## 构造带场景子节点的相机 rig（契约：PitchPivot/Camera3D 由场景提供）。
func _make_camera_rig() -> Table3dCamera:
	var rig := Table3dCamera.new()
	var pivot := Node3D.new()
	pivot.name = "PitchPivot"
	rig.add_child(pivot)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	pivot.add_child(cam)
	add_child(rig)
	return rig

func _test_camera() -> void:
	var rig := _make_camera_rig()
	rig.frame_for_seat(0.0)
	_check("相机基准朝向 0°", is_equal_approx(rig.base_yaw, 0.0))
	_check("相机默认俯角对准桌心", is_equal_approx(rig.pitch, Table3dCamera.aim_pitch_deg(rig.EYE_HEIGHT, Table3dLayout.SEAT_RADIUS + rig.CAMERA_BACK)))
	_check("相机座位位置", rig.position.is_equal_approx(Vector3(0.0, rig.EYE_HEIGHT, Table3dLayout.SEAT_RADIUS + rig.CAMERA_BACK)))
	rig.look(Vector2(-100.0, 0.0))
	_check("鼠标左移 → yaw +50（方向正确、灵敏度 0.5）", is_equal_approx(rig.yaw, 50.0))
	rig.look(Vector2(1000.0, 1000.0))
	_check("yaw 夹下限 -90", is_equal_approx(rig.yaw, -Table3dCamera.YAW_LIMIT))
	_check("pitch 夹上限 60", is_equal_approx(rig.pitch, Table3dCamera.PITCH_LIMIT))
	rig.look(Vector2(-5000.0, -5000.0))
	_check("yaw 夹上限 +90", is_equal_approx(rig.yaw, Table3dCamera.YAW_LIMIT))
	_check("pitch 夹下限 -60", is_equal_approx(rig.pitch, -Table3dCamera.PITCH_LIMIT))
	rig.frame_for_seat(180.0)
	_check("对面基准朝向 180°", is_equal_approx(rig.base_yaw, 180.0))
	_check("对面座位位置", rig.position.is_equal_approx(Vector3(0.0, rig.EYE_HEIGHT, -(Table3dLayout.SEAT_RADIUS + rig.CAMERA_BACK))))
	# 同一座位重复取景（每次 render 调 frame_for_seat）不应复位用户环视
	rig.look(Vector2(20.0, 10.0))
	var yaw_after_look: float = rig.yaw
	rig.frame_for_seat(180.0)
	_check("重复取景保留环视（不复位）", is_equal_approx(rig.yaw, yaw_after_look))

func _test_discard_glow_ability() -> void:
	var view = load("res://scenes/ui/table3d.tscn").instantiate()
	add_child(view)
	await get_tree().process_frame
	var state := {
		"viewer_id": 0, "current_player": 0, "phase": 3,
		"draw_count": 30,
		"discard": {"rank": "K", "suit": "♠"},
		"pending": {"rank": "A", "suit": "♥", "source": "draw"},
		"players": [
			{"id": 0, "name": "甲", "count": 2, "currency": 0, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c1"}, {"card_id": "c2"}]},
			{"id": 1, "name": "乙", "count": 2, "currency": 0, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c3"}, {"card_id": "c4"}]},
		],
	}
	view.render(state)
	await get_tree().process_frame
	_check("用能力前弃牌堆亮橙光", view._discard_block.has_glow())
	view.render(state, Callable(), true)
	await get_tree().process_frame
	_check("发起用能力后弃牌堆立即熄灭", not view._discard_block.has_glow())
	# 取自弃牌堆的 pending：可继续弃掉，但光晕是金色可操作而不是橙色用能力
	var from_discard := state.duplicate(true)
	from_discard["pending"] = {"rank": "7", "suit": "♣", "source": "discard"}
	from_discard["discard"] = {}
	view.render(from_discard)
	await get_tree().process_frame
	_check("弃牌来源 pending 弃牌堆可点", view._discard_block.is_pick_enabled())
	_check("弃牌来源光晕=金色可操作", view._discard_block.has_glow() and view._discard_block.glow_color() == Table3dLayout.ACTIONABLE_COLOR)
	# 拾取门控：弃牌顶只读 hover / 抽牌堆仅当前玩家抽牌前
	var other := state.duplicate(true)
	other["current_player"] = 1
	other["phase"] = 2
	other["pending"] = {}
	view.render(other)
	await get_tree().process_frame
	_check("其他玩家可 hover 弃牌顶（只读）", view._discard_block.is_pick_enabled())
	_check("其他玩家抽牌堆可 hover（动作不可用）", view._deck_block.is_pick_enabled() and not view._deck_block.is_actionable())
	var mine := other.duplicate(true)
	mine["current_player"] = 0
	view.render(mine)
	await get_tree().process_frame
	_check("当前玩家抽牌前抽牌堆可 hover", view._deck_block.is_pick_enabled())
	var after := mine.duplicate(true)
	after["phase"] = 3
	after["pending"] = {"rank": "A", "suit": "♥", "source": "draw"}
	view.render(after)
	await get_tree().process_frame
	_check("抽牌后抽牌堆可 hover（动作不可用）", view._deck_block.is_pick_enabled() and not view._deck_block.is_actionable())
	_check("抽牌后弃牌顶仍可 hover（大牌能力）", view._discard_block.is_pick_enabled())
	view.queue_free()
	await get_tree().process_frame


func _test_ability_discard() -> void:
	var scene: PackedScene = load("res://scenes/ui/table3d.tscn")
	var view := scene.instantiate()
	add_child(view)
	await get_tree().process_frame
	var state := {
		"viewer_id": 0,
		"players": [
			{"id": 0, "name": "甲", "count": 4, "currency": 100, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c1"}, {"card_id": "c2"}, {"card_id": "c3"}, {"card_id": "c4"}]},
			{"id": 1, "name": "乙", "count": 4, "currency": 80, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c9"}, {"card_id": "c10"}, {"card_id": "c11"}, {"card_id": "c12"}]},
		],
		"draw_count": 30,
		"discard": {"rank": "9", "suit": "♠"},
		"discard_count": 1,
		"pending": {"rank": "Q", "suit": "♦", "source": "draw"},
		"phase": 3,
	}
	view.render(state)
	await get_tree().create_timer(1.0).timeout
	var center = view.get_node("Center")
	var pending_block: CardBlock = center.get_node("Pending")
	var discard_block: CardBlock = center.get_node("DiscardTop")
	_check("能力前 pending 可见", pending_block.visible)
	# 行动者：牌面飞到弃牌堆
	view.begin_ability_discard({"rank": "Q", "suit": "♦"}, true)
	await get_tree().create_timer(1.0).timeout
	_check("能力中 pending 隐藏", not pending_block.visible)
	_check("行动者弃牌顶显示 Q♦", discard_block.label_text() == "Q♦" and not discard_block.is_peek_hidden())
	# 服务器 pending 仍在：重新 render 不应让大牌回来
	view.render(state)
	await get_tree().process_frame
	_check("render 后 pending 仍隐藏", not pending_block.visible)
	_check("render 后弃牌顶仍 Q♦", discard_block.label_text() == "Q♦")
	# 其他人视角：眼睛
	view.clear_ability_discard()
	view.render(state)
	await get_tree().process_frame
	view.begin_ability_discard({}, false)
	await get_tree().create_timer(1.0).timeout
	_check("其他人弃牌顶为眼睛", discard_block.is_peek_hidden())
	# 进入 slap：清除覆盖，显示真实牌面
	view.clear_ability_discard()
	var clear_state: Dictionary = state.duplicate(true)
	clear_state["pending"] = {}
	clear_state["slap_open"] = true
	clear_state["discard"] = {"rank": "Q", "suit": "♦"}
	clear_state["discard_count"] = 2
	view.render(clear_state)
	await get_tree().process_frame
	_check("slap 后 pending 隐藏", not pending_block.visible)
	_check("slap 后弃牌顶显示真实牌面", discard_block.label_text() == "Q♦" and not discard_block.is_peek_hidden())
	view.queue_free()
	await get_tree().process_frame

func _test_flip_label() -> void:
	var b := CardBlock.new()
	add_child(b)
	await get_tree().process_frame
	b.setup({})
	_check("卡背默认不显示点数", not b._label.visible)
	b.reveal({"rank": "A", "suit": "♥"})
	_check("翻面开始时不在背面显示点数", not b._label.visible)
	await get_tree().create_timer(0.35).timeout
	_check("翻到正面后显示点数", b._label.visible)
	b.show_back(true)
	_check("切回卡背后隐藏点数", not b._label.visible)
	b.queue_free()
	await get_tree().process_frame


func _test_view_render() -> void:
	var scene: PackedScene = load("res://scenes/ui/table3d.tscn")
	var view := scene.instantiate()
	add_child(view)
	await get_tree().process_frame
	var state := {
		"viewer_id": 0,
		"players": [
			{"id": 0, "name": "甲", "count": 2, "currency": 100, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c1"}, {"card_id": "c2"}, {"card_id": "c3"},
			           {"card_id": "c4", "card": {"rank": "A", "suit": "♥"}}]},
			{"id": 1, "name": "乙", "count": 1, "currency": 80, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c9"}, {"card_id": "c10"}, {"card_id": "c11"}, {"card_id": "c12"}]},
		],
		"draw_count": 30,
		"run": {"prev_winners": [1]},
		"discard": {},
		"pending": {},
		"phase": 2,
	}
	view.render(state)
	await get_tree().process_frame
	_check("抽牌堆显示 剩余/总数（30/54）", view._deck_label.text == "30/54")
	var deck_pile = view.get_node_or_null("Center/DeckPile")
	_check("抽牌堆有 DeckPile", deck_pile != null)
	_check("牌堆张数 = draw_count-1（29）", deck_pile != null and deck_pile.count() == 29 and deck_pile.card_nodes() == 29)
	_check("顶牌显示卡背", (view.get_node("Center/Deck") as CardBlock).has_back_texture())
	_check("顶牌抬到堆顶（30×厚）", is_equal_approx((view.get_node("Center/Deck") as Node3D).position.y, 30.0 * DeckPile.CARD_THICKNESS + Table3dView.STACK_BASE_LIFT))
	_check("viewer 座位可见", view._seat_nodes[0].visible)
	_check("对手座位可见", view._seat_nodes[1].visible)
	_check("空座位隐藏", not view._seat_nodes[2].visible and not view._seat_nodes[3].visible)
	_check("viewer 手牌 4 槽", view._seat_nodes[0].get_node("HandAnchor").get_child_count() == 4)
	_check("主手牌两列关于座位中轴居中", is_zero_approx(view._slot_local(0).origin.x + view._slot_local(1).origin.x) and is_zero_approx(view._slot_local(2).origin.x + view._slot_local(3).origin.x))
	_check("viewer 面板 data", view._seat_panels[0].data.get("name") == "甲" and int(view._seat_panels[0].data.get("currency")) == 100)
	_check("对手面板 data", view._seat_panels[1].data.get("name") == "乙")
	_check("每席面板各一", view._seat_panels.size() == 4)
	_check("viewer 相机基准 0°", is_equal_approx(view.camera.base_yaw, 0.0))
	var crown_robot = view._seat_nodes[1].get_node("Avatar/RobotAvatar")
	_check("上一局冠军戴皇冠", crown_robot != null and crown_robot.crown_visible())
	view.crown_ready = false
	view.render(state)
	await get_tree().process_frame
	_check("冠军音未结束前藏皇冠", not crown_robot.crown_visible())
	view.crown_ready = true
	view.render(state)
	await get_tree().process_frame
	_check("音结束后显示皇冠", crown_robot.crown_visible())
	_check("抽牌堆数字跟随堆顶", view._deck_label.position.y > (view.get_node("Center/Deck") as Node3D).position.y + 0.1)
	var table_model = view.get_node_or_null("PokerTable")
	var table_mesh = table_model.find_child("table", true, false) as MeshInstance3D if table_model != null else null
	var table_mat = table_mesh.get_surface_override_material(0) as ShaderMaterial if table_mesh != null else null
	_check("桌面表面使用光影 shader", table_mat != null and table_mat.shader != null and float(table_mat.get_shader_parameter("sheen_strength")) > 0.0)

	var found_ace := false
	var ace_block = null
	for child in view._seat_nodes[0].get_node("HandAnchor").get_children():
		if child is CardBlock and child.label_text() == "A♥":
			found_ace = true
			ace_block = child
	_check("已知牌 A♥ 渲染", found_ace)
	_check("点数标签有同步投影（悬浮）", ace_block != null and ace_block.shadow_text() == "A♥")
	_check("投影在主标签下方", ace_block != null and ace_block._label_shadow.position.y < ace_block._label.position.y)
	var hidden_ok := true
	for child in view._seat_nodes[1].get_node("HandAnchor").get_children():
		if child is CardBlock and child.label_text() != "":
			hidden_ok = false
	_check("他人未知牌无点数标签", hidden_ok)
	# 弃牌顶与 pending 已知牌渲染
	view.render({
		"viewer_id": 0,
		"players": state.players,
		"draw_count": 29,
		"discard": {"rank": "7", "suit": "♣"},
		"discard_count": 5,
		"pending": {"rank": "Q", "suit": "♦", "source": "draw"},
		"phase": 3,
	})
	await get_tree().process_frame
	var center = view.get_node("Center")
	_check("弃牌顶标签 7♣", (center.get_node("DiscardTop") as CardBlock).label_text() == "7♣")
	_check("弃牌堆有 DiscardPile", center.get_node_or_null("DiscardPile") != null)
	_check("弃牌堆张数 = discard_count-1（4）", center.get_node("DiscardPile").count() == 4 and center.get_node("DiscardPile").card_nodes() == 4)
	_check("弃牌顶抬到堆顶（5×厚）", is_equal_approx((center.get_node("DiscardTop") as Node3D).position.y, 5.0 * DeckPile.CARD_THICKNESS + Table3dView.STACK_BASE_LIFT))
	_check("pending 标签 Q♦", (center.get_node("Pending") as CardBlock).label_text() == "Q♦")
	# pending 首次出现会触发抽牌飞牌（期间大牌隐藏），落地后才显示
	await get_tree().create_timer(1.0).timeout
	_check("pending 可见（抽牌飞牌落地后）", (center.get_node("Pending") as Node3D).visible)
	_check("大牌位于桌心正上方", (center.get_node("Pending") as Node3D).position.is_equal_approx(Vector3(0.0, Table3dView.PENDING_Y, 0.0)))
	var deck_n: Node3D = center.get_node("Deck")
	var disc_n: Node3D = center.get_node("DiscardTop")
	_check("两堆关于桌心对称", is_zero_approx(deck_n.position.x + disc_n.position.x) and is_zero_approx(deck_n.position.z - disc_n.position.z))
	_check("抽牌后牌堆变矮（28）", deck_pile != null and deck_pile.count() == 28 and deck_pile.card_nodes() == 28)
	_check("顶牌高度随张数（29×厚）", is_equal_approx(deck_n.position.y, 29.0 * DeckPile.CARD_THICKNESS + Table3dView.STACK_BASE_LIFT))
	# 空槽（贴牌成功被清掉的牌）不渲染 → 卡牌消失
	view.render({
		"viewer_id": 0,
		"players": [
			{"id": 0, "name": "甲", "count": 3, "currency": 100, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c1"}, {"card_id": ""}, {"card_id": "c3"}, {"card_id": "c4"}]},
			{"id": 1, "name": "乙", "count": 1, "currency": 80, "health": 2, "eliminated": false,
			 "slots": [{"card_id": "c9"}, {"card_id": "c10"}, {"card_id": "c11"}, {"card_id": "c12"}]},
		],
		"draw_count": 28, "discard": {}, "pending": {}, "phase": 6,
	})
	await get_tree().process_frame
	_check("空槽不渲染（卡牌消失）", view._seat_nodes[0].get_node("HandAnchor").get_child_count() == 3)
	_check("空槽无 CardBlock 登记", not view._card_blocks[0].has(1) and view._card_blocks[0].has(3))
