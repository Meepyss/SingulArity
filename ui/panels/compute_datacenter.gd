class_name ComputeDatacenter
extends RefCounted
## Datacenter próprio em três decisões: o hardware, os lugares e a energia. A
## planta de cada prédio é montada no campus (Construir, aba Datacenter); aqui se
## compra já montado.

var painel: GamePanel
var _parte := "gpus"
var _lugar := SiteSystem.HOME
var _entrega := ""  # lugar que recebe a compra


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar(onde: Control) -> void:
	if _parte == "gpus":
		onde.add_child(_kpis())
	onde.add_child(painel._escolha([["gpus", "Hardware"], ["lugares", "Lugares e prédios"], ["energia", "Energia e manutenção"]], _parte, func(id): _parte = id))
	match _parte:
		"lugares":
			Lugares.montar(painel.sim, onde, _lugar, func(id):
				_lugar = id
				painel.rebuild())
		"energia":
			onde.add_child(_energia())
			onde.add_child(Obras.manutencao(painel.sim))
		_:
			onde.add_child(_comprar())
			if not painel.sim.state.owned_gpus.is_empty():
				onde.add_child(_minhas_gpus())


func _kpis() -> Control:
	var sim := painel.sim
	var row := UIKit.hbox(12)
	var n: int = sim.state.owned_gpus.reduce(func(acc, l): return acc + int(l.qty), 0)
	row.add_child(Glossary.kpi(UIKit.kpi("Hardware próprio", "%s PFLOPS" % UIKit.num(InfraSystem.owned_pflops(sim)), "%d GPUs compradas" % n), "datacenter_proprio"))
	var usa := InfraSystem.power_used(sim)
	var cabe := InfraSystem.power_capacity(sim)
	row.add_child(painel._com_grafico(UIKit.kpi("Energia em uso", "%s kW" % UIKit.num(usa, 0), "de %s kW instalados" % UIKit.num(cabe, 0) if cabe > 0.0 else "nenhum prédio pronto"),
		BarraMetas.new(usa, maxf(cabe, 1.0))))
	row.add_child(UIKit.kpi("Operação por mês", UIKit.money_short(InfraSystem.monthly_operating(sim)), "energia, manutenção e custo fixo"))
	row.add_child(UIKit.kpi("Depreciação por mês", UIKit.money_short(InfraSystem.depreciation(sim)), "perda de valor, não sai do caixa"))
	return row


func _minhas_gpus() -> Control:
	var sim := painel.sim
	var card := UIKit.card("GPUs do lab")
	var rows := []
	for lot in sim.state.owned_gpus:
		var lid: String = lot.id
		var chegou := RackSystem.has_arrived(sim, lot)
		rows.append([_geracao(lot.gpu_id), str(int(lot.qty)), UIKit.date_br(lot.bought), "em uso" if chegou else "chega em %s" % UIKit.date_br(lot.arrives),
			UIKit.money_short(InfraSystem.resale_value(sim, lot)), UIKit.button("Vender 1", func(): UIKit.act(sim.sell_gpus(lid, 1)))])
	card.add_child(UIKit.table(["Geração", "Unidades", "Comprada em", "Situação", "Revenda/un.", ""], rows))
	return card.get_parent()


func _comprar() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Comprar GPUs")
	if sim.state.datacenters.is_empty():
		card.add_child(UIKit.muted("Para comprar, construa antes um prédio.", 14))
	var rows := []
	var com_predio := SiteSystem.all(sim).filter(func(s): return not SiteSystem.buildings(sim, s.id).is_empty())
	if not com_predio.any(func(s): return s.id == _entrega):
		_entrega = "" if com_predio.is_empty() else str(com_predio[0].id)
	if com_predio.size() > 1:
		card.add_child(painel._escolha(com_predio.map(func(s): return [s.id, s.name]), _entrega, func(id): _entrega = id))
	var entrega := _entrega
	var ofertas := ComputeSystem.available_offers(sim)
	ofertas.reverse()  # a geração nova primeiro
	for g in ofertas:
		var gid: String = g.id
		var meses := InfraSystem.delivery_months(sim, gid)
		var linha := [_geracao(gid), UIKit.num(float(g.pflops), 2 if float(g.pflops) < 1.0 else 1), UIKit.money_short(InfraSystem.unit_price(sim, g)),
			"%s kW" % UIKit.num(float(g.get("power_kw", 0.0)), 0), "%d meses" % meses if meses != 1 else "1 mês"]
		for n in [1, 10]:
			var b := UIKit.button("Comprar %d" % n, func(): UIKit.act(sim.buy_gpus(gid, n, entrega)), "Já montado, com a refrigeração que faltar")
			b.disabled = sim.state.datacenters.is_empty()
			linha.append(b)
		rows.append(linha)
	card.add_child(UIKit.table(["Geração", Glossary.label("PFLOPS/un.", "pflops", 13), "Preço/un.", "Energia/un.", "Entrega", "", ""], rows))
	return card.get_parent()


func _geracao(gpu_id: String) -> String:
	return SupplierSystem.short_gpu(painel.sim.data.get_item("gpu", gpu_id))


func _energia() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Contrato de energia")
	card.add_child(ListaEscolha.par("Preço de hoje", "%s por MWh" % UIKit.money(int(InfraSystem.energy_price(sim)))))
	var ate := str(sim.state.energy.get("until", ""))
	if ate != "":
		card.add_child(ListaEscolha.par("Preso até", UIKit.date_br(ate)))
	for e in sim.data.get_all("energy_contract"):
		var eid: String = e.id
		var atual := eid == str(sim.state.energy.get("contract_id", "spot"))
		var h := UIKit.hbox(12)
		var b := UIKit.button("Em vigor" if atual else "Assinar", func(): UIKit.act(sim.sign_energy_contract(eid)))
		b.custom_minimum_size.x = 100
		b.disabled = atual
		h.add_child(b)
		var nome := UIKit.label(e.name, 14)
		nome.custom_minimum_size.x = 150
		h.add_child(nome)
		var d := UIKit.wrap(e.description, 14)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(d)
		card.add_child(h)
	return card.get_parent()
