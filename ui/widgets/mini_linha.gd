class_name MiniLinha
extends Control
## Linha pequena, sem eixo, para dizer num KPI se o número sobe ou cai. O valor
## exato fica no número ao lado; aqui só interessa a forma.

const MESES := 24

var valores: Array = []
## Variação que ocupa a altura toda. Abaixo dela a linha fica mais plana, para
## meio ponto não parecer um salto.
var faixa_minima := 0.0


func _init(p_valores: Array, p_faixa_minima: float = 0.0) -> void:
	faixa_minima = p_faixa_minima
	valores = p_valores.slice(-MESES)
	custom_minimum_size.y = 30
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_text = "Últimos %d meses" % valores.size()


## Pontos na área dada, do mais antigo ao mais novo. Série parada fica no meio.
func pontos(area: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if valores.size() < 2:
		return out
	var meio := (float(valores.min()) + float(valores.max())) / 2.0
	var faixa := maxf(float(valores.max()) - float(valores.min()), faixa_minima)
	for i in valores.size():
		var y := 0.5 if is_zero_approx(faixa) else 0.5 + (float(valores[i]) - meio) / faixa
		out.append(Vector2(area.x * i / (valores.size() - 1), area.y * (1.0 - y)))
	return out


func _draw() -> void:
	const MARGEM := 4.0
	var p := pontos(size - Vector2(MARGEM, MARGEM) * 2.0)
	if p.is_empty():
		return
	draw_set_transform(Vector2(MARGEM, MARGEM))
	draw_polyline(p, UIKit.MUTED, 1.5, true)
	draw_circle(p[-1], 3.0, UIKit.TEXT)
