class_name SiteSystem
extends RefCounted
## Lugares em que o lab pode ter datacenters: o campus e quatro terrenos fora dele.
##
## Cada lugar (`data/compute/locais.json`) muda a mesma conta por um lado:
##
## - `land_price` e `license_months`: o terreno sai do caixa na hora, e só se
##   constrói quando a licença sai;
## - `grid_kw`: soma dos prédios que a rede elétrica do lugar aguenta;
## - `energy_mult`: preço da energia, sobre o contrato do lab;
## - `cooling_mult`: o clima. Quanto rende cada refrigerador; as quebras são
##   divididas por ele;
## - `outage_mult`: chance de queda de energia;
## - `serving`: parte do compute que chega aos clientes. A distância atrasa a
##   resposta da API, mas não atrapalha um treino;
## - `crew_monthly`: equipe no local, enquanto houver prédio lá;
## - `tax_chance`: chance por ano de o governo local criar uma taxa sobre a
##   energia. Boa reputação com o governo diminui; má, aumenta.
##
## `state.sites` = [{id, ready, paid, announced, tax_until}] dos terrenos
## comprados. O campus não entra: ele é do lab desde o começo. `dc.site` diz onde
## cada prédio está.

const HOME := "campus"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.sites


static func ensure_state(sim: Simulation) -> void:
	for dc in sim.state.datacenters:
		dc.merge({"site": HOME})


# --- Leituras ---------------------------------------------------------------------

static func all(sim: Simulation) -> Array:
	var r := sim.data.get_all("dc_site")
	r.sort_custom(func(a, b): return a.order < b.order)
	return r


static func def_of(sim: Simulation, id: String) -> Dictionary:
	return sim.data.get_item("dc_site", id)


static func site_of(sim: Simulation, dc: Dictionary) -> Dictionary:
	return def_of(sim, str(dc.get("site", HOME)))


## O terreno comprado, ou {}.
static func owned(sim: Simulation, id: String) -> Dictionary:
	return sim.state.find_by_id(sim.state.sites, id)


## Já dá para construir ali?
static func is_open(sim: Simulation, id: String) -> bool:
	if id == HOME:
		return true
	var s := owned(sim, id)
	return not s.is_empty() and sim.clock.date.to_iso() >= str(s.ready)


static func open_sites(sim: Simulation) -> Array:
	return all(sim).filter(func(s): return is_open(sim, s.id))


static func buildings(sim: Simulation, id: String) -> Array:
	return sim.state.datacenters.filter(func(dc): return str(dc.get("site", HOME)) == id)


## Rede elétrica já reservada pelos prédios, sem contar transformador.
static func grid_used(sim: Simulation, id: String) -> float:
	return buildings(sim, id).reduce(func(acc, dc): return acc + float(RackSystem.tier_of(sim, dc).power_kw), 0.0)


static func is_taxed(sim: Simulation, id: String) -> bool:
	return sim.clock.date.to_iso() < str(owned(sim, id).get("tax_until", ""))


## Multiplicador do preço da energia, com a taxa local.
static func energy_mult(sim: Simulation, id: String) -> float:
	return float(def_of(sim, id).energy_mult) * (float(cfg(sim).tax_mult) if is_taxed(sim, id) else 1.0)


static func crew_cost(sim: Simulation) -> float:
	var total := 0.0
	for s in sim.state.sites:
		if not buildings(sim, s.id).is_empty():
			total += float(def_of(sim, s.id).crew_monthly)
	return total


## Chance no mês: a do ano dividida por 12, vezes 0,5 (governo a 100) a 1,5 (a 0).
static func tax_chance(sim: Simulation, id: String) -> float:
	return float(def_of(sim, id).tax_chance) / 12.0 * (1.5 - float(sim.state.reputation.get("government", 50.0)) / 100.0)


# --- Comprar, vender e construir --------------------------------------------------

static func buy_error(sim: Simulation, id: String) -> String:
	var s := def_of(sim, id)
	if s.is_empty():
		return "Lugar não encontrado."
	if id == HOME or not owned(sim, id).is_empty():
		return "Este lugar já é do lab."
	return CampusSystem._afford(sim, int(s.land_price))


static func buy(sim: Simulation, id: String) -> String:
	var err := buy_error(sim, id)
	if err != "":
		return err
	var s := def_of(sim, id)
	var ready := sim.clock.date.copy()
	for i in int(s.license_months):
		ready = RivalSystem._add_month(ready)
	sim.state.month_acc["capex"] = InfraSystem.committed(sim) + int(s.land_price)
	sim.state.sites.append({"id": id, "ready": ready.to_iso(), "paid": int(s.land_price), "announced": false, "tax_until": ""})
	return ""


static func resale(sim: Simulation, id: String) -> int:
	return int(int(owned(sim, id).get("paid", 0)) * float(cfg(sim).resale))


static func sell_error(sim: Simulation, id: String) -> String:
	if owned(sim, id).is_empty():
		return "O lab não tem terreno aqui."
	if not buildings(sim, id).is_empty():
		return "Há um datacenter do lab neste terreno."
	return ""


static func sell(sim: Simulation, id: String) -> String:
	var err := sell_error(sim, id)
	if err == "":
		sim.state.month_acc["capex"] = InfraSystem.committed(sim) - resale(sim, id)
		sim.state.sites.erase(owned(sim, id))
	return err


static func build_cost(sim: Simulation, tier: Dictionary, id: String) -> int:
	return int(float(tier.build_cost) * float(def_of(sim, id).build_mult))


## Por que este prédio não cabe no lugar ("" = cabe).
static func build_error(sim: Simulation, tier: Dictionary, id: String) -> String:
	var s := def_of(sim, id)
	if s.is_empty():
		return "Lugar não encontrado."
	if not is_open(sim, id):
		return "O lab não tem terreno aqui." if owned(sim, id).is_empty() else "A licença sai em %s." % str(owned(sim, id).ready)
	var left := float(s.grid_kw) - grid_used(sim, id)
	if float(tier.power_kw) > left:
		return "A rede elétrica daqui só aguenta mais %s kW." % Simulation.fmt(maxf(0.0, left), 0)
	return ""


# --- Tempo ------------------------------------------------------------------------

static func tick_day(sim: Simulation) -> void:
	for s in sim.state.sites:
		if not s.announced and is_open(sim, s.id):
			s.announced = true
			sim.notify("Saiu a licença: %s já aceita datacenters." % def_of(sim, s.id).name, "success", true)


static func tick_month(sim: Simulation) -> void:
	var rng := sim.rng.stream("sites")
	for s in sim.state.sites:
		if buildings(sim, s.id).is_empty() or is_taxed(sim, s.id):
			continue
		if rng.randf() < tax_chance(sim, s.id):
			var until := sim.clock.date.copy()
			for i in int(cfg(sim).tax_months):
				until = RivalSystem._add_month(until)
			s.tax_until = until.to_iso()
			sim.notify("Taxa nova em %s: a energia de lá custa %d%% a mais por %d meses." % [def_of(sim, s.id).name,
				roundi((float(cfg(sim).tax_mult) - 1.0) * 100.0), int(cfg(sim).tax_months)], "warning", true)
