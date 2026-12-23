class_name LetreiroAnimado
extends Control
## Texto grande em que cada letra cai no lugar, uma depois da outra. `t` vai de 0
## (nada) a 1 (tudo assentado). Encolhe a fonte para caber na largura.

const QUEDA := 46.0
## Parte de `t` que cada letra leva para assentar; o resto é o atraso entre elas.
const CADA := 0.45
const MENOR := 26

var t := 1.0:
	set(v):
		t = v
		queue_redraw()
var _texto: String
var _cor: Color
var _tamanho: int


func _init(texto: String, tamanho: int, cor: Color, caixa: Vector2) -> void:
	_texto = texto
	_cor = cor
	size = caixa
	mouse_filter = MOUSE_FILTER_IGNORE
	_tamanho = tamanho
	while _tamanho > MENOR and _largura(texto) > caixa.x:
		_tamanho -= 2


func _largura(texto: String) -> float:
	return UIKit.heading_font.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, _tamanho).x


func _draw() -> void:
	var fonte := UIKit.heading_font
	var x := (size.x - _largura(_texto)) / 2.0
	var y := (size.y + fonte.get_ascent(_tamanho) - fonte.get_descent(_tamanho)) / 2.0
	for i in _texto.length():
		var inicio := (1.0 - CADA) * i / maxf(1.0, _texto.length() - 1)
		var p := clampf((t - inicio) / CADA, 0.0, 1.0)
		if p <= 0.0:
			continue
		var queda: float = Tween.interpolate_value(-QUEDA, QUEDA, p, 1.0, Tween.TRANS_BACK, Tween.EASE_OUT)
		# A largura do trecho já escrito, e não a soma das letras, mantém o kerning.
		draw_string(fonte, Vector2(x + _largura(_texto.left(i)), y + queda), _texto[i], HORIZONTAL_ALIGNMENT_LEFT, -1, _tamanho,
			Color(_cor, minf(1.0, p * 2.5)))
