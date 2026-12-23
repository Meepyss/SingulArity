class_name Obras
extends RefCounted
## Cartões e linhas de aluguel, terreno, falha e conserto. Cada função recebe a
## Simulation e devolve o controle pronto (ou enche a caixa recebida), para
## Construir e Compute mostrarem a mesma coisa.


## Botão que não dá para usar agora, com o porquê na dica.
static func travar(b: Button, motivo: String) -> void:
	b.disabled = motivo != ""
	if motivo != "":
		b.tooltip_text = motivo


# --- Espaço do escritório ---------------------------------------------------------

## A aba Prédio: o endereço de hoje e, quando existe, o terreno em que o lab ainda
## não mora. Trocar de prédio e comprar terreno ficam na janela Mudanca.
static func enderecos(sim: Simulation, lista: HBoxContainer) -> void:
	var o := CampusSystem.office(sim)
	var c := _endereco(sim, o, false, lista)
	var mudar := UIKit.button("Mudar de prédio", func(): Mudanca.abridor.call(""))
	c.add_child(UIKit.no_pe(mudar))
	if not SpaceSystem.plot(sim).is_empty():
		lista.add_child(VSeparator.new())
		_terreno(sim, lista)


## Foto e planta de um endereço; devolve a coluna do meio, com nome e contas.
static func _endereco(sim: Simulation, o: Dictionary, no_terreno: bool, lista: HBoxContainer) -> VBoxContainer:
	var tem: int = (SpaceSystem.plot(sim).blocks if no_terreno else SpaceSystem.blocks(sim)).size()
	lista.add_child(Mudanca.foto(sim, o, Vector2i(150, 118)))
	var c := UIKit.vbox(3)
	c.custom_minimum_size.x = 190
	lista.add_child(c)
	c.add_child(UIKit.nome(o.name, 16))
	var custo: int = tem * int(o.block.monthly_cost) if no_terreno else SpaceSystem.monthly_here(sim)
	c.add_child(Glossary.label(Mudanca.resumo(SpaceSystem.area_of(o, tem), custo), "terreno_proprio" if SpaceSystem.is_own(o) else "espacos", 13, UIKit.TEXT))
	if not no_terreno or SpaceSystem.has_deed(sim):
		lista.add_child(_mapa(sim, o, no_terreno))
	return c


## Planta do endereço, um botão por bloco, com a frente embaixo.
static func _mapa(sim: Simulation, o: Dictionary, no_terreno: bool) -> Control:
	var g := GridContainer.new()
	g.columns = SpaceSystem.grid(o).x
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	for b in SpaceSystem.total(o):
		var bloco: int = b
		var tem := SpaceSystem.block_of(sim, b, no_terreno)
		var botao := UIKit.button("", func(): _tocar(bloco, no_terreno))
		botao.focus_mode = Control.FOCUS_NONE
		botao.custom_minimum_size = Vector2(38, 34)
		if tem.is_empty():
			botao.text = "+"
			botao.tooltip_text = "%s por %s, mais %s/mês" % ["Construir" if SpaceSystem.is_own(o) else "Alugar", UIKit.money(o.block.price), UIKit.money(o.block.monthly_cost)]
			travar(botao, SpaceSystem.block_error(sim, b, no_terreno))
		else:
			botao.text = "✓"
			botao.disabled = SpaceSystem.is_own(o)
			botao.tooltip_text = "Aberto" if SpaceSystem.is_own(o) else "Alugado. Clique para devolver."
		g.add_child(botao)
	return g


static func _tocar(bloco: int, no_terreno: bool) -> void:
	var sim := GameState.sim
	var tem := SpaceSystem.block_of(sim, bloco, no_terreno)
	if tem.is_empty():
		UIKit.act(sim.add_office_block(bloco, no_terreno))
		return
	var motivo := SpaceSystem.return_error(sim, bloco)
	if motivo != "":
		UIKit.act(motivo)
		return
	UIKit.confirm("Devolver este espaço?", "O custo cai %s por mês. As luvas não voltam." % UIKit.money(CampusSystem.office(sim).block.monthly_cost), "Devolver",
		func(): UIKit.act(GameState.sim.return_office_block(bloco)))


static func _terreno(sim: Simulation, lista: HBoxContainer) -> void:
	var o := SpaceSystem.plot_office(sim)
	var c := _endereco(sim, o, true, lista)
	if not SpaceSystem.has_deed(sim):
		c.add_child(UIKit.label("Escritura em %s" % UIKit.date_br(SpaceSystem.plot(sim).ready), 13, UIKit.MUTED))
		c.add_child(UIKit.progress(SpaceSystem.deed_progress(sim), 1.0))
		return
	var id: String = o.id
	var pe := UIKit.hbox(6)
	var mudar := UIKit.button("Mudar para cá", func(): Mudanca.abridor.call(id))
	travar(mudar, "Construa pelo menos um bloco antes." if SpaceSystem.plot(sim).blocks.is_empty() else "")
	pe.add_child(mudar)
	pe.add_child(UIKit.button("Vender", func(): UIKit.confirm("Vender %s?" % str(o.name).to_lower(),
		"O terreno e o que foi construído voltam por %s." % UIKit.money(SpaceSystem.plot_value(GameState.sim)), "Vender", func(): UIKit.act(GameState.sim.sell_land()))))
	c.add_child(UIKit.no_pe(pe))


# --- Falhas do datacenter ---------------------------------------------------------

## Queda de energia, peças paradas e o conserto expresso de um prédio.
static func falhas(sim: Simulation, dc: Dictionary, onde: Control) -> void:
	if FaultSystem.in_blackout(dc):
		onde.add_child(Glossary.label("▲ Sem energia da rede até %s" % UIKit.date_br(dc.blackout.until), "queda_energia", 12, UIKit.BAD))
	var quebradas := FaultSystem.broken(dc)
	if quebradas.is_empty():
		return
	onde.add_child(Glossary.label("▲ Quebradas: %d" % quebradas.size(), "falhas_datacenter", 12, UIKit.WARN))
	var id: String = dc.id
	var preco := FaultSystem.express_cost(sim, quebradas)
	var b := UIKit.button("Consertar tudo hoje · %s" % UIKit.money_short(preco), func(): UIKit.act(GameState.sim.repair_now(id)), "Sem isso, cada peça volta no prazo do plano de manutenção")
	travar(b, CampusSystem._afford(sim, preco))
	onde.add_child(b)


## Situação de uma peça parada; devolve false se ela está funcionando.
static func peca_parada(sim: Simulation, dc: Dictionary, it: Dictionary, onde: Control) -> bool:
	if not FaultSystem.is_down(it):
		return false
	onde.add_child(Glossary.label("▲ Quebrada: volta em %s" % UIKit.date_br(it.down), "falhas_datacenter", 13, UIKit.WARN))
	var preco := FaultSystem.express_cost(sim, [it])
	var ids := [dc.id, it.id]
	var b := UIKit.button("Consertar hoje por %s" % UIKit.money(preco), func(): UIKit.act(GameState.sim.repair_now(ids[0], ids[1])))
	travar(b, CampusSystem._afford(sim, preco))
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
