extends GamePanel
## Compute: ofertas de nuvem, contratos ativos e divisão entre treino,
## inferência e trabalho interno.

var _split_label: Label
var _slider: HSlider


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state

	var split := Glossary.title(UIKit.card("Divisão do compute"), "divisao_compute")
	split.add_child(UIKit.wrap("Treino usa compute para terminar modelos mais rápido. Inferência serve a API: sem ela, um modelo lançado não atende ninguém. A mudança vale na hora."))
	var row := UIKit.hbox(12)
	row.add_child(UIKit.label("Treino"))
	_slider = HSlider.new()
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.min_value = 0
	_slider.max_value = 100
	_slider.step = 5
	_slider.value = roundf(s.training_share * 100)
	_slider.custom_minimum_size.x = 360
	_slider.drag_ended.connect(func(_changed): UIKit.act(sim.set_training_share(_slider.value / 100.0)))
	_slider.value_changed.connect(func(_v): _update_split_label())
	row.add_child(_slider)
	row.add_child(UIKit.label("Inferência"))
	_split_label = UIKit.label("")
	row.add_child(_split_label)
	split.add_child(row)
	if AutomationSystem.is_visible(sim):
		split.add_child(_internal_row())
	content.add_child(split.get_parent())
	_update_split_label()

	var contracts := UIKit.card("Contratos ativos (%s PFLOPS · %s/mês)" % [UIKit.num(ComputeSystem.total_pflops(sim)), UIKit.money(ComputeSystem.monthly_cost(sim))])
	if s.clusters.is_empty():
		contracts.add_child(UIKit.muted("Nenhuma GPU alugada. Sem compute não há treino nem API."))
	else:
		var rows := []
		for c in s.clusters:
			rows.append([c.name, str(c.qty), UIKit.num(c.qty * c.pflops_each), UIKit.money(c.monthly_cost), UIKit.date_br(c.since),
				UIKit.button("Devolver 1", func(): UIKit.act(sim.release_compute(c.id, 1))),
				UIKit.button("Devolver tudo", func(): UIKit.act(sim.release_compute(c.id, 0)))])
		contracts.add_child(UIKit.table(["Oferta", "Unidades", Glossary.label("PFLOPS", "pflops", 13), "Custo/mês", "Desde", "", ""], rows))
	if s.compute_credit > 0:
		contracts.add_child(Glossary.label("Créditos de nuvem restantes: %s (pagam o compute antes do caixa)" % UIKit.money(s.compute_credit), "creditos_nuvem", 14, UIKit.GOOD))
	content.add_child(contracts.get_parent())

	var offers := Glossary.title(UIKit.card("Ofertas de nuvem"), "compute")
	offers.add_child(UIKit.wrap("Cobrança por dia de uso. Gerações novas destravam com o tempo e custam menos por PFLOPS."))
	var orows := []
	for g in ComputeSystem.all_offers(sim):
		var unlocked := int(g.unlock_year) <= sim.clock.date.year
		var per_pf := float(g.monthly_cost) / float(g.pflops)
		var qty := SpinBox.new()
		qty.min_value = 1
		qty.max_value = 500
		qty.value = 1
		qty.editable = unlocked
		var rent := UIKit.button("Alugar", func(): UIKit.act(sim.rent_compute(g.id, int(qty.value))))
		rent.disabled = not unlocked
		orows.append([
			UIKit.label(g.name, 0, UIKit.TEXT if unlocked else UIKit.MUTED),
			UIKit.num(float(g.pflops)), UIKit.money(g.monthly_cost), UIKit.money(int(per_pf)),
			"agora" if unlocked else str(int(g.unlock_year)), qty, rent])
	offers.add_child(UIKit.table(["Oferta", Glossary.label("PFLOPS/un.", "pflops", 13), "Custo/mês", "Custo por PFLOPS", "Disponível", "Qtd.", ""], orows))
	content.add_child(offers.get_parent())
	content.add_child(_infra_card())


## Fatia do modelo da casa: sai antes da divisão entre treino e inferência.
func _internal_row() -> Control:
	var row := UIKit.hbox(12)
	row.add_child(Glossary.label("Interno", "compute_interno"))
	var slider := HSlider.new()
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = 0
	slider.max_value = float(sim.cfg.automation.max_compute_share) * 100.0
	slider.step = 1
	slider.value = roundf(ComputeSystem.internal_share(sim) * 100)
	slider.custom_minimum_size.x = 240
	var text := UIKit.label("")
	var update := func(_v = 0.0): text.text = "%s (%s PF) · as equipes pedem %s PF" % [UIKit.pct(slider.value / 100.0, 0),
		UIKit.num(ComputeSystem.total_pflops(sim) * slider.value / 100.0), UIKit.num(AutomationSystem.compute_need(sim))]
	slider.value_changed.connect(update)
	slider.drag_ended.connect(func(_changed): UIKit.act(sim.set_internal_share(slider.value / 100.0)))
	update.call()
	row.add_child(slider)
	row.add_child(text)
	row.add_child(Equipes.botao_reserva(sim))
	return row


func _update_split_label() -> void:
	var total := ComputeSystem.total_pflops(sim) * (1.0 - ComputeSystem.internal_share(sim))
	var t := _slider.value / 100.0
	_split_label.text = "%s treino (%s PF) · %s inferência (%s PF)" % [UIKit.pct(t, 0), UIKit.num(total * t), UIKit.pct(1.0 - t, 0), UIKit.num(total * (1.0 - t))]


## Datacenter próprio, hardware comprado e energia. Painel provisório: a
## interface 3D deve ler `state.datacenters`, `state.owned_gpus` e
## `state.energy`, e chamar as ações da Simulation.
func _infra_card() -> Control:
	var card := Glossary.title(UIKit.card("Datacenter próprio"), "datacenter_proprio")
	var c: Dictionary = sim.cfg.infra
	card.add_child(UIKit.wrap("Construir custa à vista e leva meses. Pronto, você compra GPUs (preço de %d meses de aluguel) e paga só energia e manutenção. O hardware fica preso à geração comprada e deprecia em %d anos." % [
		int(c.purchase_months), int(c.depreciation_years)]))
	card.add_child(UIKit.wrap("Energia: %s de %s kW em uso · %s/MWh (%s) · operação %s/mês · depreciação %s/mês" % [
		UIKit.num(InfraSystem.power_used(sim), 0), UIKit.num(InfraSystem.power_capacity(sim), 0), UIKit.money(int(InfraSystem.energy_price(sim))),
		InfraSystem.contract(sim).get("name", ""), UIKit.money(InfraSystem.monthly_operating(sim)), UIKit.money(InfraSystem.depreciation(sim))], 14, UIKit.TEXT))
	var trow := []
	for t in sim.data.get_all("datacenter"):
		var id: String = t.id
		var b := UIKit.button("Construir", func(): UIKit.act(sim.build_datacenter(id)))
		b.disabled = int(t.unlock_year) > sim.clock.date.year
		trow.append([t.name, UIKit.money_short(int(t.build_cost)), "%d meses" % int(t.build_months), "%s kW" % UIKit.num(float(t.power_kw), 0),
			UIKit.money(int(t.monthly_fixed)), "agora" if int(t.unlock_year) <= sim.clock.date.year else str(int(t.unlock_year)), b])
	card.add_child(UIKit.table(["Tipo", "Obra", "Prazo", "Energia", "Fixo/mês", "Disponível", ""], trow))
	for dc in sim.state.datacenters:
		card.add_child(UIKit.muted("%s: %s" % [dc.name, "pronto" if InfraSystem.is_ready(sim, dc) else "em obra até %s" % UIKit.date_br(dc.ready)], 13))
	var brow := []
	for g in ComputeSystem.available_offers(sim):
		var gid: String = g.id
		brow.append([g.name, UIKit.money_short(InfraSystem.unit_price(sim, g)), "%s kW" % UIKit.num(float(g.get("power_kw", 0.0)), 0),
			UIKit.button("Comprar 1", func(): UIKit.act(sim.buy_gpus(gid, 1))), UIKit.button("Comprar 10", func(): UIKit.act(sim.buy_gpus(gid, 10)))])
	card.add_child(UIKit.table(["Geração", "Preço/un.", "Energia/un.", "", ""], brow))
	for lot in sim.state.owned_gpus:
		var lid: String = lot.id
		var h := UIKit.hbox(10)
		h.add_child(UIKit.label("%d × %s (comprado em %s, revenda %s/un.)" % [int(lot.qty), lot.name, UIKit.date_br(lot.bought), UIKit.money_short(InfraSystem.resale_value(sim, lot))], 13))
		h.add_child(UIKit.button("Vender 1", func(): UIKit.act(sim.sell_gpus(lid, 1))))
		card.add_child(h)
	var erow := UIKit.hbox(10)
	for e in sim.data.get_all("energy_contract"):
		var eid: String = e.id
		var b := UIKit.button(e.name, func(): UIKit.act(sim.sign_energy_contract(eid)), e.description)
		b.disabled = eid == str(sim.state.energy.get("contract_id", ""))
		erow.add_child(b)
	card.add_child(erow)
	return card.get_parent()
