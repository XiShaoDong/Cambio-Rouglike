#!/usr/bin/env bash
# 一键跑全量 headless 回归测试（含双实例网络测试 + 网络条件注入测试）。
#
# 用法：
#   tools/run_all_tests.sh                  # 全量
#   tools/run_all_tests.sh --quick          # 只跑单进程核心回归，跳过双实例/网络注入
#   tools/run_all_tests.sh --area core      # 只跑某范围：core|ui|table3d|lobby|net|shop
#   tools/run_all_tests.sh --area table3d --quick
#
# 环境变量：
#   GODOT=/path/to/Godot   覆盖 Godot 可执行路径（默认 macOS 安装路径）
#
# 退出码：全过 0；有失败 1。

set -u
cd "$(dirname "$0")/.." || exit 1

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
QUICK=0
AREA=""
while [ $# -gt 0 ]; do
	case "$1" in
		--quick) QUICK=1; shift ;;
		--area) AREA="${2:-}"; shift 2 ;;
		--area=*) AREA="${1#*=}"; shift ;;
		*) echo "未知参数: $1"; exit 2 ;;
	esac
done
case "$AREA" in
	""|core|ui|table3d|lobby|net|shop) ;;
	*) echo "未知 area: $AREA（可选 core|ui|table3d|lobby|net|shop）"; exit 2 ;;
esac

# 按 area 过滤测试 label。一个测试可以属于多个 area。
area_matches() {
	local area="$1" label="$2"
	case "$area" in
		core)
			case "$label" in
				protocol|swap|discard_take_discard|duel|reconnect|kongbaya|settlement|series|economy|shop|relics|relic_rules|relic_ui|item_cards|item_hand|turn_effect|turn_effect_rules|reduction|slap_burst|e2e_code) return 0 ;;
			esac ;;
		ui)
			case "$label" in
				actions|stat_panel|hint|hint_hud|card_animation|card_fly|q_hold|j_swap|manual|keybind|card_tooltip|hover_state|card_order|card_skin|restart|hand_pose|item_hand|tutorial|settlement|swap|duel|nose) return 0 ;;
			esac ;;
		table3d)
			case "$label" in
				table3d_layout|table3d|table3d_mouse|table3d_interaction|table3d_exchange|table3d_relics|camera_fly|card_fly|card_animation|board3d|manual|robot_avatar|nose|mark|emote|hover_state|card_tilt) return 0 ;;
			esac ;;
		lobby)
			case "$label" in
				lobby|directory_client|pool_registrar|account_client|steam_stub|dedicated|e2e_code|room_pool_e2e) return 0 ;;
			esac ;;
		net)
			case "$label" in
				net|proxy/*|protocol|reconnect|dedicated|e2e_code|room_pool_e2e) return 0 ;;
			esac ;;
		shop)
			case "$label" in
				shop|relics|relic_rules|relic_ui|table3d_relics|item_cards|item_hand|economy|series) return 0 ;;
			esac ;;
	esac
	return 1
}

should_skip() {
	[ -n "$AREA" ] || return 1
	area_matches "$AREA" "$1" && return 1
	return 0
}

PASS=0; FAIL=0
FAILED=()
TMP="$(mktemp -d)"

say() { printf '%s\n' "$*"; }

# 单进程测试：<label> <scene.tscn> [额外参数...]
run_single() {
	local label="$1"; shift
	if should_skip "$label"; then
		say "SKIP  $label  (area=$AREA)"
		return 0
	fi
	local out
	out="$("$GODOT" --headless --path . "$@" 2>&1)"
	local rc=$?
	local result
	result="$(printf '%s\n' "$out" | grep -E "RESULT|PASS|FAIL" | tail -1)"
	if [ $rc -eq 0 ]; then
		PASS=$((PASS+1)); say "PASS  $label  $result"
	else
		FAIL=$((FAIL+1)); FAILED+=("$label"); say "FAIL  $label  $result"
		printf '%s\n' "$out" | grep -E "SCRIPT ERROR|Parse Error|printerr|VERIFY.*FAIL|ERROR" | head -6 | sed 's/^/        /'
	fi
}

# 双实例测试：<label> <scene.tscn> <host参数> <client参数>
run_dual() {
	local label="$1"; local scene="$2"; local host_args="$3"; local client_args="$4"
	if should_skip "$label"; then
		say "SKIP  $label  (area=$AREA)"
		return 0
	fi
	local logbase="${label//\//_}"
	"$GODOT" --headless --path . "$scene" -- $host_args > "$TMP/$logbase.host.log" 2>&1 &
	local hp=$!
	sleep 1
	"$GODOT" --headless --path . "$scene" -- $client_args > "$TMP/$logbase.client.log" 2>&1
	local crc=$?
	wait $hp; local hrc=$?
	if [ $hrc -eq 0 ] && [ $crc -eq 0 ]; then
		PASS=$((PASS+1)); say "PASS  $label  (host+client)"
	else
		FAIL=$((FAIL+1)); FAILED+=("$label")
		say "FAIL  $label  (host=$hrc client=$crc)"
		grep -E "VERIFY.*FAIL|SCRIPT ERROR|Parse Error" "$TMP/$logbase.host.log" "$TMP/$logbase.client.log" | head -6 | sed 's/^/        /'
	fi
}

say "== 编译检查 =="
if ! "$GODOT" --headless --path . --quit-after 5 > "$TMP/compile.log" 2>&1; then
	say "FAIL  编译检查"
	grep -E "SCRIPT ERROR|Parse Error" "$TMP/compile.log" | head -6 | sed 's/^/        /'
	exit 1
fi
PASS=$((PASS+1)); say "PASS  编译检查（无脚本错误）"

say "== 目录服务（Python，P2）=="
if command -v python3 >/dev/null 2>&1 && python3 server/directory/test_directory.py > "$TMP/dir.log" 2>&1; then
	PASS=$((PASS+1)); say "PASS  directory        $(grep RESULT "$TMP/dir.log" | tail -1)"
else
	FAIL=$((FAIL+1)); FAILED+=("directory(python)"); say "FAIL  directory        (python3 缺失或断言失败)"
	grep -E 'FAIL|Error|Traceback' "$TMP/dir.log" | head -6 | sed 's/^/        /'
fi
if command -v python3 >/dev/null 2>&1 && python3 server/account/test_account.py > "$TMP/acc.log" 2>&1; then
	PASS=$((PASS+1)); say "PASS  account          $(grep RESULT "$TMP/acc.log" | tail -1)"
else
	FAIL=$((FAIL+1)); FAILED+=("account(python)"); say "FAIL  account          (python3 缺失或断言失败)"
	grep -E 'FAIL|Error|Traceback' "$TMP/acc.log" | head -6 | sed 's/^/        /'
fi

say "== 单进程核心回归 =="
run_single "protocol"   res://tests/verify_protocol.tscn
run_single "swap"       res://tests/verify_swap.tscn
run_single "discard_take_discard" res://tests/verify_discard_take_discard.tscn
run_single "duel"       res://tests/verify_duel.tscn
run_single "reconnect"  res://tests/verify_reconnect.tscn
run_single "camera_fly" res://tests/verify_camera_fly.tscn
run_single "lobby"      res://tests/verify_lobby.tscn
run_single "dedicated"  res://tests/verify_dedicated.tscn -- --port 17081
run_single "directory_client" res://tests/verify_directory_client.tscn
run_single "pool_registrar" res://tests/verify_pool_registrar.tscn
run_single "account_client"  res://tests/verify_account_client.tscn
run_single "steam_stub"      res://tests/verify_steam_stub.tscn
run_single "kongbaya"   res://tests/verify_kongbaya.tscn
run_single "settlement" res://tests/verify_settlement.tscn
run_single "series"     res://tests/verify_series.tscn
run_single "economy"    res://tests/verify_economy.tscn
run_single "shop"       res://tests/verify_shop.tscn
run_single "relics"     res://tests/verify_relics.tscn
run_single "relic_rules" res://tests/verify_relic_rules.tscn
run_single "relic_ui"   res://tests/verify_relic_ui.tscn
run_single "table3d_relics" res://tests/verify_table3d_relics.tscn
run_single "item_cards" res://tests/verify_item_cards.tscn
run_single "item_hand" res://tests/verify_item_hand.tscn
run_single "card_skin"  res://tests/verify_card_skin.tscn
run_single "table3d_layout" res://tests/verify_table3d_layout.tscn
run_single "table3d" res://tests/verify_table3d.tscn
run_single "table3d_mouse" res://tests/verify_table3d_mouse.tscn
run_single "robot_avatar" res://tests/verify_robot_avatar.tscn
run_single "nose" res://tests/verify_nose.tscn
run_single "mark" res://tests/verify_mark.tscn
run_single "emote" res://tests/verify_emote.tscn
run_single "restart" res://tests/verify_restart.tscn
run_single "actions" res://tests/verify_actions.tscn
run_single "stat_panel" res://tests/verify_stat_panel.tscn
run_single "table3d_interaction" res://tests/verify_table3d_interaction.tscn
run_single "card_animation" res://tests/verify_card_animation.tscn
run_single "card_fly"   res://tests/verify_card_fly.tscn
run_single "table3d_exchange" res://tests/verify_table3d_exchange.tscn
run_single "q_hold"     res://tests/verify_q_hold.tscn
run_single "j_swap"     res://tests/verify_j_swap.tscn
run_single "manual"     res://tests/verify_manual.tscn
run_single "keybind"    res://tests/verify_keybind.tscn
run_single "card_tooltip" res://tests/verify_card_tooltip.tscn
run_single "hover_state" res://tests/verify_hover_state.tscn
run_single "card_order"  res://tests/verify_card_order.tscn
run_single "turn_effect" res://tests/verify_turn_effect.tscn
run_single "turn_effect_rules" res://tests/verify_turn_effect_rules.tscn
run_single "board3d"    res://tests/verify_board3d.tscn
run_single "hint"       res://tests/verify_hint.tscn
run_single "hint_hud"   res://tests/verify_hint_hud.tscn
run_single "slap_burst" res://tests/verify_slap_burst.tscn
run_single "card_tilt"  res://tests/verify_card_tilt_math.tscn
run_single "tutorial"   res://tests/verify_tutorial.tscn
run_single "audio_sfx"  res://tests/verify_audio_sfx.tscn
run_single "hand_pose"  res://tests/verify_hand_pose.tscn
run_single "reduction"  res://tests/verify_reduction.tscn
run_single "table3d_tuner" res://tests/verify_table3d_tuner.tscn

if [ "$QUICK" -eq 1 ]; then
	say ""
	say "== 结果：$PASS 过 / $FAIL 败 =="
	[ "$FAIL" -eq 0 ] && exit 0 || exit 1
fi

say "== 双实例网络测试 =="
run_dual "net"  res://tests/verify_net.tscn   "-role host"   "-role client"

say "== P2 输码联机 E2E =="
if command -v python3 >/dev/null 2>&1; then
	python3 server/directory/directory.py --port 8080 > "$TMP/dir_e2e.log" 2>&1 &
	_DIRPID=$!
	sleep 1
	run_dual "e2e_code" res://tests/verify_e2e_code.tscn \
		"-role host -port 17099 -dir http://127.0.0.1:8080" \
		"-role client -port 17099 -dir http://127.0.0.1:8080"
	kill "$_DIRPID" 2>/dev/null
	wait "$_DIRPID" 2>/dev/null
else
	say "SKIP  e2e_code  (python3 缺失)"
fi

say "== 房间池 E2E（目录 + --pool 实例 + creator/joiner）=="
if command -v python3 >/dev/null 2>&1; then
	python3 server/directory/directory.py --port 18191 > "$TMP/dir_pool.log" 2>&1 &
	_POOL_DIR_PID=$!
	sleep 1
	"$GODOT" --headless --path . res://scenes/server.tscn -- --port 17107 --pool --directory http://127.0.0.1:18191 > "$TMP/pool_server.log" 2>&1 &
	_POOL_SRV_PID=$!
	sleep 2
	run_dual "room_pool_e2e" res://tests/verify_room_pool_e2e.tscn \
		"-role creator -dir http://127.0.0.1:18191" \
		"-role joiner -dir http://127.0.0.1:18191"
	kill "$_POOL_SRV_PID" "$_POOL_DIR_PID" 2>/dev/null
	wait "$_POOL_SRV_PID" "$_POOL_DIR_PID" 2>/dev/null
else
	say "SKIP  room_pool_e2e  (python3 缺失)"
fi

say "== 网络条件注入测试（ProxyRelay UDP 中继）=="
for S in baseline latency loss jitter; do
	run_dual "proxy/$S" res://tests/verify_proxy.tscn "-role host -scenario $S" "-role client -scenario $S"
done
run_dual "proxy/reconnect" res://tests/verify_proxy.tscn "-role host -scenario baseline -mode reconnect" "-role client -scenario baseline -mode reconnect"

say ""
say "== 汇总：$PASS 过 / $FAIL 败 =="
if [ "$FAIL" -gt 0 ]; then
	say "失败项："
	for f in "${FAILED[@]}"; do say "  - $f"; done
	exit 1
fi
exit 0