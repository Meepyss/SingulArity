extends Control
## Tela de debug da Fase 0: prova que relógio, estado, save e telemetria
## funcionam juntos. Será substituída pelo dashboard da Fase 1.
##
## A interface é montada em código para não depender de layout no editor.
## Telas de verdade (desenhadas no Figma) vão virar cenas .tscn em ui/.

var _date_label: Label
var _cash_label: Label
var _info_label: Label
var _status_label: Label
var _seed_input: LineEdit
var _speed_buttons: Array[Button] = []


func _ready() -> void:
	_build_ui()
	EventBus.day_passed.connect(func(_d): _refresh())
	EventBus.paused_changed.connect(func(_p): _refresh())
	EventBus.speed_changed.connect(func(_s): _refresh())
	EventBus.game_started.connect(func(_l): _refresh())
	EventBus.game_saved.connect(_on_saved)
	EventBus.game_loaded.connect(_on_loaded)
	if GameState.data.has_errors():
		_set_status("Erros nos dados do jogo:\n" + "\n".join(GameState.data.errors), true)
	GameState.new_game()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE):
		GameClock.toggle_pause()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var title := Label.new()
	title.text = "SingulArity · Fase 0 (debug)"
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)

	_date_label = _big_label(box)
	_cash_label = _big_label(box)
	_info_label = Label.new()
	box.add_child(_info_label)

	var time_row := HBoxContainer.new()
	box.add_child(time_row)
	time_row.add_child(_button("Pausar / seguir (espaço)", GameClock.toggle_pause))
	for i in 3:
		var b := _button("%dx" % (i + 1), GameClock.set_speed.bind(i))
		b.toggle_mode = true
		_speed_buttons.append(b)
		time_row.add_child(b)

	var game_row := HBoxContainer.new()
	box.add_child(game_row)
	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "seed (vazio = aleatória)"
	_seed_input.custom_minimum_size.x = 220
	game_row.add_child(_seed_input)
	game_row.add_child(_button("Novo jogo", _on_new_game))
	game_row.add_child(_button("Salvar", func(): GameState.save_game("slot1")))
	game_row.add_child(_button("Carregar", func(): GameState.load_game("slot1")))
	game_row.add_child(_button("Abrir pasta da telemetria", func(): OS.shell_open(Telemetry.folder_absolute_path())))

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)


func _big_label(parent: Node) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 22)
	parent.add_child(l)
	return l


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(callback)
	return b


func _on_new_game() -> void:
	var text := _seed_input.text.strip_edges()
	GameState.new_game(text.to_int() if text.is_valid_int() else -1)
	_set_status("Partida nova com seed %d" % GameState.sim.rng.master_seed)


func _on_saved(path: String, ok: bool, message: String) -> void:
	_set_status(("Salvo em " + path) if ok else ("Erro ao salvar: " + message), not ok)


func _on_loaded(path: String, ok: bool, message: String) -> void:
	_set_status(("Carregado de " + path) if ok else ("Erro ao carregar: " + message), not ok)


func _set_status(text: String, is_error: bool = false) -> void:
	_status_label.text = text
	_status_label.modulate = Color(1, 0.5, 0.5) if is_error else Color(1, 1, 1)


func _refresh() -> void:
	if not GameState.has_game():
		return
	var sim := GameState.sim
	var clock := sim.clock
	_date_label.text = "Data: %s%s" % [clock.date.to_iso(), "  (pausado)" if clock.paused else ""]
	_cash_label.text = "Caixa: %s   ·   Custo fixo: %s/mês" % [format_money(sim.state.cash), format_money(sim.state.monthly_fixed_costs)]
	_info_label.text = "%s · seed %d · %d meses · %d tecnologias e %d rivais nos dados" % [
		sim.state.company_name, sim.rng.master_seed, clock.months_elapsed(),
		GameState.data.count("tech"), GameState.data.count("rival")]
	for i in _speed_buttons.size():
		_speed_buttons[i].button_pressed = (i == clock.speed_index and not clock.paused)


## 1234567 -> "$1.234.567" (separador de milhar no padrão brasileiro).
static func format_money(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "." + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-$" if value < 0 else "$") + digits + out
