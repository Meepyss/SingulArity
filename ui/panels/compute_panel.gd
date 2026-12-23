extends GamePanel
## Compute, em quatro sub-abas: Nuvem (divisão, contratos e ofertas de GPU),
## Fornecedoras (relação e tecnologia), Dados (armazenamento e processamento) e
## Datacenter próprio.

const VOLUMES := {SupplierSystem.STORAGE: 500, SupplierSystem.PROCESSING: 100}
## Gerações por fornecedora na lista de ofertas; as mais velhas perdem em tudo.
const GERACOES := 2

var _split_label: Label
var _slider: HSlider
## Modalidade escolhida para os próximos contratos, por serviço.
var _plano := {}
var _exclusivo := {}


func subabas() -> Array:
	return [["nuvem", "Nuvem"], ["fornecedoras", "Fornecedoras"], ["dados", "Dados"], ["datacenter", "Datacenter próprio"]]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	_add_subabas()
	match sub:
		"nuvem":
			_add_split()
			content.add_child(_contracts_card(SupplierSystem.COMPUTE))
			content.add_child(_offers_card())
		"fornecedoras":
			content.add_child(_suppliers_grid())
		"dados":
			content.add_child(_data_kpis())
			content.add_child(_contracts_card(SupplierSystem.STORAGE))
			for kind in [SupplierSystem.STORAGE, SupplierSystem.PROCESSING]:
				content.add_child(_data_card(kind))
		"datacenter":
			content.add_child(_infra_card())


func _add_split() -> void:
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
	content.add_child(split.get_parent())
	_update_split_label()


# --- Contratos ------------------------------------------------------------------------

## Os de GPU, ou os de dados (armazenamento e processamento juntos).
func _contracts_card(kind: String) -> Control:
	var s := sim.state
	var gpu := kind == SupplierSystem.COMPUTE
	var linhas: Array = s.clusters if gpu else s.supply_contracts
	var card := UIKit.card("Contratos ativos (%s PFLOPS · %s/mês)" % [UIKit.num(ComputeSystem.total_pflops(sim)), UIKit.money(ComputeSystem.monthly_cost(sim))] if gpu
		else "Contratos de dados (%s/mês)" % UIKit.money(SupplierSystem.monthly_cost(sim)))
	if linhas.is_empty():
		card.add_child(UIKit.muted("Nenhuma GPU alugada. Sem compute não há treino nem API." if gpu else "Nenhum contrato de dados."))
	else:
		var rows := []
		for c in linhas:
			var linha := [_fornecedora(c.supplier_id, c.name if gpu else str(SupplierSystem.get_def(sim, c.supplier_id).name)),
				str(int(c.qty)) if gpu else "%s bi %s" % [UIKit.num(c.qty, 0), "guardados" if c.service == SupplierSystem.STORAGE else "tratados por mês"]]
			if gpu:
				linha.append(UIKit.num(c.qty * c.pflops_each))
			rows.append(linha + [UIKit.money(c.monthly_cost), _prazo(c), _acoes_contrato(c)])
		card.add_child(UIKit.table(["Oferta", "Unidades" if gpu else "Volume"] + ([Glossary.label("PFLOPS", "pflops", 13)] if gpu else [])
			+ ["Custo/mês", Glossary.label("Modalidade", "contratos_fornecedoras", 13), ""], rows))
	if gpu and s.compute_credit > 0:
		card.add_child(Glossary.label("Créditos de nuvem restantes: %s (pagam o compute antes do caixa)" % UIKit.money(s.compute_credit), "creditos_nuvem", 14, UIKit.GOOD))
	return card.get_parent()


func _prazo(c: Dictionary) -> Control:
	if not SupplierSystem.is_term(c):
		return UIKit.label("Avulso", 14, UIKit.MUTED)
	return UIKit.label("Até %s%s" % [UIKit.date_br(c.until), " · exclusivo" if c.exclusive else ""], 14)


func _acoes_contrato(c: Dictionary) -> Control:
	var h := UIKit.hbox(6)
	var id: String = c.id
	if not SupplierSystem.is_term(c):
		for p in SupplierSystem.plans(sim):
			if int(p.months) == 0:
				continue
			var preco := SupplierSystem.unit_price(sim, c.supplier_id, SupplierSystem.service_of(c), str(c.get("gpu_id", "")), p.id) * int(c.qty)
			h.add_child(UIKit.button("Fixar %d meses" % int(p.months), func(): UIKit.act(sim.commit_supply(id, p.id)),
				"%s Fica em %s por mês." % [p.description, UIKit.money(preco)]))
	if int(c.qty) > 1 and c.has("gpu_id"):
		h.add_child(UIKit.button("Devolver 1", _devolver.bind(c, 1)))
	h.add_child(UIKit.button("Devolver tudo" if c.has("gpu_id") else "Encerrar", _devolver.bind(c, 0)))
	return h


## Com multa, pergunta antes e diz quanto custa.
func _devolver(c: Dictionary, qty: int) -> void:
	var fee := SupplierSystem.break_fee(sim, c, qty)
	var id: String = c.id
	if fee <= 0:
		UIKit.act(sim.release_compute(id, qty))
		return
	UIKit.confirm("Quebrar o contrato?", "O contrato vale até %s. Sair agora custa %s de multa e esfria a relação com a %s." % [
		UIKit.date_br(c.until), UIKit.money(fee), SupplierSystem.get_def(sim, c.supplier_id).name], "Pagar a multa",
		func(): UIKit.act(sim.release_compute(id, qty, true)))


func _fornecedora(id: String, texto: String, tamanho: int = 14) -> Control:
	var h := UIKit.hbox(8)
	h.add_child(Icones.novo(str(SupplierSystem.get_def(sim, id).icon), UIKit.TEXT, 20))
	h.add_child(UIKit.label(texto, tamanho))
	return h


# --- Ofertas -------------------------------------------------------------------------

## Escolha de modalidade e exclusividade, no topo de cada lista de ofertas.
func _modalidade(kind: String) -> Control:
	var h := UIKit.hbox(10)
	h.add_child(Glossary.label("Modalidade", "contratos_fornecedoras"))
	var atual: String = _plano.get(kind, SupplierSystem.SPOT)
	for p in SupplierSystem.plans(sim):
		var id: String = p.id
		var b := UIKit.button("%s%s" % [p.name, " (-%d%%)" % int(roundf(float(p.discount) * 100)) if float(p.discount) > 0.0 else ""], func():
			_plano[kind] = id
			if id == SupplierSystem.SPOT:
				_exclusivo[kind] = false
			rebuild(), p.description)
		b.toggle_mode = true
		b.set_pressed_no_signal(id == atual)
		h.add_child(b)
	if atual != SupplierSystem.SPOT:
		var ex := CheckBox.new()
		ex.text = "Exclusivo (-%d%%)" % int(roundf(float(SupplierSystem.cfg(sim).exclusive_discount) * 100))
		ex.tooltip_text = "Fecha este serviço para as outras fornecedoras até o fim do contrato, e elas esfriam com o lab."
		ex.button_pressed = _exclusivo.get(kind, false)
		ex.toggled.connect(func(on: bool):
			_exclusivo[kind] = on
			rebuild())
		h.add_child(ex)
	return h


func _offers_card() -> Control:
	var kind := SupplierSystem.COMPUTE
	var card := Glossary.title(UIKit.card("Alugar GPUs"), "compute")
	card.add_child(_modalidade(kind))
	var crise := SupplierSystem.crisis(sim)
	if not crise.is_empty():
		card.add_child(UIKit.label("● %s: avulso +%d%% e cotas menores" % [crise.name, int(roundf((float(crise.price_mult) - 1.0) * 100))], 14, UIKit.WARN))
	var plano: String = _plano.get(kind, SupplierSystem.SPOT)
	var exclusivo: bool = _exclusivo.get(kind, false)
	var rows := []
	for def in sim.data.get_all("supplier"):
		if not def.services.has(kind):
			continue
		var gens := ComputeSystem.all_offers(sim).filter(func(g): return SupplierSystem.has_launched(sim, def.id, g.id))
		for g in gens.slice(-GERACOES):
			var preco := SupplierSystem.unit_price(sim, def.id, kind, g.id, plano, exclusivo)
			var pf := SupplierSystem.pflops_each(sim, def.id, g.id)
			rows.append({"forn": def, "gpu": g, "preco": preco, "pf": pf, "por_pf": preco / pf})
	rows.sort_custom(func(a, b): return a.por_pf < b.por_pf)
	var cells := []
	for r in rows:
		var sid: String = r.forn.id
		var gid: String = r.gpu.id
		var left := SupplierSystem.quota_left(sim, sid)
		var qty := SpinBox.new()
		qty.min_value = 1
		qty.max_value = maxi(left, 1) if left >= 0 else 500
		var b := UIKit.button("Alugar", func(): UIKit.act(sim.sign_supply(sid, kind, gid, int(qty.value), plano, exclusivo)))
		var motivo := SupplierSystem.sign_block_reason(sim, sid, kind, gid, 1, plano, exclusivo)
		b.disabled = motivo != ""
		b.tooltip_text = motivo
		cells.append([_fornecedora(sid, r.forn.name), SupplierSystem.short_gpu(r.gpu), UIKit.num(r.pf, 2 if r.pf < 1.0 else 1), UIKit.money(r.preco),
			UIKit.money(r.por_pf), "sem limite" if left < 0 else "mais %d" % left, qty, b])
	card.add_child(UIKit.table(["Fornecedora", "Geração", Glossary.label("PFLOPS/un.", "pflops", 13), "Custo/mês", "Custo por PFLOPS", "Cota", "Qtd.", ""], cells))
	return card.get_parent()


# --- Dados ---------------------------------------------------------------------------------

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


func _data_card(kind: String) -> Control:
	var guarda := kind == SupplierSystem.STORAGE
	var card := UIKit.card("Armazenamento" if guarda else "Processamento de dados")
	Glossary.title(card, "armazenamento" if guarda else "processamento_dados")
	card.add_child(_modalidade(kind))
	var plano: String = _plano.get(kind, SupplierSystem.SPOT)
	var exclusivo: bool = _exclusivo.get(kind, false)
	var rows := []
	for def in sim.data.get_all("supplier"):
		if not def.services.has(kind):
			continue
		var sid: String = def.id
		var passo: int = VOLUMES[kind]
		var preco := SupplierSystem.unit_price(sim, sid, kind, "", plano, exclusivo)
		var qty := SpinBox.new()
		qty.min_value = passo / 10.0
		qty.max_value = 100000
		qty.step = passo / 10.0
		qty.value = maxf(qty.min_value, ceilf(SupplierSystem.storage_overflow(sim) / qty.step) * qty.step) if guarda else float(passo)
		qty.suffix = "bi"
		var total := UIKit.label("")
		var mostrar := func(_v = 0.0): total.text = "%s/mês" % UIKit.money(preco * qty.value)
		qty.value_changed.connect(mostrar)
		mostrar.call()
		var b := UIKit.button("Contratar", func(): UIKit.act(sim.sign_supply(sid, kind, "", int(qty.value), plano, exclusivo)))
		var motivo := SupplierSystem.sign_block_reason(sim, sid, kind, "", 1, plano, exclusivo)
		b.disabled = motivo != ""
		b.tooltip_text = motivo
		var linha := [_fornecedora(sid, def.name), "%s por bi" % UIKit.preco(preco)]
		if not guarda:
			linha.append(_barra_com_texto(SupplierSystem.processing_quality(sim, sid), 1.0, UIKit.pct(SupplierSystem.processing_quality(sim, sid), 0)))
			linha.append("%s bi" % UIKit.num(SupplierSystem.processable(sim, sid), 0))
		rows.append(linha + [qty, total, b])
	card.add_child(UIKit.table(["Fornecedora", "Preço/mês"] + ([] if guarda else ["Leva a qualidade até", "Ainda pode melhorar"]) + ["Volume", "Total", ""], rows))
	return card.get_parent()


# --- Fornecedoras ---------------------------------------------------------------------------

func _suppliers_grid() -> Control:
	var g := GridContainer.new()
	g.columns = 2
	for sep in ["h_separation", "v_separation"]:
		g.add_theme_constant_override(sep, 12)
	for def in sim.data.get_all("supplier"):
		g.add_child(_supplier_card(def))
	return g


func _supplier_card(def: Dictionary) -> Control:
	var id: String = def.id
	var box := UIKit.card()
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := UIKit.hbox(10)
	head.add_child(Icones.novo(def.icon, UIKit.TEXT, 30))
	head.add_child(UIKit.nome(def.name, 20))
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.label("%s/mês" % UIKit.money_short(SupplierSystem.spend(sim, id)), 14, UIKit.MUTED))
	box.add_child(head)
	box.add_child(UIKit.wrap(def.description, 13))

	var rel := UIKit.hbox(10)
	rel.add_child(Glossary.label(str(SupplierSystem.level(sim, id).name), "relacao_fornecedoras", 14))
	var metas: Array = SupplierSystem.cfg(sim).levels.slice(1).map(func(l): return float(l.min))
	var barra := BarraMetas.new(SupplierSystem.relation(sim, id), 100.0, metas)
	barra.tooltip_text = "Conta-chave em %d, parceiro em %d, estratégico em %d" % metas
	rel.add_child(barra)
	rel.add_child(UIKit.label(UIKit.num(SupplierSystem.relation(sim, id), 0), 14))
	box.add_child(rel)
	var log: Array = SupplierSystem.state_of(sim, id).log
	if not log.is_empty():
		var u: Dictionary = log.back()
		var h := UIKit.hbox(8)
		h.add_child(_variacao(float(u.delta)))
		h.add_child(UIKit.muted("%s, %s" % [u.why, UIKit.date_br(u.date)]))
		h.tooltip_text = "\n".join(log.map(func(e): return "%s  %s%s  %s" % [UIKit.date_br(e.date), "+" if float(e.delta) > 0.0 else "", UIKit.num(float(e.delta)), e.why]))
		h.mouse_filter = Control.MOUSE_FILTER_STOP
		box.add_child(h)

	for par in [["✓", UIKit.GOOD, def.gains], ["●", UIKit.WARN, def.pays]]:
		var h := UIKit.hbox(8)
		h.add_child(UIKit.label(par[0], 14, par[1]))
		h.add_child(UIKit.wrap(par[2], 14, UIKit.TEXT))
		h.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(h)
	var parceiro := SupplierSystem.has_perk(sim, id)
	box.add_child(UIKit.wrap("%s: %s" % ["Benefício ativo" if parceiro else "Como parceiro", def.perk.text], 13, UIKit.GOOD if parceiro else UIKit.MUTED))
	box.add_child(UIKit.wrap(_tecnologia(def), 13))
	if SupplierSystem.deal(sim, id) > 0.0:
		box.add_child(UIKit.label("Negociado: -%d%% no próximo contrato com prazo" % int(roundf(SupplierSystem.deal(sim, id) * 100)), 14, UIKit.GOOD))
	box.add_child(UIKit.no_pe(_supplier_actions(id)))
	return box.get_parent()


## O que ela tem hoje e o que o lab consegue ver do plano dela.
func _tecnologia(def: Dictionary) -> String:
	var id: String = def.id
	var partes := []
	var gens := ComputeSystem.all_offers(sim).filter(func(g): return SupplierSystem.has_launched(sim, id, g.id))
	partes.append("GPU mais nova: %s" % ("nenhuma ainda" if gens.is_empty() else "%s, %s PFLOPS" % [SupplierSystem.short_gpu(gens.back()),
		UIKit.num(SupplierSystem.pflops_each(sim, id, gens.back().id))]))
	var n := SupplierSystem.next_launch(sim, id)
	if SupplierSystem.sees_next(sim, id):
		partes.append("%s sai em %s com %s PFLOPS" % [SupplierSystem.short_gpu(n.gpu), UIKit.month_br(str(n.date).left(7)), UIKit.num(SupplierSystem.pflops_each(sim, id, n.gpu.id))])
	elif not n.is_empty():
		partes.append("próxima geração em segredo")
	if def.services.has(SupplierSystem.PROCESSING):
		partes.append("trata dados até %s" % UIKit.pct(SupplierSystem.processing_quality(sim, id), 0))
	return " · ".join(partes)


func _supplier_actions(id: String) -> Control:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	h.add_theme_constant_override("v_separation", 6)
	var c := SupplierSystem.cfg(sim)
	var def := SupplierSystem.get_def(sim, id)
	_acao(h, "Reunião (%s)" % UIKit.money_short(SupplierSystem.meeting_cost(sim, id)), SupplierSystem.meeting_block_reason(sim, id),
		"+%d de relação. Uma a cada %d meses." % [int(c.meeting_gain), int(c.meeting_months)], func(): UIKit.act(sim.meet_supplier(id)))
	_acao(h, "Negociar (%s)" % UIKit.pct(SupplierSystem.negotiate_chance(sim, id), 0), SupplierSystem.negotiate_block_reason(sim, id),
		"Chance de ganhar mais %d%% no próximo contrato com prazo. Se ela recusar, a relação cai %d." % [int(roundf(float(c.negotiate_discount) * 100)), int(c.negotiate_loss)],
		func(): UIKit.act(sim.negotiate_supplier(id)))
	_acao(h, "Caso de sucesso", SupplierSystem.case_block_reason(sim, id),
		"+%d com a %s, -%d com todas as outras." % [int(c.case_gain), def.name, int(c.case_rival_loss)], func(): UIKit.act(sim.publish_supplier_case(id)))
	var custo := SupplierSystem.codev_cost(sim, id)
	_acao(h, "Desenvolver juntos%s" % (" (%s)" % UIKit.money_short(custo) if custo > 0 else ""), SupplierSystem.codev_block_reason(sim, id),
		"A próxima geração dela sai até %d meses antes e com +%d%% de desempenho." % [int(c.codev_months), int(roundf(float(c.codev_perf) * 100))],
		func(): UIKit.act(sim.codevelop_gpu(id)))
	return h


## Botão que, travado, diz por quê.
func _acao(onde: Control, texto: String, motivo: String, dica: String, fazer: Callable) -> void:
	var b := UIKit.button(texto, fazer, dica if motivo == "" else "%s\n%s" % [dica, motivo])
	b.disabled = motivo != ""
	onde.add_child(b)


# --- Divisão interna e datacenter --------------------------------------------------------------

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
