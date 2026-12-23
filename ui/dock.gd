class_name Dock
extends PanelContainer
## Barra de baixo. As abas ficam em grupos, pela pergunta que leva o jogador até
## elas: o dock mostra o grupo com um resumo da situação, e as abas dele ficam na
## `tira`, em cima da janela aberta. Aba nova entra num grupo, e o dock não cresce.
##
## Fora dos grupos: Construir, que é um modo; as abas de consulta, em que não se
## decide nada; e os cards, que só aparecem ou somem.

## [nome, ícone, abas]. A primeira aba é a que abre na primeira vez.
const GRUPOS := [
	["Lab", "pessoas", ["Pessoas", "Fundador", "Compute"]],            # com quem e com o que se trabalha
	["Criação", "modelos", ["Modelos", "Pesquisa", "Produtos"]],       # o que está sendo feito
	["Setor", "mundo", ["Mercado", "Mundo"]],                          # o que acontece lá fora
	["Empresa", "financas", ["Painel", "Finanças", "Investidores", "Estratégia"]],  # dinheiro e rumo
]
const CONSULTA := ["Conquistas", "Glossário"]
const ALTURA := 58.0
const LARGURA_GRUPO := 168.0       # fixa: o resumo muda todo dia, e o dock não pode dançar
const ALTURA_TIRA := 38.0

var tira: HBoxContainer            # vai na camada das abas, em cima da janela

var _botoes := {}                  # aba de consulta, card ou Construir -> botão
var _grupos := {}                  # nome do grupo -> {botao, resumo}
var _marcas := {}                  # nome do grupo, da aba ou do botão -> Label
var _da_tira := {}                 # aba -> botão da tira
var _ultima := {}                  # grupo -> última aba aberta


## `paineis` é Main.PANELS e `cards`, Main.CARDS. `alternar` abre ou fecha pelo
## nome; `abrir` só abre.
func _init(paineis: Array, cards: Array, alternar: Callable, abrir: Callable) -> void:
	add_theme_stylebox_override("panel", Janela.moldura())
	var linha := UIKit.hbox(4)
	add_child(linha)
	var obra := _botao(Pendencias.CONSTRUIR, "construir", alternar, "B: comprar móveis, mudar de prédio e cuidar da marca")
	obra.text = Pendencias.CONSTRUIR
	obra.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	obra.custom_minimum_size.x = 78
	linha.add_child(obra)
	linha.add_child(VSeparator.new())
	for g in GRUPOS:
		linha.add_child(_botao_grupo(g, alternar, abrir))
	linha.add_child(VSeparator.new())
	for c in cards:
		var b := _botao(c[0], c[2], alternar, "Mostrar ou esconder: %s%s" % [c[0], " (L)" if c[1] == "Log" else ""])
		# Cartão à vista é só um traço âmbar: o botão cheio fica para a aba aberta.
		var aceso := UIKit.control_box(UIKit.CARD, UIKit.CARD, 5)
		aceso.set_corner_radius_all(0)
		aceso.set_border_width_all(0)
		aceso.border_width_bottom = 3
		aceso.border_color = UIKit.PRESSED
		b.add_theme_stylebox_override("pressed", aceso)
		b.add_theme_stylebox_override("hover_pressed", aceso)
		linha.add_child(b)
	linha.add_child(VSeparator.new())
	tira = UIKit.hbox(4)
	tira.mouse_filter = MOUSE_FILTER_IGNORE
	tira.visible = false
	for i in paineis.size():
		var nome: String = paineis[i][0]
		var tecla := "F%d" % (i + 1) if i < 12 else ""
		if nome in CONSULTA:
			linha.add_child(_botao(nome, paineis[i][2], alternar, nome))
		else:
			_da_tira[nome] = _aba_da_tira(nome, paineis[i][2], abrir, tecla)
	# Na ordem do grupo, que não é a das teclas.
	for g in GRUPOS:
		for nome in g[2]:
			tira.add_child(_da_tira[nome])


## Nome do grupo de uma aba; "" para as de consulta.
static func grupo_de(aba: String) -> String:
	for g in GRUPOS:
		if aba in g[2]:
			return g[0]
	return ""


## Onde clicar para chegar a `nome` com a aba `aberta`: a tira, se o grupo já está
## aberto; senão, o dock. O tutorial aponta para cá.
func onde(nome: String, aberta: String) -> Control:
	var g := grupo_de(nome)
	if g == "":
		return _botoes.get(nome)
	return _da_tira[nome] if grupo_de(aberta) == g else _grupos[g].botao


## Partida nova: cada grupo volta a abrir na primeira aba.
func esquecer() -> void:
	_ultima = {}


## Acende o que está à vista e monta a tira do grupo aberto.
func marcar(aberta: String, a_vista: Callable) -> void:
	for nome in _botoes:
		_botoes[nome].set_pressed_no_signal(a_vista.call(nome))
	var grupo := grupo_de(aberta)
	if grupo != "":
		_ultima[grupo] = aberta
	for g in _grupos:
		_grupos[g].botao.set_pressed_no_signal(g == grupo)
		_grupos[g].resumo.add_theme_color_override("font_color", UIKit.ON_PRESSED if g == grupo else UIKit.MUTED)
	tira.visible = grupo != ""
	for nome in _da_tira:
		_da_tira[nome].visible = grupo_de(nome) == grupo
		_da_tira[nome].set_pressed_no_signal(nome == aberta)
	tira.reset_size()


## `niveis`: aba -> pior pendência. O grupo mostra a mais grave das abas dele.
## Sugestão não marca nada: marca em tudo deixa de ser sinal.
func avisar(niveis: Dictionary) -> void:
	var todos := niveis.duplicate()
	for g in GRUPOS:
		for nivel in Pendencias.ORDEM:
			if g[2].any(func(aba): return niveis.get(aba, "") == nivel):
				todos[g[0]] = nivel
				break
	for nome in _marcas:
		var nivel: String = todos.get(nome, "")
		_marcas[nome].text = UIKit.LEVEL_SYMBOLS[nivel] if nivel in [Pendencias.URGENTE, Pendencias.ATENCAO] else ""
		_marcas[nome].add_theme_color_override("font_color", UIKit.LEVEL_COLORS.get(nivel, UIKit.TEXT))


func atualizar(sim: Simulation) -> void:
	for g in _grupos:
		_grupos[g].resumo.text = resumo(sim, g)


## A situação do grupo numa frase curta.
static func resumo(sim: Simulation, grupo: String) -> String:
	var s := sim.state
	match grupo:
		"Lab":
			var n := s.employees.size()
			return "Só você" if n == 0 else "%d %s" % [n, "pessoa" if n == 1 else "pessoas"]
		"Criação":
			if not s.training.is_empty():
				return _com_prazo(str(s.training.name), ModelSystem.eta_days(sim))
			var alvo := ResearchSystem.current_target(sim)
			if alvo != "":
				return _com_prazo(str(sim.data.get_item("tech", alvo).get("name", alvo)), ResearchSystem.eta_days(sim))
			return "Nada em andamento"
		"Setor":
			var lugar := Cartoes.ordem_placar(sim).find_custom(func(l): return l.id == "player") + 1
			return "%dº lugar · %s" % [lugar, UIKit.pct(s.market_share)]
		"Empresa":
			if s.statements.is_empty():
				return "Primeiro mês"
			var saldo := int(s.statements.back().get("net_income", 0))
			return "%s%s no mês" % ["+" if saldo > 0 else "", UIKit.money_short(saldo)]
	return ""


## O prazo vem antes: se o nome for longo, é ele que o corte leva.
static func _com_prazo(nome: String, dias: int) -> String:
	return "%s · %s" % ["parado" if dias < 0 else UIKit.days(dias), nome]


# --- Botões -----------------------------------------------------------------------

func _botao_grupo(g: Array, alternar: Callable, abrir: Callable) -> Button:
	var b := UIKit.button("", func():
		var ultima: String = _ultima.get(g[0], g[2][0])
		# Clicar no grupo aberto fecha a janela, como nos outros botões.
		if _grupos[g[0]].botao.button_pressed:
			abrir.call(ultima)
		else:
			alternar.call(ultima), ", ".join(g[2]))
	_vestir(b)
	b.custom_minimum_size = Vector2(LARGURA_GRUPO, ALTURA)
	var linha := UIKit.hbox(9)
	linha.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	linha.offset_left = 10
	linha.offset_right = -8
	linha.mouse_filter = MOUSE_FILTER_IGNORE
	linha.add_child(Icones.novo(g[1], UIKit.TEXT, 26))
	var textos := UIKit.vbox(-2)
	textos.alignment = BoxContainer.ALIGNMENT_CENTER
	textos.size_flags_horizontal = SIZE_EXPAND_FILL
	textos.mouse_filter = MOUSE_FILTER_IGNORE
	textos.add_child(UIKit.heading(g[0], 14))
	var resumo_label := UIKit.muted("", 13)
	resumo_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	textos.add_child(resumo_label)
	linha.add_child(textos)
	b.add_child(linha)
	_por_marca(b, g[0])
	_grupos[g[0]] = {"botao": b, "resumo": resumo_label}
	return b


func _botao(nome: String, icone: String, alternar: Callable, dica: String) -> Button:
	var b := UIKit.button("", alternar.bind(nome), dica)
	_vestir(b)
	b.icon = Icones.textura(icone)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", UIKit.font_size(13))
	b.custom_minimum_size = Vector2(40, ALTURA)
	_por_marca(b, nome)
	_botoes[nome] = b
	return b


func _aba_da_tira(nome: String, icone: String, abrir: Callable, tecla: String) -> Button:
	var b := UIKit.button(nome, func():
		abrir.call(nome), tecla)
	b.toggle_mode = true
	b.focus_mode = FOCUS_NONE
	b.icon = Icones.textura(icone, 18)
	b.add_theme_constant_override("icon_max_width", 18)
	b.add_theme_constant_override("h_separation", 7)
	b.custom_minimum_size.y = ALTURA_TIRA
	_cores_do_icone(b)
	for estado in [["normal", UIKit.LINE, UIKit.BORDER], ["hover", UIKit.CARD, UIKit.BORDER], ["pressed", UIKit.PRESSED, UIKit.PRESSED], ["hover_pressed", UIKit.PRESSED, UIKit.PRESSED]]:
		var caixa := UIKit.control_box(estado[1], estado[2], 14)
		caixa.corner_radius_bottom_left = 0
		caixa.corner_radius_bottom_right = 0
		caixa.border_width_bottom = 0
		b.add_theme_stylebox_override(estado[0], caixa)
	_por_marca(b, nome)
	return b


func _vestir(b: Button) -> void:
	b.toggle_mode = true
	b.focus_mode = FOCUS_NONE  # sem foco, o Espaço sempre pausa
	_cores_do_icone(b)
	b.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, UIKit.CARD, 5))
	b.add_theme_stylebox_override("hover", UIKit.control_box(UIKit.CARD_HOVER, UIKit.BORDER, 5))
	b.add_theme_stylebox_override("pressed", UIKit.control_box(UIKit.PRESSED, UIKit.PRESSED, 5))
	b.add_theme_stylebox_override("hover_pressed", UIKit.control_box(UIKit.PRESSED, UIKit.PRESSED, 5))


func _cores_do_icone(b: Button) -> void:
	b.add_theme_color_override("icon_normal_color", UIKit.MUTED)
	b.add_theme_color_override("icon_hover_color", UIKit.ACCENT)
	b.add_theme_color_override("icon_pressed_color", UIKit.ON_PRESSED)
	b.add_theme_color_override("icon_hover_pressed_color", UIKit.ON_PRESSED)


func _por_marca(b: Button, nome: String) -> void:
	var marca := UIKit.label("", 13)
	marca.mouse_filter = MOUSE_FILTER_IGNORE
	marca.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	marca.grow_horizontal = GROW_DIRECTION_BEGIN
	marca.offset_left = -5
	marca.offset_right = -5
	b.add_child(marca)
	_marcas[nome] = marca
