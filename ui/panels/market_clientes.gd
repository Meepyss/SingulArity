class_name MercadoClientes
extends RefCounted
## Clientes: a investida que espera resposta, quanto custa atender e para onde
## foram os que saíram.

const RESPOSTAS := {CustomerSystem.COVER: "Você cobriu", CustomerSystem.CUT: "Você baixou o preço", CustomerSystem.LET_GO: "Foram embora"}
const HISTORICO := 5

var painel: GamePanel


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar() -> void:
	for raid in painel.sim.state.customers.raids:
		painel.content.add_child(_investida(raid))
	painel.content.add_child(_kpis())
	painel.content.add_child(_atendimento())
	if not painel.sim.state.customers.gone.is_empty() or not painel.sim.state.customers.log.is_empty():
		painel.content.add_child(_saidas())


func _rival(id: String) -> String:
	return painel.sim.data.get_item("rival", id).get("name", id)


func _investida(raid: Dictionary) -> Control:
	var sim := painel.sim
	var card := Glossary.title(UIKit.card("A %s quer os seus clientes" % _rival(raid.rival_id)), "investida")
	card.add_child(UIKit.wrap("%s dos seus clientes, que pagam %s por mês, receberam uma proposta. Responda até %s." % [
		UIKit.pct(float(raid.slice), 0), UIKit.money_short(raid.value), UIKit.date_br(raid.deadline)], 14, UIKit.TEXT))
	var c := CustomerSystem.cfg(sim)
	var linha := UIKit.hbox(12)
	linha.add_child(_resposta(raid, CustomerSystem.COVER, "Cobrir a oferta", "Ninguém sai.", "%s agora." % UIKit.money_short(raid.cost)))
	linha.add_child(_resposta(raid, CustomerSystem.CUT, "Baixar o preço", "Só %s saem." % UIKit.pct(CustomerSystem.slice_after_cut(sim, raid), 0),
		"API a %s por %d meses, para todos." % [UIKit.preco(CustomerSystem.cut_price(sim)), int(c.cap_months)]))
	linha.add_child(_resposta(raid, CustomerSystem.LET_GO, "Deixar ir", "Não custa nada.",
		"%s saem e só voltam em %d meses." % [UIKit.pct(float(raid.slice), 0), int(c.gone_months)]))
	card.add_child(linha)
	return card.get_parent()


func _resposta(raid: Dictionary, id: String, nome: String, ganha: String, paga: String) -> Control:
	var sim := painel.sim
	var motivo := CustomerSystem.choice_blocked(sim, raid, id)
	var card := _ganha_e_paga(nome, ganha, paga)
	if motivo != "":
		card.add_child(UIKit.wrap(motivo, 13, UIKit.WARN))
	var b := UIKit.button(nome, func(): UIKit.act(sim.respond_raid(raid.key, id)))
	b.disabled = motivo != ""
	card.add_child(UIKit.no_pe(b))
	return card.get_parent()


func _ganha_e_paga(nome: String, ganha: String, paga: String) -> VBoxContainer:
	var card := UIKit.card()
	card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(UIKit.nome(nome, 16))
	card.add_child(UIKit.ganho(ganha))
	card.add_child(UIKit.preco_a_pagar(paga))
	return card


func _kpis() -> Control:
	var sim := painel.sim
	var c := sim.state.customers
	var receita := float(sim.state.statements.back().revenue) if not sim.state.statements.is_empty() else 0.0
	var row := UIKit.hbox(12)
	row.add_child(painel._com_grafico(Glossary.kpi(UIKit.kpi("Custo de atender", UIKit.money_short(CustomerSystem.monthly_cost(sim)),
		"%s da receita" % UIKit.pct(CustomerSystem.cost_rate(sim, receita), 0) if receita > 0.0 else "ainda sem receita"), "atendimento"), MiniLinha.new(painel._serie("service_cost"))))
	var presos := CustomerSystem.gone_share(sim)
	row.add_child(painel._com_grafico(UIKit.kpi("Clientes presos nos rivais", UIKit.pct(presos, 0), "voltam a escolher quando o contrato acaba",
		UIKit.WARN if presos > 0.0 else UIKit.TEXT), MiniLinha.new(painel._serie("customers_gone"), 0.05)))
	row.add_child(Glossary.kpi(UIKit.kpi("Investidas", str(int(c.raids_total)), "%d seguradas" % int(c.raids_held) if int(c.raids_total) > 0 else "nenhuma até agora"), "investida"))
	return row


func _atendimento() -> Control:
	var sim := painel.sim
	var card := Glossary.title(UIKit.card("Nível de atendimento"), "atendimento")
	var receita := float(sim.state.statements.back().revenue) if not sim.state.statements.is_empty() else 0.0
	var espera := CustomerSystem.level_wait(sim)
	var linha := UIKit.hbox(12)
	for lv in CustomerSystem.levels(sim):
		var id: String = lv.id
		var atual := id == str(sim.state.customers.service)
		var op := _ganha_e_paga(lv.name, lv.gains, lv.pays)
		var taxa := CustomerSystem.cost_rate(sim, maxf(receita, float(CustomerSystem.cfg(sim).cost_from)), id)
		op.add_child(ListaEscolha.par("Custa hoje", "%s da receita" % UIKit.pct(taxa, 0)))
		var b := UIKit.button("Em uso" if atual else "Escolher", func(): UIKit.act(sim.set_service_level(id)))
		b.disabled = atual or espera > 0
		op.add_child(UIKit.no_pe(b))
		linha.add_child(op.get_parent())
	card.add_child(linha)
	if espera > 0:
		card.add_child(UIKit.muted("Dá para trocar de novo em %s." % ("1 mês" if espera == 1 else "%d meses" % espera)))
	return card.get_parent()


func _saidas() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Quem os rivais tentaram levar")
	for g in sim.state.customers.gone:
		var h := UIKit.hbox(8)
		h.add_child(UIKit.lab_tag(_rival(g.rival_id), g.rival_id))
		h.add_child(UIKit.label("tem %s dos seus clientes até %s" % [UIKit.pct(float(g.slice), 0), UIKit.month_br(str(g.until).left(7))], 14))
		card.add_child(h)
	var log: Array = sim.state.customers.log.slice(-HISTORICO)
	log.reverse()
	if not log.is_empty():
		card.add_child(UIKit.table(["Rival", "Alvo", "Resposta", "Quando"], log.map(func(l):
			return [UIKit.lab_tag(_rival(l.rival_id), l.rival_id), UIKit.pct(float(l.slice), 0), RESPOSTAS[l.choice], UIKit.date_br(l.date)])))
	return card.get_parent()
