class_name PeopleSystem
extends RefCounted
## Candidatos, contratação, demissão, equipes e moral.
##
## Todas as funções são estáticas e recebem a Simulation. Assim os sistemas não
## guardam referência para a simulação (evita ciclo de RefCounted, que vazaria
## memória) e cada regra fica testável sozinha.

const SKILLS := ["research", "engineering", "data", "safety"]
const SKILL_NAMES := {"research": "Pesquisa", "engineering": "Engenharia", "data": "Dados", "safety": "Segurança"}
const TEAMS := ["", "research", "training", "product", "safety"]
const TEAM_NAMES := {"": "Sem equipe", "research": "Pesquisa", "training": "Treino", "product": "Produto", "safety": "Segurança"}


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.people


# --- Candidatos -------------------------------------------------------------

## Abre as vagas do lab ou troca a área pedida ("" = qualquer uma). A partida
## começa sem vaga e sem candidato: é a primeira decisão do jogador. Na abertura
## os candidatos chegam na hora; depois, a troca vale na próxima leva, senão
## daria para sortear a lista até vir uma estrela.
static func open_jobs(sim: Simulation, area: String) -> String:
	if area != "" and not area in SKILLS:
		return "Área inválida."
	var first := sim.state.jobs.is_empty()
	sim.state.jobs = {"area": area, "since": sim.clock.date.to_iso() if first else str(sim.state.jobs.since)}
	if first:
		refresh_candidates(sim)
	return ""


static func jobs_open(sim: Simulation) -> bool:
	return not sim.state.jobs.is_empty()


static func refresh_candidates(sim: Simulation) -> void:
	var s := sim.state
	# Quem chegou por uma história fica o prazo dele, senão some na virada do mês.
	var hoje := sim.clock.date.to_iso()
	s.candidates.assign(s.candidates.filter(func(c): return str(c.get("stays_until", "")) >= hoje))
	if s.jobs.is_empty():
		return
	for i in int(cfg(sim).candidate_pool_size):
		s.candidates.append(generate_candidate(sim))


static func generate_candidate(sim: Simulation) -> Dictionary:
	var rng := sim.rng.stream("people")
	var names: Dictionary = sim.data.get_config("names")
	var first: Array = names.get("first", ["Pessoa"])
	var last: Array = names.get("last", ["Silva"])
	var traits := sim.data.get_all("trait")

	var specialty: String = SKILLS[rng.randi_range(0, SKILLS.size() - 1)]
	# Só sorteia de novo com uma área pedida: sem ela, a seed repete a lista de sempre.
	var wanted := str(sim.state.jobs.get("area", ""))
	if wanted != "" and rng.randf() < float(cfg(sim).job_area_share):
		specialty = wanted
	var star := rng.randf() < float(cfg(sim).star_chance) * talent_mult(sim)
	var skills := {}
	for k in SKILLS:
		if k == specialty:
			# Média de dois sorteios: concentra perto de 65 e deixa os extremos raros.
			skills[k] = rng.randi_range(88, 100) if star else int((rng.randi_range(35, 95) + rng.randi_range(35, 95)) / 2.0)
		else:
			skills[k] = rng.randi_range(10, 55)
	var trait_id: String = traits[rng.randi_range(0, traits.size() - 1)].id if not traits.is_empty() else ""
	var person := {
		"id": sim.state.new_id("p"),
		"name": "%s %s" % [first[rng.randi_range(0, first.size() - 1)], last[rng.randi_range(0, last.size() - 1)]],
		"specialty": specialty,
		"skills": skills,
		"trait": trait_id,
		"star": star,
		"team": "",
		"morale": float(cfg(sim).morale_start),
		"hired": "",
	}
	var ask := float(get_trait(sim, person).get("salary_ask", 1.0)) * rng.randf_range(0.92, 1.1)
	person["salary"] = int(roundf(market_salary(sim, person) * ask / 100.0) * 100)
	# Área de pesquisa de interesse: sorteada por último para não mudar os
	# outros sorteios do candidato.
	var areas := sim.data.get_all("research_area")
	person["research_area"] = areas[rng.randi_range(0, areas.size() - 1)].id if not areas.is_empty() else ""
	IntelSystem.maybe_ex_rival(sim, person)
	TalentSystem.assign_perk(sim, person)
	TeamSystem.assign_profile(sim, person)
	return person


## Salário de mercado: pesa mais a melhor habilidade (especialistas valem mais)
## e sobe com a inflação de salários a cada ano.
## Fase 2: multiplicador da chance de candidato estrela, somando reputação
## científica, filosofia, papers recentes e ecossistema aberto.
static func talent_mult(sim: Simulation) -> float:
	return maxf(0.0, ReputationSystem.talent_mult(sim) * IdentitySystem.modifier(sim, "talent") * TalentSystem.modifier(sim, "talent") * FounderSystem.mult(sim, "talent") * (1.0 + OpennessSystem.talent_bonus(sim)) * SpotlightSystem.talent_mult(sim))


static func market_salary(sim: Simulation, person: Dictionary) -> int:
	var c := cfg(sim)
	var best := 0.0
	var total := 0.0
	for k in SKILLS:
		best = maxf(best, person.skills[k])
		total += person.skills[k]
	var value := 0.6 * best + 0.4 * total / SKILLS.size()
	var years := sim.clock.date.year - sim.clock.start_date.year
	var inflation := pow(1.0 + float(c.salary_inflation_per_year), years)
	return int(roundf((float(c.salary_base) + float(c.salary_per_skill_point) * value) * inflation))


static func get_trait(sim: Simulation, person: Dictionary) -> Dictionary:
	return sim.data.get_item("trait", person.get("trait", ""))


# --- Ações do jogador -------------------------------------------------------

static func hire(sim: Simulation, candidate_id: String, team: String = "") -> String:
	var s := sim.state
	var c := s.find_by_id(s.candidates, candidate_id)
	if c.is_empty():
		return "Candidato não encontrado."
	if not team in TEAMS:
		return "Equipe inválida."
	s.candidates.erase(c)
	c.team = team
	c.hired = sim.clock.date.to_iso()
	s.employees.append(c)
	IntelSystem.on_hire(sim, c)
	FounderSystem.gain_xp(sim, "lideranca", "hire")
	return ""


static func fire(sim: Simulation, employee_id: String) -> String:
	var s := sim.state
	var e := s.find_by_id(s.employees, employee_id)
	if e.is_empty():
		return "Funcionário não encontrado."
	s.employees.erase(e)
	var hit := float(cfg(sim).morale_hit_on_fire) + AuditSystem.on_fire(sim, e.team, e.name)
	s.month_acc.severance += int(e.salary * float(cfg(sim).severance_months))
	# Demitir abala quem fica.
	for other in s.employees:
		other.morale = maxf(0.0, other.morale - hit)
	TeamSystem.on_leave(sim, e)
	return ""


static func assign(sim: Simulation, employee_id: String, team: String) -> String:
	var e := sim.state.find_by_id(sim.state.employees, employee_id)
	if e.is_empty():
		return "Funcionário não encontrado."
	if not team in TEAMS:
		return "Equipe inválida."
	e.team = team
	if team == "":
		e["project"] = ""
	return ""


static func set_salary(sim: Simulation, employee_id: String, salary: int) -> String:
	var e := sim.state.find_by_id(sim.state.employees, employee_id)
	if e.is_empty():
		return "Funcionário não encontrado."
	if salary < int(e.salary) * 0.5 or salary <= 0:
		return "Corte de mais de 50% não é permitido."
	e.salary = salary
	return ""


static func set_work_pace(sim: Simulation, pace: String) -> String:
	if not cfg(sim).work_paces.has(pace):
		return "Ritmo inválido."
	sim.state.work_pace = pace
	return ""


# --- Produtividade -----------------------------------------------------------

## Multiplicador de produção de uma pessoa: moral (0,6 a 1,2) × ritmo ×
## personalidade × local de trabalho (mesa e móveis, ver CampusSystem) ×
## trabalho em equipe (líder, foco e relações, ver TeamSystem).
static func productivity(sim: Simulation, person: Dictionary) -> float:
	var pace: Dictionary = cfg(sim).work_paces[sim.state.work_pace]
	var by_morale: float = 0.6 + 0.6 * person.morale / 100.0
	return by_morale * float(pace.productivity) * float(get_trait(sim, person).get("productivity", 1.0)) * float(person.get("workplace", 1.0)) * float(person.get("teamwork", 1.0))


static func team(sim: Simulation, team_id: String) -> Array:
	return sim.state.employees.filter(func(e): return e.team == team_id)


## Quem está de fato no trabalho da equipe, fora quem foi para um projeto.
static func available(sim: Simulation, team_id: String) -> Array:
	return sim.state.employees.filter(func(e): return e.team == team_id and e.get("project", "") == "")


static func total_salaries(sim: Simulation) -> int:
	var total := 0
	for e in sim.state.employees:
		total += int(e.salary)
	return total


# --- Mês ---------------------------------------------------------------------

## Tudo o que mexe no alvo de moral de uma pessoa, por motivo: [{id, text, value}].
## É a mesma lista que a ficha e os pensamentos mostram, para o jogador nunca ver um
## motivo que a regra não usa.
static func morale_parts(sim: Simulation, e: Dictionary) -> Array:
	var c := cfg(sim)
	var t := get_trait(sim, e)
	var expected := float(market_salary(sim, e))
	var pace_term := float(c.work_paces[sim.state.work_pace].morale)
	if pace_term < 0:
		pace_term *= float(t.get("pace_tolerance", 1.0))
	var out := [
		{"id": "salario", "text": "Salário", "value": clampf((e.salary / expected - 1.0) * 100.0 * float(t.get("salary_sensitivity", 1.0)), -30.0, 20.0)},
		{"id": "ritmo", "text": "Ritmo de trabalho", "value": pace_term},
		{"id": "sem_equipe", "text": "Sem equipe", "value": -float(c.unassigned_morale_penalty) if e.team == "" else 0.0},
		{"id": "personalidade", "text": "Personalidade", "value": float(t.get("morale_base", 0))},
		{"id": "cultura", "text": "Cultura do lab", "value": TalentSystem.morale_term(sim, e)},
	]
	out.append_array(CampusSystem.morale_parts(sim, e))
	out.append_array(TeamSystem.morale_parts(sim, e))
	out.append_array(StorySystem.morale_parts(sim, e))
	out.append({"id": "fundador", "text": "Fundador", "value": FounderSystem.bonus(sim, "morale")})
	return out.filter(func(x): return x.value != 0.0)


## Para onde a moral da pessoa caminha.
static func morale_target(sim: Simulation, e: Dictionary) -> float:
	return clampf(float(cfg(sim).morale_base) + morale_parts(sim, e).reduce(func(acc, x): return acc + x.value, 0.0), 0.0, 100.0)


## Moral anda 35% do caminho até o alvo a cada mês.
static func tick_month(sim: Simulation) -> void:
	var s := sim.state
	var c := cfg(sim)
	var rng := sim.rng.stream("people")
	var quitters := []
	for e in s.employees:
		e.morale = clampf(e.morale + (morale_target(sim, e) - e.morale) * float(c.morale_adjust_rate), 0.0, 100.0)
		var threshold := float(c.morale_quit_threshold)
		if e.morale < threshold and rng.randf() < (threshold - e.morale) / 100.0 + 0.05:
			quitters.append(e)
	for q in quitters:
		s.employees.erase(q)
		for o in s.poach_offers.filter(func(x): return x.employee_id == q.id):
			s.poach_offers.erase(o)
		sim.notify("%s pediu demissão (moral %d)." % [q.name, int(q.morale)], "warning")
		TeamSystem.on_leave(sim, q)
	refresh_candidates(sim)
