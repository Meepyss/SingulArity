class_name WorksSystem
extends RefCounted
## Obra em etapas: datacenters, salas e blocos construídos em terreno próprio.
##
## Uma obra é qualquer dicionário com `started`, `ready` e `announced`: um prédio
## de `state.datacenters`, uma sala de `state.campus.rooms` ou um bloco do
## SpaceSystem.
##
## Regras:
## - A obra passa por três etapas conforme o prazo corre. Elas aparecem no campus
##   e não mudam nenhuma conta: o lugar só abre no fim.
## - Acelerar paga turno extra e corta parte do prazo que falta, uma vez por obra.
##   Custa em proporção ao que falta, então não vale esperar para decidir.

const STAGES := [["Fundação", 0.0], ["Estrutura", 0.3], ["Acabamento", 0.7]]


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.works


# --- Qualquer obra ----------------------------------------------------------------

static func is_done(sim: Simulation, work: Dictionary) -> bool:
	return sim.clock.date.to_iso() >= str(work.get("ready", ""))


static func _days(from: String, to: String) -> int:
	return SimDate.from_iso(to).to_days() - SimDate.from_iso(from).to_days()


static func days_left(sim: Simulation, work: Dictionary) -> int:
	return maxi(0, _days(sim.clock.date.to_iso(), work.ready))


## Quanto do prazo já passou, de 0 a 1.
static func progress(sim: Simulation, work: Dictionary) -> float:
	return clampf(1.0 - float(days_left(sim, work)) / maxi(1, _days(work.started, work.ready)), 0.0, 1.0)


## Índice da etapa em `STAGES`.
static func stage(sim: Simulation, work: Dictionary) -> int:
	var now := progress(sim, work)
	var out := 0
	for i in STAGES.size():
		if now >= float(STAGES[i][1]):
			out = i
	return out


static func stage_name(sim: Simulation, work: Dictionary) -> String:
	return STAGES[stage(sim, work)][0]


static func _date_after(sim: Simulation, months: int) -> String:
	var d := sim.clock.date.copy()
	for i in months:
		d = RivalSystem._add_month(d)
	return d.to_iso()


# --- Acelerar ---------------------------------------------------------------------

static func find(sim: Simulation, id: String) -> Dictionary:
	var dc := RackSystem.dc_by_id(sim, id)
	return dc if not dc.is_empty() else sim.state.find_by_id(RoomSystem.rooms(sim) + SpaceSystem.blocks(sim) + SpaceSystem.plot(sim).get("blocks", []), id)


static func _price_of(sim: Simulation, work: Dictionary) -> int:
	return int(RackSystem.tier_of(sim, work).build_cost) if work.has("tier") else int(work.paid)


static func rush_cost(sim: Simulation, work: Dictionary) -> int:
	return roundi(_price_of(sim, work) * float(cfg(sim).rush_cost_share) * (1.0 - progress(sim, work)))


static func rush_days(sim: Simulation, work: Dictionary) -> int:
	return int(days_left(sim, work) * float(cfg(sim).rush_time_share))


static func rush_error(sim: Simulation, work: Dictionary) -> String:
	if work.is_empty() or is_done(sim, work):
		return "Nenhuma obra para acelerar."
	if bool(work.get("rushed", false)):
		return "Esta obra já está em turno extra."
	if rush_days(sim, work) < 1:
		return "Falta pouco: não há o que acelerar."
	return CampusSystem._afford(sim, rush_cost(sim, work))


static func rush(sim: Simulation, id: String) -> String:
	var work := find(sim, id)
	var err := rush_error(sim, work)
	if err != "":
		return err
	CampusSystem._spend(sim, rush_cost(sim, work))
	work.ready = sim._plus_days(days_left(sim, work) - rush_days(sim, work))
	work["rushed"] = true
	return ""


# --- Dia --------------------------------------------------------------------------

## Avisa as obras que terminam. Devolve true se algum datacenter abriu.
static func tick_day(sim: Simulation) -> bool:
	SpaceSystem.tick_day(sim)
	for r in RoomSystem.rooms(sim):
		if not bool(r.get("announced", true)) and is_done(sim, r):
			r.announced = true
			sim.notify("Obra pronta: %s." % str(RoomSystem.kind_of(sim, r).name).to_lower(), "success")
	var opened := false
	for dc in sim.state.datacenters:
		if not bool(dc.get("announced", false)) and is_done(sim, dc):
			dc.announced = true
			opened = true
			sim.notify("%s pronto: %s kW esperando racks (Construir, aba Datacenter)." % [dc.name,
				Simulation.fmt(RackSystem.capacity_kw(sim, dc), 0)], "success", true)
	return opened
