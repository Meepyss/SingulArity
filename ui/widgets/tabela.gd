class_name Tabela
extends GridContainer
## Tabela com faixas: linha sim, linha não ganha um fundo discreto, para o olho
## ir do nome até os números sem trocar de linha.


func _init() -> void:
	sort_children.connect(queue_redraw)


func _draw() -> void:
	# A linha 0 é o cabeçalho.
	for linha in range(1, ceili(get_child_count() / float(columns)), 2):
		var topo := INF
		var base := -INF
		for i in range(linha * columns, mini((linha + 1) * columns, get_child_count())):
			var c := get_child(i) as Control
			topo = minf(topo, c.position.y)
			base = maxf(base, c.position.y + c.size.y)
		if topo < base:
			draw_rect(Rect2(-6, topo - 2, size.x + 12, base - topo + 4), UIKit.CARD_HOVER)
