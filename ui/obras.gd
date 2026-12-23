class_name Obras
extends RefCounted
## Cartões e linhas de obra, aluguel, terreno, falha e conserto. Cada função recebe a
## Simulation e devolve o controle pronto (ou enche a caixa recebida), para
## Construir e Compute mostrarem a mesma coisa.


# --- Qualquer obra ----------------------------------------------------------------

## Etapa, barra, prazo e o botão de turno extra.
static func andamento(sim: Simulation, obra: Dictionary) -> Control:
	var c := UIKit.vbox(4)
	c.add_child(Glossary.label("%s · etapa %d de %d" % [WorksSystem.stage_name(sim, obra), WorksSystem.stage(sim, obra) + 1, WorksSystem.STAGES.size()],
		"obra_etapas", 13, UIKit.TEXT))
	c.add_child(UIKit.progress(WorksSystem.progress(sim, obra), 1.0))
	c.add_child(UIKit.wrap("Pronto em %s" % UIKit.date_br(obra.ready), 12))
	if bool(obra.get("rushed", false)):
		c.add_child(UIKit.wrap("Em turno extra", 12))
		return c
	var id: String = obra.id
	var b := UIKit.button("Acelerar por %s" % UIKit.money_short(WorksSystem.rush_cost(sim, obra)), func(): UIKit.act(GameState.sim.rush_work(id)),
		"Turno extra: termina %d dias antes. Uma vez por obra." % WorksSystem.rush_days(sim, obra))
	_travar(b, WorksSystem.rush_error(sim, obra))
	c.add_child(b)
	return c


static func _travar(b: Button, motivo: String) -> void:
	b.disabled = motivo != ""
	if motivo != "":
		b.tooltip_text = motivo


# --- Espaço do escritório ---------------------------------------------------------

## A aba Prédio inteira: o endereço de hoje, outros prédios e terrenos.
static func enderecos(sim: Simulation, lista: Control) -> void:
	var o := CampusSystem.office(sim)
	var c := UIKit.card(o.name)
	c.add_child(Glossary.label("%s · %s/mês" % ["Próprio" if SpaceSystem.is_own(o) else "Alugado", UIKit.money(CampusSystem.monthly_cost(sim))], "espacos", 12, UIKit.TEXT))
	c.add_child(_mapa(sim, o, false))
	_contas_do_bloco(sim, o, SpaceSystem.blocks(sim), c)
	lista.add_child(c.get_parent())
	if not SpaceSystem.plot(sim).is_empty():
		lista.add_child(_terreno(sim))
	var maiores := CampusSystem.offices(sim).filter(func(x): return x.id != o.id and (SpaceSystem.is_own(o) or int(x.order) > int(o.order)))
	if not maiores.is_empty():
		lista.add_child(UIKit.muted("Alugar outro prédio", 13))
	for x in maiores:
		lista.add_child(_predio(sim, x))
	if SpaceSystem.plot(sim).is_empty():
		lista.add_child(UIKit.muted("Comprar um terreno e construir", 13))
		for x in SpaceSystem.plots(sim):
			if x.id != o.id:
				lista.add_child(_a_venda(sim, x))


## Planta do endereço, um botão por bloco, com a recepção embaixo.
static func _mapa(sim: Simulation, o: Dictionary, no_terreno: bool) -> Control:
	var c := UIKit.vbox(3)
	var g := GridContainer.new()
	g.columns = SpaceSystem.grid(o).x
	g.add_theme_constant_override("h_separation", 3)
	g.add_theme_constant_override("v_separation", 3)
	for b in SpaceSystem.total(o):
		var bloco: int = b
		var tem := SpaceSystem.block_of(sim, b, no_terreno)
		var botao := UIKit.button("", func(): _tocar(bloco, no_terreno))
		botao.custom_minimum_size = Vector2(0, 34)
		botao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		botao.add_theme_font_size_override("font_size", UIKit.font_size(12))
		if tem.is_empty():
			var motivo := SpaceSystem.block_error(sim, b, no_terreno)
			botao.text = "+"
			botao.tooltip_text = "%s por %s · mais %s/mês" % ["Construir" if SpaceSystem.is_own(o) else "Alugar", UIKit.money(o.block.price), UIKit.money(o.block.monthly_cost)]
			_travar(botao, motivo)
		elif WorksSystem.is_done(sim, tem):
			botao.text = "✓"
			botao.disabled = SpaceSystem.is_own(o)
			botao.tooltip_text = "Aberto" if SpaceSystem.is_own(o) else "Alugado. Clique para devolver."
		elif SpaceSystem.is_own(o):
			botao.text = "%s%%" % roundi(100.0 * WorksSystem.progress(sim, tem))
			botao.tooltip_text = "%s até %s. Clique para acelerar." % [WorksSystem.stage_name(sim, tem), UIKit.date_br(tem.ready)]
			_travar(botao, WorksSystem.rush_error(sim, tem))
		else:
			botao.text = "…"
			botao.disabled = true
			botao.tooltip_text = "O contrato começa em %s" % UIKit.date_br(tem.ready)
		g.add_child(botao)
	c.add_child(g)
	var hall := UIKit.label("Recepção", 12, UIKit.MUTED)
	hall.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(hall)
	return c


static func _tocar(bloco: int, no_terreno: bool) -> void:
	var sim := GameState.sim
	var tem := SpaceSystem.block_of(sim, bloco, no_terreno)
	if tem.is_empty():
		UIKit.act(sim.add_office_block(bloco, no_terreno))
		return
	if not WorksSystem.is_done(sim, tem):
		UIKit.confirm("Acelerar este bloco?", "Turno extra por %s: termina %d dias antes." % [UIKit.money(WorksSystem.rush_cost(sim, tem)), WorksSystem.rush_days(sim, tem)], "Acelerar",
			func(): UIKit.act(GameState.sim.rush_work(tem.id)))
		return
	var motivo := SpaceSystem.return_error(sim, bloco)
	if motivo != "":
		UIKit.act(motivo)
		return
	UIKit.confirm("Devolver este espaço?", "O custo cai %s por mês. As luvas não voltam." % UIKit.money(CampusSystem.office(sim).block.monthly_cost), "Devolver",
		func(): UIKit.act(GameState.sim.return_office_block(bloco)))


static func _contas_do_bloco(sim: Simulation, o: Dictionary, tem: Array, c: Control) -> void:
	var proprio := SpaceSystem.is_own(o)
	c.add_child(UIKit.wrap("%d de %d espaços · cada um %d x %d m" % [tem.size(), SpaceSystem.total(o), int(o.block.width), int(o.block.depth)], 12, UIKit.TEXT))
	if tem.size() < SpaceSystem.total(o):
		c.add_child(UIKit.wrap("%s: %s, em %s, e mais %s/mês" % ["Construir um" if proprio else "Alugar mais um", UIKit.money(o.block.price),
			_meses(int(o.block.months)) if proprio else "%d dias" % int(o.block.days), UIKit.money(o.block.monthly_cost)], 12))
	var em_obra := tem.filter(func(b): return proprio and not WorksSystem.is_done(sim, b))
	em_obra.sort_custom(func(a, b): return a.ready < b.ready)
	if not em_obra.is_empty():
		c.add_child(Glossary.label("Em obra: %d · o próximo abre em %s" % [em_obra.size(), UIKit.date_br(em_obra[0].ready)], "obra_etapas", 12, UIKit.TEXT))


static func _terreno(sim: Simulation) -> Control:
	var o := SpaceSystem.plot_office(sim)
	var t := SpaceSystem.plot(sim)
	var c := UIKit.card(o.name)
	if not WorksSystem.is_done(sim, t):
		c.add_child(Glossary.label("Pago. A escritura sai em %s." % UIKit.date_br(t.ready), "terreno_proprio", 12, UIKit.TEXT))
		return c.get_parent()
	c.add_child(Glossary.label("✓ É do lab", "terreno_proprio", 12, UIKit.GOOD))
	c.add_child(_mapa(sim, o, true))
	_contas_do_bloco(sim, o, t.blocks, c)
	var falta := SpaceSystem.missing_on_plot(sim)
	if not falta.is_empty():
		var preco: int = falta.size() * int(o.block.price)
		var b := UIKit.button("Construir o que falta para mudar · %s" % UIKit.money_short(preco), func(): UIKit.act(GameState.sim.build_missing_blocks()),
			"São %d blocos: os que cobrem os móveis e as salas de hoje" % falta.size())
		_travar(b, CampusSystem._afford(sim, preco))
		c.add_child(b)
	c.add_child(_mudar(sim, o))
	c.add_child(UIKit.button("Vender por %s" % UIKit.money_short(SpaceSystem.plot_value(sim)), func(): UIKit.confirm("Vender %s?" % str(o.name).to_lower(),
		"O terreno e o que foi construído voltam por %s." % UIKit.money(SpaceSystem.plot_value(GameState.sim)), "Vender", func(): UIKit.act(GameState.sim.sell_land()))))
	return c.get_parent()


static func _predio(sim: Simulation, o: Dictionary) -> Control:
	var c := UIKit.card(o.name)
	c.get_parent().tooltip_text = Glossary.wrap_text(o.description)
	var q := SpaceSystem.move_quote(sim, o.id)
	c.add_child(UIKit.wrap("%d espaços de %d x %d m" % [SpaceSystem.total(o), int(o.block.width), int(o.block.depth)], 12, UIKit.TEXT))
	c.add_child(UIKit.wrap("Com os móveis de hoje: %d espaços, %s/mês" % [q.blocos.size(), UIKit.money(q.aluguel)], 12))
	c.add_child(_mudar(sim, o))
	return c.get_parent()


static func _mudar(sim: Simulation, o: Dictionary) -> Button:
	var q := SpaceSystem.move_quote(sim, o.id)
	var id: String = o.id
	var b := UIKit.button("Mudar por %s" % UIKit.money_short(q.custo), func(): _confirmar_mudanca(id))
	_travar(b, q.erro)
	return b


static func _confirmar_mudanca(id: String) -> void:
	var sim := GameState.sim
	var o := sim.data.get_item("office", id)
	var q := SpaceSystem.move_quote(sim, id)
	var texto := "Custa %s, e o gasto por mês passa de %s para %s. A planta vai junto." % [UIKit.money(q.custo), UIKit.money(CampusSystem.monthly_cost(sim)), UIKit.money(q.aluguel)]
	if q.volta > 0:
		texto += " A venda do endereço de hoje devolve %s." % UIKit.money(q.volta)
	UIKit.confirm("Mudar para %s?" % str(o.name).to_lower(), texto, "Mudar", func(): UIKit.act(GameState.sim.move_office(id)))


static func _a_venda(sim: Simulation, o: Dictionary) -> Control:
	var c := UIKit.card(o.name)
	c.get_parent().tooltip_text = Glossary.wrap_text(o.description)
	c.add_child(Glossary.label("%d x %d m · cada bloco %s" % [int(o.width), int(o.depth), UIKit.money_short(o.block.price)], "terreno_proprio", 12, UIKit.TEXT))
	var id: String = o.id
	for negociar in [false, true]:
		var preco := SpaceSystem.land_price(sim, o, negociar)
		var meses := int(sim.cfg.works.haggle_months if negociar else sim.cfg.works.deed_months)
		var b := UIKit.button("%s · %s · %s" % ["Negociar" if negociar else "Pagar o pedido", UIKit.money_short(preco), _meses(meses)],
			func(): UIKit.act(GameState.sim.buy_land(id, negociar)), "Prazo da escritura. O lab continua onde está até você mudar.")
		_travar(b, SpaceSystem.land_error(sim, id, negociar))
		c.add_child(b)
	return c.get_parent()


static func _meses(n: int) -> String:
	return "1 mês" if n == 1 else "%d meses" % n


# --- Falhas do datacenter ---------------------------------------------------------

## Queda de energia, peças paradas e o conserto expresso de um prédio.
static func falhas(sim: Simulation, dc: Dictionary, onde: Control) -> void:
	if FaultSystem.in_blackout(dc):
		onde.add_child(Glossary.label("▲ Sem energia da rede até %s" % UIKit.date_br(dc.blackout.until), "queda_energia", 12, UIKit.BAD))
	var instalando: int = dc.items.filter(FaultSystem.in_setup).size()
	if instalando > 0:
		onde.add_child(UIKit.wrap("Em instalação: %d" % instalando, 12))
	var quebradas := FaultSystem.broken(dc)
	if quebradas.is_empty():
		return
	onde.add_child(Glossary.label("▲ Quebradas: %d" % quebradas.size(), "falhas_datacenter", 12, UIKit.WARN))
	var id: String = dc.id
	var preco := FaultSystem.express_cost(sim, quebradas)
	var b := UIKit.button("Consertar tudo hoje · %s" % UIKit.money_short(preco), func(): UIKit.act(GameState.sim.repair_now(id)), "Sem isso, cada peça volta no prazo do plano de manutenção")
	_travar(b, CampusSystem._afford(sim, preco))
	onde.add_child(b)


## Situação de uma peça parada; devolve false se ela está funcionando.
static func peca_parada(sim: Simulation, dc: Dictionary, it: Dictionary, onde: Control) -> bool:
	if FaultSystem.in_setup(it):
		onde.add_child(Glossary.label("Em instalação até %s" % UIKit.date_br(it.setup), "obra_etapas", 13, UIKit.TEXT))
		return true
	if not FaultSystem.is_down(it):
		return false
	onde.add_child(Glossary.label("▲ Quebrada: volta em %s" % UIKit.date_br(it.down), "falhas_datacenter", 13, UIKit.WARN))
	var preco := FaultSystem.express_cost(sim, [it])
	var ids := [dc.id, it.id]
	var b := UIKit.button("Consertar hoje por %s" % UIKit.money(preco), func(): UIKit.act(GameState.sim.repair_now(ids[0], ids[1])))
	_travar(b, CampusSystem._afford(sim, preco))
	onde.add_child(b)
	return true


## Escolha do plano de manutenção, para a aba Compute.
static func manutencao(sim: Simulation) -> Control:
	var card := UIKit.card("Manutenção")
	var linhas := []
	for p in FaultSystem.plans(sim):
		var id: String = p.id
		var atual: bool = id == FaultSystem.plan(sim).id
		var b := UIKit.button("Em vigor" if atual else "Escolher", func(): UIKit.act(GameState.sim.set_maintenance_plan(id)), p.description)
		b.disabled = atual
		linhas.append([p.name, UIKit.pct(p.cost_mult, 0), UIKit.pct(p.failure_mult, 0), "%d dias" % int(p.repair_days), b])
	card.add_child(UIKit.table(["Plano", "Custo", Glossary.label("Quebras", "falhas_datacenter", 13), "Conserto", ""], linhas))
	return card.get_parent()
