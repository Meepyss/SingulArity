extends GamePanel
## Compute, uma pergunta por sub-aba:
##   Visão geral   o que eu tenho, para onde vai e o que pede atenção
##   GPUs          alugar capacidade
##   Dados         guardar e tratar dados
##   Contratos     o que já assinei, travar preço e devolver
##   Fornecedoras  relação com cada empresa
##   Datacenter    hardware próprio
## Lista com detalhe ao lado (ListaEscolha) em GPUs, Dados, Contratos e Fornecedoras.

var _split_label: Label
var _slider: HSlider
var _servico := SupplierSystem.STORAGE  # à vista em Dados
var _lojas := {}
var _contratos := ComputeContratos.new(self)
var _empresas := ComputeFornecedoras.new(self)


func subabas() -> Array:
	return [["geral", "Visão geral"], ["gpus", "GPUs"], ["dados", "Dados"], ["contratos", "Contratos"], ["fornecedoras", "Fornecedoras"], ["datacenter", "Datacenter próprio"]]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	_add_subabas()
	match sub:
		"geral":
			_visao_geral()
		"gpus":
			content.add_child(_loja(SupplierSystem.COMPUTE))
		"dados":
			content.add_child(_data_kpis())
			content.add_child(_escolha_servico())
			content.add_child(_loja(_servico))
		"contratos":
			_contratos.montar(content)
		"fornecedoras":
			content.add_child(_empresas.montar())
		"datacenter":
			content.add_child(_infra_card())


func _loja(kind: String) -> Control:
	if not _lojas.has(kind):
		_lojas[kind] = ComputeLoja.new(self, kind)
	return _lojas[kind].montar()


# --- Visão geral ------------------------------------------------------------------------

func _visao_geral() -> void:
	var avisos := Pendencias.listar(sim).filter(func(p): return p.painel == "Compute")
	if not avisos.is_empty():
		content.add_child(_avisos(avisos))
	content.add_child(_kpis())
	content.add_child(_divisao())
	content.add_child(_de_onde_vem())


func _avisos(avisos: Array) -> Control:
	var card := UIKit.card("Precisa de atenção")
	for p in avisos:
		var h := UIKit.hbox(10)
		h.add_child(UIKit.level_mark(p.nivel))
		h.add_child(UIKit.label(p.texto, 14))
		var d := UIKit.wrap(p.detalhe, 13)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(d)
		if p.sub != "":
			h.add_child(UIKit.button("Resolver", trocar_sub.bind(p.sub)))
		card.add_child(h)
	return card.get_parent()


func _kpis() -> Control:
	var s := sim.state
	var row := UIKit.hbox(12)
	var proprio := InfraSystem.owned_pflops(sim)
	var total := ComputeSystem.total_pflops(sim)
	row.add_child(Glossary.kpi(UIKit.kpi("Capacidade", "%s PFLOPS" % UIKit.num(total), "%s alugados · %s próprios" % [UIKit.num(total - proprio), UIKit.num(proprio)]), "pflops"))
	row.add_child(UIKit.kpi("Treino", "%s PFLOPS" % UIKit.num(ComputeSystem.training_pflops(sim)),
		"nenhum modelo em treino" if s.training.is_empty() else "treinando %s" % s.training.name))
	var pedido := float(s.last_market.get("player_demand", 0.0))
	var cabe := float(s.last_market.get("player_capacity", 0.0))
	var uso := pedido / cabe if cabe > 0.0 else 0.0
	var sem_api := s.active_model().is_empty() or cabe <= 0.0
	row.add_child(_com_grafico(UIKit.kpi("Atendimento da API", "sem uso" if sem_api else UIKit.pct(uso, 0),
		"nenhum pedido no último mês" if sem_api else ("da capacidade foi usada no último mês" if uso <= 1.0 else "pedidos acima da capacidade no último mês"),
		UIKit.WARN if uso > 1.0 and not sem_api else UIKit.TEXT), BarraMetas.new(0.0 if sem_api else uso, maxf(1.1, uso), [1.0])))
	row.add_child(UIKit.kpi("Custo por mês", UIKit.money_short(ComputeSystem.monthly_cost(sim) + SupplierSystem.monthly_cost(sim) + InfraSystem.monthly_operating(sim)), "GPUs, dados e datacenter"))
	return row


## Cada serviço numa linha, com o caminho para a sub-aba dele.
func _de_onde_vem() -> Control:
	var card := UIKit.card("O que o lab usa")
	var gpus: int = sim.state.clusters.reduce(func(acc, c): return acc + int(c.qty), 0)
	var proprias: int = sim.state.owned_gpus.reduce(func(acc, l): return acc + int(l.qty), 0)
	var guardado := SupplierSystem.stored_btokens(sim)
	var trata := SupplierSystem.contracted(sim, SupplierSystem.PROCESSING)
	var custo := func(kind): return SupplierSystem.rows(sim, kind).reduce(func(acc, c): return acc + SupplierSystem.row_cost(sim, c), 0.0)
	var linhas := [
		["GPUs alugadas", "%d em uso" % gpus if gpus > 0 else "nenhuma", ComputeSystem.monthly_cost(sim), "Alugar GPUs", "gpus", ""],
		["Armazenamento", "%s bi guardados" % UIKit.num(guardado, 0), int(custo.call(SupplierSystem.STORAGE)) + SupplierSystem.overflow_cost(sim), "Ver espaço", "dados", SupplierSystem.STORAGE],
		["Processamento", "%s bi por mês" % UIKit.num(trata, 0) if trata > 0 else "nenhum", int(custo.call(SupplierSystem.PROCESSING)), "Ver tratamento", "dados", SupplierSystem.PROCESSING],
		["Datacenter próprio", "%d GPUs" % proprias if not sim.state.datacenters.is_empty() else "nenhum", InfraSystem.monthly_operating(sim), "Ver datacenter", "datacenter", ""],
	]
	var rows := []
	for l in linhas:
		var b := UIKit.button(l[3], func():
			if l[5] != "":
				_servico = l[5]
			trocar_sub(l[4]))
		b.custom_minimum_size.x = 140
		rows.append([l[0], l[1], UIKit.money(l[2]), b])
	card.add_child(UIKit.table(["Serviço", "Quanto", "Custo/mês", ""], rows))
	return card.get_parent()


func _divisao() -> Control:
	var s := sim.state
	var split := Glossary.title(UIKit.card("Divisão do compute"), "divisao_compute")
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
	_update_split_label()
	return split.get_parent()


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


# --- Dados ---------------------------------------------------------------------------------

## Guardar e tratar são compras diferentes: uma por vez.
func _escolha_servico() -> Control:
	var h := UIKit.hbox(6)
	for par in [[SupplierSystem.STORAGE, "Contratar armazenamento"], [SupplierSystem.PROCESSING, "Contratar processamento"]]:
		var b := UIKit.button(par[1], func():
			_servico = par[0]
			rebuild())
		b.toggle_mode = true
		b.set_pressed_no_signal(par[0] == _servico)
		b.focus_mode = Control.FOCUS_NONE
		h.add_child(b)
	return h


func _data_kpis() -> Control:
	var row := UIKit.hbox(12)
	var guardado := SupplierSystem.stored_btokens(sim)
	var livre := float(SupplierSystem.cfg(sim).free_storage_btokens)
	var contratado := SupplierSystem.contracted(sim, SupplierSystem.STORAGE)
	var fora := SupplierSystem.storage_overflow(sim)
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Dados guardados", "%s bi" % UIKit.num(guardado, 0),
		"cabem %s bi: %s do lab e %s contratados" % [UIKit.num(livre + contratado, 0), UIKit.num(livre, 0), UIKit.num(contratado, 0)]), "armazenamento"),
		BarraMetas.new(guardado, maxf(guardado, livre + contratado) * 1.1, [livre + contratado])))
	row.add_child(UIKit.kpi("Excedente", "%s bi" % UIKit.num(fora, 0), "%s por mês no avulso" % UIKit.money(SupplierSystem.overflow_cost(sim)),
		UIKit.WARN if fora > 0.0 else UIKit.TEXT))
	var qualidade := DataSystem.avg_quality(sim)
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Qualidade média", UIKit.pct(qualidade, 0), "%s bi em tratamento por mês" % UIKit.num(SupplierSystem.contracted(sim, SupplierSystem.PROCESSING), 0)),
		"processamento_dados"), BarraMetas.new(qualidade, 1.0)))
	return row


# --- Datacenter --------------------------------------------------------------------------------

## Datacenter próprio, hardware comprado e energia. Painel provisório: a
## interface 3D deve ler `state.datacenters`, `state.owned_gpus` e
## `state.energy`, e chamar as ações da Simulation.
func _infra_card() -> Control:
	var card := Glossary.title(UIKit.card("Datacenter próprio"), "datacenter_proprio")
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
