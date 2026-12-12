extends Node
## 新 headless 测试的统一基类（旧测试暂未迁移）。
##
## 用法：
##   extends TestBase
##   func _suite_name() -> String: return "SHOP"
##   func _run() -> void:
##       _check("...", true)
##
## 运行结果格式与现有测试一致，run_all_tests.sh 只依赖退出码。
## 需要异步初始化时覆写 _setup()（在 _run() 之前 await）。

var failures := 0
var checks := 0


func _ready() -> void:
	await _setup()
	await _run()
	var suffix := " (FAILURES!)" if failures else ""
	print("=== %s RESULT: %d/%d passed%s ===" % [_suite_name(), checks - failures, checks, suffix])
	get_tree().quit(1 if failures else 0)


func _suite_name() -> String:
	return "TEST"


func _setup() -> void:
	pass


func _run() -> void:
	push_error("TestBase._run() 未实现：请在子类覆写")


func _check(name: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("[PASS] " + name)
	else:
		failures += 1
		printerr("[FAIL] " + name)
