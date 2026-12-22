class_name LineChart
extends Control
## Gráfico de linhas para séries mensais, desenhado com _draw (sem plugin).
##
## Uso:
##   chart.set_data(["2017-01", ...], [{"name": "Caixa", "values": [...], "color": Color.CYAN}])
##   chart.value_format = UIKit.money_short
## Com uma janela (`window`), mostra só os últimos N meses para não espremer.

var title: String = ""
var labels: Array = []
var series: Array = []
var value_format: Callable = func(v): return UIKit.num(v, 0)
var window: int = 36
## Força o zero no eixo Y (bom para receita e share; ruim para caixa negativo).
var include_zero: bool = true
var y_max_fixed: float = NAN

var _hover: int = -1  # mês sob o mouse, para a leitura dos valores

const PAD_LEFT := 88.0  # cabe "-$652,9 mi" inteiro
const PAD_RIGHT := 12.0
const PAD_TOP := 60.0
## Altura da legenda quando ela não cabe ao lado do título.
const LEGEND_ROW := 20.0
const PAD_BOTTOM := 24.0


func _init() -> void:
	custom_minimum_size = Vector2(320, 240)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func set_data(p_labels: Array, p_series: Array) -> void:
	labels = p_labels
	series = p_series
	queue_redraw()


func _ready() -> void:
	mouse_exited.connect(func(): _set_hover(-1))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(month_at(event.position.x))


func _set_hover(i: int) -> void:
	if i != _hover:
		_hover = i
		queue_redraw()


## Índice do mês mais perto de `x`, ou -1 fora da área do gráfico.
func month_at(x: float) -> int:
	var start := maxi(0, labels.size() - window)
	var count := labels.size() - start
	var width := size.x - PAD_LEFT - PAD_RIGHT
	if count < 1 or x < PAD_LEFT - 8 or x > PAD_LEFT + width + 8:
		return -1
	return start + clampi(roundi((x - PAD_LEFT) / width * (count - 1)), 0, count - 1)


## Caixa com o mês e o valor de cada série, da maior para a menor.
func _draw_reading(font: Font, fs: int, x: float, plot: Rect2) -> void:
	draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), UIKit.MUTED, 1.0)
	var rows := series.filter(func(s): return _hover < s.values.size())
	rows.sort_custom(func(a, b): return float(a.values[_hover]) > float(b.values[_hover]))
	var texts := rows.map(func(s): return "%s  %s" % [s.name, value_format.call(float(s.values[_hover]))])
	var w := font.get_string_size(UIKit.month_br(str(labels[_hover])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	for t in texts:
		w = maxf(w, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16)
	var line := fs + 5.0
	var box := Rect2(x + 10, plot.position.y, w + 20, line * (rows.size() + 1) + 8)
	if box.end.x > size.x - 2:
		box.position.x = x - 10 - box.size.x
	draw_style_box(UIKit.control_box(UIKit.CARD_HOVER, UIKit.BORDER, 8), box)
	var y := box.position.y + line
	draw_string(font, Vector2(box.position.x + 10, y), UIKit.month_br(str(labels[_hover])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
	for i in rows.size():
		y += line
		draw_rect(Rect2(box.position.x + 10, y - 9, 10, 10), rows[i].color)
		draw_string(font, Vector2(box.position.x + 26, y), texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := UIKit.font_size(12)
	var title_size := UIKit.font_size(16)
	var heading := UIKit.heading_text(title)
	# Título como nos cards, com a legenda à direita; muitas séries descem uma linha.
	var legend_width := 0.0
	for s in series:
		legend_width += font.get_string_size(s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 26.0
	var title_width := UIKit.heading_font.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var legend_below := title_width + legend_width + 40.0 > size.x
	var legend_y := 26.0
	if UIKit.titulo_com_linha():
		draw_style_box(UIKit.card_box(), Rect2(Vector2.ZERO, size))
		draw_string(UIKit.heading_font, Vector2(14, 27), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, UIKit.TITLE)
		draw_rect(Rect2(1, 40, size.x - 2, 1), UIKit.LINE)
		if legend_below:
			legend_y = 58.0
	else:
		var top := float(UIKit.TITLE_DROP)
		legend_y = 34.0
		draw_style_box(UIKit.card_box(), Rect2(0, top, size.x, size.y - top))
		draw_rect(Rect2(14, top - 1, title_width + 12, 3), UIKit.CARD)
		draw_string(UIKit.heading_font, Vector2(20, top + title_size * 0.36), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, UIKit.TITLE)

	var n := labels.size()
	var start := maxi(0, n - window)
	if n - start < 1:
		draw_string(font, Vector2(12, size.y / 2), "Sem dados ainda: o gráfico começa no primeiro fechamento de mês.", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
		return

	# Escala Y
	var lo := INF
	var hi := -INF
	for s in series:
		for i in range(start, mini(n, s.values.size())):
			lo = minf(lo, float(s.values[i]))
			hi = maxf(hi, float(s.values[i]))
	if include_zero:
		lo = minf(lo, 0.0)
		hi = maxf(hi, 0.0)
	if not is_nan(y_max_fixed):
		hi = y_max_fixed
	if is_equal_approx(lo, hi):
		hi = lo + 1.0
	var pad_top := PAD_TOP + (LEGEND_ROW if legend_below and UIKit.titulo_com_linha() else 0.0)
	var plot := Rect2(PAD_LEFT, pad_top, size.x - PAD_LEFT - PAD_RIGHT, size.y - pad_top - PAD_BOTTOM)
	var count := n - start
	var x_of := func(i: int) -> float:
		return plot.position.x + (plot.size.x * (i - start) / maxf(1.0, count - 1))
	var y_of := func(v: float) -> float:
		return plot.position.y + plot.size.y * (1.0 - (v - lo) / (hi - lo))

	# Grade e eixo Y
	for k in 5:
		var v := lo + (hi - lo) * k / 4.0
		var y: float = y_of.call(v)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), UIKit.LINE, 1.0)
		draw_string(font, Vector2(4, y + 4), str(value_format.call(v)), HORIZONTAL_ALIGNMENT_RIGHT, PAD_LEFT - 12, fs, UIKit.MUTED)
	if lo < 0.0 and hi > 0.0:
		var y0: float = y_of.call(0.0)
		draw_line(Vector2(plot.position.x, y0), Vector2(plot.end.x, y0), UIKit.MUTED, 1.0)

	# Rótulos do eixo X (no máximo 6)
	var step := maxi(1, int(ceil(count / 6.0)))
	for i in range(start, n, step):
		draw_string(font, Vector2(x_of.call(i) - 18, size.y - 6), UIKit.month_br(str(labels[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)

	# Linhas
	for s in series:
		var pts := PackedVector2Array()
		for i in range(start, mini(n, s.values.size())):
			pts.append(Vector2(x_of.call(i), y_of.call(float(s.values[i]))))
		if pts.size() == 1:
			draw_circle(pts[0], 3.0, s.color)
		elif pts.size() > 1:
			draw_polyline(pts, s.color, 2.0, true)

	# Legenda
	var lx := size.x - PAD_RIGHT
	for idx in range(series.size() - 1, -1, -1):
		var s: Dictionary = series[idx]
		var w := font.get_string_size(s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		lx -= w
		draw_string(font, Vector2(lx, legend_y), s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
		lx -= 14
		draw_rect(Rect2(lx, legend_y - 9, 10, 10), s.color)
		lx -= 12

	if _hover >= start and _hover < n:
		_draw_reading(font, fs, x_of.call(_hover), plot)
