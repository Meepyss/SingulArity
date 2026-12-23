class_name LinhaDoTempo
extends Control
## Fatia de mercado da partida inteira, com um pino numerado em cada momento.
## O número é o mesmo da lista ao lado, então o gráfico não precisa de texto.

const PAD_LEFT := 52.0
const PAD_RIGHT := 16.0
const PAD_BOTTOM := 22.0
const RAIO := 10.0
## Pinos próximos sobem um andar em vez de se cobrir.
const ANDARES := 3

var _meses: Array  # "AAAA-MM", um por valor
var _meu: Array
var _rival: Array
var _momentos: Array
var _nome: String


## `rival`: a maior fatia entre os rivais em cada mês.
func _init(meses: Array, meu: Array, rival: Array, momentos: Array, nome: String) -> void:
	_meses = meses
	_meu = meu
	_rival = rival
	_momentos = momentos
	_nome = nome
	custom_minimum_size = Vector2(400, 190)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func cor(m: Dictionary) -> Color:
	return UIKit.BAD if m.kind == "crise" else UIKit.PRESSED


func _plot() -> Rect2:
	var topo := ANDARES * (RAIO * 2.0 + 2.0) + 4.0
	return Rect2(PAD_LEFT, topo, size.x - PAD_LEFT - PAD_RIGHT, size.y - topo - PAD_BOTTOM)


## Posição de cada pino: [Vector2 do centro, x no gráfico].
func pinos() -> Array:
	var p := _plot()
	var livre := []  # até que x cada andar está ocupado
	livre.resize(ANDARES)
	livre.fill(-INF)
	var out := []
	for m in _momentos:
		var x := p.position.x + p.size.x * _fracao(str(m.date))
		var andar := 0
		while andar < ANDARES - 1 and livre[andar] > x - RAIO:
			andar += 1
		var centro := maxf(x, livre[andar] + RAIO + 1.0)
		livre[andar] = centro + RAIO
		out.append([Vector2(centro, p.position.y - 4.0 - RAIO - andar * (RAIO * 2.0 + 2.0)), x])
	return out


func _fracao(iso: String) -> float:
	if _meses.size() < 2:
		return 0.0
	var d := SimDate.from_iso(iso)
	var meses := d.months_since(SimDate.from_iso(str(_meses[0]) + "-01")) + (d.day - 1) / 31.0
	return clampf(meses / (_meses.size() - 1), 0.0, 1.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := UIKit.font_size(12)
	var p := _plot()
	var teto := 0.1
	for v in _meu + _rival:
		teto = maxf(teto, float(v))
	teto = minf(1.0, ceilf(teto * 10.0) / 10.0)
	for k in 3:
		var y := p.end.y - p.size.y * k / 2.0
		draw_line(Vector2(p.position.x, y), Vector2(p.end.x, y), UIKit.LINE, 1.0)
		draw_string(font, Vector2(0, y + 4), UIKit.pct(teto * k / 2.0, 0), HORIZONTAL_ALIGNMENT_RIGHT, PAD_LEFT - 8, fs, UIKit.MUTED)
	var ultimo := -INF
	for i in _meses.size():
		var x := p.position.x + p.size.x * i / maxf(1.0, _meses.size() - 1)
		if str(_meses[i]).ends_with("-01") and x - ultimo > 46.0 and x < p.end.x - 20.0:
			ultimo = x
			draw_string(font, Vector2(x - 14, size.y - 4), str(_meses[i]).left(4), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
	_curva(p, _rival, teto, UIKit.MUTED, false)
	_curva(p, _meu, teto, UIKit.ACCENT, true)
	var onde := pinos()
	for i in onde.size():
		var c: Vector2 = onde[i][0]
		draw_line(Vector2(onde[i][1], p.position.y - 3.0), Vector2(onde[i][1], p.end.y), Color(UIKit.MUTED, 0.45), 1.0)
		draw_line(c, Vector2(onde[i][1], p.position.y - 3.0), Color(UIKit.MUTED, 0.45), 1.0)
	for i in onde.size():
		numero(self, onde[i][0], i + 1, cor(_momentos[i]), font)


func _curva(p: Rect2, valores: Array, teto: float, tinta: Color, cheia: bool) -> void:
	var pts := PackedVector2Array()
	for i in mini(valores.size(), _meses.size()):
		pts.append(Vector2(p.position.x + p.size.x * i / maxf(1.0, _meses.size() - 1), p.end.y - p.size.y * minf(float(valores[i]) / teto, 1.0)))
	if pts.size() < 2:
		return
	if cheia:
		# Faixas por mês: um polígono só falha quando a curva encosta no zero.
		for i in pts.size() - 1:
			if pts[i].y < p.end.y - 0.5 or pts[i + 1].y < p.end.y - 0.5:
				draw_primitive([pts[i], pts[i + 1], Vector2(pts[i + 1].x, p.end.y), Vector2(pts[i].x, p.end.y)],
					[Color(tinta, 0.18), Color(tinta, 0.18), Color(tinta, 0.18), Color(tinta, 0.18)], [])
	draw_polyline(pts, tinta, 2.5 if cheia else 1.5, true)


static func numero(onde: CanvasItem, centro: Vector2, n: int, fundo: Color, font: Font) -> void:
	var fs := UIKit.font_size(12)
	onde.draw_circle(centro, RAIO, UIKit.TEXT, true, -1.0, true)
	onde.draw_circle(centro, RAIO - 1.5, fundo, true, -1.0, true)
	var tinta := UIKit.CARD if fundo == UIKit.BAD else UIKit.ON_PRESSED
	var w := font.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	onde.draw_string(font, centro + Vector2(-w / 2.0, fs * 0.36), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tinta)


## O pino sozinho, para a lista.
class Pino extends Control:
	var _n: int
	var _fundo: Color

	func _init(n: int, fundo: Color) -> void:
		_n = n
		_fundo = fundo
		custom_minimum_size = Vector2(RAIO * 2.0, RAIO * 2.0)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	func _draw() -> void:
		LinhaDoTempo.numero(self, Vector2(RAIO, RAIO), _n, _fundo, get_theme_default_font())
