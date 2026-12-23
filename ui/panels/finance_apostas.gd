class_name FinancasApostas
extends RefCounted
## Apostas grandes numa tela só: as quatro em cartões, o caixa mês a mês com e sem
## a escolhida, e ao lado o que ela pede e devolve.

const SINAIS := {BetSystem.WON: "✓", BetSystem.LOST: "◆", BetSystem.QUIT: "◆", BetSystem.BROKE: "◆"}
const RESULTADOS := {BetSystem.WON: "Ganha", BetSystem.LOST: "Perdida", BetSystem.QUIT: "Desistência", BetSystem.BROKE: "Caiu por falta de caixa"}
const HISTORICO := 4

var painel: GamePanel
var _aberta := ""


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


## Escolhe a aposta à vista.
func abrir(id: String) -> void:
	_aberta = id
	painel.rebuild()


func montar() -> void:
	var sim := painel.sim
	var lista := BetSystem.list(sim)
	if not lista.any(func(d): return d.id == _aberta):
		_aberta = BetSystem.active(sim).get("bet_id", lista[0].id)
	var cartoes := UIKit.hbox(12)
	for def in lista:
		cartoes.add_child(_cartao(def))
	painel.content.add_child(cartoes)
	var linha := UIKit.hbox(12)
	linha.add_child(_grafico())
	linha.add_child(_andamento() if BetSystem.active(sim).get("bet_id", "") == _aberta else _proposta(BetSystem.def_of(sim, _aberta)))
	painel.content.add_child(linha)
	if not sim.state.bets.perks.is_empty() or not sim.state.bets.log.is_empty():
		painel.content.add_child(_historico())


func _cartao(def: Dictionary) -> Control:
	var sim := painel.sim
	var b := BetSystem.active(sim)
	var ativa: bool = b.get("bet_id", "") == def.id
	var box := UIKit.card()
	var pc: PanelContainer = box.get_parent()
	pc.name = "aposta_" + str(def.id)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pc.tooltip_text = def.description
	var fundo := UIKit.card_box()
	if def.id == _aberta:
		fundo.border_color = UIKit.ACCENT
		fundo.set_border_width_all(2)
	pc.add_theme_stylebox_override("panel", fundo)
	pc.mouse_entered.connect(func(): fundo.bg_color = UIKit.CARD_HOVER)
	pc.mouse_exited.connect(func(): fundo.bg_color = UIKit.CARD)
	pc.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			abrir(def.id))
	var topo := UIKit.hbox(10)
	topo.add_child(Icones.novo("aposta_" + str(def.kind), UIKit.ACCENT, 28))
	topo.add_child(UIKit.nome(def.name, 16))
	box.add_child(topo)
	var preco := UIKit.hbox(8)
	preco.add_child(UIKit.nome(UIKit.money_short(b.total if ativa else BetSystem.quote(sim, def.id).total), 20, UIKit.TEXT))
	preco.add_child(UIKit.spacer())
	if ativa:
		preco.add_child(UIKit.label("em andamento", 14, UIKit.ACCENT))
	elif int(def.from_year) > sim.clock.date.year:
		preco.add_child(UIKit.muted("a partir de %d" % int(def.from_year), 14))
	else:
		preco.add_child(UIKit.muted("%d meses" % int(def.months), 14))
	box.add_child(preco)
	# O clique é do cartão inteiro.
	for filho in box.find_children("*", "Control", true, false) + [box]:
		filho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc


func _grafico() -> Control:
	var f := BetSystem.forecast(painel.sim, _aberta)
	var g := LineChart.new()
	g.title = "Caixa previsto, no ritmo do último mês"
	g.value_format = UIKit.money_short
	g.window = f.months.size()
	var series := []
	if not f.without.is_empty():
		series.append({"name": "Sem apostar", "values": f.without, "color": UIKit.MUTED})
	if not f.won.is_empty():
		series.append({"name": "Se ganhar", "values": f.won, "color": UIKit.GOOD})
	series.append({"name": "Pagando a aposta", "values": f.with, "color": UIKit.lab_color("player")})
	g.set_data(f.months, series)
	return g


func _lado(titulo: String) -> VBoxContainer:
	var card := Glossary.title(UIKit.card(titulo), "aposta")
	card.get_parent().custom_minimum_size.x = 440
	card.add_theme_constant_override("separation", 8)  # cabe na janela sem rolar
	return card


func _proposta(def: Dictionary) -> Control:
	var sim := painel.sim
	var q := BetSystem.quote(sim, def.id)
	var card := _lado(def.name)
	card.add_child(UIKit.wrap(def.goal, 14, UIKit.TEXT))
	if def.kind == "research" and not BetSystem.research_target(sim).is_empty():
		card.add_child(ListaEscolha.par(BetSystem.research_target(sim).name, "%s de chance" % UIKit.pct(BetSystem.research_chance(sim), 0)))
	card.add_child(UIKit.ganho(def.gains))
	card.add_child(UIKit.preco_a_pagar(def.pays))
	card.add_child(HSeparator.new())
	var caixa := sim.state.cash - InfraSystem.committed(sim)
	card.add_child(ListaEscolha.par("Entrada", UIKit.money_short(q.upfront)))
	card.add_child(ListaEscolha.par("%d parcelas de" % int(q.months), UIKit.money_short(q.installment)))
	var parte := float(q.total) / maxf(float(caixa), 1.0)
	card.add_child(ListaEscolha.par("Total, em parte do caixa", UIKit.pct(parte, 0) if caixa > 0 else "sem caixa",
		UIKit.BAD if parte > 1.0 else UIKit.WARN if parte > 0.5 else UIKit.TEXT))
	var motivo := BetSystem.block_reason(sim, def.id)
	if motivo != "":
		card.add_child(UIKit.wrap(motivo, 14, UIKit.WARN))
	var b := UIKit.principal(UIKit.button("Apostar %s" % UIKit.money_short(q.total), func(): UIKit.confirm("Apostar em %s?" % def.name,
		"%s saem agora e %s por mês durante %d meses. Desistir no meio perde o que foi pago e cobra multa." % [UIKit.money_short(q.upfront), UIKit.money_short(q.installment), int(q.months)],
		"Apostar", func(): UIKit.act(sim.start_bet(def.id)))))
	b.disabled = motivo != ""
	card.add_child(UIKit.no_pe(b))
	return card.get_parent()


func _andamento() -> Control:
	var sim := painel.sim
	var b := BetSystem.active(sim)
	var def := BetSystem.def_of(sim, b.bet_id)
	var p := BetSystem.progress(sim)
	var card := _lado(def.name)
	card.add_child(UIKit.wrap(def.goal, 14, UIKit.TEXT))
	card.add_child(BarraMetas.new(float(p.share), 1.0))
	var meta := UIKit.hbox(8)
	meta.add_child(UIKit.level_mark("success" if p.done else "info"))
	meta.add_child(UIKit.wrap(p.text, 14, UIKit.TEXT))
	meta.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(meta)
	card.add_child(HSeparator.new())
	var meses := int(b.months_left)
	card.add_child(ListaEscolha.par("Falta 1 parcela de" if meses == 1 else "Faltam %d parcelas de" % meses, UIKit.money_short(b.installment)))
	card.add_child(ListaEscolha.par("Pago", "%s de %s" % [UIKit.money_short(b.paid), UIKit.money_short(b.total)]))
	var multa := UIKit.money_short(BetSystem.quit_fee(sim))
	card.add_child(ListaEscolha.par("Multa para desistir", multa, UIKit.BAD))
	card.add_child(UIKit.no_pe(UIKit.button("Desistir", func(): UIKit.confirm("Desistir de %s?" % def.name,
		"Os %s já pagos se perdem." % UIKit.money_short(b.paid), "Desistir", func(): UIKit.act(sim.quit_bet()), "Multa de %s" % multa))))
	return card.get_parent()


## Prêmios que ainda valem e os últimos resultados, um ao lado do outro.
func _historico() -> Control:
	var sim := painel.sim
	var linha := HFlowContainer.new()
	linha.add_theme_constant_override("h_separation", 28)
	linha.add_theme_constant_override("v_separation", 6)
	for p in sim.state.bets.perks:
		var texto := "Prêmio de %s até %s" % [BetSystem.def_of(sim, p.bet_id).name, UIKit.month_br(str(p.until).left(7))]
		linha.add_child(_resultado("✓", UIKit.GOOD, texto, "%s por mês" % UIKit.money_short(p.income) if int(p.income) > 0 else ""))
	var log: Array = sim.state.bets.log.slice(-HISTORICO)
	log.reverse()
	for l in log:
		linha.add_child(_resultado(SINAIS[l.result], UIKit.GOOD if l.result == BetSystem.WON else UIKit.BAD,
			"%s, %s" % [BetSystem.def_of(sim, l.bet_id).name, UIKit.month_br(str(l.date).left(7))], UIKit.money_short(l.paid), RESULTADOS[l.result]))
	return linha


func _resultado(sinal: String, cor: Color, texto: String, valor: String, dica: String = "") -> Control:
	var h := UIKit.hbox(6)
	h.tooltip_text = dica
	h.add_child(UIKit.label(sinal, 14, cor))
	h.add_child(UIKit.label(texto, 14))
	if valor != "":
		h.add_child(UIKit.muted(valor, 14))
	return h
