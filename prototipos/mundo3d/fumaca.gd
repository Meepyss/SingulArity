extends SceneTree
## Fumaça do protótipo 3D: abre a sala, roda a mobília automática, coloca uma
## planta, desfaz e confere se todo mundo chegou sentado na mesa.
## Uso: godot --headless -s prototipos/mundo3d/fumaca.gd
##      xvfb-run godot -s prototipos/mundo3d/fumaca.gd -- --screenshot=/tmp/sala.png

const MAX_MS := 40000  # tempo real: no headless os frames correm mais rápido que a física

var _scene: Node3D
var _frames := 0
var _start_ms := 0
var _shot := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_shot = arg.trim_prefix("--screenshot=")
	_scene = load("res://prototipos/mundo3d/escritorio.tscn").instantiate()
	root.add_child.call_deferred(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 80 and _shot != "" and DisplayServer.get_name() != "headless":
		root.get_viewport().get_texture().get_image().save_png(_shot.replace(".png", "_antes.png"))
	if _frames == 90:
		var placed: int = _scene.auto_furnish()
		var ok_plant := false
		for x in range(13, -1, -1):
			if _scene.place_item("planta", Vector2i(x, 9), 0):
				ok_plant = true
				break
		if ok_plant:
			_scene.undo()
		print("mesas automáticas: %d, planta colocada e desfeita: %s" % [placed, ok_plant])
		_start_ms = Time.get_ticks_msec()
	if _frames > 90:
		var st: Dictionary = _scene.stats()
		if st.avatars > 0 and st.seated == st.avatars:
			print("OK em %d frames: %s" % [_frames, st])
			if _shot != "" and DisplayServer.get_name() != "headless":
				root.get_viewport().get_texture().get_image().save_png(_shot)
			return true
		if Time.get_ticks_msec() - _start_ms >= MAX_MS:
			push_error("Nem todos sentaram: %s" % st)
			quit(1)
	return false
