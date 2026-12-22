class_name Tabela
extends GridContainer
## Tabela com uma linha fina entre as fileiras, para o olho ir do nome até os
## números sem trocar de linha. O cabeçalho e as linhas de total têm um traço
## mais forte: a linha diz a hierarquia, e a cor de fundo fica livre.

## Fileiras (a partir de 1) que somam as de cima: traço forte sobre elas.
var totais: Array[int] = []
## Lista "nome e valor" não tem cabeçalho: todas as linhas ficam finas.
var cabecalho := true


func _init() -> void:
	sort_children.connect(queue_redraw)


func _draw() -> void:
	var anterior := -INF
	for linha in ceili(get_child_count() / float(columns)):
		var topo := INF
		var base := -INF
		for i in range(linha * columns, mini((linha + 1) * columns, get_child_count())):
			var c := get_child(i) as Control
			if c.visible:
				topo = minf(topo, c.position.y)
				base = maxf(base, c.position.y + c.size.y)
		if topo > base:
			continue
		if linha > 0:
			var forte := (cabecalho and linha == 1) or linha in totais
			draw_rect(Rect2(0, roundf((anterior + topo) / 2.0), size.x, 1), UIKit.BORDER if forte else UIKit.LINE)
		anterior = base
