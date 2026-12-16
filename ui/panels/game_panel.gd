class_name GamePanel
extends ScrollContainer
## Base dos painéis (abas). Cada painel tem duas formas de atualizar:
##   rebuild():      refaz a estrutura (listas, botões). Roda quando o jogador age,
##                   no fechamento do mês e quando a aba fica visível.
##   refresh_live(): só troca textos e barras que mudam todo dia. É barato,
##                   roda a cada dia de jogo.
## Por quê: refazer listas inteiras 10 vezes por segundo (velocidade 3) faria a
## interface piscar e perder o foco de campos de texto.

var content: VBoxContainer


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content = UIKit.vbox(14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_child(content)
	add_child(margin)


var sim: Simulation:
	get:
		return GameState.sim


func rebuild() -> void:
	pass


func refresh_live() -> void:
	pass
