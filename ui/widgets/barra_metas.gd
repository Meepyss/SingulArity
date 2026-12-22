class_name BarraMetas
extends BlockBar
## Barra com metas marcadas e, se houver, o trecho que o teto não deixa alcançar.

var metas: Array = []  # valores na escala da barra
var teto := INF


func _init(valor: float, maximo: float, p_metas: Array = [], p_teto: float = INF) -> void:
	max_value = maxf(maximo, 0.001)
	step = 0.0
	value = valor
	metas = p_metas
	teto = p_teto
	if teto < maximo:
		tooltip_text = "Teto atual: %s" % UIKit.num(teto, 0)
	custom_minimum_size = Vector2(60, 16)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	show_percentage = false


func _draw() -> void:
	super()
	if teto < max_value:
		var x := size.x * teto / max_value
		draw_rect(Rect2(x, 1.0, size.x - x - 1.0, size.y - 2.0), UIKit.MUTED)
	for m in metas:
		var x := clampf(size.x * float(m) / max_value, 1.0, size.x - 1.0)
		draw_line(Vector2(x, -3.0), Vector2(x, size.y + 3.0), UIKit.TEXT, 2.0)
