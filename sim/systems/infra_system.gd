class_name InfraSystem
extends RefCounted
## Compute avançado: datacenter próprio, hardware comprado e energia.
##
## Nuvem (ComputeSystem) continua sendo o caminho flexível: sem investimento,
## paga por dia, troca de geração quando quiser. O caminho próprio é:
##
## 1. Construir um datacenter (`data/compute/datacenters.json`): custo à vista
##    e meses de obra. Pronto, ele dá uma capacidade de energia (kW) e cobra
##    um custo fixo mensal.
## 2. Comprar GPUs de uma geração já lançada: preço = aluguel mensal ×
##    `purchase_months`. Cada unidade consome `power_kw` da capacidade.
##    Depois de comprada, custa por mês só manutenção (`maintenance_share` do
##    aluguel) e energia. A geração fica presa: quando sai a próxima, o
##    hardware vale menos (depreciação linear em `depreciation_years`, com
##    piso `resale_floor` na revenda).
## 3. Energia: kW × horas do mês × preço do MWh. O preço base sobe todo ano;
##    o contrato (`data/compute/energia.json`) decide se você paga o preço do
##    mês (oscila), trava um preço por alguns anos, ou paga mais por energia
##    renovável em troca de reputação.
##
## Contabilidade: obra e compra são investimento (saem do caixa, não da DRE);
## a DRE recebe a depreciação mensal do hardware, o custo de operação
## (manutenção, energia e custo fixo dos datacenters prontos) e a revenda
## entra de volta no caixa.

static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.infra


static func ensure_state(sim: Simulation) -> void:
	if sim.state.energy.is_empty():
		sim.state.energy = {"contract_id": "spot", "price": base_energy_price(sim, sim.clock.date), "until": ""}


# --- Energia ----------------------------------------------------------------------

static func base_energy_price(sim: Simulation, date: SimDate) -> float:
	var years := float(date.year - sim.clock.start_date.year) + (date.month - 1) / 12.0
	return float(cfg(sim).energy_price_mwh) * pow(1.0 + float(cfg(sim).energy_growth_per_year), years)


static func energy_price(sim: Simulation) -> float:
	return float(sim.state.energy.get("price", base_energy_price(sim, sim.clock.date)))


static func contract(sim: Simulation) -> Dictionary:
	return sim.data.get_item("energy_contract", str(sim.state.energy.get("contract_id", "spot")))


static func sign_contract(sim: Simulation, contract_id: String) -> String:
	var c := sim.data.get_item("energy_contract", contract_id)
	if c.is_empty():
		return "Contrato de energia não encontrado."
	if contract_id == str(sim.state.energy.get("contract_id", "")):
		return "Esse já é o contrato atual."
	# Contrato com prazo é compromisso: só troca depois que vence. Sem isso,
	# alternar renovável e mercado livre dava reputação de graça.
	var until_now := SimDate.from_iso(str(sim.state.energy.get("until", "")))
	if until_now != null and sim.clock.date.months_since(until_now) < 0:
		return "O contrato atual vale até %s." % until_now.to_iso()
	var until := ""
	if int(c.months) > 0:
		var d := sim.clock.date.copy()
		for i in int(c.months):
			d = RivalSystem._add_month(d)
		until = d.to_iso()
	sim.state.energy = {"contract_id": c.id, "price": snappedf(base_energy_price(sim, sim.clock.date) * float(c.price_mult), 0.01), "until": until}
	var rep: Dictionary = c.get("reputation", {})
	if not rep.is_empty():
		var applied := ReputationSystem.apply(sim, rep, "Contrato de %s" % c.name.to_lower())
		sim.notify("%s assinado. %s" % [c.name, ReputationSystem.describe(applied)], "success")
	return ""


## Fim do mês: contrato vencido volta ao mercado livre; no mercado livre o
## preço do mês sorteia em torno do preço base.
static func _update_energy(sim: Simulation, date: SimDate) -> void:
	var e: Dictionary = sim.state.energy
	var until := str(e.get("until", ""))
	if until != "" and date.to_iso() >= until:
		sim.notify("O contrato de energia venceu; o lab voltou ao mercado livre.", "info")
		e.contract_id = "spot"
		e.until = ""
	if str(e.contract_id) == "spot":
		var swing := float(cfg(sim).spot_swing)
		e.price = snappedf(base_energy_price(sim, date) * (1.0 + sim.rng.stream("energy").randf_range(-swing, swing)), 0.01)


# --- Datacenters ---------------------------------------------------------------------

static func is_ready(sim: Simulation, dc: Dictionary) -> bool:
	return sim.clock.date.to_iso() >= str(dc.ready)


static func power_capacity(sim: Simulation) -> float:
	var total := 0.0
	for dc in sim.state.datacenters:
		if is_ready(sim, dc):
			total += float(sim.data.get_item("datacenter", dc.tier).power_kw)
	return total


static func power_used(sim: Simulation) -> float:
	var total := 0.0
	for lot in sim.state.owned_gpus:
		total += float(lot.qty) * float(lot.power_kw)
	return total


## Investimento comprometido no mês (sai do caixa no fechamento).
static func committed(sim: Simulation) -> int:
	return int(sim.state.month_acc.get("capex", 0))


static func build(sim: Simulation, tier_id: String) -> String:
	var t := sim.data.get_item("datacenter", tier_id)
	if t.is_empty():
		return "Tipo de datacenter não encontrado."
	if int(t.unlock_year) > sim.clock.date.year:
		return "%s só fica disponível em %d." % [t.name, int(t.unlock_year)]
	var cost := int(t.build_cost)
	if cost > sim.state.cash - committed(sim):
		return "Caixa insuficiente: a obra custa %s." % FinanceSystem.format_money(cost)
	var ready := sim.clock.date.copy()
	for i in int(t.build_months):
		ready = RivalSystem._add_month(ready)
	sim.state.datacenters.append({"id": sim.state.new_id("dc"), "tier": t.id, "name": t.name, "started": sim.clock.date.to_iso(),
		"ready": ready.to_iso(), "announced": false})
	sim.state.month_acc["capex"] = committed(sim) + cost
	sim.notify("Obra iniciada: %s, pronto em %s." % [t.name, ready.to_year_month()], "info")
	return ""


# --- Hardware próprio --------------------------------------------------------------------

static func unit_price(sim: Simulation, gpu: Dictionary) -> int:
	return int(float(gpu.monthly_cost) * float(cfg(sim).purchase_months))


static func buy(sim: Simulation, gpu_id: String, qty: int) -> String:
	var g := sim.data.get_item("gpu", gpu_id)
	if g.is_empty():
		return "Geração de GPU não encontrada."
	if int(g.unlock_year) > sim.clock.date.year:
		return "%s só fica disponível em %d." % [g.name, int(g.unlock_year)]
	if qty <= 0:
		return "Quantidade precisa ser positiva."
	var need := float(qty) * float(g.get("power_kw", 0.0))
	if power_used(sim) + need > power_capacity(sim) + 0.001:
		return "Falta energia: %s precisa de %s kW e sobram %s kW nos datacenters prontos." % [g.name, Simulation.fmt(need, 0),
			Simulation.fmt(maxf(0.0, power_capacity(sim) - power_used(sim)), 0)]
	var cost := unit_price(sim, g) * qty
	if cost > sim.state.cash - committed(sim):
		return "Caixa insuficiente: %d unidades custam %s." % [qty, FinanceSystem.format_money(cost)]
	sim.state.owned_gpus.append({"id": sim.state.new_id("hw"), "gpu_id": g.id, "name": g.name, "qty": qty,
		"pflops_each": float(g.pflops), "power_kw": float(g.get("power_kw", 0.0)), "unit_price": unit_price(sim, g),
		"bought": sim.clock.date.to_iso()})
	sim.state.month_acc["capex"] = committed(sim) + cost
	return ""


static func age_years(sim: Simulation, lot: Dictionary) -> float:
	var d := SimDate.from_iso(str(lot.bought))
	return 0.0 if d == null else sim.clock.date.months_since(d) / 12.0


static func resale_value(sim: Simulation, lot: Dictionary) -> int:
	var left := maxf(float(cfg(sim).resale_floor), 1.0 - age_years(sim, lot) / float(cfg(sim).depreciation_years))
	return int(float(lot.unit_price) * left)


static func sell(sim: Simulation, lot_id: String, qty: int = 0) -> String:
	var lot := sim.state.find_by_id(sim.state.owned_gpus, lot_id)
	if lot.is_empty():
		return "Lote de hardware não encontrado."
	var n := int(lot.qty) if qty <= 0 or qty >= int(lot.qty) else qty
	var value := resale_value(sim, lot) * n
	if n == int(lot.qty):
		sim.state.owned_gpus.erase(lot)
	else:
		lot.qty = int(lot.qty) - n
	sim.state.month_acc["capex"] = committed(sim) - value
	sim.notify("Vendidas %d unidades de %s por %s." % [n, lot.name, FinanceSystem.format_money(value)], "info")
	return ""


static func owned_pflops(sim: Simulation) -> float:
	var total := 0.0
	for lot in sim.state.owned_gpus:
		total += float(lot.qty) * float(lot.pflops_each)
	return total


# --- Custos ----------------------------------------------------------------------------------

static func energy_cost(sim: Simulation) -> float:
	return power_used(sim) * float(cfg(sim).hours_per_month) / 1000.0 * energy_price(sim)


static func maintenance_cost(sim: Simulation) -> float:
	var total := 0.0
	for lot in sim.state.owned_gpus:
		total += float(lot.qty) * float(lot.unit_price) / float(cfg(sim).purchase_months) * float(cfg(sim).maintenance_share)
	return total


static func fixed_cost(sim: Simulation) -> float:
	var total := 0.0
	for dc in sim.state.datacenters:
		if is_ready(sim, dc):
			total += float(sim.data.get_item("datacenter", dc.tier).monthly_fixed)
	return total


## Custo mensal de operar a infraestrutura própria (vai para a DRE por dia).
static func monthly_operating(sim: Simulation) -> int:
	return int(roundf(energy_cost(sim) + maintenance_cost(sim) + fixed_cost(sim)))


## Depreciação do mês `date` (o mês que fecha; padrão: o mês atual): linear,
## uma parcela por mês desde o mês da compra, `depreciation_years` * 12 parcelas.
static func depreciation(sim: Simulation, date: SimDate = null) -> int:
	var ref := sim.clock.date if date == null else date
	var total := 0.0
	var years := float(cfg(sim).depreciation_years)
	for lot in sim.state.owned_gpus:
		var bought := SimDate.from_iso(str(lot.bought))
		if bought != null and ref.months_since(bought) < int(years * 12.0):
			total += float(lot.qty) * float(lot.unit_price) / (years * 12.0)
	return int(roundf(total))


# --- Mês --------------------------------------------------------------------------------------

static func tick_month(sim: Simulation, date: SimDate) -> void:
	_update_energy(sim, date)
	for dc in sim.state.datacenters:
		if not bool(dc.get("announced", false)) and date.to_iso() >= str(dc.ready):
			dc.announced = true
			sim.notify("%s pronto: %s kW de capacidade para hardware próprio (aba Compute)." % [dc.name,
				Simulation.fmt(float(sim.data.get_item("datacenter", dc.tier).power_kw), 0)], "success", true)
