extends Control
## Tela do jogo: o campus 3D ocupa tudo e a interface fica por cima dele.
##
## - Barra no topo (data, caixa, tempo) e dock embaixo, sempre à vista.
## - Plaquinhas presas aos lugares do campus (ver Etiquetas).
## - Cards nos cantos: "Precisa de você", placar dos labs, log e a pessoa clicada.
## - Abas de gestão (GamePanel) em janelas, uma por vez. Menu, confirmações,
##   rodada seed e fim de jogo param o tempo e ficam por cima de tudo.
##
## A interface é montada em código (ver UIKit).

const PANELS := [
	["Painel", "res://ui/panels/dashboard_panel.gd", "painel"],
	["Mundo", "res://ui/panels/world_panel.gd", "mundo"],
	["Pessoas", "res://ui/panels/people_panel.gd", "pessoas"],
	["Compute", "res://ui/panels/compute_panel.gd", "compute"],
	["Pesquisa", "res://ui/panels/research_panel.gd", "pesquisa"],
	["Modelos", "res://ui/panels/models_panel.gd", "modelos"],
	["Produtos", "res://ui/panels/products_panel.gd", "produtos"],
	["Mercado", "res://ui/panels/market_panel.gd", "mercado"],
	["Finanças", "res://ui/panels/finance_panel.gd", "financas"],
	["Estratégia", "res://ui/panels/strategy_panel.gd", "estrategia"],
	["Investidores", "res://ui/panels/investors_panel.gd", "invest"],
	["Fundador", "res://ui/panels/founder_panel.gd", "fundador"],
	["Conquistas", "res://ui/panels/achievements_panel.gd", "conquistas"],
	["Glossário", "res://ui/panels/glossary_panel.gd", "gloss"],
]
## Cards do canto: [nome, nome curto, ícone, canto (0 a 1), aberto no começo].
const CARDS := [
	["Precisa de você", "Avisos", "avisos", Vector2(1, 0), true],
	["Placar", "Placar", "placar", Vector2(0, 1), true],
	["Log de eventos", "Log", "log", Vector2(1, 1), false],
]
const PESSOA := "Pessoa"
const CONSTRUIR := Pendencias.CONSTRUIR

const MARGEM := 12.0
const CARD_WIDTH := 316.0
const LOG_HEIGHT := 240.0
## Largura em que as abas foram desenhadas: 1200 de conteúdo, margens e rolagem.
const TAM_PAINEL := Vector2(1264, 760)
const ARRASTO_MIN := 6.0  # abaixo disso, soltar o botão conta como clique
const LOG_FILTERS := [["Tudo", []], ["Meu lab", ["error", "warning", "success", "info"]], ["Alertas", ["error", "warning"]], ["Rivais", ["rival"]]]
const LOG_MAX := 60
const PEND_MAX := 5

var campus: Campus
var _audio := Sonorizacao.new()

var _panels: Array[GamePanel] = []
var _dirty: Dictionary = {}  # nome da janela -> precisa refazer
var _janelas: Dictionary = {}  # nome -> Janela
var _cards: Control   # camada dos cards; some enquanto há aba aberta
var _abas: Control    # camada das abas
var _camada_obra: Control  # a barra de Construir, no lugar do dock
var _etiquetas: Etiquetas
var _tutorial: Tutorial
var _barra: PanelContainer
var _dock: Dock
var _mapa: PanelContainer  # troca entre o campus e os terrenos do lab
var _agarrado := ""   # móvel sob o botão apertado; vira arrasto se o mouse andar
var _levando := false # arrastando um móvel com o botão apertado
var _obra_mudou := false  # entrou ou saiu da obra: a câmera desliza até o novo enquadramento
var _niveis: Dictionary = {}  # aba -> pior pendência
var _pessoa_id := ""

var _date_label: Label
var _hora_label: Label
var _cash_label: Label
var _runway_label: Label
var _share_label: Label
var _assets_label: Label
var _speed_buttons: Array[Button] = []
var _auto_pause_button: Button
var _pause_button: Button
var _pend_list: VBoxContainer
var _pend_seen := ""  # evita refazer a lista quando nada mudou
var _placar: VBoxContainer
var _pessoa: VBoxContainer
var _construir: Construir
var _na_mao: Label                 # preço ou alcance do que está na mão, junto do cursor
var _placar_antes := true  # o placar volta como estava quando a obra acaba
var _log_filter := 0
var _notif_list: VBoxContainer
var _aviso: AvisoConquista
var _adiadas: Dictionary = {}  # histórias que já abriram sozinhas nesta sessão
var _novas: Array = []  # conquistas que entraram na coleção nesta sessão da partida
var _toast: Label
var _toast_timer: float = 0.0
var _overlay: Control
var _overlay_closable := false
var _slot: String = SaveSystem.SLOTS[0]  # onde a partida atual salva
var _novo := {}  # rascunho da partida nova: {mundo, fundador}, para ir e voltar entre os passos
var _resume_after := false
var _retomar_obra := false  # a construção parou o relógio, e sair dela o solta
var _com_tutorial := false  # a partida que vai começar pediu o tutorial
var _clique := Vector2.INF  # onde o botão desceu, enquanto não vira arrasto
var _arrastando := false
var _arrumar_pendente := true


func _ready() -> void:
	theme = UIKit.build_theme()
	add_child(_audio)
	UIKit.button_sound = _audio.cue.bind(Sonorizacao.Cue.TAP)
	_build_ui()
	Glossary.opener = open_glossary
	GamePanel.abridor = abrir
	Lugares.viajante = visitar
	UIKit.confirmer = _show_confirm
	CriacaoFundador.abridor = _show_founder
	EditorLogo.abridor = _show_logo_editor
	Historia.abridor = _abrir_historia
	Mudanca.abridor = _show_mudanca
	get_window().content_scale_factor = Preferencias.escala()
	Preferencias.aplicar_tela()
	get_viewport().size_changed.connect(func(): _arrumar_pendente = true)
	EventBus.day_passed.connect(func(_d): _on_day())
	EventBus.paused_changed.connect(func(paused):
		_audio.set_running(not paused)
		_retomar_obra = false  # o jogador mexeu na pausa durante a obra: vale a escolha dele
		_refresh_top()
		_tutorial.conferir())
	EventBus.speed_changed.connect(func(_s):
		_refresh_top()
		_tutorial.conferir())
	EventBus.game_started.connect(_on_game_started)
	EventBus.month_closed.connect(func(_r): _mark_all_dirty())
	EventBus.sim_changed.connect(_mark_all_dirty)
	EventBus.sim_notification.connect(_on_sim_notification)
	EventBus.achieved.connect(_on_achieved)
	EventBus.launched.connect(_on_launched)
	EventBus.scenario_ended.connect(_on_scenario_ended)
	EventBus.game_over.connect(func(_i):
		_audio.cue(Sonorizacao.Cue.END)
		_show_game_over())
	EventBus.notify.connect(_show_toast)
	EventBus.game_saved.connect(func(path, ok, msg): _show_toast(("Salvo em " + path) if ok else ("Erro ao salvar: " + msg), "info" if ok else "error"))
	EventBus.game_loaded.connect(func(path, ok, msg): _show_toast(("Carregado de " + path) if ok else ("Erro ao carregar: " + msg), "info" if ok else "error"))
	if GameState.data.has_errors():
		_show_toast("Erros nos dados do jogo:\n" + "\n".join(GameState.data.errors), "error")
	# Atrás do menu fica o campus do último save; sem save, a garagem vazia.
	var recente := SaveSystem.latest_slot()
	if recente == "" or not GameState.load_game(recente):
		GameState.new_game()
	else:
		_toast.visible = false
	_abrir_menu_inicial()


## Solta as referências estáticas a esta tela.
func _exit_tree() -> void:
	Glossary.opener = Callable()
	GamePanel.abridor = Callable()
	Lugares.viajante = Callable()
	UIKit.confirmer = Callable()
	UIKit.button_sound = Callable()
	CriacaoFundador.abridor = Callable()
	EditorLogo.abridor = Callable()
	Historia.abridor = Callable()
	Mudanca.abridor = Callable()
	Icones.limpar()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
	if _arrumar_pendente:
		_arrumar_pendente = false
		_arrumar()
	# Reconstrói só o que está à vista; o resto espera a janela abrir.
	for nome in _dirty.keys():
		if _janelas[nome].visible:
			_dirty.erase(nome)
			_refazer(nome)
	_atualizar_mundo()
	_atualizar_hora()
	_mostrar_historias()


## Plaquinhas e nome da pessoa seguem a câmera a cada quadro.
func _atualizar_mundo() -> void:
	var livre := _area()
	var com_dica: bool = GameState.has_game() and _overlay == null and get_viewport().gui_get_hovered_control() == null
	Etiquetas.escrever(_na_mao, campus.dica_da_mao() if com_dica else "", campus.lugar_da_dica())
	_etiquetas.visible = _overlay == null and _painel_aberto() == "" and not campus.obra
	campus.clicavel = _mundo_clicavel()
	if not _etiquetas.visible or not GameState.has_game():
		campus.pensamentos.com_texto = {}
		Input.set_default_cursor_shape(_cursor_da_obra() if campus.obra and com_dica else (Input.CURSOR_DRAG if _arrastando else Input.CURSOR_ARROW))
		return
	var ocupados := _janelas.values().filter(func(j): return j.is_visible_in_tree()).map(func(j): return Rect2(j.position, j.size))
	_etiquetas.posicionar(campus, livre, ocupados)
	var quem := campus.apontada if campus.apontada != "" else _pessoa_id
	var e := _achar_pessoa(quem)
	var fazendo := campus.fazendo(quem)
	_etiquetas.nomear(("★ " if e.get("star", false) else "") + str(e.get("name", "")) + (" · " + fazendo if fazendo != "" else ""), campus.cabeca_na_tela(quem))
	_etiquetas.pensar(campus, quem, livre)
	var em_algo: bool = campus.apontada != "" or not campus.zona_apontada.is_empty()
	Input.set_default_cursor_shape(Input.CURSOR_DRAG if _arrastando else (Input.CURSOR_POINTING_HAND if em_algo else Input.CURSOR_ARROW))


func _cursor_da_obra() -> Input.CursorShape:
	if campus.marcando_sala():
		return Input.CURSOR_CROSS
	if campus.construindo():
		return Input.CURSOR_DRAG if campus.previa().erro == "" else Input.CURSOR_FORBIDDEN
	if _arrastando:
		return Input.CURSOR_DRAG
	return Input.CURSOR_POINTING_HAND if campus.movel_apontado != "" or campus.sala_apontada != "" else Input.CURSOR_ARROW


func _achar_pessoa(id: String) -> Dictionary:
	if id == "":
		return {}
	if id == PlantaCampus.FUNDADOR:
		return GameState.sim.state.founder
	var e := GameState.sim.state.find_by_id(GameState.sim.state.employees, id)
	return e if not e.is_empty() else GameState.sim.state.find_by_id(GameState.sim.state.candidates, id)


# --- Entrada ----------------------------------------------------------------------

## Só chega aqui o que nenhum botão ou janela usou: é o mundo.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		if _overlay == null:
			_mouse_no_mundo(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		if _tecla(event.keycode):
			get_viewport().set_input_as_handled()


## Com uma aba ou janela por cima, o que está no campus não responde ao mouse; só
## a câmera. Os cards dos cantos e Construir, que se usa clicando no chão, não travam.
func _mundo_clicavel() -> bool:
	return _overlay == null and _painel_aberto() == ""


func _mouse_no_mundo(event: InputEventMouse) -> void:
	campus.cursor = event.position
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					campus.camera.aproximar(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_clique = event.position
					if event.button_index == MOUSE_BUTTON_LEFT and _mundo_clicavel():
						if campus.marcando_sala():
							campus.comecar_sala()
						elif campus.obra and not campus.construindo():
							_agarrado = campus.movel_em(event.position)
				else:
					if _levando:
						# Arrastou o móvel: soltar o botão é soltar o móvel.
						_colocar(event.position)
					elif _clique != Vector2.INF and not _arrastando:
						if event.button_index == MOUSE_BUTTON_LEFT and _mundo_clicavel():
							if campus.marcando_sala():
								# Soltar na mesma célula deixa a quina marcada: dá para arrastar
								# ou clicar nas duas pontas.
								if campus.sala_marcada():
									_colocar(event.position)
							elif campus.construindo():
								_colocar(event.position)
							else:
								campus.clicar(event.position)
						elif event.button_index == MOUSE_BUTTON_RIGHT and campus.construindo():
							_devolver()
					_clique = Vector2.INF
					_arrastando = false
					_agarrado = ""
					_levando = false
	elif event is InputEventMouseMotion and _clique != Vector2.INF:
		if event.button_mask == 0:  # soltou em cima de uma janela
			_clique = Vector2.INF
			_arrastando = false
			_agarrado = ""
			_levando = false
		elif _levando:
			pass  # o móvel segue o cursor; a câmera fica
		elif _agarrado != "" and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if event.position.distance_to(_clique) > ARRASTO_MIN:
				_levando = true
				# Preso no ponto em que o jogador apertou, não onde o cursor já está.
				campus.cursor = _clique
				_pegar(_agarrado)
				campus.cursor = event.position
		elif campus.marcando_sala() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			pass  # o arrasto marca a sala, não move a câmera
		elif _arrastando or event.position.distance_to(_clique) > ARRASTO_MIN:
			_arrastando = true
			campus.camera.arrastar(event.relative)


func _tecla(tecla: Key) -> bool:
	if tecla == KEY_ESCAPE:
		_on_escape()
		return true
	if _overlay != null:
		return false
	if tecla == KEY_Z and Input.is_key_pressed(KEY_CTRL):
		_construir.desfazer()
		return true
	var aba: int = tecla - KEY_F1
	if aba >= 0 and aba < mini(PANELS.size(), 12):
		alternar(PANELS[aba][0])
		return true
	match tecla:
		KEY_B:
			alternar(CONSTRUIR)
		KEY_R:
			if not campus.obra:
				return false
			if campus.construindo():
				campus.girar_previa()
			else:
				_construir.girar_escolhido()
			_audio.cue(Sonorizacao.Cue.TAP)
		KEY_DELETE, KEY_BACKSPACE:
			if not campus.obra:
				return false
			_construir.vender_escolhido()
		KEY_L:
			alternar("Log de eventos")
		KEY_Q:
			campus.camera.girar(-1)
		KEY_E:
			campus.camera.girar(1)
		KEY_C:
			campus.enquadrar(_area_do_mundo())
		KEY_SPACE:
			GameClock.toggle_pause()
		KEY_1, KEY_2, KEY_3:
			GameClock.set_speed(tecla - KEY_1)
		_:
			return false
	return true


func _on_campus_clicou(pessoa: String, zona: Dictionary) -> void:
	if pessoa != "":
		_pessoa_id = pessoa
		campus.selecionada = pessoa
		abrir(PESSOA)
	else:
		if zona.painel == CONSTRUIR:
			_construir._trocar_aba("predio")
		abrir(zona.painel)


## Na obra, o clique põe o móvel na mão. Fora dela, só entra na obra com ele
## escolhido: um clique perdido no campus não pode tirar nada do lugar.
func _on_campus_clicou_movel(id: String) -> void:
	if campus.obra:
		_pegar(id)
		return
	_construir.escolher_movel(id)
	abrir(CONSTRUIR)


func _on_campus_clicou_sala(id: String) -> void:
	_construir.escolher_sala(id)
	abrir(CONSTRUIR)


func _pegar(id: String) -> void:
	_construir.pegar_movel(id)
	_audio.cue(Sonorizacao.Cue.TAP)


## Larga o que está na mão: a compra some e o móvel volta para onde estava.
func _devolver() -> void:
	campus.soltar()
	_construir.refazer()
	_audio.cue(Sonorizacao.Cue.CLOSE)


## Clique com um item na mão: compra ou muda de lugar.
func _colocar(tela: Vector2) -> void:
	var feito := _construir.colocar()
	if feito.erro != "":
		if campus.construindo() and not campus.marcando_sala():
			campus.recusar()
			_audio.cue(Sonorizacao.Cue.ALERT)
		else:
			_show_toast(feito.erro, "warning")
		return
	_audio.cue(Sonorizacao.Cue.PLACE)
	var pulse := Centelha.new()
	pulse.position = tela
	add_child(pulse)
	if feito.preco > 0:
		_etiquetas.flutuar("-%s" % UIKit.money(feito.preco), UIKit.ACCENT, tela)


# --- Montagem ---------------------------------------------------------------------

func _build_ui() -> void:
	# Sem isto a tela cheia engoliria os cliques antes de chegarem ao mundo.
	mouse_filter = MOUSE_FILTER_IGNORE
	get_viewport().msaa_3d = Viewport.MSAA_4X
	campus = Campus.new()
	add_child(campus)
	campus.clicou.connect(_on_campus_clicou)
	campus.clicou_movel.connect(_on_campus_clicou_movel)
	campus.clicou_sala.connect(_on_campus_clicou_sala)
	campus.clicou_vazio.connect(func(): _construir.limpar_escolha())

	_etiquetas = Etiquetas.new()
	_etiquetas.ao_abrir = abrir
	add_child(_etiquetas)
	_na_mao = Etiquetas.rotulo()
	add_child(_na_mao)
	_cards = _nova_camada()
	_abas = _nova_camada()
	_camada_obra = _nova_camada()
	_barra = _build_top_bar()
	add_child(_barra)
	_mapa = PanelContainer.new()
	_mapa.add_theme_stylebox_override("panel", Janela.moldura())
	_mapa.add_child(UIKit.hbox(5))
	_mapa.visible = false
	add_child(_mapa)
	_dock = Dock.new(PANELS, CARDS, alternar, abrir)
	add_child(_dock)
	_abas.add_child(_dock.tira)
	_aviso = AvisoConquista.new()
	_aviso.exibida.connect(_audio.cue.bind(Sonorizacao.Cue.AWARD))
	_aviso.clicado.connect(func():
		if _overlay == null:
			abrir("Conquistas"))
	add_child(_aviso)

	for p in PANELS:
		var corpo := _nova_janela(p[0], p[2], true)
		var panel: GamePanel = load(p[1]).new()
		panel.name = p[0]
		panel.size_flags_vertical = SIZE_EXPAND_FILL
		corpo.add_child(panel)
		_panels.append(panel)
		_janelas[p[0]].item_rect_changed.connect(_encostar_tira)
	_pend_list = _novo_card(CARDS[0][0], CARDS[0][2])
	_placar = _novo_card(CARDS[1][0], CARDS[1][2])
	_build_log(_novo_card(CARDS[2][0], CARDS[2][2]))
	_pessoa = _novo_card(PESSOA, "pessoas")
	_construir = Construir.new(campus)
	_nova_janela(CONSTRUIR, "construir").add_child(_construir)
	_janelas[CONSTRUIR].fixar(_construir.barra, _construir.sair)
	_construir.trocou_aba.connect(func():
		# Datacenter e escritório são lugares diferentes: a câmera vai junto.
		_mostrar_mapa()
		_arrumar_pendente = true
		_obra_mudou = true)
	_construir.sair.pressed.connect(_janelas[CONSTRUIR].fechar)
	_janelas[CONSTRUIR].reparent(_camada_obra, false)
	_janelas[CONSTRUIR].minimum_size_changed.connect(func(): _arrumar_pendente = true)
	for c in CARDS:
		_janelas[c[0]].visible = c[4]
	_marcar_dock()

	_tutorial = Tutorial.new(self)
	add_child(_tutorial)

	_toast = UIKit.wrap("", 14, UIKit.TEXT)
	_toast.visible = false
	_toast.custom_minimum_size.x = 600
	_toast.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_toast)


func _nova_camada() -> Control:
	var c := Control.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _nova_janela(nome: String, icone: String, redimensiona: bool = false) -> VBoxContainer:
	var j := Janela.new(nome, icone, redimensiona)
	j.visible = false
	j.fechada.connect(_ao_fechar.bind(nome))
	if GameState.data.get_all("tab_guide").any(func(g): return str(g.id).get_slice("/", 0) == nome):
		j.com_ajuda(_show_guide.bind(nome))
	(_abas if redimensiona else _cards).add_child(j)
	_janelas[nome] = j
	return j.corpo


func _novo_card(nome: String, icone: String) -> VBoxContainer:
	var corpo := _nova_janela(nome, icone)
	corpo.custom_minimum_size.x = CARD_WIDTH - 26.0
	# O card muda de altura com o conteúdo e continua encostado no canto dele.
	corpo.minimum_size_changed.connect(func(): _arrumar_pendente = true)
	return corpo


func _build_log(caixa: VBoxContainer) -> void:
	var filter_items := []
	for i in LOG_FILTERS.size():
		filter_items.append([LOG_FILTERS[i][0], i])
	var filter := UIKit.option(filter_items, 0, func(i): _log_filter = i; _rebuild_log())
	filter.focus_mode = Control.FOCUS_NONE
	filter.tooltip_text = "O que aparece no log"
	caixa.add_child(filter)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = LOG_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_notif_list = UIKit.vbox(8)
	_notif_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_notif_list)
	caixa.add_child(scroll)


## Rótulo pequeno com o valor embaixo, na barra superior. Devolve o Label do valor.
func _top_stat(row: Container, caption: String, term_id: String = "") -> Label:
	var pair := UIKit.vbox(-2)
	pair.alignment = BoxContainer.ALIGNMENT_CENTER
	pair.add_child(UIKit.muted(UIKit.heading_text(caption), 12))
	var value := UIKit.label("", 16)
	value.add_theme_font_override("font", UIKit.number_font)
	pair.add_child(value)
	if term_id != "":
		Glossary.attach(value, term_id)
	row.add_child(pair)
	return value


func _build_top_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Janela.moldura())
	var row := UIKit.hbox(16)
	bar.add_child(row)
	_date_label = _top_stat(row, "Data")
	_hora_label = _top_stat(row, "Dia", "dia_visivel")
	row.add_child(VSeparator.new())
	_cash_label = _top_stat(row, "Caixa", "caixa")
	_runway_label = _top_stat(row, "Runway", "runway")
	_assets_label = _top_stat(row, "Bens", "patrimonio")
	row.add_child(VSeparator.new())
	_share_label = _top_stat(row, "Share", "market_share")
	row.add_child(VSeparator.new())
	var tempo := UIKit.hbox(5)
	_pause_button = UIKit.button("Pausar", GameClock.toggle_pause, "Espaço")
	_pause_button.custom_minimum_size.x = 100
	tempo.add_child(_pause_button)
	for i in 3:
		var b := UIKit.button("%dx" % (i + 1), GameClock.set_speed.bind(i), "Tecla %d" % (i + 1))
		b.toggle_mode = true
		_speed_buttons.append(b)
		tempo.add_child(b)
	_auto_pause_button = UIKit.button("Auto-pausa", func(): GameState.sim.set_auto_pause(_auto_pause_button.button_pressed),
		"Para o relógio quando algo pede decisão: fim de treino e de avaliação, marcos históricos, labs novos, metas do board")
	_auto_pause_button.toggle_mode = true
	tempo.add_child(_auto_pause_button)
	tempo.add_child(UIKit.button("Menu", _show_menu, "Esc: salvar, carregar, nova partida, tamanho da interface e atalhos"))
	row.add_child(tempo)
	# Sem foco nos botões, o Espaço sempre pausa em vez de repetir o último clique.
	for c in tempo.get_children():
		c.focus_mode = Control.FOCUS_NONE
	return bar


# --- Janelas ----------------------------------------------------------------------

## A barra de baixo que está à vista: o dock ou, na obra, a de Construir.
func _rodape() -> Control:
	return _janelas[CONSTRUIR] if _janelas[CONSTRUIR].visible else _dock


## Faixa entre as barras de cima e de baixo, em que as janelas podem ficar.
func _area() -> Rect2:
	var tela := get_viewport_rect().size
	var topo := MARGEM * 2 + _barra.size.y + (_mapa.size.y + MARGEM / 2.0 if _mapa.visible else 0.0)
	return Rect2(MARGEM, topo, tela.x - MARGEM * 2, tela.y - topo - _rodape().size.y - MARGEM * 2)


## Onde o campus é enquadrado. Os cards ficam nos cantos, que a vista em losango
## deixa vazios; a sobra maior à esquerda é das plaquinhas.
func _area_do_mundo() -> Rect2:
	if _overlay is MenuInicial:
		# À direita do menu.
		return get_viewport_rect().grow_individual(-MenuInicial.MARGEM - MenuInicial.LARGURA_MENU, -80, -40, -80)
	if campus.obra:
		return _area().grow_individual(-60, -50, -60, -20)
	return _area().grow_individual(-CARD_WIDTH * 0.75, -80, -CARD_WIDTH * 0.35, -10)


## Barras centralizadas e cada card no canto dele. Refeito quando a tela, a
## escala ou o tamanho de um card muda.
func _arrumar() -> void:
	var tela := get_viewport_rect().size
	for faixa in [_barra, _dock, _mapa]:
		faixa.reset_size()
		faixa.position.x = roundf((tela.x - faixa.size.x) / 2.0)
	_barra.position.y = MARGEM
	_mapa.position.y = _barra.position.y + _barra.size.y + MARGEM / 2.0
	_aviso.position.x = roundf((tela.x - AvisoConquista.LARGURA) / 2.0)
	_dock.position.y = tela.y - _dock.size.y - MARGEM
	_encostar_tira()
	var obra: Janela = _janelas[CONSTRUIR]
	obra.size = Vector2(tela.x - MARGEM * 2, 0)  # a altura é a do conteúdo
	obra.position = Vector2(MARGEM, tela.y - obra.size.y - MARGEM)
	var area := _area()
	for nome in _janelas:
		var j: Janela = _janelas[nome]
		if j == obra:
			continue
		var livre := area
		if Dock.grupo_de(nome) != "":
			livre = area.grow_side(SIDE_TOP, -Dock.ALTURA_TIRA)  # as abas do grupo vão em cima dela
		if j.area != livre:
			j.area = livre
			j.movida = false
		if _eh_painel(nome):
			if not j.movida:
				j.size = TAM_PAINEL.min(livre.size)
				j.position = livre.position + (livre.size - j.size) / 2.0
			continue
		j.reset_size()
		if not j.movida:
			var canto := Vector2.ZERO
			for c in CARDS:
				if c[0] == nome:
					canto = c[3]
			j.position = (area.position + (area.size - j.size) * canto).round()
		j.encaixar()
	if not campus.camera.mexida:
		campus.enquadrar(_area_do_mundo(), _obra_mudou)
	_obra_mudou = false


func _eh_painel(nome: String) -> bool:
	return PANELS.any(func(p): return p[0] == nome)


func _painel_aberto() -> String:
	for p in PANELS:
		if _janelas[p[0]].visible:
			return p[0]
	return ""


## Fecha a aba e mostra um lugar do lab no mapa.
func visitar(id: String) -> void:
	for p in PANELS:
		if _janelas[p[0]].visible:
			_janelas[p[0]].fechar()
	campus.ir_para(id)
	if campus.obra:
		_construir._trocar_aba("datacenter")
	_mostrar_mapa()
	_atualizar_etiquetas()
	_arrumar_pendente = true
	_obra_mudou = true


## Os lugares do lab, um botão cada. Só aparece quando há mais de um.
func _mostrar_mapa() -> void:
	_mapa.visible = GameState.has_game() and not GameState.sim.state.sites.is_empty() and _barra.visible
	if not _mapa.visible:
		return
	var sim := GameState.sim
	var linha: Control = _mapa.get_child(0)
	UIKit.clear(linha)
	for s in SiteSystem.all(sim):
		if s.id == SiteSystem.HOME or not SiteSystem.owned(sim, s.id).is_empty():
			var b := UIKit.button(s.name, visitar.bind(s.id))
			b.toggle_mode = true
			b.set_pressed_no_signal(s.id == campus.lugar)
			b.focus_mode = FOCUS_NONE
			linha.add_child(b)


func alternar(nome: String) -> void:
	if _janelas[nome].visible:
		_janelas[nome].fechar()
	else:
		abrir(nome)


## Abre uma aba ou um card. Aba é uma por vez, e abrir um card volta ao campus.
func abrir(nome: String) -> void:
	var antes := _painel_aberto()
	if not _janelas[nome].visible:
		_audio.cue(Sonorizacao.Cue.OPEN)
	for p in PANELS:
		_janelas[p[0]].visible = false
	if nome != CONSTRUIR and (_eh_painel(nome) or nome == PESSOA) and _janelas[CONSTRUIR].visible:
		_janelas[CONSTRUIR].fechar()
	var j: Janela = _janelas[nome]
	if nome == CONSTRUIR and not j.visible:
		# Na obra, só o campus e o catálogo.
		if _janelas[PESSOA].visible:
			_janelas[PESSOA].fechar()
		_pausar_obra()
		_placar_antes = _janelas["Placar"].visible
		_janelas["Placar"].visible = false
		campus.modo_obra(true)
		if campus.lugar != SiteSystem.HOME and not _construir.tem_escolha():
			_construir._trocar_aba("datacenter")
		_arrumar_pendente = true
		_obra_mudou = true
	if antes != "" and antes != nome and Dock.grupo_de(antes) != "" and Dock.grupo_de(antes) == Dock.grupo_de(nome):
		# Trocar de aba no grupo não pode parecer outra janela.
		j.size = _janelas[antes].size
		j.position = _janelas[antes].position
		j.movida = _janelas[antes].movida
	j.visible = true
	j.move_to_front()
	_dirty[nome] = true
	_marcar_dock()


func _ao_fechar(nome: String) -> void:
	_audio.cue(Sonorizacao.Cue.CLOSE)
	if nome == PESSOA:
		_pessoa_id = ""
		campus.selecionada = ""
	elif nome == CONSTRUIR:
		_construir.encerrar()
		campus.modo_obra(false)
		_arrumar_pendente = true
		_obra_mudou = true
		_janelas["Placar"].visible = _placar_antes
		if _retomar_obra:
			GameClock.set_paused(false)
	_marcar_dock()


## Construir para o tempo. Sair volta ao ritmo de antes, ou à pausa de antes.
func _pausar_obra() -> void:
	var andando := not GameClock.is_paused()
	GameClock.set_paused(true)
	_retomar_obra = andando


func _marcar_dock() -> void:
	_cards.visible = _painel_aberto() == ""
	_dock.visible = _barra.visible and not _janelas[CONSTRUIR].visible
	_dock.marcar(_painel_aberto(), func(nome): return _janelas[nome].visible)
	_encostar_tira()


## As abas do grupo acompanham a janela aberta, também enquanto ela é arrastada.
## O aviso de conquista desce para não cobrir a tira, que fica logo abaixo da barra.
func _encostar_tira() -> void:
	_aviso.position.y = _area().position.y + (Dock.ALTURA_TIRA if _dock.tira.visible else 0.0)
	var aberta := _painel_aberto()
	if aberta != "":
		_dock.tira.position = _janelas[aberta].position + Vector2(12, -Dock.ALTURA_TIRA)


func _refazer(nome: String) -> void:
	for panel in _panels:
		if panel.name == nome:
			panel.rebuild()
	match nome:
		CONSTRUIR:
			_construir.refazer()
		"Placar":
			Cartoes.placar(_placar, GameState.sim)
		PESSOA:
			if not Cartoes.pessoa(_pessoa, GameState.sim, _pessoa_id, abrir):
				_janelas[PESSOA].fechar()


# --- Eventos ----------------------------------------------------------------------

## Tela de abertura. `tela`: "" ou "mundo", para começar outra partida.
func _abrir_menu_inicial(tela: String = "") -> void:
	_close_overlay()
	GameClock.set_paused(true)
	_retomar_obra = false
	for nome in _janelas:
		if not nome in CARDS.map(func(c): return c[0]) and _janelas[nome].visible:
			_janelas[nome].fechar()
	_overlay_closable = false
	_resume_after = false
	var menu := MenuInicial.new(GameState.data, _novo.get("mundo", {}), _novo.get("slot", ""), tela)
	menu.carregar.connect(_carregar)
	menu.volume_mudou.connect(_audio.set_volume)
	menu.comecar.connect(_comecar_partida)
	menu.escala_mudou.connect(func(v):
		_set_ui_scale(v)
		menu.abrir("config"))
	_overlay = menu
	add_child(menu)
	_mostrar_hud(false)
	_aviso.limpar()
	campus.camera.mexida = false
	_arrumar_pendente = true


func _mostrar_hud(visivel: bool) -> void:
	for c in [_barra, _dock, _cards, _abas, _camada_obra, _tutorial]:
		c.visible = visivel
	_mostrar_mapa()
	if visivel:
		_marcar_dock()


func _carregar(slot: String) -> void:
	if GameState.load_game(slot):
		_slot = slot
		_novo = {}


## Mundo escolhido: cria a partida, que abre na criação do fundador.
func _comecar_partida(mundo: Dictionary, slot: String) -> void:
	_novo.merge({"mundo": mundo, "slot": slot}, true)
	_slot = slot
	_com_tutorial = mundo.tutorial and mundo.scenario == ScenarioSystem.FREE
	var regras := WorldSetup.overrides(GameState.data, mundo)
	if WorldSetup.start_year(GameState.data, mundo.scenario) > int(regras.get("start_year", GameState.data.get_config("balance").start_year)):
		await GameState.new_game_in_background(WorldSetup.seed_of(mundo), regras)
	else:
		GameState.new_game(WorldSetup.seed_of(mundo), regras)
	GameState.sim.start_with_logo(mundo.logo)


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
		# Fecha a aba, depois a pessoa. Os cards do canto só saem pelo dock.
		if campus.construindo():
			_devolver()
		elif _painel_aberto() != "":
			_janelas[_painel_aberto()].fechar()
		elif _janelas[CONSTRUIR].visible and _construir.tem_escolha():
			_construir.limpar_escolha()
		elif _janelas[CONSTRUIR].visible:
			_janelas[CONSTRUIR].fechar()
		elif _janelas[PESSOA].visible:
			_janelas[PESSOA].fechar()
		else:
			_show_menu()
	elif _overlay is MenuInicial:
		_overlay.voltar()
	elif _overlay_closable:
		_dismiss_overlay()


func _on_game_started(_loaded: bool) -> void:
	_audio.set_running(not GameClock.is_paused())
	_close_overlay()
	_retomar_obra = false
	if _com_tutorial:
		_com_tutorial = false
		Roteiro.comecar(GameState.sim)
	_tutorial.reiniciar()
	_dock.esquecer()
	for p in PANELS:
		_janelas[p[0]].visible = false
	if _janelas[PESSOA].visible:
		_janelas[PESSOA].fechar()
	if _janelas[CONSTRUIR].visible:
		_janelas[CONSTRUIR].fechar()
	_marcar_dock()
	campus.reiniciar()
	campus.camera.mexida = false
	_arrumar_pendente = true
	_pend_seen = ""
	_novas = []
	_adiadas = {}
	_aviso.limpar()
	Colecao.juntar(GameState.sim.state.achievements, GameState.sim.state.company_name)
	_rebuild_log()
	_mark_all_dirty()
	_refresh_top()
	if GameState.sim.state.is_game_over():
		_show_game_over()
	elif ScenarioSystem.awaits_founder(GameState.sim):
		_show_founder()
	elif not GameState.sim.state.is_funded():
		if FounderSystem.exists(GameState.sim):
			_show_funding()
		else:
			_show_founder()


## Abre o Glossário já no termo pedido (botões "?" de qualquer aba).
func open_glossary(term_id: String) -> void:
	abrir("Glossário")
	for panel in _panels:
		if panel.has_method("focus_term"):
			panel.focus_term(term_id)


func _on_day() -> void:
	_refresh_top()
	_tutorial.conferir()
	_refresh_pending()
	_atualizar_etiquetas()
	for panel in _panels:
		if _janelas[str(panel.name)].visible and not _dirty.has(str(panel.name)):
			panel.refresh_live()


func _mark_all_dirty() -> void:
	for nome in _janelas:
		_dirty[nome] = true
	_refresh_top()
	_refresh_pending()
	_tutorial.conferir()
	if GameState.has_game():
		campus.atualizar()
		_mostrar_mapa()
		_atualizar_etiquetas()
		if not campus.camera.mexida:
			_arrumar_pendente = true


func _atualizar_etiquetas() -> void:
	_etiquetas.atualizar(GameState.sim, campus.planta.get("zonas", []), _niveis)


func _on_achieved(def: Dictionary) -> void:
	var s := GameState.sim.state
	var nova := not Colecao.juntar({def.id: s.achievements[def.id]}, s.company_name).is_empty()
	if nova:
		_novas.append(def.name)
	_aviso.mostrar(def, nova)


## Um modelo estreou. A partida já mudou; a cena só conta o que aconteceu.
func _on_launched(relatorio: Dictionary) -> void:
	if GameState.sim.state.is_game_over():
		return
	if not Preferencias.cena_lancamento():
		_show_toast("%s lançado. %s" % [relatorio.modelo.name, " · ".join(DiaLancamento.frase_do_veredito(relatorio))], "success", 6.0)
		return
	var andando := not GameClock.is_paused()
	_close_overlay()
	GameClock.set_paused(true)
	_aviso.segurar(true)
	_toast.visible = false
	_overlay_closable = false
	_resume_after = andando
	var cena := DiaLancamento.new(relatorio)
	cena.terminou.connect(func(aba):
		_dismiss_overlay()
		if aba != "":
			abrir(aba)
		elif _painel_aberto() != "":
			_janelas[_painel_aberto()].fechar())
	_overlay = cena
	add_child(cena)
	_mostrar_hud(false)


## Mostra sozinha o que as histórias trazem, quando nada mais pede atenção: primeiro
## a volta de uma escolha, depois a cena nova. Com a pausa automática desligada, a
## cena espera em "Precisa de você" e a volta fica no log.
func _mostrar_historias() -> void:
	if _overlay != null or not _in_progress() or not GameState.sim.state.auto_pause or campus.obra or _arrastando:
		return
	var st: Dictionary = GameState.sim.state.stories
	if not st.news.is_empty():
		_abrir_volta(st.news[0])
		return
	for p in st.pending:
		if not _adiadas.has(p.key):
			_abrir_historia(p.key)
			return


func _abrir_historia(key: String) -> void:
	var p := StorySystem.find_pending(GameState.sim, key)
	if p.is_empty():
		return
	_adiadas[key] = true  # sair sem decidir não abre de novo sozinha
	var tela := Historia.cena(GameState.sim, p)
	tela.adiou.connect(_dismiss_overlay)
	tela.escolheu.connect(func(id):
		if UIKit.act(GameState.sim.resolve_story(key, id)):
			_dismiss_overlay())
	_por_historia(tela, Sonorizacao.Cue.OPEN)


func _abrir_volta(n: Dictionary) -> void:
	# Sai da fila ao abrir: fechar de qualquer jeito já é ter visto.
	GameState.sim.read_story(n.story_id)
	var tela := Historia.volta(GameState.sim, n)
	tela.seguiu.connect(_dismiss_overlay)
	_por_historia(tela, Sonorizacao.Cue.SUCCESS if n.good else Sonorizacao.Cue.ALERT)


func _por_historia(tela: Historia, som: Sonorizacao.Cue) -> void:
	var caixa := _open_overlay(Historia.LARGURA, true)
	var cartao := caixa.get_parent()
	var centro := cartao.get_parent()
	centro.remove_child(cartao)  # a história traz a própria moldura
	cartao.queue_free()
	centro.add_child(tela)
	_toast.visible = false
	_aviso.segurar(true)  # a conquista espera a história fechar
	_audio.cue(som)


func _on_sim_notification(entry: Dictionary) -> void:
	if entry.level == "success":
		_audio.cue(Sonorizacao.Cue.SUCCESS)
	elif entry.level == "error" or (entry.level == "warning" and entry.get("pause", false)):
		_audio.cue(Sonorizacao.Cue.ALERT)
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


# --- Pendências ---------------------------------------------------------------------

## Card "Precisa de você", marcas no dock e nas plaquinhas.
func _refresh_pending() -> void:
	if not GameState.has_game():
		return
	var list := Pendencias.listar(GameState.sim)
	var seen := str(list)
	if seen == _pend_seen:
		return
	_pend_seen = seen
	_janelas[CARDS[0][0]].titulo.text = UIKit.heading_text("Precisa de você" + (" (%d)" % list.size() if not list.is_empty() else ""))
	UIKit.clear(_pend_list)
	if list.is_empty():
		_pend_list.add_child(UIKit.wrap("Nada parado. Pode correr o tempo.", 13))
	for p in list.slice(0, PEND_MAX):
		_pend_list.add_child(_pending_row(p))
	if not list.is_empty() and list.size() <= PEND_MAX:
		# Depois do último não há nada para separar.
		_pend_list.get_child(-1).add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	if list.size() > PEND_MAX:
		_pend_list.add_child(UIKit.muted("e mais %d, marcadas no dock" % (list.size() - PEND_MAX), 12))
	_niveis = {}
	for p in list:
		if not _niveis.has(p.painel):  # a lista já vem da mais grave para a menos
			_niveis[p.painel] = p.nivel
	_dock.avisar(_niveis)


func _pending_row(p: Dictionary) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Abrir %s" % p.painel
	b.pressed.connect(func():
		abrir(p.painel)
		if p.get("sub", "") != "":
			_panels[PANELS.map(func(x): return x[0]).find(p.painel)].trocar_sub(p.sub))
	var fundo := UIKit.control_box(Color.TRANSPARENT, UIKit.LINE, 0)
	fundo.set_corner_radius_all(0)
	fundo.set_border_width_all(0)
	fundo.border_width_bottom = 1
	b.add_theme_stylebox_override("normal", fundo)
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
		margin.add_theme_constant_override("margin_" + side, 7)
	margin.add_child(box)
	b.add_child(margin)
	margin.minimum_size_changed.connect(func(): b.custom_minimum_size.y = margin.get_combined_minimum_size().y)
	return b


func _refresh_top() -> void:
	if not GameState.has_game():
		return
	var sim := GameState.sim
	var clock := sim.clock
	_date_label.text = UIKit.date_br(clock.date.to_iso())
	# Obra e compra do mês só saem no fechamento, mas o dinheiro já tem dono:
	# comprar uma mesa precisa mexer neste número na hora.
	_cash_label.text = UIKit.money(sim.state.cash - InfraSystem.committed(sim))
	_assets_label.text = UIKit.money_short(CampusSystem.assets_value(sim))
	_cash_label.add_theme_color_override("font_color", UIKit.BAD if sim.state.cash < 0 else UIKit.TEXT)
	var runway := FinanceSystem.runway_months(sim)
	_runway_label.text = UIKit.runway(runway)
	_share_label.text = UIKit.pct(sim.state.market_share)
	_pause_button.text = "▶ Seguir" if clock.paused else "Pausar"
	_pause_button.add_theme_color_override("font_color", UIKit.ACCENT if clock.paused else UIKit.TEXT)
	for i in _speed_buttons.size():
		_speed_buttons[i].button_pressed = (i == clock.speed_index and not clock.paused)
	_auto_pause_button.set_pressed_no_signal(sim.state.auto_pause)
	_dock.atualizar(sim)
	if _barra.get_combined_minimum_size().x > _barra.size.x:
		_arrumar_pendente = true


## A hora anda de 10 em 10 minutos na barra: de minuto em minuto, vira um borrão.
func _atualizar_hora() -> void:
	if not GameState.has_game():
		return
	var clock := GameState.sim.clock
	var minutos := int(fmod(clock.hour(), 24.0) * 6.0) * 10
	var texto := "%d/%d %02d:%02d" % [clock.visible_day(), clock.visible_days, minutos / 60, minutos % 60]
	if _hora_label.text != texto:
		_hora_label.text = texto


func _show_toast(message: String, level: String, seconds: float = 4.0) -> void:
	if level in ["warning", "error"]:
		_audio.cue(Sonorizacao.Cue.ALERT)
	# O símbolo diz o nível para quem não distingue a cor da borda.
	var symbol: String = UIKit.LEVEL_SYMBOLS.get(level, "")
	_toast.text = message if level == "info" or symbol == "" else "%s %s" % [symbol, message]
	var color: Color = UIKit.LEVEL_COLORS.get(level, UIKit.TEXT)
	_toast.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, color, 12))
	_toast.visible = true
	_toast.reset_size()
	_toast.position = Vector2((size.x - _toast.size.x) / 2.0, _rodape().position.y - _toast.size.y - MARGEM).round()
	_toast_timer = seconds
	_toast.move_to_front()


# --- Janelas que param o jogo -------------------------------------------------------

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
		var sem_hud := _overlay is MenuInicial or _overlay is DiaLancamento
		_overlay.queue_free()
		_overlay = null
		if sem_hud:
			_mostrar_hud(true)
		_aviso.segurar(false)
	_overlay = null


func _dismiss_overlay() -> void:
	var resume := _resume_after
	_close_overlay()
	if resume:
		GameClock.set_paused(false)


func _show_confirm(title: String, text: String, action: String, callback: Callable, custo: String = "") -> void:
	var box := _open_overlay(560, true)
	box.add_child(UIKit.heading(title, 20))
	if custo != "":
		box.add_child(UIKit.nome(custo, 20, UIKit.BAD))
	box.add_child(UIKit.wrap(text, 14, UIKit.TEXT))
	var row := UIKit.hbox(12)
	row.add_child(UIKit.spacer())
	row.add_child(UIKit.button("Voltar", _dismiss_overlay, "Esc"))
	var go := UIKit.button(action, func():
		_dismiss_overlay()
		callback.call())
	go.add_theme_color_override("font_color", UIKit.BAD)
	row.add_child(go)
	box.add_child(row)


## Guia de uma aba (data/tutorial/guias.json): o que a tela não explica. Numa aba
## dividida, vale o da sub-aba à vista.
func _show_guide(nome: String) -> void:
	var guia := GameState.data.get_item("tab_guide", nome)
	var titulo := nome
	for panel in _panels:
		if panel.name == nome and panel.sub != "":
			guia = GameState.data.get_item("tab_guide", "%s/%s" % [nome, panel.sub])
			titulo = "%s · %s" % [nome, panel.subabas().filter(func(a): return a[0] == panel.sub)[0][1]]
	var box := _open_overlay(760, true)
	box.add_child(UIKit.heading(titulo, 20))
	var rolagem := ScrollContainer.new()
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lista := UIKit.vbox(12)
	lista.size_flags_horizontal = SIZE_EXPAND_FILL
	rolagem.add_child(lista)
	box.add_child(rolagem)
	for p in guia.get("points", []):
		var item := UIKit.vbox(2)
		item.add_child(UIKit.heading(p.title, 14))
		item.add_child(UIKit.wrap(Glossary.resolve(p.text, GameState.sim.cfg), 14, UIKit.TEXT))
		lista.add_child(item)
	box.add_child(UIKit.button("Fechar", _dismiss_overlay, "Esc"))
	# A altura do texto só existe depois que a largura foi repartida.
	await get_tree().process_frame
	if is_instance_valid(rolagem):
		rolagem.custom_minimum_size.y = minf(lista.get_combined_minimum_size().y, get_viewport_rect().size.y - 260.0)


func _show_menu() -> void:
	var box := _open_overlay(560, true)
	box.add_child(UIKit.heading("Menu", 20))
	box.add_child(UIKit.button("Continuar", _dismiss_overlay, "Esc"))
	box.add_child(UIKit.button("Salvar", func(): GameState.save_game(_slot), "No espaço %d" % (SaveSystem.SLOTS.find(_slot) + 1)))
	var load_button := UIKit.button("Carregar", _guard_progress.bind("Carregar o último save?", "Carregar", GameState.load_game.bind(_slot)))
	load_button.disabled = not _has_save()
	box.add_child(load_button)
	box.add_child(UIKit.button("Sair para o menu inicial", _guard_progress.bind("Sair para o menu inicial?", "Sair", _sair_para_o_menu),
		"Outra partida, outro save ou fechar o jogo"))
	var ligado := Roteiro.ligado(GameState.sim)
	box.add_child(UIKit.button("Desligar o tutorial" if ligado else "Ligar o tutorial", func():
		_dismiss_overlay()
		if ligado:
			_tutorial.desligar()
		else:
			_tutorial.ligar(), "Passo a passo até o primeiro modelo. Pula o que você já fez"))
	box.add_child(HSeparator.new())
	MenuInicial.ajustes(box, func(v):
		_set_ui_scale(v)
		_show_menu(), _audio.set_volume)
	box.add_child(HSeparator.new())
	box.add_child(UIKit.wrap("B constrói · Espaço pausa · 1, 2 e 3 mudam a velocidade · F1 a F12 abrem as abas · L abre o log · Esc fecha a janela aberta ou abre este menu", 13))
	box.add_child(UIKit.wrap("Câmera: arraste ou use WASD para andar, a roda aproxima, Q e E giram, C mostra o campus inteiro", 13))
	box.add_child(UIKit.button("Abrir a pasta dos CSVs", func(): OS.shell_open(Telemetry.folder_absolute_path()), "Telemetria da partida, uma linha por mês"))


func _has_save() -> bool:
	return FileAccess.file_exists(SaveSystem.slot_path(_slot))


func _set_ui_scale(value: float) -> void:
	Preferencias.gravar("escala", value)
	get_window().content_scale_factor = value
	_arrumar_pendente = true


func _sair_para_o_menu() -> void:
	_novo = {}
	_abrir_menu_inicial()


## Criação do fundador: abre a partida e, em saves antigos, vem da aba Fundador.
func _show_founder() -> void:
	var assumindo := ScenarioSystem.awaits_founder(GameState.sim)
	var started := GameState.sim.state.is_funded() and not assumindo
	var box := _open_overlay(1180, started)
	_por_faixa(box, "fundador")
	var tela := CriacaoFundador.new(GameState.sim, _novo.get("fundador", {}), not started)
	tela.voltou.connect(func():
		_novo["fundador"] = tela.rascunho()
		_abrir_menu_inicial("mundo"))
	tela.pronto.connect(func():
		if started:
			_dismiss_overlay()
		else:
			_novo = {}
			if assumindo:
				_show_scenario()
			else:
				_show_funding())
	box.add_child(tela)


func _show_logo_editor() -> void:
	var sim := GameState.sim
	var box := _open_overlay(700, true)
	box.add_child(UIKit.heading("Logo do laboratório", 20))
	var editor := EditorLogo.new(sim.data, LogoSystem.logo_of(sim, "player"), sim.state.company_name)
	box.add_child(editor)
	box.add_child(HSeparator.new())
	var pe := UIKit.hbox(12)
	pe.add_child(UIKit.button("Voltar", _dismiss_overlay, "Esc"))
	pe.add_child(UIKit.spacer())
	pe.add_child(UIKit.button("Usar esta logo", func():
		if UIKit.act(GameState.sim.set_lab_logo(editor.logo)):
			_dismiss_overlay()))
	box.add_child(pe)


## Prédios e terrenos, por cima de Construir. Mudou: a barra já abre no inventário.
func _show_mudanca(escolhido: String = "") -> void:
	var tela := Mudanca.new(escolhido)
	tela.fechar.connect(_dismiss_overlay)
	tela.mudou.connect(func():
		_dismiss_overlay()
		abrir(CONSTRUIR)
		_construir._trocar_aba(Construir.INVENTARIO)
		campus.camera.mexida = false)
	_open_overlay(0, true).add_child(tela)


## O passo do tutorial, se for o desta janela.
func _por_faixa(box: VBoxContainer, passo: String) -> void:
	var faixa := Tutorial.faixa(GameState.sim, passo)
	if faixa != null:
		box.add_child(faixa)


func _show_funding() -> void:
	var sim := GameState.sim
	var box := _open_overlay(900)
	box.add_child(UIKit.heading("Rodada seed", 26))
	_por_faixa(box, "rodada")
	box.add_child(UIKit.wrap("Janeiro de %d. %s tem %s no banco e uma ideia: modelos de linguagem vão mudar tudo. Escolha quem financia o começo do %s. Não há resposta certa: menos diluição significa menos dinheiro para errar." % [
		sim.clock.date.year, sim.state.founder.get("name", "Você"), UIKit.money(sim.state.cash), sim.state.company_name], 14, UIKit.TEXT))
	var row := UIKit.hbox(12)
	for def in sim.data.get_all("funding_offer"):
		var offer := FinanceSystem.seed_offer(sim, def.id)
		var c := UIKit.card(offer.name)
		c.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(UIKit.label(UIKit.money(offer.amount), 20))
		c.add_child(Glossary.attach(UIKit.label("por %s da empresa" % UIKit.pct(float(offer.equity), 0), 14), "diluicao"))
		if float(offer.compute_credit) > 0:
			c.add_child(Glossary.attach(UIKit.label("+ %s em créditos de nuvem" % UIKit.money(offer.compute_credit), 14, UIKit.GOOD), "creditos_nuvem"))
		c.add_child(UIKit.wrap(offer.get("description", ""), 13))
		c.add_child(UIKit.no_pe(UIKit.button("Aceitar", func():
			if UIKit.act(GameState.sim.accept_funding(offer.id)):
				_show_jobs())))
		row.add_child(c.get_parent())
	box.add_child(row)


## O que o cenário pede, antes do primeiro dia.
func _show_scenario() -> void:
	var sim := GameState.sim
	var def := ScenarioSystem.def_of(sim)
	var pronto := sim.state.is_funded()
	var box := _open_overlay(720, pronto)
	box.add_child(_topo_do_cenario(def, def.name, UIKit.TITLE))
	box.add_child(UIKit.wrap(def.description, 14, UIKit.TEXT))
	box.add_child(Metas.trocas(def))
	box.add_child(UIKit.heading("Objetivo até %s" % Metas.prazo(def), 16))
	for st in GoalSystem.all(sim, def.conditions):
		box.add_child(Metas.linha(st))
	box.add_child(UIKit.wrap("O andamento fica em Estratégia, na sub-aba Finais.", 13))
	var b := UIKit.button("Assumir o lab" if pronto else "Escolher quem financia", _dismiss_overlay if pronto else _show_funding)
	b.size_flags_horizontal = SIZE_SHRINK_END
	box.add_child(b)


func _topo_do_cenario(def: Dictionary, titulo: String, cor: Color) -> Control:
	var h := UIKit.hbox(14)
	h.add_child(Conquistas.emblema(def.icon, true))
	var t := UIKit.heading(titulo, 26, cor)
	t.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(t)
	return h


## O objetivo acabou, bem ou mal. A partida continua.
func _on_scenario_ended(resultado: String) -> void:
	if GameState.sim.state.is_game_over():
		return
	var def := ScenarioSystem.def_of(GameState.sim)
	var cumprido := resultado == ScenarioSystem.DONE
	var box := _open_overlay(640, true)
	box.add_child(_topo_do_cenario(def, "Objetivo cumprido" if cumprido else "O prazo acabou", UIKit.GOOD if cumprido else UIKit.BAD))
	box.add_child(UIKit.wrap(("Você cumpriu o objetivo de %s." if cumprido else "O objetivo de %s não saiu a tempo.") % def.name, 14, UIKit.TEXT))
	for st in GoalSystem.all(GameState.sim, def.conditions):
		box.add_child(Metas.linha(st))
	box.add_child(UIKit.wrap("A partida segue livre, com todos os finais em aberto.", 14, UIKit.TEXT))
	var linha := UIKit.hbox(12)
	linha.add_child(UIKit.spacer())
	linha.add_child(UIKit.button("Outro cenário", func(): _guard_progress("Sair desta partida?", "Escolher outro cenário", _abrir_menu_inicial.bind("cenario"))))
	linha.add_child(UIKit.button("Seguir jogando", _dismiss_overlay, "Esc"))
	box.add_child(linha)


## Primeiro trabalho do jogador: o lab abre só com o fundador.
func _show_jobs() -> void:
	var sim := GameState.sim
	var box := _open_overlay(760, true)
	box.add_child(UIKit.heading("Primeiro trabalho: contratar", 26))
	_por_faixa(box, "vagas")
	box.add_child(UIKit.wrap("Por enquanto o %s é só %s e uma garagem. Quem você procura primeiro?" % [
		sim.state.company_name, sim.state.founder.get("name", "você")], 14, UIKit.TEXT))
	box.add_child(Vagas.escolher(sim, _dismiss_overlay))


func _show_game_over() -> void:
	var tela := TelaFinal.new(GameState.sim, _novas)
	tela.nova_partida.connect(_abrir_menu_inicial.bind("cenario"))
	tela.ver_partida.connect(_close_overlay)
	_open_overlay(1180).add_child(tela)
