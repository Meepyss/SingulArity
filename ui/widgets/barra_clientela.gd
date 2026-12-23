class_name BarraClientela
extends Control
## A clientela inteira numa barra: cada trecho é de quem atende aqueles clientes.
## Trecho listrado ainda é do jogador, mas está em disputa.

## [{"parte": 0 a 1, "cor": Color, "listrado": bool, "dica": String}, ...]
var trechos: Array


func _init(p_trechos: Array, altura: float = 28.0) -> void:
	trechos = p_trechos.filter(func(t): return float(t.parte) > 0.0)
	custom_minimum_size = Vector2(80, altura)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	tooltip_text = "\n".join(trechos.map(func(t): return "%s: %s" % [t.dica, UIKit.pct(float(t.parte), 0)]))


## Retângulo de cada trecho, na ordem.
func faixas(area: Vector2) -> Array:
	var out := []
	var x := 0.0
	for t in trechos:
		var largura := area.x * float(t.parte)
		out.append(Rect2(x, 0.0, largura, area.y))
		x += largura
	return out


func _draw() -> void:
	const PASSO := 10.0
	var rs := faixas(size)
	# Listrados primeiro: a ponta das listras some debaixo do trecho vizinho.
	var ordem := range(rs.size())
	ordem.sort_custom(func(a, b): return trechos[a].get("listrado", false) and not trechos[b].get("listrado", false))
	for i in ordem:
		var r: Rect2 = rs[i]
		var cor: Color = trechos[i].cor
		if not trechos[i].get("listrado", false):
			draw_rect(r, cor)
			continue
		draw_rect(r, UIKit.CARD)
		# Diagonais cortadas nas bordas do trecho.
		var x := r.position.x - r.size.y
		while x < r.end.x:
			var a := Vector2(x, r.end.y)
			var b := Vector2(x + r.size.y, 0.0)
			if a.x < r.position.x:
				a = Vector2(r.position.x, r.end.y - (r.position.x - x))
			if b.x > r.end.x:
				b = Vector2(r.end.x, b.x - r.end.x)
			draw_line(a, b, cor, 3.0)
			x += PASSO
	for i in range(1, rs.size()):
		draw_rect(Rect2(rs[i].position.x - 1.0, 0.0, 2.0, size.y), UIKit.CARD)
	draw_rect(Rect2(Vector2.ZERO, size), UIKit.BORDER, false, 1.0)
