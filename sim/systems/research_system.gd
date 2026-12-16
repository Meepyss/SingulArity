class_name ResearchSystem
extends RefCounted
## Árvore de tecnologia: pontos de pesquisa por dia, fila de prioridades e
## efeitos das técnicas.
##
## Técnicas "global" valem para todo modelo assim que pesquisadas. Técnicas
## "model" precisam ser escolhidas na spec de cada modelo e quase sempre trazem
## um custo junto (treino mais caro, inferência mais cara, menos capacidade).


## LOCKED_BRANCH (Fase 2): a técnica é de um ramo exclusivo fechado pela
## escolha do ramo rival. Fica no fim para não mudar os valores dos outros.
enum Status { DONE, RESEARCHING, AVAILABLE, LOCKED_PREREQ, LOCKED_YEAR, LOCKED_BRANCH }


static func status(sim: Simulation, tech_id: String) -> Status:
	var s := sim.state
	if tech_id in s.researched:
		return Status.DONE
	var t := sim.data.get_item("tech", tech_id)
	if not IdentitySystem.can_research(sim, tech_id):
		return Status.LOCKED_BRANCH
	if int(t.unlock_year) > sim.clock.date.year:
		return Status.LOCKED_YEAR
	for req in t.requires:
		if not req in s.researched:
			return Status.LOCKED_PREREQ
	return Status.RESEARCHING if current_target(sim) == tech_id else Status.AVAILABLE


## Primeiro item da fila que já pode ser pesquisado.
static func current_target(sim: Simulation) -> String:
	for id in sim.state.research_queue:
		if _can_research(sim, id):
			return id
	return ""


static func _can_research(sim: Simulation, tech_id: String) -> bool:
	var s := sim.state
	if tech_id in s.researched:
		return false
	var t := sim.data.get_item("tech", tech_id)
	if t.is_empty() or int(t.unlock_year) > sim.clock.date.year:
		return false
	if not IdentitySystem.can_research(sim, tech_id):
		return false
	for req in t.requires:
		if not req in s.researched:
			return false
	return true


## Coloca na fila, junto com os pré-requisitos que faltam (na ordem certa).
static func enqueue(sim: Simulation, tech_id: String) -> String:
	var t := sim.data.get_item("tech", tech_id)
	if t.is_empty():
		return "Tecnologia não encontrada."
	if tech_id in sim.state.researched:
		return "%s já foi pesquisada." % t.name
	if not IdentitySystem.can_research(sim, tech_id):
		return "%s é de um ramo fechado pela escolha do ramo rival." % t.name
	for req in t.requires:
		if not req in sim.state.researched and not req in sim.state.research_queue:
			enqueue(sim, req)
	if not tech_id in sim.state.research_queue:
		sim.state.research_queue.append(tech_id)
	return ""


static func dequeue(sim: Simulation, tech_id: String) -> String:
	sim.state.research_queue.erase(tech_id)
	return ""


## Move para o topo da fila.
static func prioritize(sim: Simulation, tech_id: String) -> String:
	var err := enqueue(sim, tech_id)
	if err != "":
		return err
	sim.state.research_queue.erase(tech_id)
	sim.state.research_queue.push_front(tech_id)
	return ""


static func points_per_day(sim: Simulation) -> float:
	var per_person := float(sim.cfg.research.points_per_person_day)
	var total := 0.0
	for e in PeopleSystem.team(sim, "research"):
		var t := PeopleSystem.get_trait(sim, e)
		var skill: float = (0.7 * e.skills.research + 0.3 * e.skills.data) / 100.0
		total += per_person * skill * PeopleSystem.productivity(sim, e) * (1.0 + float(t.get("research_bonus", 0.0)))
	return total * IdentitySystem.modifier(sim, "research_speed")


## Custo efetivo de uma técnica: base × filosofia × atraso de ramo exclusivo.
static func cost_of(sim: Simulation, tech_id: String) -> float:
	return float(sim.data.get_item("tech", tech_id).research_cost) * IdentitySystem.research_cost_mult(sim, tech_id) \
		* RivalSystem.research_discount(sim, tech_id)


static func tick_day(sim: Simulation) -> void:
	var s := sim.state
	var points := points_per_day(sim)
	s.research_points_month += points
	# Sobra de pontos passa para o próximo da fila no mesmo dia.
	while points > 0.0:
		var target := current_target(sim)
		if target == "":
			return
		var t := sim.data.get_item("tech", target)
		IdentitySystem.on_research_started(sim, target)
		var progress: float = s.research_progress.get(target, 0.0) + points
		var cost := cost_of(sim, target)
		if progress < cost:
			s.research_progress[target] = progress
			return
		points = progress - cost
		s.research_progress.erase(target)
		s.research_queue.erase(target)
		s.researched.append(target)
		sim.notify("Pesquisa concluída: %s." % t.name, "info")
		if current_target(sim) == "" and PeopleSystem.team(sim, "research").size() > 0:
			sim.notify("A fila de pesquisa está vazia: a equipe de pesquisa está parada.", "warning")


## Dias até terminar a pesquisa atual, no ritmo de hoje (-1 = nunca).
static func eta_days(sim: Simulation) -> int:
	var target := current_target(sim)
	var ppd := points_per_day(sim)
	if target == "" or ppd <= 0.0:
		return -1
	var left: float = cost_of(sim, target) - sim.state.research_progress.get(target, 0.0)
	return int(ceilf(left / ppd))


# --- Efeitos -----------------------------------------------------------------

## Soma dos efeitos de uma lista de técnicas. Efeitos "inference" e "train_cost"
## são variações percentuais: somadas aqui e aplicadas como multiplicador (1 + soma).
static func sum_effects(sim: Simulation, tech_ids: Array) -> Dictionary:
	var out := {"capability": 0.0, "safety": 0.0, "inference": 0.0, "train_cost": 0.0, "training_speed": 0.0}
	for id in tech_ids:
		var effects: Dictionary = sim.data.get_item("tech", id).get("effects", {})
		for k in effects:
			out[k] += float(effects[k])
	return out


static func global_techs(sim: Simulation, researched: Array) -> Array:
	return researched.filter(func(id): return sim.data.get_item("tech", id).get("kind", "global") == "global")


static func model_techs(sim: Simulation, researched: Array) -> Array:
	return researched.filter(func(id): return sim.data.get_item("tech", id).get("kind", "global") == "model")


## Técnicas que o mundo já conhece numa data, com atraso em meses. Usado pelos
## rivais, que não têm árvore própria na Fase 1.
static func known_by(sim: Simulation, date: SimDate, lag_months: int) -> Array:
	var out := []
	var months := date.year * 12 + date.month - 1 - lag_months
	for t in sim.data.get_all("tech"):
		if int(t.unlock_year) * 12 <= months:
			out.append(t.id)
	return out
