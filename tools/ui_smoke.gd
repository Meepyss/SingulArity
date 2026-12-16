extends SceneTree
## Teste de fumaça da interface: abre a tela principal, aceita a rodada seed,
## joga alguns meses com o bot e visita todas as abas. Serve para pegar erro de
## script nos painéis sem precisar clicar. Com --screenshots=PASTA, salva uma
## imagem de cada aba (precisa de janela: rode com xvfb-run no Linux sem tela).
##
## Uso: godot --headless -s tools/ui_smoke.gd
##      xvfb-run godot -s tools/ui_smoke.gd -- --screenshots=/tmp/telas

var _frames := 0
var _main: Control
var _shots := ""
var _tab := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_shots = arg.trim_prefix("--screenshots=")
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child.call_deferred(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	var gs = root.get_node("GameState")
	if _frames == 5:
		gs.new_game(7)
	if _frames == 10:
		_screenshot("00_rodada_seed")
	if _frames == 12:
		var bot := AutoPlayer.new("equilibrado")
		bot.act(gs.sim)
		gs.sim.month_closed.connect(bot.on_month_closed.bind(gs.sim))
		gs.sim.advance_months(int(OS.get_environment("UI_SMOKE_MONTHS")) if OS.get_environment("UI_SMOKE_MONTHS") != "" else 30)
		gs.sim.month_closed.disconnect(bot.on_month_closed)
		_main._close_overlay()
	if _frames >= 20 and _frames % 6 == 0:
		var tabs: TabContainer = _main._tabs
		if _tab < tabs.get_tab_count():
			if _frames % 12 == 0:
				_screenshot("%02d_%s" % [_tab + 1, tabs.get_tab_title(_tab).to_lower()])
				_tab += 1
			else:
				tabs.current_tab = _tab
		else:
			print("UI ok: %d abas visitadas" % tabs.get_tab_count())
			return true
	return false


func _screenshot(name: String) -> void:
	if _shots == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shots)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_shots.path_join(name + ".png"))
