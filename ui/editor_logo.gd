class_name EditorLogo
extends HBoxContainer
## Editor da logo do laboratório: forma, símbolo, padrão, borda e cores, com
## sorteio. Usado na nova partida e no card Construir. Não toca na partida: quem
## usa lê `logo` e decide o que fazer.

## Largura e altura da grade de vértices: 8 px por unidade.
const LADO_DA_GRADE := 384

signal mudou(logo: Dictionary)

## Quem mostra o editor durante a partida. A tela principal preenche.
static var abridor: Callable

const LARGURA_ESCOLHAS := 484.0
const ESTADOS := ["normal", "hover", "pressed", "hover_pressed", "disabled"]
const TITULOS := {"shape": "Forma", "symbol": "Símbolo", "ink": "Cor do símbolo", "color": "Cor do fundo",
	"pattern": "Padrão", "detail": "Cor do padrão", "border": "Borda"}

var logo := {}

var _data: DataRegistry
var _nome: String
var _escolhas: VBoxContainer
var _amostras: Array[LogoLab] = []
## "shape" ou "symbol" enquanto o jogador mexe nos vértices; "" nas peças.
var _desenhando := ""


func _init(data: DataRegistry, inicial: Dictionary, nome: String) -> void:
	_data = data
	_nome = nome
	logo = inicial.duplicate()
	add_theme_constant_override("separation", 20)
	var esquerda := UIKit.vbox(12)
	esquerda.size_flags_vertical = SIZE_SHRINK_BEGIN
	add_child(esquerda)
	esquerda.add_child(_amostra(148))
	# Nos tamanhos em que ele aparece no jogo.
	var pequenos := UIKit.hbox(12)
	for lado in [48, 22]:
		pequenos.add_child(_amostra(lado))
	esquerda.add_child(pequenos)
	esquerda.add_child(UIKit.wrap(nome, 14, UIKit.ACCENT))
	esquerda.add_child(UIKit.button("Sortear", sortear))
	_escolhas = UIKit.vbox(4)
	_escolhas.custom_minimum_size.x = LARGURA_ESCOLHAS
	add_child(_escolhas)
	_refazer()


## Sorteio só de aparência: não usa o RNG da partida.
func sortear() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var novo := LogoSystem.draw(_data, rng)
	for chave in ["shape_points", "symbol_points"]:  # o desenho do jogador não se perde
		if logo.has(chave):
			novo[chave] = logo[chave]
	_desenhando = ""
	_definir(novo)


func _amostra(lado: int) -> LogoLab:
	var i := LogoLab.new(_data, logo, _nome, lado)
	_amostras.append(i)
	return i


func _trocar(chave: String, id: String) -> void:
	_definir(LogoSystem.change(_data, logo, chave, id))


func _definir(novo: Dictionary) -> void:
	logo = novo
	_refazer()
	mudou.emit(logo)


func _refazer() -> void:
	for a in _amostras:
		a.mostrar(logo, _nome)
	UIKit.clear(_escolhas)
	if _desenhando != "":
		_vertices()
		return
	for chave in TITULOS:
		if chave == "detail" and logo.pattern == "liso":
			continue
		var titulo := UIKit.hbox(8)
		titulo.add_child(UIKit.muted("%s: %s" % [TITULOS[chave], _nome_da_opcao(chave)], 12))
		_escolhas.add_child(titulo)
		var linha := HFlowContainer.new()
		linha.add_theme_constant_override("h_separation", 3)
		linha.add_theme_constant_override("v_separation", 3)
		if chave in ["ink", "detail"]:
			linha.add_child(_texto("Auto", chave, LogoSystem.AUTO, "O jogo escolhe a cor que se lê melhor"))
		for o in LogoSystem.options(_data, chave):
			linha.add_child(_cor(chave, o) if chave in ["ink", "detail", "color"] else _peca(chave, o))
		if chave in ["shape", "symbol"]:
			if logo.has(chave + "_points"):
				linha.add_child(_peca(chave, {"id": LogoSystem.FREE, "name": "Seu desenho"}))
			titulo.add_child(UIKit.spacer())
			var editar := UIKit.button("Editar vértices", _desenhar.bind(chave), "Desenhe a partir da peça escolhida")
			editar.focus_mode = FOCUS_NONE
			editar.add_theme_font_size_override("font_size", UIKit.font_size(12))
			titulo.add_child(editar)
		_escolhas.add_child(linha)
	_escolhas.add_child(UIKit.muted("Tamanho e giro do símbolo", 12))
	var ajustes := UIKit.hbox(4)
	for o in LogoSystem.options(_data, "size"):
		ajustes.add_child(_texto(o.name, "size", o.id))
	ajustes.add_child(UIKit.spacer())
	ajustes.add_child(UIKit.button("Girar 45°", _girar))
	_escolhas.add_child(ajustes)


## A grade de vértices no lugar das peças. As amostras ao lado mudam junto.
func _vertices() -> void:
	var chave := _desenhando
	_escolhas.add_child(UIKit.label("Vértices: %s" % str(TITULOS[chave]).to_lower(), 14, UIKit.ACCENT))
	var tela := TelaVertices.new(_data, logo, chave, LADO_DA_GRADE)
	tela.mudou.connect(func(novo):
		logo = novo
		for a in _amostras:
			a.mostrar(logo, _nome)
		mudou.emit(logo))
	_escolhas.add_child(tela)
	_escolhas.add_child(UIKit.wrap("Arraste um ponto para mover e um + para criar outro. Botão direito apaga.", 12))
	var acoes := HFlowContainer.new()
	acoes.add_theme_constant_override("h_separation", 4)
	acoes.add_theme_constant_override("v_separation", 4)
	var botoes := {}
	for b in [["curva", "Curva", tela.alternar_curva, "Canto reto ou curva no ponto escolhido"],
			["apagar", "Apagar ponto", tela.apagar_ponto, "Delete ou botão direito"],
			["parte", "Nova parte", tela.nova_parte, "Outro contorno. Dentro de uma parte, abre um furo"],
			["sem_parte", "Apagar parte", tela.apagar_parte, "Apaga o contorno escolhido"],
			["desfazer", "Desfazer", tela.desfazer, "Volta uma mudança"]]:
		if chave == "shape" and b[0] in ["parte", "sem_parte"]:
			continue
		var botao := UIKit.button(b[1], b[2], b[3])
		botao.focus_mode = FOCUS_NONE
		botao.add_theme_font_size_override("font_size", UIKit.font_size(12))
		botoes[b[0]] = botao
		acoes.add_child(botao)
	botoes.curva.toggle_mode = true
	_escolhas.add_child(acoes)
	var atualizar := func():
		for acao in botoes:
			botoes[acao].disabled = not tela.pode(acao)
		botoes.curva.set_pressed_no_signal(tela.em_curva())
	tela.selecao_mudou.connect(atualizar)
	atualizar.call()
	var volta := UIKit.button("Voltar às peças", _desenhar.bind(""))
	volta.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_escolhas.add_child(volta)


func _desenhar(chave: String) -> void:
	_desenhando = chave
	_refazer()


func _nome_da_opcao(chave: String) -> String:
	if LogoSystem.is_free(logo, chave):
		return "seu desenho"
	return str(LogoSystem.option(_data, chave, logo[chave]).get("name", "automática"))


func _girar() -> void:
	var voltas := LogoSystem.options(_data, "turn").map(func(o): return o.id)
	_trocar("turn", voltas[(voltas.find(logo.turn) + 1) % voltas.size()])


## A opção aparece na própria logo do jogador, e não solta.
func _peca(chave: String, o: Dictionary) -> Button:
	var b := _botao(chave, o.id, o.name)
	b.custom_minimum_size = Vector2(34, 34)
	var i := LogoLab.new(_data, LogoSystem.change(_data, logo, chave, o.id), _nome, 28)
	i.position = Vector2(3, 3)
	b.add_child(i)
	for estado in ESTADOS:
		b.add_theme_stylebox_override(estado, _moldura(UIKit.CARD, estado, 1))
	return b


func _cor(chave: String, o: Dictionary) -> Button:
	var b := _botao(chave, o.id, o.name)
	b.custom_minimum_size = Vector2(22, 22)
	for estado in ESTADOS:
		b.add_theme_stylebox_override(estado, _moldura(Color(str(o.hex)), estado, 0))
	return b


func _texto(texto: String, chave: String, id: String, dica: String = "") -> Button:
	var b := _botao(chave, id, dica)
	b.text = texto
	b.add_theme_font_size_override("font_size", UIKit.font_size(12))
	return b


func _botao(chave: String, id: String, dica: String) -> Button:
	var b := UIKit.button("", _trocar.bind(chave, id), dica)
	b.focus_mode = FOCUS_NONE
	b.toggle_mode = true
	b.set_pressed_no_signal(logo[chave] == id)
	var motivo := LogoSystem.error(_data, LogoSystem.change(_data, logo, chave, id))
	if motivo != "":
		b.disabled = true
		b.modulate.a = 0.3
		b.tooltip_text = motivo
	return b


static func _moldura(fundo: Color, estado: String, margem: int) -> StyleBoxFlat:
	var ligado := "pressed" in estado
	var s := UIKit.control_box(fundo, UIKit.TEXT if ligado or estado == "hover" else UIKit.BORDER, margem)
	s.set_border_width_all(3 if ligado else 1)
	return s
