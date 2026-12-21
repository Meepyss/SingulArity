extends Control
## Tela principal da Fase 1: barra superior (data, caixa, tempo, save), abas de
## gestão à esquerda e notificações à direita. Janelas de rodada seed e de fim
## de jogo aparecem por cima.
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

var _tabs: TabContainer
var _panels: Array[GamePanel] = []
var _dirty: Dictionary = {}  # índice da aba -> precisa de rebuild

var _date_label: Label
var _cash_label: Label
var _runway_label: Label
var _share_label: Label
var _speed_buttons: Array[Button] = []
var _auto_pause_button: Button
var _pause_button: Button
var _seed_input: LineEdit
var _toast: Label
var _toast_timer: float = 0.0
var _notif_list: VBoxContainer
var _overlay: Control


func _ready() -> void:
	theme = UIKit.build_theme()
	_build_ui()
	Glossary.opener = open_glossary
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
		match event.keycode:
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

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(_i): _dirty[_tabs.current_tab] = true)
	split.add_child(_tabs)
	for i in PANELS.size():
		var panel: GamePanel = load(PANELS[i][1]).new()
		panel.name = PANELS[i][0]
		_tabs.add_child(panel)
		_tabs.set_tab_title(i, "F%d %s" % [i + 1, UIKit.heading_text(PANELS[i][0])])
		_panels.append(panel)

	var side := PanelContainer.new()
	side.custom_minimum_size.x = 340
	var sbox := UIKit.vbox(6)
	side.add_child(sbox)
	sbox.add_child(UIKit.heading("Log de eventos", 15))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_notif_list = UIKit.vbox(8)
	_notif_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_notif_list)
	sbox.add_child(scroll)
	split.add_child(side)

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
	row.add_child(UIKit.heading("SingulArity", 20))
	_date_label = _top_stat(row, "Data")
	_cash_label = _top_stat(row, "Caixa", "caixa")
	_runway_label = _top_stat(row, "Runway", "runway")
	_share_label = _top_stat(row, "Share", "market_share")
	row.add_child(UIKit.spacer())

	_pause_button = UIKit.button("Pausar", GameClock.toggle_pause, "Espaço")
	_pause_button.custom_minimum_size.x = 84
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
	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "seed"
	_seed_input.tooltip_text = "Número da partida: a mesma seed repete os mesmos sorteios. Vazio = aleatória"
	_seed_input.custom_minimum_size.x = 90
	row.add_child(_seed_input)
	row.add_child(UIKit.button("Novo", _on_new_game, "Começa outra partida"))
	row.add_child(UIKit.button("Salvar", func(): GameState.save_game("slot1")))
	row.add_child(UIKit.button("Carregar", func(): GameState.load_game("slot1")))
	row.add_child(UIKit.button("CSVs", func(): OS.shell_open(Telemetry.folder_absolute_path()), "Abre a pasta dos CSVs de telemetria"))
	return bar


# --- Eventos ----------------------------------------------------------------------

func _on_new_game() -> void:
	var text := _seed_input.text.strip_edges()
	GameState.new_game(text.to_int() if text.is_valid_int() else -1)


func _on_game_started(_loaded: bool) -> void:
	_close_overlay()
	UIKit.clear(_notif_list)
	for entry in GameState.sim.state.notifications:
		_add_notification(entry)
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
	_panels[_tabs.current_tab].refresh_live()


func _mark_all_dirty() -> void:
	for i in _panels.size():
		_dirty[i] = true
	_refresh_top()


func _on_sim_notification(entry: Dictionary) -> void:
	_add_notification(entry)
	# Marcos que pedem decisão (fim de etapa do modelo etc.) mudam ações
	# disponíveis nos painéis: reconstrói para o jogador agir na hora.
	if entry.get("pause", false):
		_mark_all_dirty()


func _add_notification(entry: Dictionary) -> void:
	var box := UIKit.hbox(8)
	var date := UIKit.muted(UIKit.date_br(entry.date).erase(6, 2), 12)  # 01/07/19
	date.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(date)
	var message := UIKit.wrap(entry.message, 13, UIKit.LEVEL_COLORS.get(entry.level, UIKit.TEXT))
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(message)
	_notif_list.add_child(box)
	_notif_list.move_child(box, 0)
	while _notif_list.get_child_count() > 60:
		_notif_list.get_child(_notif_list.get_child_count() - 1).queue_free()
		_notif_list.remove_child(_notif_list.get_child(_notif_list.get_child_count() - 1))


func _refresh_top() -> void:
	if not GameState.has_game():
		return
	var sim := GameState.sim
	var clock := sim.clock
	_date_label.text = UIKit.date_br(clock.date.to_iso())
	_cash_label.text = UIKit.money(sim.state.cash)
	_cash_label.add_theme_color_override("font_color", UIKit.BAD if sim.state.cash < 0 else UIKit.TEXT)
	var runway := FinanceSystem.runway_months(sim)
	_runway_label.text = "sem queima" if runway < 0 else "%s m" % UIKit.num(runway)
	_share_label.text = UIKit.pct(sim.state.market_share)
	_pause_button.text = "Seguir" if clock.paused else "Pausar"
	for i in _speed_buttons.size():
		_speed_buttons[i].button_pressed = (i == clock.speed_index and not clock.paused)
	_auto_pause_button.set_pressed_no_signal(sim.state.auto_pause)


func _show_toast(message: String, level: String) -> void:
	_toast.text = message
	var color: Color = UIKit.LEVEL_COLORS.get(level, UIKit.TEXT)
	_toast.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, color, 12))
	_toast.visible = true
	_toast_timer = 4.0


# --- Janelas ----------------------------------------------------------------------

func _open_overlay(width: float = 760) -> VBoxContainer:
	_close_overlay()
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
	box.add_child(UIKit.wrap("Depois: contrate na aba Pessoas, alugue GPUs em Compute, escolha pesquisas e treine o primeiro modelo. Espaço pausa; teclas 1, 2 e 3 mudam a velocidade; F1 a F11 trocam de aba. Passe o mouse sobre um termo para ver o que ele significa; nas abas, o ? ao lado abre a explicação completa na aba Glossário.", 13))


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
	row.add_child(UIKit.button("Novo jogo", _on_new_game))
	row.add_child(UIKit.button("Ver a partida", _close_overlay, "Fecha esta janela; a partida fica parada"))
	box.add_child(row)
