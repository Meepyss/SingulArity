class_name InfraSystem
extends RefCounted
## Compute avançado: datacenter próprio, hardware comprado e energia.
##
## Nuvem (ComputeSystem) continua sendo o caminho flexível: sem investimento,
## paga por dia, troca de geração quando quiser. O caminho próprio é:
##
## 1. Construir um datacenter (`data/compute/datacenters.json`): custo à vista
##    e pronto na hora. Ele é um salão vazio com um limite de energia (kW) e um
##    custo fixo mensal. O que vai dentro está no RackSystem, e o que muda
##    conforme o lugar, no SiteSystem.
## 2. Comprar GPUs de uma geração já lançada: preço = aluguel mensal ×
##    `purchase_months`. Chegam depois de `delivery_months`, mais demoradas
##    quanto mais nova a geração. Depois custam por mês só manutenção
##    (`maintenance_share` do aluguel) e energia. A geração fica presa: a revenda
##    cai com a idade e a cada geração nova, com piso `resale_floor`.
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
	RackSystem.ensure_state(sim)
	SiteSystem.ensure_state(sim)
	FaultSystem.ensure_state(sim)
	RackSystem.refresh(sim)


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

static func power_capacity(sim: Simulation) -> float:
	var total := 0.0
	for dc in sim.state.datacenters:
		total += RackSystem.capacity_kw(sim, dc)
	return total


## Tudo o que reserva energia, inclusive o que ainda vai chegar.
static func power_used(sim: Simulation) -> float:
	var total := 0.0
	for dc in sim.state.datacenters:
		total += RackSystem.used_kw(sim, dc)
	return total


## Investimento comprometido no mês (sai do caixa no fechamento).
static func committed(sim: Simulation) -> int:
	return int(sim.state.month_acc.get("capex", 0))


static func build(sim: Simulation, tier_id: String, site_id: String = SiteSystem.HOME) -> String:
	var t := sim.data.get_item("datacenter", tier_id)
	if t.is_empty():
		return "Tipo de datacenter não encontrado."
	if int(t.unlock_year) > sim.clock.date.year:
		return "%s só fica disponível em %d." % [t.name, int(t.unlock_year)]
	var err := SiteSystem.build_error(sim, t, site_id)
	if err != "":
		return err
	var cost := SiteSystem.build_cost(sim, t, site_id)
	if cost > sim.state.cash - committed(sim):
		return "Caixa insuficiente: a obra custa %s." % FinanceSystem.format_money(cost)
	sim.state.datacenters.append({"id": sim.state.new_id("dc"), "tier": t.id, "name": t.name, "site": site_id,
		"items": [], "out": {}, "blackout": {}})
	sim.state.month_acc["capex"] = committed(sim) + cost
	sim.notify("%s pronto: %s kW esperando racks (Construir, aba Datacenter)." % [t.name, Simulation.fmt(float(t.power_kw), 0)], "success")
	return ""


# --- Hardware próprio --------------------------------------------------------------------

static func unit_price(sim: Simulation, gpu: Dictionary) -> int:
	return int(float(gpu.monthly_cost) * float(cfg(sim).purchase_months) * float(SupplierSystem.cfg(sim).gpu_price_mult))


## Compra racks já montados: o jogo escolhe o lugar e põe a refrigeração. Quem
## quer decidir a planta usa RackSystem.place.
static func buy(sim: Simulation, gpu_id: String, qty: int, site_id: String = "") -> String:
	var g := sim.data.get_item("gpu", gpu_id)
	if g.is_empty():
		return "Geração de GPU não encontrada."
	if int(g.unlock_year) > sim.clock.date.year:
		return "%s só fica disponível em %d." % [g.name, int(g.unlock_year)]
	if qty <= 0:
		return "Quantidade precisa ser positiva."
	return RackSystem.buy_mounted(sim, gpu_id, qty, site_id)


## Meses entre a compra e a chegada: GPU recém-lançada tem fila.
static func delivery_months(sim: Simulation, gpu_id: String) -> int:
	var steps: Array = cfg(sim).delivery_months
	var years := sim.clock.date.year - int(sim.data.get_item("gpu", gpu_id).unlock_year)
	return int(steps[clampi(years, 0, steps.size() - 1)])


static func arrival_date(sim: Simulation, gpu_id: String) -> String:
	var d := sim.clock.date.copy()
	for i in delivery_months(sim, gpu_id):
		d = RivalSystem._add_month(d)
	return d.to_iso()


## Soma uma unidade à compra de hoje desta geração e devolve o id do lote.
static func add_to_lot(sim: Simulation, gpu_id: String) -> String:
	var today := sim.clock.date.to_iso()
	for lot in sim.state.owned_gpus:
		if lot.gpu_id == gpu_id and str(lot.bought) == today:
			lot.qty = int(lot.qty) + 1
			return lot.id
	var g := sim.data.get_item("gpu", gpu_id)
	var lot := {"id": sim.state.new_id("hw"), "gpu_id": g.id, "name": g.name, "qty": 1,
		"pflops_each": float(g.pflops), "power_kw": float(g.get("power_kw", 0.0)), "unit_price": unit_price(sim, g),
		"bought": today, "arrives": arrival_date(sim, gpu_id)}
	sim.state.owned_gpus.append(lot)
	return lot.id


static func take_from_lot(sim: Simulation, lot: Dictionary) -> void:
	lot.qty = int(lot.qty) - 1
	if int(lot.qty) <= 0:
		sim.state.owned_gpus.erase(lot)


## A idade conta da chegada.
static func age_years(sim: Simulation, lot: Dictionary) -> float:
	var d := SimDate.from_iso(str(lot.arrives))
	return 0.0 if d == null else maxf(0.0, sim.clock.date.months_since(d) / 12.0)


## No dia da compra volta tudo. Depois, o valor cai na hora, com a idade e a cada
## geração mais nova no mercado.
static func resale_value(sim: Simulation, lot: Dictionary) -> int:
	if str(lot.bought) == sim.clock.date.to_iso():
		return int(lot.unit_price)
	var launched := int(sim.data.get_item("gpu", lot.gpu_id).unlock_year)
	var newer := ComputeSystem.available_offers(sim).filter(func(g): return int(g.unlock_year) > launched).size()
	var left := float(cfg(sim).resale_share) * (1.0 - age_years(sim, lot) / float(cfg(sim).depreciation_years)) \
		* pow(float(cfg(sim).resale_generation_mult), newer)
	return int(float(lot.unit_price) * maxf(float(cfg(sim).resale_floor), left))


static func sell(sim: Simulation, lot_id: String, qty: int = 0) -> String:
	var lot := sim.state.find_by_id(sim.state.owned_gpus, lot_id)
	if lot.is_empty():
		return "Lote de hardware não encontrado."
	var n := int(lot.qty) if qty <= 0 or qty >= int(lot.qty) else qty
	var value := resale_value(sim, lot) * n
	# Saem primeiro os que rendem menos.
	var units := []
	for dc in sim.state.datacenters:
		units.append_array(dc.items.filter(func(it): return it.lot == lot_id))
	units.sort_custom(func(a, b): return a.cool < b.cool or (a.cool == b.cool and int(str(a.id).substr(1)) > int(str(b.id).substr(1))))
	for it in units.slice(0, n):
		RackSystem.sell(sim, it.id)
	sim.notify("Vendidas %d unidades de %s por %s." % [n, lot.name, FinanceSystem.format_money(value)], "info")
	return ""


## Compute próprio já descontado o calor.
static func owned_pflops(sim: Simulation) -> float:
	return _sum_out(sim, "pflops")


## O mesmo, com o efeito da rede no treino.
static func owned_training_pflops(sim: Simulation) -> float:
	return _sum_out(sim, "training")


static func _sum_out(sim: Simulation, key: String) -> float:
	var total := 0.0
	for dc in sim.state.datacenters:
		total += float(dc.out.get(key, 0.0))
	return total


# --- Custos ----------------------------------------------------------------------------------

static func energy_cost(sim: Simulation) -> float:
	var kw := 0.0  # já pesado pelo preço de cada lugar
	for dc in sim.state.datacenters:
		kw += RackSystem.running_kw(sim, dc) * SiteSystem.energy_mult(sim, dc.site)
	return kw * float(cfg(sim).hours_per_month) / 1000.0 * energy_price(sim)


## Contrato de manutenção dos racks, pelo plano escolhido, mais a reserva de energia.
static func maintenance_cost(sim: Simulation) -> float:
	var total := 0.0
	for lot in sim.state.owned_gpus.filter(func(l): return RackSystem.has_arrived(sim, l)):
		total += float(lot.qty) * float(lot.unit_price) / float(cfg(sim).purchase_months) * float(cfg(sim).maintenance_share)
	total *= float(FaultSystem.plan(sim).cost_mult)
	# Gerador e baterias: combustível e teste todo mês.
	for dc in sim.state.datacenters:
		for it in dc.items:
			total += float(RackSystem.def_of(sim, it.item_id).get("monthly_cost", 0.0))
	return total


static func fixed_cost(sim: Simulation) -> float:
	var total := SiteSystem.crew_cost(sim)
	for dc in sim.state.datacenters:
		total += float(sim.data.get_item("datacenter", dc.tier).monthly_fixed)
	return total


## Custo mensal de operar a infraestrutura própria (vai para a DRE por dia).
static func monthly_operating(sim: Simulation) -> int:
	return int(roundf(energy_cost(sim) + maintenance_cost(sim) + fixed_cost(sim)))


## Depreciação do mês `date` (o mês que fecha; padrão: o mês atual): linear,
## uma parcela por mês desde o mês da chegada, `depreciation_years` * 12 parcelas.
static func depreciation(sim: Simulation, date: SimDate = null) -> int:
	var ref := sim.clock.date if date == null else date
	var total := 0.0
	var years := float(cfg(sim).depreciation_years)
	for lot in sim.state.owned_gpus:
		var since := SimDate.from_iso(str(lot.arrives))
		if since != null and ref.months_since(since) >= 0 and ref.months_since(since) < int(years * 12.0):
			total += float(lot.qty) * float(lot.unit_price) / (years * 12.0)
	return int(roundf(total))


# --- Mês --------------------------------------------------------------------------------------

static func tick_month(sim: Simulation, date: SimDate) -> void:
	_update_energy(sim, date)
	SiteSystem.tick_month(sim)
	FaultSystem.tick_month(sim)
