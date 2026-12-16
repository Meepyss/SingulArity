extends SceneTree
## Executor de testes headless.
##
## Uso (na raiz do projeto):
##   godot --headless --import            # só na primeira vez, gera o cache de classes
##   godot --headless -s tests/run_tests.gd
##   godot --headless -s tests/run_tests.gd -- --filter=rng   # só arquivos com "rng" no nome
##
## Sai com código 1 se algum teste falhar, o que serve para CI.

const UNIT_DIR := "res://tests/unit"


func _initialize() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.trim_prefix("--filter=")

	var total := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at(UNIT_DIR))
	files.sort()
	for file in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		if filter != "" and not file.contains(filter):
			continue
		var script: GDScript = load(UNIT_DIR.path_join(file))
		print("\n%s" % file)
		for method in script.get_script_method_list():
			var name: String = method.name
			if not name.begins_with("test_"):
				continue
			var tc: TestCase = script.new()
			tc.current_test = name
			tc.before_each()
			tc.call(name)
			tc.after_each()
			total += 1
			if tc.failures.is_empty():
				print("  ok    %s" % name)
			else:
				failed += 1
				print("  FALHA %s" % name)
				for f in tc.failures:
					print("        " + f)

	_cleanup("user://test_tmp")
	print("\n%d testes, %d falhas" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)


static func _cleanup(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_cleanup(path.path_join(d))
	DirAccess.remove_absolute(path)
