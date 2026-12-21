extends Control
## PROTÓTIPO DESCARTÁVEL da interface em janelas flutuantes sobre o campus (ver
## docs/guia-visual.md). Os painéis são os do jogo, sem mudança; o campus é uma
## imagem, porque o mundo 3D ainda não existe. Construir só mostra o layout.
##
## Uso: godot res://prototipos/janelas/janelas.tscn

const Janela := preload("janela.gd")
const Icones := preload("icones.gd")
const MARGEM := 16.0
const BARRA := 50.0
const DOCK := 68.0
## Largura em que os painéis foram desenhados: 1200 px mais margens e rolagem.
const TAM_PAINEL := Vector2(1240, 640)

const PAINEIS := [
	["Painel", "painel", "dashboard"], ["Mundo", "mundo", "world"], ["Pessoas", "pessoas", "people"],
	["Compute", "compute", "compute"], ["Pesquisa", "pesquisa", "research"], ["Modelos", "modelos", "models"],
	["Mercado", "mercado", "market"], ["Finanças", "financas", "finance"], ["Estratégia", "estrategia", "strategy"],
	["Investidores", "invest", "investors"], ["Glossário", "gloss", "glossary"],
]
const ITENS := [["mesa", "Mesa"], ["rack", "Rack"], ["sala", "Sala"], ["energia", "Energia"], ["frio", "Refrigeração"], ["planta", "Planta"]]
const NIVEL_ICONE := {"error": "los", "warning": "bola", "success": "ok"}

var janelas := {}  # nome -> Janela
var paineis := {}  # nome -> GamePanel
var menu: Control

var _sujo := {}
var _hud: Control
var _camada: Control
var _dock := {}
var _recolhidas: Array[String] = []  # widgets escondidos enquanto um painel está aberto
var _valores := {}
var _pausa: Button
var _velocidades: Array[Button] = []
var _alertas: VBoxContainer
var _treino: VBoxContainer
var _pessoa: VBoxContainer
var _aviso: Label


func _ready() -> void:
	theme = UIKit.build_theme()
	set_anchors_preset(PRESET_FULL_RECT)
	var fundo := TextureRect.new()
	fundo.texture = load("res://prototipos/janelas/campus.jpg")
	fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fundo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fundo.set_anchors_preset(PRESET_FULL_RECT)
	add_child(fundo)
	_hud = Control.new()
	_hud.set_anchors_preset(PRESET_FULL_RECT)
	_hud.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_hud)
	_camada = Control.new()
	_camada.set_anchors_preset(PRESET_FULL_RECT)
	_camada.mouse_filter = MOUSE_FILTER_IGNORE
	_hud.add_child(_camada)
	_montar_barra()
	_montar_dock()
	_montar_janelas()
	_aviso = UIKit.wrap("", 14, UIKit.TEXT)
	_aviso.custom_minimum_size.x = 520
	_aviso.visible = false
	_hud.add_child(_aviso)
	Glossary.opener = func(termo): abrir("Glossário"); paineis["Glossário"].focus_term(termo)
	EventBus.day_passed.connect(func(_d): _atualizar_dia())
	EventBus.month_closed.connect(func(_r): _sujar())
	EventBus.sim_changed.connect(_sujar)
	EventBus.sim_notification.connect(func(_e): _sujar())
	EventBus.paused_changed.connect(func(_p): _atualizar_barra())
	EventBus.speed_changed.connect(func(_s): _atualizar_barra())
	EventBus.game_started.connect(func(_l): _sujar())
	EventBus.notify.connect(_mostrar_aviso)
	get_viewport().size_changed.connect(_arrumar)
	GameState.new_game()
	_montar_menu()
	_arrumar.call_deferred()


## Solta as referências estáticas antes de o servidor de vídeo fechar.
func _exit_tree() -> void:
	Glossary.opener = Callable()
	Icones.limpar()


func _process(_delta: float) -> void:
	if _sujo.is_empty() or not GameState.has_game():
		return
	# Só reconstrói o que está à vista; o resto espera a janela abrir.
	for nome in _sujo.keys():
		if janelas[nome].visible:
			_sujo.erase(nome)
			if paineis.has(nome):
				paineis[nome].rebuild()
			elif nome == "Alertas":
				_montar_alertas()
			elif nome == "Seleção":
				_montar_pessoa()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not menu.visible:
		abrir("Seleção")  # no jogo, só ao clicar num avatar
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE:
		_voltar()
	elif menu.visible:
		return
	elif event.keycode >= KEY_F1 and event.keycode < KEY_F1 + PAINEIS.size():
		alternar(PAINEIS[event.keycode - KEY_F1][0])
	elif event.keycode == KEY_B:
		alternar("Construir")
	elif event.keycode == KEY_SPACE:
		GameClock.toggle_pause()
	elif event.keycode >= KEY_1 and event.keycode <= KEY_3:
		GameClock.set_speed(event.keycode - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()


## Esc fecha a janela da frente; sem janela aberta, chama o menu.
func _voltar() -> void:
	if not menu.visible:
		for i in range(_camada.get_child_count() - 1, -1, -1):
			var j = _camada.get_child(i)
			if j.visible:
				j.fechar()
				return
	mostrar_menu(not menu.visible)


# --- Janelas ----------------------------------------------------------------------

func alternar(nome: String) -> void:
	if janelas[nome].visible:
		janelas[nome].fechar()
	else:
		abrir(nome)


func abrir(nome: String) -> void:
	var j: Control = janelas[nome]
	# Um painel grande por vez: dois lado a lado não cabem em 1600 px.
	if paineis.has(nome):
		for outro in paineis:
			janelas[outro].visible = false
		# Os widgets saem de trás do painel e voltam quando ele fecha.
		for widget in janelas:
			if not paineis.has(widget) and janelas[widget].visible:
				janelas[widget].visible = false
				_recolhidas.append(widget)
	j.visible = true
	j.move_to_front()
	j.encaixar()
	_sujo[nome] = true
	_marcar_dock()


func _ao_fechar(nome: String) -> void:
	if paineis.has(nome):
		for widget in _recolhidas:
			janelas[widget].visible = true
			_sujo[widget] = true
		_recolhidas.clear()
	_marcar_dock()


func _nova_janela(nome: String, icone: String, redimensiona: bool = false) -> VBoxContainer:
	var j := Janela.new(nome, icone, redimensiona)
	j.visible = false
	j.fechada.connect(_ao_fechar.bind(nome))
	_camada.add_child(j)
	janelas[nome] = j
	return j.corpo


func _montar_janelas() -> void:
	for p in PAINEIS:
		var corpo := _nova_janela(p[0], p[1], true)
		var painel: GamePanel = load("res://ui/panels/%s_panel.gd" % p[2]).new()
		painel.size_flags_vertical = SIZE_EXPAND_FILL
		corpo.add_child(painel)
		paineis[p[0]] = painel
	_alertas = _nova_janela("Alertas", "los")
	_alertas.custom_minimum_size.x = 290
	_treino = _nova_janela("Treino", "modelos")
	_treino.custom_minimum_size.x = 290
	_pessoa = _nova_janela("Seleção", "pessoas")
	_pessoa.custom_minimum_size.x = 290
	var construir := _nova_janela("Construir", "obra")
	var linha := UIKit.hbox(8)
	for item in ITENS:
		var b := UIKit.button(item[1], func(): pass, "O modo construção chega na Fase 4")
		b.disabled = true
		b.icon = Icones.textura(item[0], 28)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.expand_icon = true
		b.custom_minimum_size = Vector2(116, 84)
		linha.add_child(b)
	construir.add_child(linha)


## Área livre e posição inicial de cada janela, refeita quando a tela muda.
func _arrumar() -> void:
	var tela := get_viewport_rect().size
	var topo := MARGEM * 2 + BARRA
	var area := Rect2(MARGEM, topo, tela.x - MARGEM * 2, tela.y - topo - DOCK - MARGEM * 2)
	for nome in janelas:
		var j = janelas[nome]
		j.area = area
		if paineis.has(nome):
			j.size = TAM_PAINEL.min(area.size)
			j.position = area.position + Vector2((area.size.x - j.size.x) / 2.0, 0)
		else:
			j.reset_size()
	_encostar("Alertas", Vector2(1, 0))
	_encostar("Treino", Vector2(1, 1))
	_encostar("Seleção", Vector2(0, 0.3))
	_encostar("Construir", Vector2(0.5, 1))


func _encostar(nome: String, onde: Vector2) -> void:
	var j = janelas[nome]
	j.position = j.area.position + (j.area.size - j.size) * onde


# --- Barras -----------------------------------------------------------------------

func _faixa(no_topo: bool) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Janela.moldura())
	p.set_anchors_and_offsets_preset(PRESET_CENTER_TOP if no_topo else PRESET_CENTER_BOTTOM)
	p.grow_horizontal = GROW_DIRECTION_BOTH
	p.grow_vertical = GROW_DIRECTION_END if no_topo else GROW_DIRECTION_BEGIN
	p.position.y += MARGEM if no_topo else -MARGEM
	_hud.add_child(p)
	var linha := UIKit.hbox(18 if no_topo else 2)
	p.add_child(linha)
	return linha


func _montar_barra() -> void:
	var linha := _faixa(true)
	for s in ["Data", "Caixa", "Runway", "Share"]:
		var par := UIKit.hbox(6)
		par.add_child(UIKit.muted(UIKit.heading_text(s), 12))
		_valores[s] = UIKit.label("", 16)
		par.add_child(_valores[s])
		linha.add_child(par)
	var tempo := UIKit.hbox(5)
	_pausa = UIKit.button("Pausar", GameClock.toggle_pause, "Espaço")
	_pausa.custom_minimum_size.x = 84
	tempo.add_child(_pausa)
	for i in 3:
		var b := UIKit.button("%dx" % (i + 1), GameClock.set_speed.bind(i), "Tecla %d" % (i + 1))
		b.toggle_mode = true
		_velocidades.append(b)
		tempo.add_child(b)
	tempo.add_child(UIKit.button("Menu", mostrar_menu.bind(true), "Esc"))
	linha.add_child(tempo)


func _montar_dock() -> void:
	var linha := _faixa(false)
	var lista := [["Construir", "obra", "B"]]
	for i in PAINEIS.size():
		lista.append([PAINEIS[i][0], PAINEIS[i][1], "F%d" % (i + 1)])
	for item in lista:
		var b := UIKit.button(item[0], alternar.bind(item[0]), item[2])
		b.toggle_mode = true
		b.focus_mode = FOCUS_NONE
		b.icon = Icones.textura(item[1])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.expand_icon = true
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_color_override("icon_normal_color", UIKit.ACCENT)
		b.add_theme_color_override("icon_pressed_color", UIKit.INPUT)
		b.add_theme_color_override("icon_hover_pressed_color", UIKit.INPUT)
		b.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, UIKit.CARD, 4))
		b.custom_minimum_size = Vector2(92, 50)
		_dock[item[0]] = b
		linha.add_child(b)


func _marcar_dock() -> void:
	for nome in _dock:
		_dock[nome].set_pressed_no_signal(janelas[nome].visible)


# --- Menu -------------------------------------------------------------------------

func _montar_menu() -> void:
	menu = CenterContainer.new()
	menu.set_anchors_preset(PRESET_FULL_RECT)
	add_child(menu)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Janela.moldura())
	p.custom_minimum_size.x = 460
	menu.add_child(p)
	var caixa := UIKit.vbox(8)
	p.add_child(caixa)
	caixa.add_child(UIKit.heading("SingulArity", 40))
	caixa.add_child(UIKit.muted("Mesa de operações de um lab de IA", 14))
	caixa.add_child(HSeparator.new())
	var semente := LineEdit.new()
	semente.placeholder_text = "seed (vazio = aleatória)"
	var opcoes := [
		["Continuar", mostrar_menu.bind(false)],
		["Nova partida", func():
			GameState.new_game(semente.text.to_int() if semente.text.is_valid_int() else -1)
			mostrar_menu(false)],
		["Carregar", func():
			if GameState.load_game("slot1"):
				mostrar_menu(false)],
		["Sair", func(): get_tree().quit()],
	]
	for o in opcoes:
		var b := UIKit.button(o[0], o[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 44
		b.add_theme_font_size_override("font_size", 18)
		caixa.add_child(b)
		if o[0] == "Nova partida":
			caixa.add_child(semente)
	mostrar_menu(true)


func mostrar_menu(sim: bool) -> void:
	menu.visible = sim
	_hud.visible = not sim
	if sim:
		GameClock.set_paused(true)
	else:
		_sujar()


# --- Conteúdo dos widgets ---------------------------------------------------------

func _sujar() -> void:
	for nome in janelas:
		_sujo[nome] = true
	if not GameState.has_game():
		return
	# O treino aparece sozinho quando começa e some quando acaba.
	var treinando := not GameState.sim.state.training.is_empty()
	if not _painel_aberto():
		janelas["Treino"].visible = treinando
	elif treinando and not _recolhidas.has("Treino"):
		_recolhidas.append("Treino")
	elif not treinando:
		_recolhidas.erase("Treino")
	_atualizar_dia()


func _painel_aberto() -> bool:
	return paineis.keys().any(func(nome): return janelas[nome].visible)


func _atualizar_dia() -> void:
	_atualizar_barra()
	_montar_treino()
	for nome in paineis:
		if janelas[nome].visible and not _sujo.has(nome):
			paineis[nome].refresh_live()


func _atualizar_barra() -> void:
	var s := GameState.sim.state
	_valores.Data.text = UIKit.date_br(GameState.sim.clock.date.to_iso())
	_valores.Caixa.text = UIKit.money(s.cash)
	var runway := FinanceSystem.runway_months(GameState.sim)
	_valores.Runway.text = "sem queima" if runway < 0 else "%s m" % UIKit.num(runway)
	_valores.Share.text = UIKit.pct(s.market_share)
	var relogio := GameState.sim.clock
	_pausa.text = "Seguir" if relogio.paused else "Pausar"
	for i in _velocidades.size():
		_velocidades[i].set_pressed_no_signal(i == relogio.speed_index and not relogio.paused)


func _montar_alertas() -> void:
	UIKit.clear(_alertas)
	var lista := GameState.sim.state.notifications.filter(func(n): return NIVEL_ICONE.has(n.level))
	for n in lista.slice(-3):
		var linha := UIKit.hbox(8)
		var icone := Icones.novo(NIVEL_ICONE[n.level], UIKit.LEVEL_COLORS[n.level], 18)
		icone.size_flags_vertical = SIZE_SHRINK_BEGIN
		linha.add_child(icone)
		var texto := UIKit.wrap(n.message, 13, UIKit.TEXT)
		texto.size_flags_horizontal = SIZE_EXPAND_FILL
		linha.add_child(texto)
		_alertas.add_child(linha)
	if lista.is_empty():
		_alertas.add_child(UIKit.muted("Nenhum alerta."))
	janelas["Alertas"].reset_size.call_deferred()


func _montar_treino() -> void:
	var t: Dictionary = GameState.sim.state.training
	if t.is_empty() or not janelas["Treino"].visible:
		return
	UIKit.clear(_treino)
	var feito := float(t.compute_done) / maxf(float(t.compute_needed), 0.001)
	var linha := UIKit.hbox(8)
	linha.add_child(UIKit.label(t.name, 15))
	linha.add_child(UIKit.spacer())
	linha.add_child(UIKit.muted(UIKit.pct(feito, 0)))
	_treino.add_child(linha)
	_treino.add_child(UIKit.progress(feito * 100.0))
	_treino.add_child(UIKit.muted("%s PFLOPS no treino" % UIKit.num(ComputeSystem.training_pflops(GameState.sim))))


## Sem mundo 3D não há em quem clicar: mostra quem está com a moral mais baixa.
func _montar_pessoa() -> void:
	UIKit.clear(_pessoa)
	var gente := GameState.sim.state.employees.duplicate()
	if gente.is_empty():
		_pessoa.add_child(UIKit.muted("Ninguém contratado ainda."))
		return
	gente.sort_custom(func(a, b): return a.morale < b.morale)
	var e: Dictionary = gente[0]
	_pessoa.add_child(UIKit.label(e.name, 16))
	_pessoa.add_child(UIKit.muted("%s/mês, desde %s" % [UIKit.money(e.salary), UIKit.date_br(e.hired)]))
	var moral := UIKit.hbox(10)
	moral.add_child(UIKit.muted("Moral"))
	var barra := UIKit.progress(e.morale)
	barra.size_flags_horizontal = SIZE_EXPAND_FILL
	barra.size_flags_vertical = SIZE_SHRINK_CENTER
	moral.add_child(barra)
	moral.add_child(UIKit.label(UIKit.num(e.morale, 0), 14))
	_pessoa.add_child(moral)
	_pessoa.add_child(UIKit.button("Ver em Pessoas", abrir.bind("Pessoas")))
	janelas["Seleção"].reset_size.call_deferred()


func _mostrar_aviso(texto: String, nivel: String) -> void:
	_aviso.text = texto
	_aviso.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, UIKit.LEVEL_COLORS.get(nivel, UIKit.TEXT), 12))
	_aviso.reset_size()
	_aviso.position = Vector2((size.x - _aviso.size.x) / 2.0, MARGEM * 2 + BARRA)
	_aviso.visible = true
	get_tree().create_timer(4.0).timeout.connect(func(): _aviso.visible = false)
