class_name ResearchSystem
extends RefCounted
## Árvore de tecnologia: pontos de pesquisa por dia, fila de prioridades e
## efeitos das técnicas.
##
## Técnicas "global" valem para todo modelo assim que pesquisadas. Técnicas
## "model" precisam ser escolhidas na spec de cada modelo e quase sempre trazem
## um custo junto (treino mais caro, inferência mais cara, menos capacidade).


## LOCKED_BRANCH (Fase 2): a técnica é de um ramo exclusivo fechado pela
## escolha do ramo rival. LOCKED_AREA: falta nível na área da técnica.
## Novos estados entram no fim para não mudar os valores dos outros.
enum Status { DONE, RESEARCHING, AVAILABLE, LOCKED_PREREQ, LOCKED_YEAR, LOCKED_BRANCH, LOCKED_AREA }


## Pesquisa em profundidade
##
## - Cada técnica pertence a uma área (o campo "category") e tem um nível
##   ("tier", 1 a 5). Para começar uma técnica de nível N a área precisa estar
##   no nível N-1. O nível da área sai da experiência: o custo base das
##   técnicas concluídas nela, mais o bônus das descobertas.
## - Cada técnica é um projeto com incerteza: ao chegar no custo, um sorteio
##   decide se deu certo. Se falhar, metade do progresso fica e a próxima
##   tentativa tem mais chance. Se der muito certo, é uma descoberta: mais
##   experiência na área e holofote.
## - Pesquisadores rendem mais na área de interesse deles, e uma estrela da
##   área conta como um nível a mais para destravar técnicas.


static func rcfg(sim: Simulation) -> Dictionary:
	return sim.cfg.research


static func area_of(sim: Simulation, tech_id: String) -> String:
	return str(sim.data.get_item("tech", tech_id).get("category", ""))


static func tier_of(t: Dictionary) -> int:
	return clampi(int(t.get("tier", 1)), 1, 5)


## Nível da área pela experiência acumulada (0 a 5).
static func area_level(sim: Simulation, area: String) -> int:
	var xp := float(sim.state.area_xp.get(area, 0.0))
	var level := 0
	for threshold in rcfg(sim).area_level_xp:
		if xp >= float(threshold):
			level += 1
	return level


## Experiência que falta para o próximo nível (0 no nível máximo).
static func next_level_xp(sim: Simulation, area: String) -> float:
	var level := area_level(sim, area)
	var thresholds: Array = rcfg(sim).area_level_xp
	if level >= thresholds.size():
		return 0.0
	return float(thresholds[level])


## Nível que conta para destravar técnicas: o da área, mais um se houver uma
## estrela dessa área na equipe de pesquisa.
static func effective_area_level(sim: Simulation, area: String) -> int:
	var level := area_level(sim, area)
	for e in PeopleSystem.available(sim, "research"):
		if e.get("star", false) and e.get("research_area", "") == area:
			return mini(level + int(rcfg(sim).star_opens_area), 5)
	return level


static func required_level(t: Dictionary) -> int:
	return tier_of(t) - 1


static func _area_ok(sim: Simulation, t: Dictionary) -> bool:
	return effective_area_level(sim, str(t.get("category", ""))) >= required_level(t)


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
	if not _area_ok(sim, t):
		return Status.LOCKED_AREA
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
	return _area_ok(sim, t)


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


## Pontos por dia da equipe de pesquisa. Quem é da área da técnica em foco
## rende mais. `area` vazio: a área da pesquisa atual.
static func points_per_day(sim: Simulation, area: String = "") -> float:
	if area == "":
		var target := current_target(sim)
		area = area_of(sim, target) if target != "" else ""
	var split := _points_split(sim, area)
	return split.total


## Fração dos pontos que vem de pesquisadores da área (0 a 1).
static func area_fit(sim: Simulation, area: String) -> float:
	var split := _points_split(sim, area)
	return split.matched / split.total if split.total > 0.0 else 0.0


static func _points_split(sim: Simulation, area: String) -> Dictionary:
	var per_person := float(rcfg(sim).points_per_person_day)
	var bonus := float(rcfg(sim).area_match_bonus)
	var total := AutomationSystem.units(sim, "research") * per_person * float(AutomationSystem.cfg(sim).agent_skill) / 100.0
	var matched := 0.0
	for e in PeopleSystem.available(sim, "research"):
		var t := PeopleSystem.get_trait(sim, e)
		var skill: float = (0.7 * e.skills.research + 0.3 * e.skills.data) / 100.0
		var p: float = per_person * skill * PeopleSystem.productivity(sim, e) * (1.0 + float(t.get("research_bonus", 0.0)))
		if area != "" and e.get("research_area", "") == area:
			p *= 1.0 + bonus
			matched += p
		total += p
	var mult := IdentitySystem.modifier(sim, "research_speed") * TalentSystem.modifier(sim, "research_speed") * FounderSystem.mult(sim, "research_speed") * IntelSystem.research_mult(sim) * AutomationSystem.output_mult(sim, "research")
	return {"total": total * mult, "matched": matched * mult}


## Custo base: o do arquivo vezes o multiplicador global de pesquisa.
static func base_cost(sim: Simulation, tech_id: String) -> float:
	return float(sim.data.get_item("tech", tech_id).research_cost) * float(rcfg(sim).get("cost_mult", 1.0))


## Custo efetivo de uma técnica: base × filosofia × atraso de ramo exclusivo.
static func cost_of(sim: Simulation, tech_id: String) -> float:
	return base_cost(sim, tech_id) * IdentitySystem.research_cost_mult(sim, tech_id) \
		* RivalSystem.research_discount(sim, tech_id)


## Risco do projeto: o do arquivo ou o padrão do nível.
static func risk_of(sim: Simulation, tech_id: String) -> float:
	var t := sim.data.get_item("tech", tech_id)
	if t.has("risk"):
		return float(t.risk)
	var risks: Array = rcfg(sim).tier_risk
	return float(risks[mini(tier_of(t) - 1, risks.size() - 1)])


## Chance de a tentativa dar certo ao chegar no custo.
static func success_chance(sim: Simulation, tech_id: String) -> float:
	var c := rcfg(sim)
	var t := sim.data.get_item("tech", tech_id)
	var area := str(t.get("category", ""))
	var above := maxi(effective_area_level(sim, area) - required_level(t), 0)
	var chance := 1.0 - risk_of(sim, tech_id) + float(c.success_per_level_above) * above \
		+ float(c.success_fit_bonus) * area_fit(sim, area) \
		+ float(c.retry_bonus) * int(sim.state.research_attempts.get(tech_id, 0)) \
		+ TeamSystem.focus_effect(sim, "research", "success") \
		+ FounderSystem.bonus(sim, "research_success") \
		- AutomationSystem.error_points(sim, "research") / 100.0
	return clampf(chance, float(c.success_min), float(c.success_max))


## Chance de descoberta quando dá certo.
static func breakthrough_chance(sim: Simulation, tech_id: String) -> float:
	var c := rcfg(sim)
	return clampf(float(c.breakthrough_base) + float(c.breakthrough_fit_bonus) * area_fit(sim, area_of(sim, tech_id)) \
		+ TeamSystem.focus_effect(sim, "research", "breakthrough"), 0.0, 1.0)


static func tick_day(sim: Simulation) -> void:
	var s := sim.state
	var target := current_target(sim)
	var points := points_per_day(sim)
	s.research_points_month += points
	# Sobra de pontos passa para o próximo da fila no mesmo dia.
	while points > 0.0:
		if target == "":
			return
		IdentitySystem.on_research_started(sim, target)
		var progress: float = s.research_progress.get(target, 0.0) + points
		var cost := cost_of(sim, target)
		if progress < cost:
			s.research_progress[target] = progress
			return
		points = progress - cost
		if not _attempt(sim, target, cost):
			return
		target = current_target(sim)
		if target == "" and AutomationSystem.staffed(sim, "research"):
			sim.notify("A fila de pesquisa está vazia: a equipe de pesquisa está parada.", "warning")


## Sorteia o resultado do projeto ao chegar no custo. Falha: guarda parte do
## progresso e a próxima tentativa tem mais chance. Devolve true se concluiu.
static func _attempt(sim: Simulation, tech_id: String, cost: float) -> bool:
	var s := sim.state
	var c := rcfg(sim)
	var t := sim.data.get_item("tech", tech_id)
	var rng := sim.rng.stream("research")
	var chance := success_chance(sim, tech_id)
	if rng.randf() >= chance:
		s.research_progress[tech_id] = cost * float(c.fail_keep)
		s.research_attempts[tech_id] = int(s.research_attempts.get(tech_id, 0)) + 1
		sim.notify("Pesquisa de %s não deu certo desta vez. %d%% do progresso ficou; a próxima tentativa tem mais chance." % [t.name, int(100 * float(c.fail_keep))], "warning")
		return false
	complete(sim, tech_id, rng.randf() < breakthrough_chance(sim, tech_id))
	return true


## Técnica pronta: experiência da área, fila e avisos.
static func complete(sim: Simulation, tech_id: String, breakthrough: bool) -> void:
	var s := sim.state
	var c := rcfg(sim)
	var t := sim.data.get_item("tech", tech_id)
	var area := str(t.get("category", ""))
	var level_before := area_level(sim, area)
	var xp := float(t.research_cost)
	if breakthrough:
		xp *= 1.0 + float(c.breakthrough_xp_share)
	s.area_xp[area] = float(s.area_xp.get(area, 0.0)) + xp
	s.research_progress.erase(tech_id)
	s.research_attempts.erase(tech_id)
	s.research_queue.erase(tech_id)
	s.researched.append(tech_id)
	FounderSystem.gain_xp(sim, "pesquisa", "tech")
	if breakthrough:
		SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, float(c.breakthrough_spotlight), "descoberta")
		sim.notify("Descoberta em %s: a equipe foi além do esperado. Mais experiência na área e holofote." % t.name, "success")
	else:
		sim.notify("Pesquisa concluída: %s." % t.name, "info")
	var level_after := area_level(sim, area)
	if level_after > level_before:
		# Com fila andando não há o que decidir agora: avisa sem parar o relógio.
		sim.notify("%s chegou ao nível %d: técnicas mais profundas da área podem ser pesquisadas." % [area_name(sim, area), level_after], "success", current_target(sim) == "")


static func area_name(sim: Simulation, area: String) -> String:
	return str(sim.data.get_item("research_area", area).get("name", area))


## Saves antigos: refaz a experiência das áreas a partir do que já foi
## pesquisado e dá uma área de interesse a quem não tem.
static func ensure_state(sim: Simulation, rebuild_xp: bool = false) -> void:
	var s := sim.state
	if rebuild_xp:
		s.area_xp.clear()
		for id in s.researched:
			var t := sim.data.get_item("tech", id)
			var area := str(t.get("category", ""))
			s.area_xp[area] = float(s.area_xp.get(area, 0.0)) + float(t.get("research_cost", 0.0))
	var areas := sim.data.get_all("research_area")
	if areas.is_empty():
		return
	for list in [s.employees, s.candidates]:
		for i in list.size():
			if not list[i].has("research_area"):
				list[i]["research_area"] = areas[i % areas.size()].id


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


## Técnicas que o mundo já conhece numa data, com atraso em meses (mais um
## atraso por nível da técnica). Usado pelos
## rivais, que não têm árvore própria na Fase 1.
static func known_by(sim: Simulation, date: SimDate, lag_months: int) -> Array:
	var out := []
	var months := date.year * 12 + date.month - 1 - lag_months
	var per_tier := int(rcfg(sim).get("rival_months_per_tier", 0))
	for t in sim.data.get_all("tech"):
		# Técnicas mais profundas levam mais tempo para virar conhecimento comum.
		if int(t.unlock_year) * 12 + per_tier * (tier_of(t) - 1) <= months:
			out.append(t.id)
	return out
