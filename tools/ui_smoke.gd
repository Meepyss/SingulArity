extends SceneTree
## Teste de fumaça da interface: abre a tela principal, aceita a rodada seed,
## joga alguns meses com o bot e visita todas as abas. Serve para pegar erro de
## script nos painéis sem precisar clicar: qualquer um faz o teste sair com código 1. Com --screenshots=PASTA, salva uma
## imagem de cada aba (precisa de janela: rode com xvfb-run no Linux sem tela).
## No fim confere se alguma aba ficou larga demais para 1600 px, se a barra cabe
## no maior tamanho de interface e se menu e confirmação abrem e fecham.
##
## Uso: godot --headless -s tools/ui_smoke.gd
##      xvfb-run godot -s tools/ui_smoke.gd -- --screenshots=/tmp/telas

## Conta erros de script: sem isso o Godot só imprime o erro e sai com código 0.
class ErrorCounter extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1


## Largura que sobra para uma aba em 1600 px, sem a coluna de notificações,
## margens e barra de rolagem. Acima disso a coluna sai da tela.
const MAX_CONTENT_WIDTH := 1200

var _too_wide := false
var _errors := ErrorCounter.new()
var _frames := 0
var _main: Control
var _shots := ""
var _tab := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	Preferencias.path = "user://smoke_interface.cfg"  # não usa a do jogador
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_shots = arg.trim_prefix("--screenshots=")
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child.call_deferred(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _errors.count > 0:
		printerr("UI com erro de script: veja acima")
		quit(1)
		return false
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
				_screenshot("%02d_%s" % [_tab + 1, _main._panels[_tab].name.to_lower()])
				_tab += 1
			else:
				tabs.current_tab = _tab
		else:
			for panel in _main._panels:
				panel.rebuild()
				var width: float = panel.content.get_combined_minimum_size().x
				if width > MAX_CONTENT_WIDTH:
					printerr("Aba %s: conteúdo com %d px, máximo %d" % [panel.name, width, MAX_CONTENT_WIDTH])
					_too_wide = true
			var root_width: float = tabs.get_parent().get_parent().get_combined_minimum_size().x
			if root_width > 1600.0:
				printerr("Tela inteira com %d px, máximo 1600 (barra superior?)" % root_width)
				_too_wide = true
			_check_windows()
			if _too_wide:
				quit(1)
				return false
			print("UI ok: %d abas visitadas" % tabs.get_tab_count())
			return true
	return false


## Menu, confirmação e o maior tamanho de interface.
func _check_windows() -> void:
	_main._show_menu()
	var ran := [false]
	_main._show_confirm("Teste?", "Texto.", "Fazer", func(): ran[0] = true)
	_main._on_escape()
	if _main._overlay != null or ran[0]:
		printerr("Esc não fechou a confirmação sem agir")
		_too_wide = true
	var biggest: float = Preferencias.ESCALAS.max()
	root.content_scale_factor = biggest
	_main._arrange_side()
	var bar_width: float = _main._tabs_margin.get_parent().get_combined_minimum_size().x
	if bar_width > 1600.0 / biggest:
		printerr("Interface em %d%%: %d px, máximo %d" % [roundi(biggest * 100), bar_width, 1600.0 / biggest])
		_too_wide = true
	root.content_scale_factor = 1.0


func _screenshot(name: String) -> void:
	if _shots == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shots)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_shots.path_join(name + ".png"))
