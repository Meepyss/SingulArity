class_name FinancasApostas
extends RefCounted
## Apostas grandes: a que está em andamento em cima; embaixo, a lista à esquerda
## e a conta da escolhida à direita, com o caixa que sobra antes de assinar.

const RESULTADOS := {BetSystem.WON: "Ganha", BetSystem.LOST: "Perdida", BetSystem.QUIT: "Desistência", BetSystem.BROKE: "Caiu por falta de caixa"}
const HISTORICO := 6

var painel: GamePanel
var _aberta := ""


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar() -> void:
	var sim := painel.sim
	var lista := BetSystem.list(sim)
	if not lista.any(func(d): return d.id == _aberta):
		_aberta = lista[0].id
	if not BetSystem.active(sim).is_empty():
		painel.content.add_child(_andamento())
	painel.content.add_child(ListaEscolha.com_detalhe(_lista(lista), _detalhe(BetSystem.def_of(sim, _aberta)), 640.0))
	if not sim.state.bets.perks.is_empty() or not sim.state.bets.log.is_empty():
		painel.content.add_child(_historico())


func _andamento() -> Control:
	var sim := painel.sim
	var b := BetSystem.active(sim)
	var def := BetSystem.def_of(sim, b.bet_id)
	var p := BetSystem.progress(sim)
	var card := Glossary.title(UIKit.card("Aposta em andamento: %s" % def.name), "aposta")
	card.add_child(UIKit.wrap(def.goal, 14, UIKit.TEXT))
	var meta := UIKit.hbox(10)
	meta.add_child(UIKit.level_mark("success" if p.done else "info"))
	meta.add_child(UIKit.label(p.text, 14))
	meta.add_child(BarraMetas.new(float(p.share), 1.0))
	card.add_child(meta)
	var conta := UIKit.hbox(24)
	for par in [["Já pago", UIKit.money_short(b.paid)], ["Ainda falta", UIKit.money_short(BetSystem.remaining(sim))],
			["Parcela", UIKit.money_short(b.installment)], ["Meses que faltam", str(int(b.months_left))]]:
		var v := UIKit.vbox(0)
		v.add_child(UIKit.muted(par[0]))
		v.add_child(UIKit.nome(par[1], 20, UIKit.TEXT))
		conta.add_child(v)
	conta.add_child(UIKit.spacer())
	var multa := UIKit.money_short(BetSystem.quit_fee(sim))
	var sair := UIKit.button("Desistir (%s)" % multa, func(): UIKit.confirm("Desistir de %s?" % def.name,
		"Você perde os %s já pagos e ainda paga %s de multa." % [UIKit.money_short(b.paid), multa], "Desistir", func(): UIKit.act(sim.quit_bet())))
	sair.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	conta.add_child(sair)
	card.add_child(conta)
	return card.get_parent()


func _lista(defs: Array) -> Control:
	var sim := painel.sim
	var card := Glossary.title(UIKit.card("Apostas"), "aposta")
	var lista := ListaEscolha.new([["Aposta", 0], ["Meses", 56, true], ["Total", 90, true]], func(id):
		_aberta = id
		painel.rebuild())
	for def in defs:
		lista.linha(def.id, [def.name, str(int(def.months)), UIKit.money_short(BetSystem.quote(sim, def.id).total)], def.id == _aberta)
	card.add_child(lista)
	return card.get_parent()


func _detalhe(def: Dictionary) -> Control:
	var sim := painel.sim
	var q := BetSystem.quote(sim, def.id)
	var card := UIKit.card()
	card.add_child(UIKit.nome(def.name, 20))
	card.add_child(UIKit.wrap(def.description, 14))
	card.add_child(UIKit.ganho(def.gains))
	card.add_child(UIKit.preco_a_pagar(def.pays))
	card.add_child(ListaEscolha.trecho("Meta"))
	card.add_child(UIKit.wrap(def.goal, 14, UIKit.TEXT))
	if def.kind == "research" and not BetSystem.research_target(sim).is_empty():
		card.add_child(ListaEscolha.par(BetSystem.research_target(sim).name, "%s de chance" % UIKit.pct(BetSystem.research_chance(sim), 0)))
	card.add_child(ListaEscolha.trecho("A conta"))
	var caixa := sim.state.cash - InfraSystem.committed(sim)
	card.add_child(ListaEscolha.par("Entrada", UIKit.money_short(q.upfront)))
	card.add_child(ListaEscolha.par("%d parcelas de" % int(q.months), UIKit.money_short(q.installment)))
	card.add_child(ListaEscolha.par("Total", UIKit.money_short(q.total), UIKit.TEXT, true))
	var parte := float(q.total) / maxf(float(caixa), 1.0)
	var uso := UIKit.hbox(10)
	uso.add_child(UIKit.muted("Parte do caixa", 14))
	uso.add_child(BarraMetas.new(clampf(parte, 0.0, 1.0), 1.0))
	uso.add_child(UIKit.label(UIKit.pct(parte, 0) if caixa > 0 else "sem caixa", 14, UIKit.BAD if parte > 1.0 else UIKit.WARN if parte > 0.5 else UIKit.TEXT))
	card.add_child(uso)
	if BetSystem.active(sim).is_empty():
		var fim := BetSystem.cash_after(sim, def.id)
		card.add_child(ListaEscolha.par("Caixa no fim, no ritmo do último mês", UIKit.money_short(fim), UIKit.BAD if fim < 0 else UIKit.TEXT))
	var motivo := BetSystem.block_reason(sim, def.id)
	if motivo != "":
		card.add_child(UIKit.wrap(motivo, 14, UIKit.WARN))
	var b := UIKit.button("Apostar %s" % UIKit.money_short(q.total), func(): UIKit.confirm("Apostar em %s?" % def.name,
		"%s saem agora e %s por mês durante %d meses. Desistir no meio perde o que foi pago e cobra multa." % [UIKit.money_short(q.upfront), UIKit.money_short(q.installment), int(q.months)],
		"Apostar", func(): UIKit.act(sim.start_bet(def.id))))
	b.disabled = motivo != ""
	card.add_child(b)
	return card.get_parent()


func _historico() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Prêmios e histórico")
	for p in sim.state.bets.perks:
		var texto := "%s: prêmio vale até %s" % [BetSystem.def_of(sim, p.bet_id).name, UIKit.month_br(str(p.until).left(7))]
		if int(p.income) > 0:
			texto += ", com %s por mês" % UIKit.money_short(p.income)
		card.add_child(UIKit.label(texto, 14, UIKit.GOOD))
	var log: Array = sim.state.bets.log.slice(-HISTORICO)
	log.reverse()
	if not log.is_empty():
		card.add_child(UIKit.table(["Aposta", "Resultado", "Pago", "Quando"], log.map(func(l):
			return [BetSystem.def_of(sim, l.bet_id).name, UIKit.label(RESULTADOS[l.result], 14, UIKit.GOOD if l.result == BetSystem.WON else UIKit.BAD), UIKit.money_short(l.paid), UIKit.date_br(l.date)])))
	return card.get_parent()
