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

const PAD_LEFT := 70.0
const PAD_RIGHT := 12.0
const PAD_TOP := 48.0
const LEGEND_Y := 32.0
const PAD_BOTTOM := 24.0


func _init() -> void:
	custom_minimum_size = Vector2(320, 230)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func set_data(p_labels: Array, p_series: Array) -> void:
	labels = p_labels
	series = p_series
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := UIKit.font_size(12)
	var title_size := UIKit.font_size(15)
	var heading := UIKit.heading_text(title)
	# Título sobre a borda, como nos cards; a legenda tem a linha de baixo só dela.
	var top := float(UIKit.TITLE_DROP)
	draw_style_box(UIKit.card_box(), Rect2(0, top, size.x, size.y - top))
	var title_width := UIKit.heading_font.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	draw_rect(Rect2(14, top - 1, title_width + 12, 3), UIKit.BG)
	draw_string(UIKit.heading_font, Vector2(20, top + title_size * 0.36), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, UIKit.ACCENT)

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
	var plot := Rect2(PAD_LEFT, PAD_TOP, size.x - PAD_LEFT - PAD_RIGHT, size.y - PAD_TOP - PAD_BOTTOM)
	var count := n - start
	var x_of := func(i: int) -> float:
		return plot.position.x + (plot.size.x * (i - start) / maxf(1.0, count - 1))
	var y_of := func(v: float) -> float:
		return plot.position.y + plot.size.y * (1.0 - (v - lo) / (hi - lo))

	# Grade e eixo Y
	for k in 5:
		var v := lo + (hi - lo) * k / 4.0
		var y: float = y_of.call(v)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), UIKit.BORDER, 1.0)
		draw_string(font, Vector2(4, y + 4), str(value_format.call(v)), HORIZONTAL_ALIGNMENT_RIGHT, PAD_LEFT - 10, fs, UIKit.MUTED)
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
		draw_string(font, Vector2(lx, LEGEND_Y), s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
		lx -= 14
		draw_rect(Rect2(lx, LEGEND_Y - 9, 10, 10), s.color)
		lx -= 12
