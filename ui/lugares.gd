class_name Lugares
extends RefCounted
## Onde ficam os datacenters: um cartão com foto por lugar e, embaixo, o lugar
## escolhido, com os prédios de lá e o que dá para construir.

## Leva a vista até um lugar. A tela principal preenche; nos testes fica vazio.
static var viajante: Callable

const PASTA := "res://assets/lugares/%s.jpg"


static func montar(sim: Simulation, onde: Control, escolhido: String, escolher: Callable) -> void:
	var linha := UIKit.hbox(10)
	for s in SiteSystem.all(sim):
		linha.add_child(_cartao(sim, s, s.id == escolhido, escolher.bind(s.id)))
	onde.add_child(linha)
	onde.add_child(_detalhe(sim, SiteSystem.def_of(sim, escolhido)))


static func _cartao(sim: Simulation, s: Dictionary, marcado: bool, escolher: Callable) -> Control:
	var numeros := [
		_numero("Energia", SiteSystem.energy_mult(sim, s.id), false),
		_numero("Clima", float(s.cooling_mult), true),
		_numero("Chega à API", float(s.serving), true),
		_numero("Quedas de luz", float(s.outage_mult), false),
	]
	return CartaoFoto.montar(load(PASTA % s.id), s.name, _situacao(sim, s), numeros, _acao(sim, s), marcado, escolher, s.description)


## Porcentagem sobre o campus. A seta diz para que lado foi; a cor, se é bom.
static func _numero(rotulo: String, v: float, maior_e_melhor: bool) -> Array:
	if is_equal_approx(v, 1.0):
		return [rotulo, "100%", UIKit.TEXT]
	var bom := (v > 1.0) == maior_e_melhor
	return [rotulo, "%s %s" % ["▲" if v > 1.0 else "▼", UIKit.pct(v, 0)], UIKit.GOOD if bom else UIKit.BAD]


static func _situacao(sim: Simulation, s: Dictionary) -> Label:
	if SiteSystem.is_taxed(sim, s.id):
		return UIKit.label("▲ Taxa até %s" % UIKit.date_br(SiteSystem.owned(sim, s.id).tax_until), 13, UIKit.WARN)
	if not SiteSystem.is_open(sim, s.id):
		var terreno := SiteSystem.owned(sim, s.id)
		return UIKit.muted("À venda" if terreno.is_empty() else "Licença em %s" % UIKit.date_br(terreno.ready), 13)
	var n := SiteSystem.buildings(sim, s.id).size()
	return UIKit.label("✓ 1 prédio" if n == 1 else ("✓ %d prédios" % n if n > 0 else "✓ Livre para construir"), 13, UIKit.GOOD)


static func _acao(sim: Simulation, s: Dictionary) -> Button:
	var id: String = s.id
	if id != SiteSystem.HOME and SiteSystem.owned(sim, id).is_empty():
		var b := UIKit.button("Comprar · %s" % UIKit.money_short(int(s.land_price)), func(): UIKit.act(GameState.sim.buy_site(id)),
			"A licença para construir sai em %s" % ("1 mês" if int(s.license_months) == 1 else "%d meses" % int(s.license_months)))
		var motivo := SiteSystem.buy_error(sim, id)
		b.disabled = motivo != ""
		if motivo != "":
			b.tooltip_text = motivo
		return b
	return UIKit.button("Visitar", func(): viajante.call(id), "Mostra este lugar no mapa")


static func _detalhe(sim: Simulation, s: Dictionary) -> Control:
	var id: String = s.id
	var card := UIKit.card(s.name)
	card.add_child(Glossary.label("+ %s" % s.gains, "lugares", 14, UIKit.GOOD))
	card.add_child(UIKit.label("− %s" % s.pays, 14, UIKit.BAD))
	var usa := SiteSystem.grid_used(sim, id)
	card.add_child(UIKit.muted("Rede elétrica: %s de %s kW · equipe local: %s/mês" % [UIKit.num(usa, 0), UIKit.num(float(s.grid_kw), 0), UIKit.money(int(s.crew_monthly))], 13))
	var linhas := []
	for dc in SiteSystem.buildings(sim, id):
		linhas.append([dc.name, _estado(dc), str(RackSystem.racks(sim, dc).size()), UIKit.num(dc.out.pflops)])
	if not linhas.is_empty():
		card.add_child(UIKit.table(["Prédio", "Situação", "Racks", Glossary.label("PFLOPS", "pflops", 13)], linhas))
	if SiteSystem.is_open(sim, id):
		card.add_child(_construir(sim, id))
	if id != SiteSystem.HOME and SiteSystem.sell_error(sim, id) == "":
		var volta := SiteSystem.resale(sim, id)
		var b := UIKit.button("Vender terreno por %s" % UIKit.money_short(volta), func(): UIKit.confirm("Vender o terreno?", "%s volta por %s." % [s.name, UIKit.money(volta)], "Vender",
			func(): UIKit.act(GameState.sim.sell_site(id))))
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		card.add_child(b)
	return card.get_parent()


static func _estado(dc: Dictionary) -> String:
	if FaultSystem.in_blackout(dc):
		return "▲ sem energia até %s" % UIKit.date_br(dc.blackout.until)
	var n := FaultSystem.broken(dc).size()
	return "funcionando" if n == 0 else "▲ %d em conserto" % n


static func _construir(sim: Simulation, id: String) -> Control:
	var linhas := []
	for t in sim.data.get_all("datacenter"):
		var tipo: String = t.id
		var b := UIKit.button("Construir · %s" % UIKit.money_short(SiteSystem.build_cost(sim, t, id)), func(): UIKit.act(GameState.sim.build_datacenter(tipo, id)))
		var motivo := "Chega em %d." % int(t.unlock_year) if int(t.unlock_year) > sim.clock.date.year else SiteSystem.build_error(sim, t, id)
		b.disabled = motivo != ""
		b.tooltip_text = motivo
		linhas.append([t.name, "%d x %d m" % [int(t.width), int(t.depth)], "%s kW" % UIKit.num(float(t.power_kw), 0), UIKit.money(int(t.monthly_fixed)), b])
	return UIKit.table(["Prédio novo", "Tamanho", "Energia", "Fixo/mês", ""], linhas)
