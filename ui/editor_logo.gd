class_name EditorLogo
extends HBoxContainer
## Editor do logo do laboratório: forma, símbolo, padrão, borda e cores, com
## sorteio. Usado na nova partida e no card Construir. Não toca na partida: quem
## usa lê `logo` e decide o que fazer.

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
	_definir(LogoSystem.draw(_data, rng))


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
	for chave in TITULOS:
		if chave == "detail" and logo.pattern == "liso":
			continue
		_escolhas.add_child(UIKit.muted("%s: %s" % [TITULOS[chave], _nome_da_opcao(chave)], 12))
		var linha := HFlowContainer.new()
		linha.add_theme_constant_override("h_separation", 3)
		linha.add_theme_constant_override("v_separation", 3)
		if chave in ["ink", "detail"]:
			linha.add_child(_texto("Auto", chave, LogoSystem.AUTO, "O jogo escolhe a cor que se lê melhor"))
		for o in LogoSystem.options(_data, chave):
			linha.add_child(_cor(chave, o) if chave in ["ink", "detail", "color"] else _peca(chave, o))
		_escolhas.add_child(linha)
	_escolhas.add_child(UIKit.muted("Tamanho e giro do símbolo", 12))
	var ajustes := UIKit.hbox(4)
	for o in LogoSystem.options(_data, "size"):
		ajustes.add_child(_texto(o.name, "size", o.id))
	ajustes.add_child(UIKit.spacer())
	ajustes.add_child(UIKit.button("Girar 45°", _girar))
	_escolhas.add_child(ajustes)


func _nome_da_opcao(chave: String) -> String:
	return str(LogoSystem.option(_data, chave, logo[chave]).get("name", "automática"))


func _girar() -> void:
	var voltas := LogoSystem.options(_data, "turn").map(func(o): return o.id)
	_trocar("turn", voltas[(voltas.find(logo.turn) + 1) % voltas.size()])


## A opção aparece no próprio logo do jogador, e não solta.
func _peca(chave: String, o: Dictionary) -> Button:
	var b := _botao(chave, o.id, o.name)
	b.custom_minimum_size = Vector2(37, 37)
	var i := LogoLab.new(_data, LogoSystem.change(_data, logo, chave, o.id), _nome, 29)
	i.position = Vector2(4, 4)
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
