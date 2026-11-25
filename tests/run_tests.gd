extends SceneTree
## Dependency-free headless test runner (D-18).
## Usage: "$GODOT_BIN" --headless --path . --script res://tests/run_tests.gd
## Runs every res://tests/test_*.gd. Exit code 0 only if all tests pass.

const TEST_DIR := "res://tests"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var files := Array(DirAccess.get_files_at(TEST_DIR)).filter(
			func(f: String) -> bool: return f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd")
	files.sort()
	var passed := 0
	var failed := 0
	for file in files:
		var script: GDScript = load(TEST_DIR.path_join(file))
		if script == null or not script.can_instantiate():
			printerr("FAIL  %s: script failed to load" % file)
			failed += 1
			continue
		var names: Array[String] = []
		for method in script.get_script_method_list():
			var method_name: String = method["name"]
			if method_name.begins_with("test_") and not names.has(method_name):
				names.append(method_name)
		for method_name in names:
			var case: RefCounted = script.new()
			case.tree = self
			await case.call(method_name)
			if case.failures.is_empty() and case.assertions > 0:
				passed += 1
				print("PASS  %s::%s (%d assertions)" % [file, method_name, case.assertions])
			else:
				failed += 1
				var reasons: PackedStringArray = case.failures
				if case.assertions == 0:
					reasons.append("no assertions ran (test aborted early?)")
				printerr("FAIL  %s::%s\n      %s" % [file, method_name, "\n      ".join(reasons)])
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 or passed == 0 else 0)
