class_name FaultSystem
extends RefCounted
## Quebras, queda de energia e manutenção dos datacenters.
##
## Todo dia 1, cada peça ligada pode quebrar:
##
##     chance = base × plano × (1 + anos × `failure_age_per_year`) × calor
##
## `calor` só vale para racks: vai de 1 (frio) a `failure_heat_mult` (sem
## refrigeração). Peça quebrada (`down` = dia em que volta) para de funcionar: o
## refrigerador deixa os vizinhos esquentarem, o switch derruba o grupo dele, o
## transformador deixa o prédio sem parte da energia e a refrigeração líquida
## vaza nos racks encostados. O conserto custa peças e sai sozinho no prazo do
## plano (`data/compute/manutencao.json`); pagando a mais, sai na hora.
##
## A rede elétrica também cai: quase sempre por um dia, às vezes por vários. Só
## fica ligado o que baterias e geradores aguentam (`backup_share` da energia do
## prédio cada um; as baterias duram `backup_days`). Quem desliga no susto pode
## queimar racks, e a API que ficou sem compute devolve dinheiro aos clientes.
##
## Uma falha nunca cancela um treino: ele só anda mais devagar.
##
## `state.upkeep` = {plan, breaks, outages}; `dc.blackout` = {} ou {since, until}.

const DEFAULT_PLAN := "padrao"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.infra


static func ensure_state(sim: Simulation) -> void:
	sim.state.upkeep.merge({"plan": DEFAULT_PLAN, "breaks": 0, "outages": 0})
	for dc in sim.state.datacenters:
		dc.merge({"blackout": {}})
		for it in dc.items:
			it.merge({"down": "", "setup": ""})


# --- Plano de manutenção ----------------------------------------------------------

static func plans(sim: Simulation) -> Array:
	var all := sim.data.get_all("maintenance_plan")
	all.sort_custom(func(a, b): return a.order < b.order)
	return all


static func plan(sim: Simulation) -> Dictionary:
	return sim.data.get_item("maintenance_plan", str(sim.state.upkeep.get("plan", DEFAULT_PLAN)))


## Vale para as próximas quebras; o que já está parado volta no prazo combinado.
static func set_plan(sim: Simulation, id: String) -> String:
	if sim.data.get_item("maintenance_plan", id).is_empty():
		return "Plano de manutenção não encontrado."
	sim.state.upkeep.plan = id
	return ""


# --- Leituras ---------------------------------------------------------------------

static func is_down(it: Dictionary) -> bool:
	return str(it.get("down", "")) != ""


## Peça de infraestrutura comprada que ainda está sendo instalada.
static func in_setup(it: Dictionary) -> bool:
	return str(it.get("setup", "")) != ""


static func is_off(it: Dictionary) -> bool:
	return is_down(it) or in_setup(it)


static func broken(dc: Dictionary) -> Array:
	return dc.items.filter(is_down)


static func in_blackout(dc: Dictionary) -> bool:
	return not dc.get("blackout", {}).is_empty()


static func failure_chance(sim: Simulation, it: Dictionary) -> float:
	var rack: bool = it.lot != ""
	var years := 0.0
	if rack:
		years = InfraSystem.age_years(sim, RackSystem.lot_of(sim, it))
	else:
		years = maxf(0.0, sim.clock.date.months_since(SimDate.from_iso(str(it.bought))) / 12.0)
	var chance := float(cfg(sim).rack_failure) if rack else float(RackSystem.def_of(sim, it.item_id).get("failure", 0.0))
	chance *= float(plan(sim).failure_mult) * (1.0 + years * float(cfg(sim).failure_age_per_year))
	return chance * (lerpf(float(cfg(sim).failure_heat_mult), 1.0, float(it.cool)) if rack else 1.0)


## kW que o prédio tem agora. Sem rede elétrica, só o que a reserva aguenta.
static func supply_kw(sim: Simulation, dc: Dictionary) -> float:
	var base := float(RackSystem.tier_of(sim, dc).power_kw)
	if not in_blackout(dc):
		# Save antigo convertido pode usar mais do que o prédio tem: não desliga ninguém.
		var total := maxf(RackSystem.capacity_kw(sim, dc), RackSystem.used_kw(sim, dc))
		for it in dc.items.filter(is_off):
			total -= base * float(RackSystem.def_of(sim, it.item_id).get("power_share", 0.0))
		return total
	var day := WorksSystem._days(dc.blackout.since, sim.clock.date.to_iso())
	return backup_kw(sim, dc, day)


## Reserva que ainda segura no dia `day` da queda (0 = primeiro).
static func backup_kw(sim: Simulation, dc: Dictionary, day: int) -> float:
	var share := 0.0
	for it in dc.items:
		var def := RackSystem.def_of(sim, it.item_id)
		if not is_off(it) and (not def.has("backup_days") or day < int(def.backup_days)):
			share += float(def.get("backup_share", 0.0))
	return float(RackSystem.tier_of(sim, dc).power_kw) * minf(1.0, share)


# --- Conserto ---------------------------------------------------------------------

static func express_cost(sim: Simulation, items: Array) -> int:
	return roundi(items.reduce(func(acc, it): return acc + float(RackSystem.def_of(sim, it.item_id).price), 0.0) * float(cfg(sim).express_share))


## Põe para funcionar hoje uma peça ("") ou todas as do prédio.
static func repair_now(sim: Simulation, dc_id: String, uid: String = "") -> String:
	var dc := RackSystem.dc_by_id(sim, dc_id)
	var items := broken(dc).filter(func(it): return uid == "" or it.id == uid) if not dc.is_empty() else []
	if items.is_empty():
		return "Nada quebrado aqui."
	var cost := express_cost(sim, items)
	var err := CampusSystem._afford(sim, cost)
	if err != "":
		return err
	_charge(sim, cost)
	for it in items:
		it.down = ""
	return ""


static func _charge(sim: Simulation, cost: float) -> void:
	sim.state.month_acc["infra"] = float(sim.state.month_acc.get("infra", 0.0)) + cost


# --- Dia e mês --------------------------------------------------------------------

## Devolve true se algo voltou ou parou e o compute precisa ser refeito.
static func tick_day(sim: Simulation) -> bool:
	var today := sim.clock.date.to_iso()
	var changed := false
	for dc in sim.state.datacenters:
		for it in dc.items:
			if is_down(it) and today >= str(it.down):
				it.down = ""
				changed = true
		for it in dc.items:
			if in_setup(it) and today >= str(it.setup):
				it.setup = ""
				changed = true
				sim.notify("%s em funcionamento: %s." % [RackSystem.def_of(sim, it.item_id).name, dc.name], "success")
		if in_blackout(dc):
			changed = true  # a bateria acaba no meio da queda
			if today >= str(dc.blackout.until):
				dc.blackout = {}
				sim.notify("A energia voltou: %s está ligado de novo." % dc.name, "success")
	return changed


static func tick_month(sim: Simulation) -> void:
	var rng := sim.rng.stream("faults")
	for dc in RackSystem.ready_dcs(sim):
		_wear(sim, dc, rng)
		_grid(sim, dc, rng)
	RackSystem.refresh(sim)


static func _break(sim: Simulation, it: Dictionary) -> void:
	it.down = sim._plus_days(int(plan(sim).repair_days))
	sim.state.upkeep.breaks = int(sim.state.upkeep.breaks) + 1
	_charge(sim, float(RackSystem.def_of(sim, it.item_id).price) * float(cfg(sim).repair_share))


static func _wear(sim: Simulation, dc: Dictionary, rng: RandomNumberGenerator) -> void:
	var new := []
	var leaked := 0
	for it in dc.items:
		if is_off(it) or (it.lot != "" and not RackSystem.has_arrived(sim, RackSystem.lot_of(sim, it))):
			continue
		if rng.randf() < failure_chance(sim, it):
			_break(sim, it)
			new.append(it)
			var reach := int(RackSystem.def_of(sim, it.item_id).get("leak_reach", 0))
			for other in dc.items if reach > 0 else []:
				if other.lot != "" and other.on and not is_down(other) and absi(int(other.x) - int(it.x)) <= reach and absi(int(other.z) - int(it.z)) <= reach:
					_break(sim, other)
					leaked += 1
	if new.is_empty():
		return
	var racks := new.filter(func(it): return it.lot != "").size()
	var parts := []
	if racks > 0:
		parts.append("1 rack" if racks == 1 else "%d racks" % racks)
	for it in new:
		if it.lot == "":
			parts.append(str(RackSystem.def_of(sim, it.item_id).name).to_lower())
	var text := "Quebrou em %s: %s." % [dc.name, ", ".join(parts)]
	if leaked > 0:
		text += " O vazamento parou %s." % ("mais 1 rack" if leaked == 1 else "mais %d racks" % leaked)
	sim.notify("%s Volta em %d dias, ou hoje pagando o conserto expresso." % [text, int(plan(sim).repair_days)], "warning", leaked > 0)


static func _grid(sim: Simulation, dc: Dictionary, rng: RandomNumberGenerator) -> void:
	var hit := rng.randf() < float(cfg(sim).outage_chance)
	if not hit or in_blackout(dc) or not dc.items.any(func(it): return it.on):
		return
	var long: Array = cfg(sim).outage_long_days
	var days := 1 if rng.randf() < float(cfg(sim).outage_short_chance) else rng.randi_range(int(long[0]), int(long[1]))
	RackSystem.refresh(sim)
	var total := ComputeSystem.total_pflops(sim)
	var was_on: Array = dc.items.filter(func(it): return it.on)
	dc.blackout = {"since": sim.clock.date.to_iso(), "until": sim._plus_days(days)}
	sim.state.upkeep.outages = int(sim.state.upkeep.outages) + 1
	# O pior dia da queda: a bateria pode não chegar até o fim.
	var lost := 0.0
	var dark := 0
	for day in days:
		var on := RackSystem.powered(sim, dc, backup_kw(sim, dc, day))
		var off := was_on.filter(func(it): return not on.has(it.id))
		dark = maxi(dark, off.size())
		lost += off.reduce(func(acc, it): return acc + float(RackSystem.def_of(sim, it.item_id).pflops) * RackSystem.performance(sim, it), 0.0) / days
	var how_long := "por 1 dia" if days == 1 else "por %d dias" % days
	if dark == 0:
		sim.notify("Queda de energia em %s %s: a reserva segurou tudo." % [dc.name, how_long], "success")
		return
	# Só queima quem desligou no susto, no primeiro dia.
	var kept := RackSystem.powered(sim, dc, backup_kw(sim, dc, 0))
	var burned := 0
	for it in was_on:
		if not kept.has(it.id) and rng.randf() < float(cfg(sim).outage_surge):
			_break(sim, it)
			burned += 1
	var text := "Queda de energia em %s %s: %d de %d racks desligados." % [dc.name, how_long, dark, was_on.size()]
	if burned > 0:
		text += " Queimou %s." % ("1 rack" if burned == 1 else "%d racks" % burned)
	var credit := _customer_credit(sim, lost / total if total > 0.0 else 0.0, days)
	if credit > 0:
		text += " Os clientes da API receberam %s de volta." % FinanceSystem.format_money(credit)
	sim.notify(text, "warning", true)


## Devolução aos clientes pela parte da demanda que ficou sem resposta. Quem tem
## folga ou nuvem alugada perde pouco: o resto do parque absorve.
static func _customer_credit(sim: Simulation, lost_share: float, days: int) -> int:
	if sim.state.active_model().is_empty() or IncidentSystem.is_offline(sim) or sim.state.statements.is_empty():
		return 0
	var demand := float(sim.state.last_market.get("player_demand", 0.0))
	var capacity := float(sim.state.last_market.get("player_capacity", 0.0))
	var served := minf(demand, capacity)
	if served <= 0.0:
		return 0
	var unserved := 1.0 - minf(demand, capacity * (1.0 - lost_share)) / served
	if unserved < 0.01:
		return 0
	var credit := int(float(sim.state.last_market.get("player_revenue", 0)) * days / 30.0 * unserved * float(cfg(sim).outage_credit_mult))
	sim.state.month_acc["incidents"] = int(sim.state.month_acc.get("incidents", 0)) + credit
	ReputationSystem.apply(sim, {"public": -float(cfg(sim).outage_reputation) * unserved}, "Queda de energia no datacenter")
	return credit
