extends GamePanel
## Compute: ofertas de nuvem, contratos ativos e divisão treino/inferência.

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


func _update_split_label() -> void:
	var total := ComputeSystem.total_pflops(sim)
	var t := _slider.value / 100.0
	_split_label.text = "%s treino (%s PF) · %s inferência (%s PF)" % [UIKit.pct(t, 0), UIKit.num(total * t), UIKit.pct(1.0 - t, 0), UIKit.num(total * (1.0 - t))]
