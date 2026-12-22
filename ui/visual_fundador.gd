class_name VisualFundador
extends HBoxContainer
## Retrato e escolhas de aparência do fundador. Usado na criação e na aba
## Fundador. Não toca na partida: quem usa lê `look` e decide o que fazer.

signal mudou(look: Dictionary)

const TITULOS := {"rosto": "Rosto", "pele": "Pele", "cabelo": "Cabelo", "cor_cabelo": "Cor do cabelo", "barba": "Barba",
	"roupa": "Roupa", "cor_roupa": "Cor da roupa", "acessorio": "Acessório"}
const LARGURA_ESCOLHAS := 236.0

var look := {}

var _opcoes: Dictionary
var _retrato: Retrato
var _escolhas: VBoxContainer


func _init(opcoes: Dictionary, inicial: Dictionary, tamanho: Vector2) -> void:
	_opcoes = opcoes
	look = inicial.duplicate()
	add_theme_constant_override("separation", 14)
	_retrato = Retrato.new(tamanho)
	_retrato.size_flags_vertical = SIZE_SHRINK_BEGIN
	add_child(_retrato)
	_escolhas = UIKit.vbox(5)
	_escolhas.custom_minimum_size.x = LARGURA_ESCOLHAS
	add_child(_escolhas)
	_refazer()


func definir(novo: Dictionary) -> void:
	look = novo.duplicate()
	_refazer()
	mudou.emit(look)


## Sorteio só de aparência: não usa o RNG da partida, para a seed continuar
## reproduzindo o mesmo jogo.
func sortear() -> void:
	var novo := {}
	for chave in FounderSystem.LOOK_KEYS:
		var lista: Array = _opcoes[chave]
		novo[chave] = _valor(lista[randi() % lista.size()].id)
	definir(novo)


static func _valor(id):
	return int(id) if id is float else id


func _refazer() -> void:
	_retrato.mostrar(look)
	UIKit.clear(_escolhas)
	for chave in TITULOS:
		_escolhas.add_child(UIKit.muted(TITULOS[chave], 12))
		if _opcoes[chave][0].has("color"):
			_escolhas.add_child(_cores(chave))
		else:
			var itens: Array = _opcoes[chave].map(func(o): return [o.name, _valor(o.id)])
			var atual := itens.find_custom(func(i): return i[1] == look[chave])
			_escolhas.add_child(UIKit.option(itens, atual, _trocar.bind(chave)))


func _trocar(valor, chave: String) -> void:
	look[chave] = valor
	_retrato.mostrar(look)
	mudou.emit(look)


func _cores(chave: String) -> Control:
	var linha := UIKit.hbox(4)
	var grupo := ButtonGroup.new()
	for o in _opcoes[chave]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		b.custom_minimum_size = Vector2(26, 26)
		b.tooltip_text = o.name
		var cor := Color(str(o.color))
		b.add_theme_stylebox_override("normal", _amostra(cor, UIKit.BORDER, 1))
		b.add_theme_stylebox_override("hover", _amostra(cor, UIKit.TEXT, 2))
		b.add_theme_stylebox_override("pressed", _amostra(cor, UIKit.ACCENT, 4))
		b.add_theme_stylebox_override("hover_pressed", _amostra(cor, UIKit.ACCENT, 4))
		b.set_pressed_no_signal(_valor(o.id) == look[chave])
		b.pressed.connect(_trocar.bind(_valor(o.id), chave))
		linha.add_child(b)
	return linha


static func _amostra(cor: Color, borda: Color, largura: int) -> StyleBoxFlat:
	var s := UIKit.control_box(cor, borda, 2)
	s.set_border_width_all(largura)
	return s
