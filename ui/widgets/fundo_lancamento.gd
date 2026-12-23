class_name FundoLancamento
extends Control
## Fundo da cena do lançamento: papel que abre em círculo sobre o jogo, uma rede
## neural que liga da esquerda para a direita, raios atrás do veredito e ondas.

const COLUNAS := 9
const POR_NEURONIO := 3       # ligações para a coluna seguinte
const RAPIDEZ_PULSO := 0.45   # colunas da tela por segundo, de 0 a 1
const RAIOS := 16
const GIRO_RAIOS := 0.12
const DURA_ONDA := 1.1
const CLAREIRA := Vector2(0.27, 0.42)  # meio da tela sem rede, para o texto
const ATRASO_PAPEL := 0.18    # a cor do lab passa na frente do papel

var abertura := 1.0           # 0 = fechado, 1 = cobre a tela
var ligada := 0.0             # quanto da rede já acendeu, da esquerda para a direita
var brilho := 1.0             # opacidade da rede
var raios := 0.0              # opacidade dos raios
var centro := Vector2(0.5, 0.5)

var _nos: Array[Vector2] = []  # em fração da tela
var _fios: Array = []          # [de, para]
var _longe: Array[float] = []  # opacidade de cada neurônio: 0 no meio da tela, 1 fora da clareira
var _tempo := 0.0
var _pulsos: Array[float] = []  # posição de cada onda de luz, de 0 a 1
var _ondas: Array = []         # [{centro, idade, raio}]


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 11  # sempre o mesmo desenho
	var antes: Array[int] = []
	for c in COLUNAS:
		var agora: Array[int] = []
		var quantos := 4 + c % 3
		for i in quantos:
			agora.append(_nos.size())
			_nos.append(Vector2((c + 0.5 + rng.randf_range(-0.22, 0.22)) / COLUNAS, (i + 0.5 + rng.randf_range(-0.28, 0.28)) / quantos))
			_longe.append(smoothstep(0.75, 1.25, ((_nos[-1] - Vector2(0.5, 0.45)) / CLAREIRA).length()))
		for a in antes:
			var perto := agora.duplicate()
			perto.sort_custom(func(m, n): return absf(_nos[m].y - _nos[a].y) < absf(_nos[n].y - _nos[a].y))
			for b in perto.slice(0, POR_NEURONIO):
				_fios.append([a, b])
		antes = agora


## Uma onda de luz atravessa a rede.
func pulsar() -> void:
	_pulsos.append(0.0)


## Anel que se abre a partir de um ponto da tela.
func onda(ponto: Vector2, raio: float = 420.0) -> void:
	_ondas.append({"centro": ponto, "idade": 0.0, "raio": raio})


func _process(delta: float) -> void:
	_tempo += delta
	for i in _pulsos.size():
		_pulsos[i] += delta * RAPIDEZ_PULSO * 2.0
	_pulsos = _pulsos.filter(func(p): return p < 1.3)
	for o in _ondas:
		o.idade += delta / DURA_ONDA
	_ondas = _ondas.filter(func(o): return o.idade < 1.0)
	queue_redraw()


func _draw() -> void:
	if abertura >= 1.0:
		draw_rect(Rect2(Vector2.ZERO, size), UIKit.BG)
	else:
		var alcance := size.length() / 2.0 * (1.0 + ATRASO_PAPEL) + 4.0
		draw_circle(size / 2.0, alcance * minf(1.0, abertura * (1.0 + ATRASO_PAPEL)), UIKit.lab_color("player"), true, -1.0, true)
		draw_circle(size / 2.0, alcance * maxf(0.0, abertura * (1.0 + ATRASO_PAPEL) - ATRASO_PAPEL), UIKit.BG, true, -1.0, true)
	if raios > 0.0:
		_desenhar_raios()
	if brilho > 0.0 and ligada > 0.0:
		_desenhar_rede()
	for o in _ondas:
		var r: float = o.raio * Tween.interpolate_value(0.0, 1.0, o.idade, 1.0, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		draw_arc(o.centro, r, 0.0, TAU, 72, Color(UIKit.lab_color("player"), 0.55 * (1.0 - o.idade)), 10.0 * (1.0 - o.idade) + 1.0, true)


func _desenhar_raios() -> void:
	var meio := centro * size
	var longe := size.length()
	var cor := Color(UIKit.PRESSED, 0.2 * raios)
	for i in RAIOS:
		var a := _tempo * GIRO_RAIOS + TAU * i / RAIOS
		draw_colored_polygon(PackedVector2Array([meio, meio + Vector2.from_angle(a) * longe,
			meio + Vector2.from_angle(a + TAU / RAIOS / 2.0) * longe]), cor)


## Quão aceso está um ponto da rede: 0 apagado, 1 ligado, até 2 com um pulso em cima.
func _luz(x: float) -> float:
	var luz := clampf((ligada * 1.15 - x) / 0.15, 0.0, 1.0)
	for p in _pulsos:
		luz += maxf(0.0, 1.0 - absf(p - x) / 0.12)
	return minf(luz, 2.0)


func _desenhar_rede() -> void:
	var acesa := UIKit.PRESSED
	for f in _fios:
		var a := _nos[f[0]]
		var b := _nos[f[1]]
		var luz := _luz(b.x)
		var forca := brilho * minf(_longe[f[0]], _longe[f[1]])
		if luz <= 0.0 or forca <= 0.0:
			continue
		draw_line(a * size, b * size, Color(UIKit.BORDER.lerp(acesa, luz / 2.0), forca * minf(1.0, 0.3 + 0.3 * luz)), 1.0 + luz * 0.6, true)
		# Um sinal anda por cada fio, cada um no seu tempo.
		var anda := fposmod(_tempo * RAPIDEZ_PULSO + f[0] * 0.37 + f[1] * 0.61, 1.0)
		draw_circle(a.lerp(b, anda) * size, 2.0, Color(UIKit.lab_color("player"), forca * 0.6), true, -1.0, true)
	for i in _nos.size():
		var n := _nos[i]
		var luz := _luz(n.x)
		var forca := brilho * _longe[i]
		if luz > 0.0 and forca > 0.0:
			draw_circle(n * size, 4.0 + 2.5 * luz, Color(UIKit.CARD.lerp(acesa, minf(1.0, luz)), forca), true, -1.0, true)
			draw_arc(n * size, 4.0 + 2.5 * luz, 0.0, TAU, 20, Color(UIKit.lab_color("player"), forca * 0.7), 1.0, true)
