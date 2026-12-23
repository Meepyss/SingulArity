class_name MercadoClientes
extends RefCounted
## Clientes: a clientela numa barra só, a investida com o que cada resposta faz
## com essa barra, e o nível de atendimento.

const RESPOSTAS := {CustomerSystem.COVER: "você cobriu", CustomerSystem.CUT: "você baixou o preço", CustomerSystem.LET_GO: "foram embora"}
const HISTORICO := 3

var painel: GamePanel


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar() -> void:
	var raids: Array = painel.sim.state.customers.raids
	# A investida já mostra a clientela: as duas juntas não cabem sem rolar.
	for raid in raids:
		painel.content.add_child(_investida(raid))
	if raids.is_empty():
		var linha := UIKit.hbox(12)
		linha.add_child(_clientela())
		linha.add_child(_investidas())
		painel.content.add_child(linha)
	painel.content.add_child(_atendimento())


func _rival(id: String) -> String:
	return painel.sim.data.get_item("rival", id).get("name", id)


func _receita() -> float:
	var dre: Array = painel.sim.state.statements
	return float(dre.back().revenue) if not dre.is_empty() else 0.0


# --- Clientela ----------------------------------------------------------------

## Trechos da barra: seus, os disputados por `raid` e os presos em cada rival.
## `saem` são os que já foram para o rival da investida, na simulação da resposta.
func _trechos(raid: Dictionary = {}, saem: float = 0.0) -> Array:
	var sim := painel.sim
	var presos := {}
	var soma: float = sim.state.customers.gone.reduce(func(a, g): return a + float(g.slice), 0.0)
	var escala := CustomerSystem.gone_share(sim) / soma if soma > 0.0 else 0.0
	for g in sim.state.customers.gone:
		presos[g.rival_id] = float(presos.get(g.rival_id, 0.0)) + float(g.slice) * escala
	var livres := 1.0 - CustomerSystem.gone_share(sim)
	var alvo := 0.0
	if saem > 0.0:
		saem = minf(saem, livres)
		presos[raid.rival_id] = float(presos.get(raid.rival_id, 0.0)) + saem
		livres -= saem
	elif not raid.is_empty():
		alvo = minf(float(raid.slice), livres)
	var out := [{"parte": livres - alvo, "cor": UIKit.lab_color("player"), "dica": "Seus clientes"}]
	if alvo > 0.0:
		out.append({"parte": alvo, "cor": UIKit.lab_color(raid.rival_id), "listrado": true, "dica": "Com proposta da %s" % _rival(raid.rival_id)})
	for id in presos:
		out.append({"parte": presos[id], "cor": UIKit.lab_color(id), "dica": "Presos na %s" % _rival(id)})
	return out


func _clientela() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Sua clientela")
	card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_barra_com_legenda(card, _trechos())
	if not sim.state.customers.gone.is_empty():
		var volta: String = sim.state.customers.gone.map(func(g): return str(g.until)).min()
		card.add_child(UIKit.muted("Os primeiros voltam a escolher em %s" % UIKit.month_br(volta.left(7)), 14))
	return card.get_parent()


func _barra_com_legenda(card: Control, trechos: Array) -> void:
	card.add_child(BarraClientela.new(trechos, 32.0))
	var legenda := HFlowContainer.new()
	legenda.add_theme_constant_override("h_separation", 24)
	for t in trechos:
		var h := UIKit.hbox(8)
		var amostra := BarraClientela.new([{"parte": 1.0, "cor": t.cor, "listrado": t.get("listrado", false), "dica": t.dica}], 14.0)
		amostra.custom_minimum_size.x = 14
		amostra.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		amostra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(amostra)
		h.add_child(UIKit.label(t.dica, 14))
		h.add_child(UIKit.nome(UIKit.pct(float(t.parte), 0), 14, UIKit.TEXT))
		legenda.add_child(h)
	card.add_child(legenda)


## Quantas vieram, as últimas e o risco da próxima.
func _investidas() -> Control:
	var sim := painel.sim
	var c := sim.state.customers
	var card := Glossary.title(UIKit.card("Investidas"), "investida")
	card.get_parent().custom_minimum_size.x = 380
	if int(c.raids_total) > 0:
		card.add_child(ListaEscolha.par("Seguradas", "%d de %d" % [int(c.raids_held), int(c.raids_total)]))
	var t := CustomerSystem.next_threat(sim)
	if t.is_empty():
		card.add_child(UIKit.muted("Nenhum rival de olho na sua clientela", 14))
	elif int(t.wait) > 0:
		card.add_child(ListaEscolha.par("Próxima só daqui a", "1 mês" if int(t.wait) == 1 else "%d meses" % int(t.wait)))
	else:
		card.add_child(ListaEscolha.par("Risco no mês, da %s" % _rival(t.rival_id), UIKit.pct(float(t.chance), 0), UIKit.WARN if float(t.chance) > 0.2 else UIKit.TEXT))
	var log: Array = c.log.slice(-HISTORICO)
	log.reverse()
	for l in log:
		var h := UIKit.hbox(8)
		h.add_child(LogoLab.do_lab(l.rival_id, 20))
		h.add_child(UIKit.label("%s, %s" % [UIKit.pct(float(l.slice), 0), RESPOSTAS[l.choice]], 14))
		h.add_child(UIKit.spacer())
		h.add_child(UIKit.muted(UIKit.month_br(str(l.date).left(7)), 14))
		card.add_child(h)
	return card.get_parent()


# --- Resposta à investida -----------------------------------------------------

func _investida(raid: Dictionary) -> Control:
	var sim := painel.sim
	var c := CustomerSystem.cfg(sim)
	var card := UIKit.card()
	card.add_theme_constant_override("separation", 6)
	var topo := UIKit.hbox(12)
	topo.add_child(LogoLab.do_lab(raid.rival_id, 36))
	topo.add_child(UIKit.nome("%s quer %s dos seus clientes" % [_rival(raid.rival_id), UIKit.pct(float(raid.slice), 0)], 20))
	topo.add_child(UIKit.spacer())
	var marca := UIKit.level_mark("error")
	marca.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	topo.add_child(marca)
	topo.add_child(UIKit.label("Responda até %s" % UIKit.date_br(raid.deadline), 14))
	card.add_child(topo)
	_barra_com_legenda(card, _trechos(raid))
	card.add_child(HSeparator.new())
	var linha := UIKit.hbox(24)
	linha.add_child(_resposta(raid, CustomerSystem.COVER, "Cobrir a oferta", 0.0, UIKit.money_short(raid.cost), "pagos agora"))
	linha.add_child(_resposta(raid, CustomerSystem.CUT, "Baixar o preço", CustomerSystem.slice_after_cut(sim, raid),
		"%s → %s" % [UIKit.preco(sim.state.api_price), UIKit.preco(CustomerSystem.cut_price(sim))], "na API, por %d meses" % int(c.cap_months)))
	linha.add_child(_resposta(raid, CustomerSystem.LET_GO, "Deixar ir", float(raid.slice), "-%s" % UIKit.money_short(raid.value), "por mês, durante %d meses" % int(c.gone_months)))
	card.add_child(linha)
	return card.get_parent()


## Uma resposta: como fica a barra e o que ela custa.
func _resposta(raid: Dictionary, id: String, nome: String, saem: float, preco: String, prazo: String) -> Control:
	var sim := painel.sim
	var motivo := CustomerSystem.choice_blocked(sim, raid, id)
	var card := UIKit.vbox(8)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(BarraClientela.new(_trechos(raid if saem > 0.0 else {}, saem), 16.0))
	card.add_child(UIKit.ganho("Ninguém sai") if saem == 0.0 else UIKit.preco_a_pagar("%s saem" % UIKit.pct(saem, 0)))
	var custo := UIKit.hbox(8)
	custo.add_child(UIKit.nome(preco, 20, UIKit.TEXT))
	custo.add_child(UIKit.muted(prazo, 14))
	card.add_child(custo)
	if motivo != "":
		card.add_child(UIKit.wrap(motivo, 14, UIKit.WARN))
	var b := UIKit.button(nome, func(): UIKit.act(sim.respond_raid(raid.key, id)))
	b.disabled = motivo != ""
	card.add_child(UIKit.no_pe(b))
	return card


# --- Atendimento --------------------------------------------------------------

func _atendimento() -> Control:
	var sim := painel.sim
	var card := Glossary.title(UIKit.card("Nível de atendimento"), "atendimento")
	var espera := CustomerSystem.level_wait(sim)
	var linha := UIKit.hbox(12)
	for lv in CustomerSystem.levels(sim):
		linha.add_child(_nivel(lv, espera))
	card.add_child(linha)
	if espera > 0:
		card.add_child(UIKit.muted("Dá para trocar de novo em %s" % ("1 mês" if espera == 1 else "%d meses" % espera), 14))
	return card.get_parent()


func _nivel(lv: Dictionary, espera: int) -> Control:
	var sim := painel.sim
	var id: String = lv.id
	var atual := id == str(sim.state.customers.service)
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.tooltip_text = "Ganha: %s\nPaga: %s" % [lv.gains, lv.pays]
	var fundo := UIKit.card_box()
	if atual:
		fundo.border_color = UIKit.ACCENT
		fundo.set_border_width_all(2)
	pc.add_theme_stylebox_override("panel", fundo)
	var box := UIKit.vbox(6)
	pc.add_child(box)
	var topo := UIKit.hbox(8)
	topo.add_child(UIKit.nome(lv.name, 16))
	topo.add_child(UIKit.spacer())
	if atual:
		topo.add_child(UIKit.label("em uso", 14, UIKit.ACCENT))
	else:
		var b := UIKit.button("Escolher", func(): UIKit.act(sim.set_service_level(id)))
		b.disabled = espera > 0
		topo.add_child(b)
	topo.custom_minimum_size.y = 33
	box.add_child(topo)
	var receita := maxf(_receita(), float(CustomerSystem.cfg(sim).cost_from))
	var taxa := CustomerSystem.cost_rate(sim, receita, id)
	box.add_child(ListaEscolha.par("Custo", "%s da receita" % UIKit.pct(taxa, 0)))
	box.add_child(BarraMetas.new(taxa, 1.0))
	box.add_child(_efeito("Saída de clientes", float(lv.leave_mult)))
	box.add_child(_efeito("Investidas", float(lv.steal_mult)))
	return pc


## Multiplicador como diferença: "▼ 40%" é bom, "▲ 80%" é ruim.
func _efeito(nome: String, mult: float) -> Control:
	if is_equal_approx(mult, 1.0):
		return ListaEscolha.par(nome, "normal")
	return ListaEscolha.par(nome, "%s %s" % ["▲" if mult > 1.0 else "▼", UIKit.pct(absf(mult - 1.0), 0)], UIKit.BAD if mult > 1.0 else UIKit.GOOD)
