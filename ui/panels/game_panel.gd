class_name GamePanel
extends ScrollContainer
## Base dos painéis (abas). Cada painel tem duas formas de atualizar:
##   rebuild():      refaz a estrutura (listas, botões). Roda quando o jogador age,
##                   no fechamento do mês e quando a aba fica visível.
##   refresh_live(): só troca textos e barras que mudam todo dia. É barato,
##                   roda a cada dia de jogo.
## Por quê: refazer listas inteiras 10 vezes por segundo (velocidade 3) faria a
## interface piscar e perder o foco de campos de texto.

## Abre outra aba pelo nome. A tela principal preenche; nos testes fica vazio.
static var abridor: Callable

var content: VBoxContainer
## Sub-aba à vista, "" numa aba sem divisão.
var sub := ""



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


## Põe um gráfico (MiniLinha, BarraMetas) no pé de um KPI.
func _com_grafico(kpi: Control, grafico: Control) -> Control:
	kpi.get_child(0).add_child(UIKit.no_pe(grafico))
	return kpi


## Uma métrica mês a mês, do histórico da partida.
func _serie(chave: String) -> Array:
	return sim.state.history.map(func(r): return float(r.get(chave, 0.0)))


## Quanto a série mudou no último mês, pronto para o subtítulo do KPI.
func _no_mes(serie: Array, casas: int = 1) -> String:
	if serie.size() < 2:
		return "primeiro mês"
	var d := snappedf(float(serie[-1]) - float(serie[-2]), pow(10.0, -casas))
	return "%s no mês" % UIKit.delta(d, UIKit.num(absf(d), casas))


## Barra pequena com o número ao lado, para célula de tabela.
func _barra_com_texto(valor: float, maximo: float, texto: String) -> Control:
	var h := UIKit.hbox(8)
	var barra := BarraMetas.new(valor, maximo)
	barra.custom_minimum_size.x = 90
	barra.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	h.add_child(barra)
	h.add_child(UIKit.label(texto, 14))
	return h


## "▲ 2,9" ou "▼ 1,5": o sinal vai no símbolo, a cor só acompanha.
func _variacao(d: float) -> Label:
	return UIKit.label("%s %s" % ["▲" if d > 0.0 else "▼", UIKit.num(absf(d), 1)], 14, UIKit.GOOD if d > 0.0 else UIKit.BAD)


func refresh_live() -> void:
	pass
