class_name MenuInicial
extends Control
## Menu inicial: continuar, nova partida (configurações do mundo), carregar e
## configurações, em janelas sobre o campus. Não age na partida: avisa a tela
## principal por sinal, e é ela que carrega ou cria.
##
## A nova partida tem três passos: o cenário e o mundo, aqui, e o fundador, que a
## tela principal abre depois (CriacaoFundador), já com a partida criada.

signal carregar(slot: String)
signal comecar(rascunho: Dictionary, slot: String)
signal escala_mudou(valor: float)
signal volume_mudou(canal: String, valor: int)

const LARGURA_MENU := 400.0
const LARGURA_LADO := 700.0
const LARGURA_ROTULO := 150.0
const LARGURA_CENARIOS := 210.0
const NOVA := ["cenario", "mundo", "logo"]  # telas do botão Nova partida
const MARGEM := 60.0
const ALTURA_LISTA := 480.0
const ALTURA_CENARIO := 370.0

## Configurações do mundo em edição (ver WorldSetup) e onde a partida vai salvar.
var rascunho: Dictionary
var slot := ""

var _data: DataRegistry
var _saves := {}  # slot -> resumo; {} = vazio
var _tela := ""
var _principal: VBoxContainer
var _lado: PanelContainer
var _aviso: Label
var _avancar: Button
var _ocupado_criando := false  # a partida está sendo criada: Esc não sai


## `p_tela`: "" (só o menu), "cenario", "mundo", "logo", "carregar", "conquistas"
## ou "config".
func _init(data: DataRegistry, p_rascunho: Dictionary = {}, p_slot: String = "", p_tela: String = "") -> void:
	_data = data
	rascunho = p_rascunho if not p_rascunho.is_empty() else WorldSetup.default_draft(data)
	rascunho.get_or_add("tutorial", Tutorial.padrao())
	if not rascunho.has("logo"):
		_sortear_logo()
	for s in SaveSystem.SLOTS:
		_saves[s] = SaveSystem.peek(SaveSystem.slot_path(s))
	slot = p_slot if p_slot != "" else _slot_livre()
	set_anchors_preset(PRESET_FULL_RECT)
	var linha := UIKit.hbox(20)
	linha.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	linha.offset_left = MARGEM
	linha.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(linha)
	var menu := _painel(LARGURA_MENU)
	menu.size_flags_vertical = SIZE_SHRINK_CENTER
	linha.add_child(menu)
	_principal = UIKit.vbox(10)
	menu.add_child(_principal)
	_lado = _painel(LARGURA_LADO)
	_lado.size_flags_vertical = SIZE_SHRINK_CENTER
	linha.add_child(_lado)
	abrir(p_tela)


static func _painel(largura: float) -> PanelContainer:
	var p := PanelContainer.new()
	var caixa := Janela.moldura()
	caixa.set_content_margin_all(24)
	p.add_theme_stylebox_override("panel", caixa)
	p.custom_minimum_size.x = largura
	return p


## Primeiro espaço vazio; com todos cheios, o save mais antigo.
func _slot_livre() -> String:
	var cheios: Array = SaveSystem.SLOTS.filter(func(s): return _ocupado(s))
	if cheios.size() < SaveSystem.SLOTS.size():
		return SaveSystem.SLOTS.filter(func(s): return not _ocupado(s))[0]
	cheios.sort_custom(func(a, b): return str(_saves[a].get("saved_at", "")) < str(_saves[b].get("saved_at", "")))
	return cheios[0]


func _ocupado(s: String) -> bool:
	return not _saves[s].is_empty()


static func resumo(save: Dictionary) -> String:
	if save.is_empty():
		return "vazio"
	if save.get("error", "") != "":
		return "não abre: %s" % save.error
	return "%s · %s · %s" % [save.lab, UIKit.date_br(save.date), UIKit.money_short(save.cash)]


func voltar() -> void:
	if _ocupado_criando:
		return
	if _tela == "logo":
		abrir("mundo")
	elif _tela == "mundo":
		abrir("cenario")
	elif _tela != "":
		abrir("")


func abrir(tela: String) -> void:
	_tela = tela
	_montar_principal()
	UIKit.clear(_lado)
	_lado.visible = tela != ""
	if tela == "":
		return
	var caixa := UIKit.vbox(12)
	_lado.add_child(caixa)
	match tela:
		"cenario":
			_cenario(caixa)
		"mundo":
			_mundo(caixa)
		"logo":
			_logo(caixa)
		"carregar":
			_carregar(caixa)
		"conquistas":
			_conquistas(caixa)
		"config":
			caixa.add_child(UIKit.heading("Configurações", 20))
			ajustes(caixa, escala_mudou.emit, volume_mudou.emit)


func _montar_principal() -> void:
	UIKit.clear(_principal)
	var titulo := UIKit.heading("SingulArity", 44)
	titulo.uppercase = true
	_principal.add_child(titulo)
	_principal.add_child(UIKit.wrap("Comece sozinho numa garagem e dispute o futuro da IA.", 14))
	_principal.add_child(HSeparator.new())
	var recente := SaveSystem.latest_slot()
	if recente != "":
		_principal.add_child(_item("Continuar", carregar.emit.bind(recente), ""))
		_principal.add_child(UIKit.wrap(resumo(_saves[recente]), 13))
	_principal.add_child(_item("Nova partida", abrir.bind("cenario"), "cenario"))
	var b := _item("Carregar", abrir.bind("carregar"), "carregar")
	b.disabled = not SaveSystem.SLOTS.any(_ocupado)
	_principal.add_child(b)
	_principal.add_child(_item("Conquistas", abrir.bind("conquistas"), "conquistas"))
	_principal.add_child(_item("Configurações", abrir.bind("config"), "config"))
	_principal.add_child(_item("Sair", func(): get_tree().quit(), ""))


func _item(texto: String, acao: Callable, tela: String) -> Button:
	var b := UIKit.button(texto, acao)
	b.toggle_mode = tela != ""
	b.set_pressed_no_signal(tela != "" and tela == ("cenario" if _tela in NOVA else _tela))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 48
	b.add_theme_font_size_override("font_size", UIKit.font_size(20))
	return b


# --- Nova partida -----------------------------------------------------------------

## Lista à esquerda, o cenário escolhido à direita.
func _cenario(caixa: VBoxContainer) -> void:
	caixa.add_child(UIKit.heading("Nova partida: o cenário", 20))
	var colecao := Colecao.ler()
	var linha := UIKit.hbox(20)
	caixa.add_child(linha)
	var lista := UIKit.vbox(6)
	lista.custom_minimum_size.x = LARGURA_CENARIOS
	linha.add_child(lista)
	for c in WorldSetup.scenarios(_data):
		var b := _opcao(("✓ " if colecao.has("cenario_" + c.id) else "") + c.name, c.id == rascunho.scenario,
			func(): rascunho.scenario = c.id; abrir("cenario"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lista.add_child(b)
	var def := _data.get_item("scenario", rascunho.scenario)
	var ficha := UIKit.vbox(12)
	ficha.size_flags_horizontal = SIZE_EXPAND_FILL
	linha.add_child(ficha)
	var topo := UIKit.hbox(12)
	topo.add_child(Conquistas.emblema(def.icon, true))
	var titulo := UIKit.vbox(2)
	titulo.size_flags_vertical = SIZE_SHRINK_CENTER
	titulo.add_child(UIKit.nome(def.name, 16))
	titulo.add_child(UIKit.muted("Começa em %d" % WorldSetup.start_year(_data, def.id), 14))
	topo.add_child(titulo)
	ficha.add_child(topo)
	ficha.add_child(UIKit.wrap(def.description, 14, UIKit.TEXT))
	ficha.add_child(Metas.trocas(def))
	if not def.conditions.is_empty():
		ficha.add_child(UIKit.heading("Objetivo até %s" % Metas.prazo(def), 14))
		for m in Metas.pedidos(def.conditions):
			ficha.add_child(UIKit.wrap("• %s" % m, 14, UIKit.TEXT))
	# Altura fixa: trocar de cenário não faz a janela pular.
	ficha.custom_minimum_size.y = ALTURA_CENARIO
	caixa.add_child(HSeparator.new())
	var pe := UIKit.hbox(12)
	pe.add_child(UIKit.button("Voltar", voltar, "Esc"))
	pe.add_child(UIKit.spacer())
	pe.add_child(UIKit.button("Configurar o mundo", abrir.bind("mundo")))
	caixa.add_child(pe)


func _mundo(caixa: VBoxContainer) -> void:
	caixa.add_child(UIKit.heading("Nova partida: o mundo", 20))
	var nome := LineEdit.new()
	nome.text = rascunho.lab
	nome.max_length = int(_data.get_config("balance").campus.name_max_length)
	nome.text_changed.connect(func(t): rascunho.lab = t; _conferir())
	_linha(caixa, "Laboratório", nome)

	var marca := UIKit.hbox(8)
	marca.add_child(LogoLab.new(_data, rascunho.logo, rascunho.lab, 48))
	for b in [UIKit.button("Personalizar", abrir.bind("logo")), UIKit.button("Sortear", func(): _sortear_logo(); abrir("mundo"))]:
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		marca.add_child(b)
	_linha(caixa, "Logo", marca)

	var dif := WorldSetup.difficulty(_data, rascunho.difficulty)
	_linha(caixa, "Dificuldade", _escolha(WorldSetup.cfg(_data).difficulties.map(func(d): return [d.name, d.id]), "difficulty"),
		"%s %s" % [dif.gain, dif.cost])

	_linha(caixa, "Labs rivais", _escolha(range(int(WorldSetup.cfg(_data).rivals_min), WorldSetup.max_rivals(_data) + 1).map(func(n): return [str(n), n]), "rivals"),
		"Menos rivais deixam mais mercado para você, e também menos papers para aproveitar e menos gente para buscar. Alguns só abrem depois de 2017.")

	_linha(caixa, "Dias por mês", _escolha(WorldSetup.days_options(_data).map(func(n): return [str(n), n]), "days"),
		"Dias de trabalho até o mês fechar. Assim, um mês dura %s minutos em 1x. Mais dias dão mais tempo para decidir e uma partida mais longa. Custos e prazos não mudam." % UIKit.num(WorldSetup.month_minutes(_data, rascunho.days), 0))

	# O tutorial ensina o começo de 2017; nos cenários ele atrapalharia.
	if rascunho.scenario == ScenarioSystem.FREE:
		_linha(caixa, "Tutorial", _escolha([["Com tutorial", true], ["Sem tutorial", false]], "tutorial"))

	var semente := LineEdit.new()
	semente.text = rascunho.seed
	semente.placeholder_text = "vazio = sorteada"
	semente.text_changed.connect(func(t): rascunho.seed = t; _conferir())
	_linha(caixa, "Seed", semente, "O número da partida. A mesma seed repete os mesmos sorteios.")

	var espacos := UIKit.hbox(6)
	for i in SaveSystem.SLOTS.size():
		var s: String = SaveSystem.SLOTS[i]
		espacos.add_child(_opcao("%d%s" % [i + 1, "" if _ocupado(s) else " · vazio"], s == slot, func(): slot = s; abrir("mundo")))
	_linha(caixa, "Salvar no espaço", espacos,
		"Ocupado: %s. Ele só é trocado quando você salvar a partida nova." % resumo(_saves[slot]) if _ocupado(slot) else "")

	caixa.add_child(HSeparator.new())
	var pe := UIKit.hbox(12)
	pe.add_child(UIKit.button("Voltar", voltar, "Esc"))
	_aviso = UIKit.wrap("", 14, UIKit.BAD)
	_aviso.size_flags_horizontal = SIZE_EXPAND_FILL
	_aviso.size_flags_vertical = SIZE_SHRINK_CENTER
	pe.add_child(_aviso)
	_avancar = UIKit.button("Criar o fundador", _comecar)
	pe.add_child(_avancar)
	caixa.add_child(pe)
	_conferir()


func _comecar() -> void:
	if WorldSetup.start_year(_data, rascunho.scenario) > int(_data.get_config("balance").start_year):
		# Os anos até lá são simulados de verdade: avisa e trava os botões.
		_aviso.text = "Simulando os anos até %d. Leva alguns segundos." % WorldSetup.start_year(_data, rascunho.scenario)
		_aviso.add_theme_color_override("font_color", UIKit.TEXT)
		for b in find_children("*", "Button", true, false):
			b.disabled = true
		_ocupado_criando = true
	comecar.emit(rascunho, slot)


func _logo(caixa: VBoxContainer) -> void:
	caixa.add_child(UIKit.heading("Logo do laboratório", 20))
	var editor := EditorLogo.new(_data, rascunho.logo, rascunho.lab)
	editor.mudou.connect(func(novo): rascunho.logo = novo)
	caixa.add_child(editor)
	caixa.add_child(HSeparator.new())
	var pronto := UIKit.button("Voltar ao mundo", abrir.bind("mundo"), "Esc")
	pronto.size_flags_horizontal = SIZE_SHRINK_BEGIN
	caixa.add_child(pronto)


func _sortear_logo() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	rascunho.logo = LogoSystem.draw(_data, rng)


func _linha(caixa: VBoxContainer, rotulo: String, controle: Control, ajuda: String = "") -> void:
	var linha := UIKit.hbox(12)
	var l := UIKit.muted(rotulo, 14)
	l.custom_minimum_size = Vector2(LARGURA_ROTULO, 34)
	l.size_flags_vertical = SIZE_SHRINK_BEGIN
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	linha.add_child(l)
	var direita := UIKit.vbox(4)
	direita.size_flags_horizontal = SIZE_EXPAND_FILL
	direita.add_child(controle)
	if ajuda != "":
		direita.add_child(UIKit.wrap(ajuda, 13))
	linha.add_child(direita)
	caixa.add_child(linha)


func _escolha(itens: Array, chave: String) -> HBoxContainer:
	var linha := UIKit.hbox(6)
	for i in itens:
		linha.add_child(_opcao(i[0], rascunho[chave] == i[1], func(): rascunho[chave] = i[1]; abrir("mundo")))
	return linha


static func _opcao(texto: String, ligada: bool, acao: Callable) -> Button:
	var b := UIKit.button(texto, acao)
	b.toggle_mode = true
	b.set_pressed_no_signal(ligada)
	b.custom_minimum_size.x = 42
	return b


func _conferir() -> void:
	_aviso.text = WorldSetup.error(_data, rascunho)
	_avancar.disabled = _aviso.text != ""


# --- Carregar e configurações -------------------------------------------------------

func _carregar(caixa: VBoxContainer) -> void:
	caixa.add_child(UIKit.heading("Carregar", 20))
	for i in SaveSystem.SLOTS.size():
		var s: String = SaveSystem.SLOTS[i]
		var linha := UIKit.hbox(12)
		linha.add_child(UIKit.label(str(i + 1), 16, UIKit.ACCENT))
		var textos := UIKit.vbox(2)
		textos.size_flags_horizontal = SIZE_EXPAND_FILL
		textos.add_child(UIKit.wrap(resumo(_saves[s]), 14, UIKit.TEXT if _ocupado(s) else UIKit.MUTED))
		if str(_saves[s].get("founder", "")) != "":
			textos.add_child(UIKit.wrap("Fundador: %s" % _saves[s].founder, 13))
		linha.add_child(textos)
		var b := UIKit.button("Carregar", carregar.emit.bind(s))
		b.disabled = not _ocupado(s) or _saves[s].get("error", "") != ""
		linha.add_child(b)
		caixa.add_child(linha)
		caixa.add_child(HSeparator.new())
	caixa.add_child(UIKit.button("Voltar", voltar, "Esc"))


## A coleção do jogador, somando todas as partidas.
func _conquistas(caixa: VBoxContainer) -> void:
	var todas := _data.get_all("achievement")
	var colecao := Colecao.ler()
	var tem := func(d): return colecao.has(d.id)
	caixa.add_child(UIKit.heading("Conquistas: %d de %d" % [todas.filter(tem).size(), todas.size()], 20))
	var rolagem := ScrollContainer.new()
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolagem.custom_minimum_size.y = ALTURA_LISTA
	var lista := UIKit.vbox(16)
	lista.size_flags_horizontal = SIZE_EXPAND_FILL
	rolagem.add_child(lista)
	caixa.add_child(rolagem)
	for cat in DataRegistry.ACHIEVEMENT_CATEGORIES:
		var itens := Conquistas.da_categoria(_data, cat)
		lista.add_child(Conquistas.categoria(cat, itens.filter(tem).size(), itens.size(),
			itens.map(func(d): return Conquistas.cartao(null, d, "", colecao.get(d.id, {}))), 1))
	var b := UIKit.button("Voltar", voltar, "Esc")
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	caixa.add_child(b)


## Ajustes que valem para o jogador, não para a partida. Também usados no menu do jogo.
static func ajustes(caixa: VBoxContainer, ao_mudar_escala: Callable, ao_mudar_volume: Callable) -> void:
	var tamanho := UIKit.hbox(8)
	tamanho.add_child(UIKit.label("Tamanho da interface"))
	tamanho.add_child(UIKit.spacer())
	for v in Preferencias.ESCALAS:
		tamanho.add_child(_opcao("%d%%" % roundi(v * 100), is_equal_approx(v, Preferencias.escala()), ao_mudar_escala.bind(v)))
	caixa.add_child(tamanho)
	var tela := UIKit.hbox(8)
	tela.add_child(UIKit.label("Tela cheia"))
	tela.add_child(UIKit.spacer())
	var cheia := CheckButton.new()
	cheia.focus_mode = FOCUS_NONE
	cheia.set_pressed_no_signal(Preferencias.tela_cheia())
	cheia.toggled.connect(func(ligada):
		Preferencias.gravar("tela_cheia", ligada)
		Preferencias.aplicar_tela())
	tela.add_child(cheia)
	caixa.add_child(tela)
	caixa.add_child(_volume("Música", "musica", ao_mudar_volume))
	caixa.add_child(_volume("Efeitos sonoros", "efeitos", ao_mudar_volume))
	var cena := UIKit.hbox(8)
	cena.add_child(UIKit.label("Cena do dia do lançamento"))
	cena.add_child(UIKit.spacer())
	var ligada := CheckButton.new()
	ligada.focus_mode = FOCUS_NONE
	ligada.set_pressed_no_signal(Preferencias.cena_lancamento())
	ligada.toggled.connect(func(v): Preferencias.gravar("cena_lancamento", v))
	cena.add_child(ligada)
	caixa.add_child(cena)


static func _volume(title: String, channel: String, apply: Callable) -> HBoxContainer:
	var row := UIKit.hbox(12)
	var caption := UIKit.label(title)
	caption.custom_minimum_size.x = LARGURA_ROTULO
	row.add_child(caption)
	var slider := HSlider.new()
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.value = Preferencias.volume(channel)
	slider.tooltip_text = title
	row.add_child(slider)
	var value := UIKit.label("%d%%" % slider.value)
	value.custom_minimum_size.x = 48
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	# Durante o arrasto, muda o som ao vivo e só grava no disco ao soltar.
	slider.drag_started.connect(func(): slider.set_meta("dragging", true))
	slider.value_changed.connect(func(v):
		value.text = "%d%%" % v
		apply.call(channel, int(v))
		if not slider.get_meta("dragging", false):
			Preferencias.gravar(channel, int(v)))
	slider.drag_ended.connect(func(changed):
		slider.set_meta("dragging", false)
		if changed:
			Preferencias.gravar(channel, int(slider.value))
			if channel == "efeitos" and UIKit.button_sound.is_valid():
				UIKit.button_sound.call())
	return row
