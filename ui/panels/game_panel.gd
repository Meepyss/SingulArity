class_name GamePanel
extends ScrollContainer
## Base dos painéis (abas). Cada painel tem duas formas de atualizar:
##   rebuild():      refaz a estrutura (listas, botões). Roda quando o jogador age,
##                   no fechamento do mês e quando a aba fica visível.
##   refresh_live(): só troca textos e barras que mudam todo dia. É barato,
##                   roda a cada dia de jogo.
## Por quê: refazer listas inteiras 10 vezes por segundo (velocidade 3) faria a
## interface piscar e perder o foco de campos de texto.

## Por quanto tempo de partida as explicações já vêm abertas.
const MESES_COM_EXPLICACAO := 12

var content: VBoxContainer
## Sub-aba à vista, "" numa aba sem divisão.
var sub := ""

var _explicacoes := {}  # título -> aberta ou não; só o que o jogador já clicou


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


## Divisão da aba: [[id, nome], ...], a mais usada primeiro. Vazia = aba única.
func subabas() -> Array:
	return []


## Troca de sub-aba começando do topo: a rolagem da outra não vale nesta.
func trocar_sub(id: String) -> void:
	sub = id
	scroll_vertical = 0
	rebuild()


## Botões das sub-abas. Chame no começo do rebuild().
func _add_subabas() -> void:
	var abas := subabas()
	if not abas.any(func(a): return a[0] == sub):
		sub = abas[0][0]
	var linha := UIKit.hbox(6)
	for a in abas:
		var b := UIKit.button(a[1], trocar_sub.bind(a[0]))
		b.toggle_mode = true
		b.set_pressed_no_signal(a[0] == sub)
		b.focus_mode = Control.FOCUS_NONE
		linha.add_child(b)
	content.add_child(linha)


## Explicação no pé do card, depois dos números e das ações. Vem aberta no
## primeiro ano e recolhida depois; o clique do jogador vale mais que a regra.
func _explicar(card: VBoxContainer, id: String, texto: String) -> void:
	var aberta: bool = _explicacoes.get(id, sim.clock.months_elapsed() < MESES_COM_EXPLICACAO)
	var corpo := UIKit.wrap(texto, 13)
	corpo.visible = aberta
	var b := Button.new()
	b.toggle_mode = true
	b.set_pressed_no_signal(aberta)
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", UIKit.font_size(12))
	for estado in ["font_color", "font_pressed_color"]:
		b.add_theme_color_override(estado, UIKit.ACCENT)
	for estado in ["font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(estado, UIKit.TEXT)
	for estado in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	var rotular := func(): b.text = "- Como funciona" if corpo.visible else "+ Como funciona"
	b.toggled.connect(func(on):
		_explicacoes[id] = on
		corpo.visible = on
		rotular.call())
	rotular.call()
	card.add_child(b)
	card.add_child(corpo)


func refresh_live() -> void:
	pass
