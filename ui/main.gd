extends Control
## Tela principal: barra superior (data, caixa, tempo), abas de gestão à esquerda
## e, à direita, o que precisa de decisão e o log. Menu, confirmações, rodada seed
## e fim de jogo são janelas por cima.
##
## A interface é montada em código (ver UIKit). Cada aba é um GamePanel.

const PANELS := [
	["Painel", "res://ui/panels/dashboard_panel.gd"],
	["Mundo", "res://ui/panels/world_panel.gd"],
	["Pessoas", "res://ui/panels/people_panel.gd"],
	["Compute", "res://ui/panels/compute_panel.gd"],
	["Pesquisa", "res://ui/panels/research_panel.gd"],
	["Modelos", "res://ui/panels/models_panel.gd"],
	["Mercado", "res://ui/panels/market_panel.gd"],
	["Finanças", "res://ui/panels/finance_panel.gd"],
	["Estratégia", "res://ui/panels/strategy_panel.gd"],
	["Investidores", "res://ui/panels/investors_panel.gd"],
	["Glossário", "res://ui/panels/glossary_panel.gd"],
]

const SIDE_WIDTH := 340
## Largura de uma aba (1200 de conteúdo mais margens e rolagem). Se não sobra
## isso ao lado da coluna, ela passa a abrir por cima.
const TAB_WIDTH := 1240
const LOG_FILTERS := [["Tudo", []], ["Meu lab", ["error", "warning", "success", "info"]], ["Alertas", ["error", "warning"]], ["Rivais", ["rival"]]]
const LOG_MAX := 60
const PEND_MAX := 5
const SLOT := "slot1"

var _tabs: TabContainer
var _panels: Array[GamePanel] = []
var _dirty: Dictionary = {}  # índice da aba -> precisa de rebuild

var _brand: Label
var _date_label: Label
var _cash_label: Label
var _runway_label: Label
var _share_label: Label
var _speed_buttons: Array[Button] = []
var _auto_pause_button: Button
var _pause_button: Button
var _side: PanelContainer
var _side_button: Button
var _side_open := false  # só vale com a coluna por cima das abas
var _tabs_margin: MarginContainer
var _pend_title: Label
var _pend_list: VBoxContainer
var _pend_seen := ""  # evita refazer a lista quando nada mudou
var _pend_icons := {}
var _log_filter := 0
var _toast: Label
var _toast_timer: float = 0.0
var _notif_list: VBoxContainer
var _overlay: Control
var _overlay_closable := false
var _resume_after := false


func _ready() -> void:
	theme = UIKit.build_theme()
	_build_ui()
	Glossary.opener = open_glossary
	UIKit.confirmer = _show_confirm
	get_window().content_scale_factor = Preferencias.escala()
	get_viewport().size_changed.connect(_arrange_side)
	_arrange_side()
	EventBus.day_passed.connect(func(_d): _on_day())
	EventBus.paused_changed.connect(func(_p): _refresh_top())
	EventBus.speed_changed.connect(func(_s): _refresh_top())
	EventBus.game_started.connect(_on_game_started)
	EventBus.month_closed.connect(func(_r): _mark_all_dirty())
	EventBus.sim_changed.connect(_mark_all_dirty)
	EventBus.sim_notification.connect(_on_sim_notification)
	EventBus.game_over.connect(func(_i): _show_game_over())
	EventBus.notify.connect(_show_toast)
	EventBus.game_saved.connect(func(path, ok, msg): _show_toast(("Salvo em " + path) if ok else ("Erro ao salvar: " + msg), "info" if ok else "error"))
	EventBus.game_loaded.connect(func(path, ok, msg): _show_toast(("Carregado de " + path) if ok else ("Erro ao carregar: " + msg), "info" if ok else "error"))
	if GameState.data.has_errors():
		_show_toast("Erros nos dados do jogo:\n" + "\n".join(GameState.data.errors), "error")
	GameState.new_game()


## Solta as referências estáticas a esta tela.
func _exit_tree() -> void:
	Glossary.opener = Callable()
	UIKit.confirmer = Callable()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
	# Reconstrói só a aba visível; as outras esperam ficar visíveis.
	var current := _tabs.current_tab
	if _dirty.get(current, false):
		_dirty[current] = false
		_panels[current].rebuild()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var tab: int = event.keycode - KEY_F1
		if tab >= 0 and tab < _panels.size() and _overlay == null:
			_tabs.current_tab = tab
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			_on_escape()
			get_viewport().set_input_as_handled()
			return
		if _overlay != null:
			return
		match event.keycode:
			KEY_L:
				_toggle_side()
			KEY_SPACE:
				GameClock.toggle_pause()
			KEY_1, KEY_2, KEY_3:
				GameClock.set_speed(event.keycode - KEY_1)
			_:
				return
		get_viewport().set_input_as_handled()


# --- Montagem ---------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = UIKit.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := UIKit.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	root.add_child(_build_top_bar())

	_tabs_margin = MarginContainer.new()
	_tabs_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs_margin)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(_i): _dirty[_tabs.current_tab] = true)
	_tabs_margin.add_child(_tabs)
	for i in PANELS.size():
		var panel: GamePanel = load(PANELS[i][1]).new()
		panel.name = PANELS[i][0]
		_tabs.add_child(panel)
		_tabs.set_tab_title(i, "F%d %s" % [i + 1, UIKit.heading_text(PANELS[i][0])])
		_panels.append(panel)

	_side = PanelContainer.new()
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.anchor_bottom = 1.0
	_side.offset_left = -SIDE_WIDTH
	add_child(_side)
	var sbox := UIKit.vbox(6)
	_side.add_child(sbox)
	_pend_title = UIKit.heading("Precisa de você", 15)
	sbox.add_child(_pend_title)
	_pend_list = UIKit.vbox(6)
	sbox.add_child(_pend_list)
	sbox.add_child(HSeparator.new())
	var log_row := UIKit.hbox(6)
	log_row.add_child(UIKit.heading("Log de eventos", 15))
	log_row.add_child(UIKit.spacer())
	var filter_items := []
	for i in LOG_FILTERS.size():
		filter_items.append([LOG_FILTERS[i][0], i])
	var filter := UIKit.option(filter_items, 0, func(i): _log_filter = i; _rebuild_log())
	filter.focus_mode = Control.FOCUS_NONE
	filter.tooltip_text = "O que aparece no log"
	log_row.add_child(filter)
	sbox.add_child(log_row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_notif_list = UIKit.vbox(8)
	_notif_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_notif_list)
	sbox.add_child(scroll)

	_toast = UIKit.wrap("", 15, UIKit.TEXT)
	_toast.visible = false
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position.y -= 60
	_toast.custom_minimum_size.x = 600
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_toast)
	if UIKit.scanlines() > 0.0:
		add_child(_build_scanlines())


## Linhas de tela por cima de tudo, uma imagem de 1 x 4 px repetida.
func _build_scanlines() -> Control:
	var img := Image.create_empty(1, 4, false, Image.FORMAT_RGBA8)
	for y in 2:
		img.set_pixel(0, y, Color(0, 0, 0, UIKit.scanlines()))
	var r := TextureRect.new()
	r.texture = ImageTexture.create_from_image(img)
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 1
	return r


## Par "RÓTULO valor" da barra superior. Devolve o Label do valor.
func _top_stat(row: Container, caption: String, term_id: String = "") -> Label:
	var pair := UIKit.hbox(6)
	pair.add_child(UIKit.muted(UIKit.heading_text(caption), 13))
	var value := UIKit.label("", 16)
	pair.add_child(value)
	if term_id != "":
		Glossary.attach(value, term_id)
	row.add_child(pair)
	return value


func _build_top_bar() -> Control:
	var bar := PanelContainer.new()
	var row := UIKit.hbox(10)
	bar.add_child(row)
	_brand = UIKit.heading("SingulArity", 20)
	row.add_child(_brand)
	_date_label = _top_stat(row, "Data")
	_cash_label = _top_stat(row, "Caixa", "caixa")
	_runway_label = _top_stat(row, "Runway", "runway")
	_share_label = _top_stat(row, "Share", "market_share")
	row.add_child(UIKit.spacer())

	_pause_button = UIKit.button("Pausar", GameClock.toggle_pause, "Espaço")
	_pause_button.custom_minimum_size.x = 100
	row.add_child(_pause_button)
	for i in 3:
		var b := UIKit.button("%dx" % (i + 1), GameClock.set_speed.bind(i), "Tecla %d" % (i + 1))
		b.toggle_mode = true
		_speed_buttons.append(b)
		row.add_child(b)
	_auto_pause_button = UIKit.button("Auto-pausa", func(): GameState.sim.set_auto_pause(_auto_pause_button.button_pressed),
		"Para o relógio quando algo pede decisão: fim de treino e de avaliação, marcos históricos, labs novos, metas do board")
	_auto_pause_button.toggle_mode = true
	row.add_child(_auto_pause_button)
	row.add_child(VSeparator.new())
	row.add_child(UIKit.button("Salvar", func(): GameState.save_game(SLOT)))
	_side_button = UIKit.button("", _toggle_side, "Tecla L: abre e fecha as pendências e o log")
	row.add_child(_side_button)
	row.add_child(UIKit.button("Menu", _show_menu, "Esc: carregar, nova partida, tamanho da interface e atalhos"))
	# Sem foco nos botões, o Espaço sempre pausa em vez de repetir o último clique.
	for c in row.get_children():
		if c is Button:
			c.focus_mode = Control.FOCUS_NONE
	return bar


# --- Eventos ----------------------------------------------------------------------

func _on_new_game(seed_text: String = "") -> void:
	var text := seed_text.strip_edges()
	GameState.new_game(text.to_int() if text.is_valid_int() else -1)


## Há progresso a perder? Antes da rodada seed e depois do fim, não.
func _in_progress() -> bool:
	return GameState.has_game() and GameState.sim.state.is_funded() and not GameState.sim.state.is_game_over()


func _guard_progress(title: String, action: String, callback: Callable) -> void:
	if _in_progress():
		UIKit.confirm(title, "O que você jogou desde o último save se perde.", action, callback)
	else:
		callback.call()


func _on_escape() -> void:
	if _overlay == null:
		if not _side_docked() and _side_open:
			_toggle_side()
		else:
			_show_menu()
	elif _overlay_closable:
		_dismiss_overlay()


func _on_game_started(_loaded: bool) -> void:
	_close_overlay()
	_rebuild_log()
	_mark_all_dirty()
	_refresh_top()
	if GameState.sim.state.is_game_over():
		_show_game_over()
	elif not GameState.sim.state.is_funded():
		_show_funding()


## Troca para a aba Glossário já no termo pedido (botões "?" de qualquer aba).
func open_glossary(term_id: String) -> void:
	for i in _panels.size():
		if _panels[i].has_method("focus_term"):
			_tabs.current_tab = i
			_panels[i].focus_term(term_id)
			return


func _on_day() -> void:
	_refresh_top()
	_refresh_pending()
	_panels[_tabs.current_tab].refresh_live()


func _mark_all_dirty() -> void:
	for i in _panels.size():
		_dirty[i] = true
	_refresh_top()
	_refresh_pending()


func _on_sim_notification(entry: Dictionary) -> void:
	_add_notification(entry)
	_refresh_pending()
	# Diz por que o relógio parou: sem isso a pausa automática parece travamento.
	if entry.get("pause", false) and GameState.sim.state.auto_pause and GameState.sim.clock.paused:
		_show_toast("Relógio parado. %s" % entry.message, entry.level, 8.0)
	# Marcos que pedem decisão (fim de etapa do modelo etc.) mudam ações
	# disponíveis nos painéis: reconstrói para o jogador agir na hora.
	if entry.get("pause", false):
		_mark_all_dirty()


func _rebuild_log() -> void:
	UIKit.clear(_notif_list)
	for entry in GameState.sim.state.notifications:
		_add_notification(entry)
	if _notif_list.get_child_count() == 0:
		_notif_list.add_child(UIKit.muted("Nada por aqui ainda."))


func _add_notification(entry: Dictionary) -> void:
	var levels: Array = LOG_FILTERS[_log_filter][1]
	if not levels.is_empty() and not entry.level in levels:
		return
	if _notif_list.get_child_count() == 1 and _notif_list.get_child(0) is Label:
		UIKit.clear(_notif_list)  # sai o aviso de lista vazia
	var box := UIKit.hbox(6)
	box.add_child(UIKit.level_mark(entry.level, 13))
	var date := UIKit.muted(UIKit.date_br(entry.date).erase(6, 2), 12)  # 01/07/19
	date.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(date)
	# Quem dá a gravidade é o símbolo; o texto fica neutro para ler rápido.
	var message := UIKit.wrap(entry.message, 13, UIKit.MUTED if entry.level in ["info", "rival"] else UIKit.TEXT)
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.max_lines_visible = 3
	message.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	message.tooltip_text = Glossary.wrap_text(entry.message)
	message.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(message)
	_notif_list.add_child(box)
	_notif_list.move_child(box, 0)
	while _notif_list.get_child_count() > LOG_MAX:
		var oldest := _notif_list.get_child(_notif_list.get_child_count() - 1)
		_notif_list.remove_child(oldest)
		oldest.queue_free()


# --- Coluna da direita --------------------------------------------------------------

func _side_docked() -> bool:
	return get_viewport_rect().size.x >= TAB_WIDTH + SIDE_WIDTH


## Com espaço, a coluna fica fixa ao lado das abas; sem espaço (interface maior
## ou janela estreita), abre por cima delas pelo botão ou pela tecla L.
func _arrange_side() -> void:
	var docked := _side_docked()
	_tabs_margin.add_theme_constant_override("margin_right", SIDE_WIDTH if docked else 0)
	_side.visible = docked or _side_open
	_side.offset_top = _tabs_margin.position.y if _tabs_margin.position.y > 0 else 58.0
	# Na barra estreita, o nome do jogo cede lugar ao botão de pendências.
	_side_button.visible = not docked
	_brand.visible = docked
	_refresh_top()


func _toggle_side() -> void:
	if not _side_docked():
		_side_open = not _side_open
		_arrange_side()


## Lista de pendências, marcas nas abas e contador do botão.
func _refresh_pending() -> void:
	if not GameState.has_game():
		return
	var list := Pendencias.listar(GameState.sim)
	var seen := str(list)
	if seen == _pend_seen:
		return
	_pend_seen = seen
	_pend_title.text = "Precisa de você (%d)" % list.size() if not list.is_empty() else "Precisa de você"
	_side_button.text = "Pendências (%d)" % list.size()
	UIKit.clear(_pend_list)
	if list.is_empty():
		_pend_list.add_child(UIKit.wrap("Nada parado. Pode correr o tempo.", 13))
	for p in list.slice(0, PEND_MAX):
		_pend_list.add_child(_pending_row(p))
	if list.size() > PEND_MAX:
		_pend_list.add_child(UIKit.muted("e mais %d, marcadas nas abas" % (list.size() - PEND_MAX), 12))
	var worst := {}
	for p in list:
		if not worst.has(p.painel):  # a lista já vem da mais grave para a menos
			worst[p.painel] = p.nivel
	for i in PANELS.size():
		var level: String = worst.get(PANELS[i][0], "")
		# Sugestão não marca aba: marca em tudo deixa de ser sinal.
		_tabs.set_tab_icon(i, _pend_icon(level) if level in [Pendencias.URGENTE, Pendencias.ATENCAO] else null)


func _pending_row(p: Dictionary) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Abrir a aba %s" % p.painel
	b.pressed.connect(open_tab.bind(p.painel))
	var box := UIKit.hbox(8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(UIKit.level_mark(p.nivel))
	var texts := UIKit.vbox(0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_child(UIKit.wrap(p.texto, 14, UIKit.TEXT))
	if p.detalhe != "":
		texts.add_child(UIKit.wrap(p.detalhe, 12))
	box.add_child(texts)
	# Um Button não cresce com os filhos: a margem de dentro dita a altura dele.
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 5)
	margin.add_child(box)
	b.add_child(margin)
	margin.minimum_size_changed.connect(func(): b.custom_minimum_size.y = margin.get_combined_minimum_size().y)
	return b


## Losango para urgente, bola para atenção: a forma também diz o nível.
func _pend_icon(level: String) -> Texture2D:
	if not _pend_icons.has(level):
		var img := Image.create_empty(10, 10, false, Image.FORMAT_RGBA8)
		for y in 10:
			for x in 10:
				var d := Vector2(absf(x - 4.5), absf(y - 4.5))
				if (d.x + d.y if level == Pendencias.URGENTE else d.length()) <= (5.0 if level == Pendencias.URGENTE else 4.0):
					img.set_pixel(x, y, UIKit.LEVEL_COLORS[level])
		_pend_icons[level] = ImageTexture.create_from_image(img)
	return _pend_icons[level]


func open_tab(panel_name: String) -> void:
	for i in PANELS.size():
		if PANELS[i][0] == panel_name:
			_tabs.current_tab = i
	_side_open = false
	_arrange_side()


func _refresh_top() -> void:
	if not GameState.has_game():
		return
	var sim := GameState.sim
	var clock := sim.clock
	_date_label.text = UIKit.date_br(clock.date.to_iso())
	_cash_label.text = UIKit.money(sim.state.cash) if _side_docked() else UIKit.money_short(sim.state.cash)
	_cash_label.add_theme_color_override("font_color", UIKit.BAD if sim.state.cash < 0 else UIKit.TEXT)
	var runway := FinanceSystem.runway_months(sim)
	_runway_label.text = "sem queima" if runway < 0 else "%s m" % UIKit.num(runway)
	_share_label.text = UIKit.pct(sim.state.market_share)
	_pause_button.text = "▶ Seguir" if clock.paused else "Pausar"
	_pause_button.add_theme_color_override("font_color", UIKit.ACCENT if clock.paused else UIKit.TEXT)
	for i in _speed_buttons.size():
		_speed_buttons[i].button_pressed = (i == clock.speed_index and not clock.paused)
	_auto_pause_button.set_pressed_no_signal(sim.state.auto_pause)


func _show_toast(message: String, level: String, seconds: float = 4.0) -> void:
	_toast.text = message
	var color: Color = UIKit.LEVEL_COLORS.get(level, UIKit.TEXT)
	_toast.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, color, 12))
	_toast.visible = true
	_toast_timer = seconds
	_toast.move_to_front()


# --- Janelas ----------------------------------------------------------------------

## `closable`: Esc fecha. Quem fecha sem decidir volta ao ritmo de antes.
func _open_overlay(width: float = 760, closable: bool = false) -> VBoxContainer:
	var was_running := not GameClock.is_paused() or (_overlay != null and _resume_after)
	_close_overlay()
	_overlay_closable = closable
	_resume_after = was_running and closable
	GameClock.set_paused(true)
	_overlay = ColorRect.new()
	(_overlay as ColorRect).color = UIKit.OVERLAY
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var box := UIKit.card()
	box.get_parent().custom_minimum_size.x = width
	center.add_child(box.get_parent())
	return box


func _close_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


func _dismiss_overlay() -> void:
	var resume := _resume_after
	_close_overlay()
	if resume:
		GameClock.set_paused(false)


func _show_confirm(title: String, text: String, action: String, callback: Callable) -> void:
	var box := _open_overlay(560, true)
	box.add_child(UIKit.heading(title, 20))
	box.add_child(UIKit.wrap(text, 15, UIKit.TEXT))
	var row := UIKit.hbox(12)
	row.add_child(UIKit.spacer())
	row.add_child(UIKit.button("Voltar", _dismiss_overlay, "Esc"))
	var go := UIKit.button(action, func():
		_dismiss_overlay()
		callback.call())
	go.add_theme_color_override("font_color", UIKit.BAD)
	row.add_child(go)
	box.add_child(row)


func _show_menu() -> void:
	var box := _open_overlay(560, true)
	box.add_child(UIKit.heading("Menu", 24))
	box.add_child(UIKit.button("Continuar", _dismiss_overlay, "Esc"))
	box.add_child(UIKit.button("Salvar", func(): GameState.save_game(SLOT)))
	var load_button := UIKit.button("Carregar", _guard_progress.bind("Carregar o último save?", "Carregar", GameState.load_game.bind(SLOT)))
	load_button.disabled = not _has_save()
	box.add_child(load_button)
	var new_row := UIKit.hbox(8)
	var seed_input := LineEdit.new()
	seed_input.placeholder_text = "seed (vazio = aleatória)"
	seed_input.tooltip_text = "Número da partida: a mesma seed repete os mesmos sorteios"
	seed_input.custom_minimum_size.x = 240
	var new_button := UIKit.button("Nova partida", func():
		var text := seed_input.text
		_guard_progress("Começar outra partida?", "Nova partida", _on_new_game.bind(text)))
	new_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_row.add_child(new_button)
	new_row.add_child(seed_input)
	box.add_child(new_row)
	box.add_child(HSeparator.new())
	var size_row := UIKit.hbox(8)
	size_row.add_child(UIKit.label("Tamanho da interface"))
	size_row.add_child(UIKit.spacer())
	for v in Preferencias.ESCALAS:
		var b := UIKit.button("%d%%" % roundi(v * 100), _set_ui_scale.bind(v))
		b.toggle_mode = true
		b.set_pressed_no_signal(is_equal_approx(v, get_window().content_scale_factor))
		size_row.add_child(b)
	box.add_child(size_row)
	box.add_child(UIKit.wrap("Acima de 100%, as pendências e o log saem do lado e abrem pela tecla L.", 13))
	box.add_child(HSeparator.new())
	box.add_child(UIKit.wrap("Espaço pausa · 1, 2 e 3 mudam a velocidade · F1 a F11 trocam de aba · Esc abre e fecha este menu", 13))
	box.add_child(UIKit.button("Abrir a pasta dos CSVs", func(): OS.shell_open(Telemetry.folder_absolute_path()), "Telemetria da partida, uma linha por mês"))


func _has_save() -> bool:
	return FileAccess.file_exists(SaveSystem.slot_path(SLOT))


func _set_ui_scale(value: float) -> void:
	Preferencias.gravar("escala", value)
	get_window().content_scale_factor = value
	_side_open = false
	_arrange_side()
	_show_menu()


func _show_funding() -> void:
	var sim := GameState.sim
	var box := _open_overlay(900)
	box.add_child(UIKit.heading("Rodada seed", 26))
	box.add_child(UIKit.wrap("Janeiro de 2017. Você tem %s no banco e uma ideia: modelos de linguagem vão mudar tudo. Escolha quem financia o começo do %s. Não há resposta certa: menos diluição significa menos dinheiro para errar." % [
		UIKit.money(sim.state.cash), sim.state.company_name], 15, UIKit.TEXT))
	var row := UIKit.hbox(12)
	for offer in sim.data.get_all("funding_offer"):
		var c := UIKit.card(offer.name)
		c.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(UIKit.label(UIKit.money(offer.amount), 24))
		c.add_child(Glossary.attach(UIKit.label("por %s da empresa" % UIKit.pct(float(offer.equity), 0), 15), "diluicao"))
		if float(offer.compute_credit) > 0:
			c.add_child(Glossary.attach(UIKit.label("+ %s em créditos de nuvem" % UIKit.money(offer.compute_credit), 14, UIKit.GOOD), "creditos_nuvem"))
		c.add_child(UIKit.wrap(offer.get("description", ""), 13))
		c.add_child(UIKit.button("Aceitar", func():
			if UIKit.act(GameState.sim.accept_funding(offer.id)):
				_close_overlay()))
		row.add_child(c.get_parent())
	box.add_child(row)
	box.add_child(UIKit.wrap("Depois, siga a lista \"Precisa de você\", à direita: cada item abre a aba certa. Passe o mouse num termo, ou clique no ?, para ver o que ele significa.", 13))
	if _has_save():
		box.add_child(UIKit.button("Carregar a partida salva", GameState.load_game.bind(SLOT)))


func _show_game_over() -> void:
	var sim := GameState.sim
	var s := sim.state
	var box := _open_overlay(640)
	box.add_child(UIKit.heading(s.game_over.get("title", "Fim de jogo"), 28, UIKit.BAD))
	box.add_child(UIKit.wrap(s.game_over.get("message", ""), 15, UIKit.TEXT))
	var best := {}
	for m in s.models:
		if best.is_empty() or m.capability > best.capability:
			best = m
	var peak_share := 0.0
	for v in s.share_history.get("player", []):
		peak_share = maxf(peak_share, v)
	var revenue := 0
	for row in s.statements:
		revenue += int(row.revenue)
	var lines := [
		"Duração: %d meses (até %s)" % [sim.clock.months_elapsed(), UIKit.date_br(s.game_over.get("date", ""))],
		"Melhor modelo: %s" % ("%s, capacidade %s" % [best.name, UIKit.num(best.capability)] if not best.is_empty() else "nenhum"),
		"Maior market share: %s" % UIKit.pct(peak_share),
		"Receita acumulada: %s" % UIKit.money(revenue),
		"Técnicas pesquisadas: %d" % s.researched.size(),
	]
	for l in lines:
		box.add_child(UIKit.label(l, 15))
	var row := UIKit.hbox(12)
	row.add_child(UIKit.button("Nova partida", _on_new_game.bind("")))
	row.add_child(UIKit.button("Ver a partida", _close_overlay, "Fecha esta janela; a partida fica parada"))
	box.add_child(row)
