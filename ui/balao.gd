class_name Balao
extends PanelContainer
## Pensamento por extenso, com as bolinhas que descem até a cabeça da pessoa. A
## seta e a palavra dizem o mesmo que a cor da borda.

const LARGURA := 236.0
const RABO := 20.0             # espaço das bolinhas, embaixo
const BOLINHAS := [[6.0, 4.5], [15.0, 2.5]]  # [distância do balão, raio]

var _motivo: Label
var _frase: Label
var _caixa: StyleBoxFlat
var _escrito := {}


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_caixa = UIKit.control_box(UIKit.CARD, UIKit.GOOD, 9)
	_caixa.set_corner_radius_all(12)
	_caixa.set_border_width_all(2)
	_caixa.shadow_color = Color(0, 0, 0, 0.25)
	_caixa.shadow_size = 4
	add_theme_stylebox_override("panel", _caixa)
	var linhas := UIKit.vbox(0)
	_motivo = UIKit.label("", 12)
	_frase = UIKit.wrap("", 14, UIKit.TEXT)
	for l in [linhas, _motivo, _frase]:
		l.mouse_filter = MOUSE_FILTER_IGNORE
	linhas.add_child(_motivo)
	linhas.add_child(_frase)
	add_child(linhas)


## `fala` vem de Pensamentos.falas.
func escrever(fala: Dictionary) -> void:
	var p: Dictionary = fala.pensamento
	if _escrito == p:
		return
	_escrito = p
	var cor := UIKit.GOOD if p.good else UIKit.BAD
	_caixa.border_color = cor
	_motivo.text = "%s %s %+d%s" % ["▲" if p.good else "▼", p.text, int(roundf(p.value)), p.unit if p.unit != "" else " na moral"]
	if p.unit != "":
		_motivo.text += " na produção"
	_motivo.add_theme_color_override("font_color", cor)
	_frase.text = p.line
	# A caixa abraça frase curta e quebra a comprida.
	var letras: float = _frase.get_theme_font("font").get_string_size(p.line, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.font_size(14)).x
	_frase.custom_minimum_size.x = minf(ceilf(letras) + 4.0, LARGURA)
	reset_size()
	queue_redraw()


## Onde o balão fica para apontar para este ponto da tela.
func lugar(cabeca: Vector2) -> Rect2:
	reset_size()
	return Rect2(cabeca - Vector2(size.x / 2.0, size.y + RABO), size)


func _draw() -> void:
	for b in BOLINHAS:
		var c := Vector2(size.x / 2.0 - b[0] * 0.25, size.y + b[0])
		draw_circle(c, b[1] + 2.0, _caixa.border_color)
		draw_circle(c, b[1], UIKit.CARD)
