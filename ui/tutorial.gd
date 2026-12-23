class_name Tutorial
extends Control
## Tutorial guiado, a parte que se vê: um card com o passo atual e um contorno
## em volta do que clicar. Não trava nada: o jogador pode fazer outra coisa, e o
## passo se cumpre pelo estado da partida (ver Roteiro).
##
## Alvos de um passo, na ordem de preferência (vale o primeiro à vista):
##   painel:JANELA/BOTÃO  botão que começa com esse texto, com a janela aberta
##   painel:JANELA        a janela inteira
##   dock:JANELA          o botão dela embaixo, ou o do grupo e depois a aba na tira
##   barra:pausa|tempo|runway
##   candidato            o melhor candidato para o passo, no campus
##   tecnica              a técnica obrigatória que falta, na árvore

const LARGURA := 330.0
const FOLGA := 14.0
## Procurar o alvo percorre a janela aberta: algumas vezes por segundo bastam.
const INTERVALO := 0.15
const PREF_FEITO := "tutorial_feito"

var tela: Control          # a tela principal, dona das janelas
var alvo := ""             # alvo em uso, "" sem nenhum à vista

var _passo := ""
var _card: PanelContainer
var _corpo: VBoxContainer
var _andamento: Label      # só nos passos de espera
var _seguir: Button        # idem
var _recolhido := false
var _contorno := Rect2()
var _ate_procurar := 0.0
var _rolado := ""          # alvo que já foi trazido à vista: depois a rolagem é do jogador
var _pulso := 0.0


func _init(p_tela: Control) -> void:
	tela = p_tela
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_card = PanelContainer.new()
	var moldura := Janela.moldura()
	moldura.border_color = UIKit.ACCENT
	moldura.set_border_width_all(2)
	_card.add_theme_stylebox_override("panel", moldura)
	_card.custom_minimum_size.x = LARGURA
	_card.visible = false
	add_child(_card)
	_corpo = UIKit.vbox(8)
	_card.add_child(_corpo)


## Quem nunca terminou nem dispensou o tutorial começa a partida com ele.
static func padrao() -> bool:
	return Preferencias.ler(PREF_FEITO, false) != true


## O passo dentro de uma janela que para o jogo, onde o card não aparece.
static func faixa(sim: Simulation, id: String) -> Control:
	var passo := Roteiro.atual(sim)
	if passo.get("id", "") != id:
		return null
	var p := PanelContainer.new()
	var caixa := UIKit.control_box(UIKit.CARD_HOVER, UIKit.ACCENT, 10)
	p.add_theme_stylebox_override("panel", caixa)
	var linha := UIKit.hbox(12)
	p.add_child(linha)
	linha.add_child(UIKit.label("Tutorial", 13, UIKit.ACCENT))
	var texto := UIKit.wrap(Roteiro.texto(sim, passo), 14, UIKit.TEXT)
	texto.size_flags_horizontal = SIZE_EXPAND_FILL
	linha.add_child(texto)
	return p


## Avança o que já foi feito e troca o card se o passo mudou.
func conferir() -> void:
	if not GameState.has_game():
		return
	var sim := GameState.sim
	var estava := Roteiro.ligado(sim)
	Roteiro.avancar(sim)
	if estava and not Roteiro.ligado(sim) and not sim.state.is_game_over():
		Preferencias.gravar(PREF_FEITO, true)
	var passo := Roteiro.atual(sim)
	var id: String = passo.get("id", "")
	if id == _passo:
		_atualizar_espera()
		return
	_passo = id
	_recolhido = false
	_rolado = ""
	_ate_procurar = 0.0
	_montar(passo)
	if passo.get("pause", false):
		GameClock.set_paused(true)


## Outra partida: esquece o passo da anterior.
func reiniciar() -> void:
	_passo = ""
	_montar({})
	_card.visible = false
	conferir()


func ligar() -> void:
	Roteiro.comecar(GameState.sim)
	conferir()


func desligar() -> void:
	Roteiro.parar(GameState.sim)
	Preferencias.gravar(PREF_FEITO, true)
	conferir()


func _entendi() -> void:
	Roteiro.entendi(GameState.sim)
	if not Roteiro.ligado(GameState.sim):
		Preferencias.gravar(PREF_FEITO, true)
	conferir()


func _montar(passo: Dictionary) -> void:
	UIKit.clear(_corpo)
	_andamento = null
	_seguir = null
	if passo.is_empty():
		return
	var sim := GameState.sim
	var topo := UIKit.hbox(8)
	topo.add_child(UIKit.muted("Tutorial · %d de %d" % Roteiro.posicao(sim, passo), 12))
	topo.add_child(UIKit.spacer())
	topo.add_child(_botao("+" if _recolhido else "−", func():
		_recolhido = not _recolhido
		_montar(passo), "Mostrar o texto" if _recolhido else "Recolher"))
	_corpo.add_child(topo)
	_corpo.add_child(UIKit.wrap(passo.name, 16, UIKit.ACCENT))
	if not _recolhido:
		_corpo.add_child(UIKit.wrap(Roteiro.texto(sim, passo), 14, UIKit.TEXT))
		if Roteiro.espera(passo):
			_andamento = UIKit.wrap("", 14, UIKit.TEXT)
			_corpo.add_child(_andamento)
		var ultimo: bool = Roteiro.passos(sim.data)[-1].id == passo.id
		var pe := UIKit.hbox(8)
		if not ultimo:
			pe.add_child(_botao("Pular tutorial", desligar, "Volta pelo Menu quando quiser"))
		pe.add_child(UIKit.spacer())
		if passo.goal == "":
			pe.add_child(_botao("Concluir" if ultimo else "Entendi", _entendi))
		if Roteiro.espera(passo):
			_seguir = _botao("", GameClock.set_speed.bind(2), "Tecla 3")
			pe.add_child(_seguir)
		_corpo.add_child(pe)
	_atualizar_espera()
	_card.reset_size()


## Numa espera, o card diz o que falta e por que o relógio parou, e tem o botão
## que o solta. Só troca texto: refazer o card no meio de um clique o perderia.
func _atualizar_espera() -> void:
	var sim := GameState.sim
	var passo := Roteiro.atual(sim)
	if _andamento == null or not Roteiro.espera(passo):
		return
	_andamento.text = Roteiro.andamento(sim, passo)
	_seguir.text = "▶ Seguir em 3x" if sim.clock.paused else "Acelerar para 3x"
	_seguir.visible = sim.clock.paused or sim.clock.speed_index != 2


## Sem foco: o Espaço tem de continuar pausando o jogo.
func _botao(texto: String, acao: Callable, dica: String = "") -> Button:
	var b := UIKit.button(texto, acao, dica)
	b.focus_mode = FOCUS_NONE
	return b


func _process(delta: float) -> void:
	_card.visible = _passo != "" and tela._overlay == null
	if not _card.visible:
		if _contorno.has_area():
			_contorno = Rect2()
			queue_redraw()
		return
	_pulso = fmod(_pulso + delta, 1.6)
	_ate_procurar -= delta
	if _ate_procurar <= 0.0:
		_ate_procurar = INTERVALO
		_procurar()
	queue_redraw()


func _draw() -> void:
	if not _contorno.has_area():
		return
	var onda := 0.5 - 0.5 * cos(_pulso / 1.6 * TAU)
	var caixa := StyleBoxFlat.new()
	caixa.draw_center = false
	caixa.border_color = UIKit.ACCENT
	caixa.set_border_width_all(3)
	caixa.set_corner_radius_all(8)
	draw_style_box(caixa, _contorno.grow(4.0 + 4.0 * onda))


# --- Alvo -------------------------------------------------------------------------

func _procurar() -> void:
	var passo := Roteiro.atual(GameState.sim)
	alvo = ""
	_contorno = Rect2()
	for t in passo.get("targets", []):
		_contorno = _achar(str(t), passo)
		if _contorno.has_area():
			alvo = t
			break
	_card.reset_size()
	_card.position = _lugar()


func _achar(t: String, passo: Dictionary) -> Rect2:
	var nome := t.get_slice(":", 1)
	match t.get_slice(":", 0):
		"dock":
			# Na obra o dock dá lugar ao catálogo: o caminho é sair dela primeiro.
			if tela.campus.obra:
				return _a_vista(tela._construir.sair, t)
			return _a_vista(tela._dock.onde(nome, tela._painel_aberto()), t)
		"barra":
			return _a_vista({"pausa": tela._pause_button, "tempo": tela._pause_button if GameClock.is_paused() else tela._speed_buttons[2],
				"runway": tela._runway_label.get_parent()}[nome], t)
		"candidato":
			return _candidato(passo)
		"tecnica":
			var arvores: Array = tela._janelas["Pesquisa"].find_children("*", "TechTreeView", true, false).filter(func(a): return not a.is_queued_for_deletion())
			return _a_vista(arvores[0]._buttons.get(Roteiro.tecnica_que_falta(GameState.sim)), t) if not arvores.is_empty() else Rect2()
		"painel":
			var janela: Control = tela._janelas.get(nome.get_slice("/", 0))
			if janela == null or not janela.is_visible_in_tree():
				return Rect2()
			if not "/" in nome:
				return _a_vista(janela, t)
			var b := _botao_da_janela(janela, nome.get_slice("/", 1), passo)
			var r := _a_vista(b, t)
			# Contratar vale para a equipe escolhida ao lado: o contorno pega os dois.
			if r.has_area() and b.text == "Contratar":
				r = r.merge(_a_vista(b.get_parent().get_child(b.get_index() - 1), t))
			return r
	return Rect2()


func _botao_da_janela(janela: Control, texto: String, passo: Dictionary) -> Button:
	var botoes: Array = janela.find_children("*", "Button", true, false).filter(func(b):
		return (b.text if b.text != "" else b.tooltip_text).begins_with(texto) and b.is_visible_in_tree() and not b.is_queued_for_deletion())
	if texto == "Contratar" and botoes.size() == GameState.sim.state.candidates.size() and not botoes.is_empty():
		return botoes[_melhor(passo)]
	botoes = botoes.filter(func(b): return not b.disabled)
	return botoes[0] if not botoes.is_empty() else null


## Retângulo do controle, só se dá para vê-lo. Na primeira vez, rola até ele.
func _a_vista(c: Control, t: String) -> Rect2:
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	var r := c.get_global_rect()
	var no := c.get_parent()
	while no != null and no != tela:
		if no is ScrollContainer:
			if _rolado != t:
				no.ensure_control_visible(c)
			r = r.intersection(no.get_global_rect())
		no = no.get_parent()
	_rolado = t
	return r


## Índice do candidato com a nota mais alta na habilidade que o passo pede.
func _melhor(passo: Dictionary) -> int:
	var nota := "engineering" if passo.goal == "treinador" else "research"
	var lista: Array = GameState.sim.state.candidates
	return range(lista.size()).reduce(func(a, b): return b if int(lista[b].skills[nota]) > int(lista[a].skills[nota]) else a)


func _candidato(passo: Dictionary) -> Rect2:
	if GameState.sim.state.candidates.is_empty() or tela._painel_aberto() != "" or tela._janelas[tela.CONSTRUIR].visible:
		return Rect2()
	var cabeca: Vector2 = tela.campus.cabeca_na_tela(GameState.sim.state.candidates[_melhor(passo)].id)
	var r := Rect2(cabeca - Vector2(20, 6), Vector2(40, 62))
	return r if tela._area().encloses(r) else Rect2()


# --- Lugar do card ----------------------------------------------------------------

## Ao lado do alvo, onde cobrir menos coisa. Com uma aba aberta, num canto: do
## lado do botão ele taparia a linha que o jogador está lendo. Idem com os
## candidatos, que esperam em fila.
func _lugar() -> Vector2:
	var area: Rect2 = tela._area()
	var t := _card.size
	var opcoes := []
	if _contorno.has_area() and tela._painel_aberto() == "" and alvo != "candidato":
		var c := _contorno.get_center() - t / 2.0
		opcoes = [Vector2(_contorno.end.x + FOLGA, c.y), Vector2(_contorno.position.x - t.x - FOLGA, c.y),
			Vector2(c.x, _contorno.end.y + FOLGA), Vector2(c.x, _contorno.position.y - t.y - FOLGA)]
	var fim := area.end - t
	opcoes.append_array([Vector2(area.position.x, fim.y), fim, area.position, Vector2(fim.x, area.position.y)])
	var ocupados: Array = tela._janelas.values().filter(func(j): return j.is_visible_in_tree()).map(func(j): return Rect2(j.position, j.size))
	var evitar: Array = [_contorno.grow(FOLGA / 2.0)] if _contorno.has_area() else []
	if tela._toast.visible:
		evitar.append(Rect2(tela._toast.position, tela._toast.size))
	var melhor := Vector2.ZERO
	var menor := INF
	for o in opcoes:
		var r := Rect2(o.clamp(area.position, fim.max(area.position)), t)
		var custo := 0.0
		for q in evitar:
			custo += 50.0 * r.intersection(q).get_area()
		for q in ocupados:
			custo += r.intersection(q).get_area()
		if custo < menor - 1.0:
			menor = custo
			melhor = r.position
	return melhor.round()
