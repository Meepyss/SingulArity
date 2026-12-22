class_name AutomationSystem
extends RefCounted
## Modelos do lab que assumem parte do trabalho das equipes. Números no bloco
## `automation` de `balance.json`; fases em `data/automation/fases.json`.
##
## `state.automation`: {model_id, compute_share, seen, teams: equipe -> {level, work}}
##   model_id: o "modelo da casa", que trabalha dentro do lab;
##   compute_share: fatia do compute reservada a ele (o resto se divide entre
##   treino e inferência, como antes);
##   level: autonomia da equipe (0 = só gente); work: parte do trabalho que o
##   modelo faz hoje;
##   seen: maior fase já anunciada ao jogador.
##
## Regras:
## - Produção da equipe = 1 / ((1 − a) + a / v): a parte que sobra para as
##   pessoas limita o resto (lei de Amdahl). `a` é `work`; `v`, a velocidade.
## - A equipe leva tempo para se adaptar: `work` sobe aos poucos até o alvo e
##   cai na hora se faltar compute ou o modelo mudar.
## - O modelo gasta tokens por pessoa da equipe. Modelo caro de servir pede
##   mais compute interno; sem compute, faz só uma parte.
## - Erros que passam pela revisão crescem com a parte do modelo e com a falta
##   de segurança dele: pesquisa dá certo menos vezes, modelos saem menos
##   seguros e produtos perdem qualidade.
## - Quem delega aprende menos.
## - Na equipe autônoma, cada estação de agentes (móvel do campus) soma postos
##   que trabalham como mais gente na equipe. Uma pessoa acompanha até `span`
##   postos, no ritmo de quem confere. Posto sem ninguém por perto não espera:
##   rende a velocidade cheia do modelo, gasta mais compute, erra mais e abre
##   mais lacuna. É assim que uma equipe funciona vazia.
##
## A lacuna de segurança e a revisão ficam em AuditSystem.
##
## Por quê: contratar era o único jeito de crescer. Agora o próprio modelo é
## uma ferramenta do lab, e guardar o melhor para uso interno é uma escolha.

## Equipes que podem ter autonomia. A de Segurança fica de fora: é ela que
## confere o trabalho dos modelos.
const TEAMS := ["research", "training", "product"]
const AGENTS_FOCUS := "agentes"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.automation


static func ensure_state(sim: Simulation) -> void:
	var a := sim.state.automation
	a.merge({"model_id": "", "compute_share": 0.0, "seen": 0, "teams": {}, "gap": 0.0, "audit": {}, "last_incident": "", "loop": {"on": false, "waiting": "", "blind": 0}, "pact": {}})
	for id in TEAMS:
		if not a.teams.has(id):
			a.teams[id] = {"level": 0, "work": 0.0}


# --- Fases ------------------------------------------------------------------------

## Da menor autonomia para a maior.
static func phases(sim: Simulation) -> Array:
	var list := sim.data.get_all("automation_phase")
	list.sort_custom(func(a, b): return a.level < b.level)
	return list


## {} na autonomia 0.
static func phase(sim: Simulation, level: int) -> Dictionary:
	for p in phases(sim):
		if int(p.level) == level:
			return p
	return {}


## Antes do ano da primeira técnica não há o que decidir, e a interface esconde.
static func is_visible(sim: Simulation) -> bool:
	return phases(sim).any(func(p): return int(sim.data.get_item("tech", p.tech).unlock_year) <= sim.clock.date.year)


static func level_of(sim: Simulation, team: String) -> int:
	return int(sim.state.automation.teams.get(team, {}).get("level", 0))


## Capacidade que o modelo da casa precisa para a fase nesta equipe. Código se
## confere sozinho, então o treino automatiza antes da pesquisa.
static func capability_for(sim: Simulation, team: String, p: Dictionary) -> float:
	return float(p.min_capability) + float(cfg(sim).team_capability_offset[team])


static func model(sim: Simulation) -> Dictionary:
	return sim.state.get_model(str(sim.state.automation.model_id))


## Modelos que podem trabalhar no lab: qualquer um já avaliado, lançado ou não.
static func usable_models(sim: Simulation) -> Array:
	return sim.state.models.filter(func(m): return m.launched or ModelSystem.stage(m) == "pronto")


static func level_block_reason(sim: Simulation, team: String, level: int, m: Dictionary = model(sim)) -> String:
	if level == 0:
		return ""
	var p := phase(sim, level)
	if p.is_empty():
		return "Fase de autonomia inválida."
	if LoopSystem.pact_active(sim) and level > int(LoopSystem.cfg(sim).pact_max_level):
		return "O pacto de ritmo não deixa passar de %s." % phase(sim, int(LoopSystem.cfg(sim).pact_max_level)).name
	if not str(p.tech) in sim.state.researched:
		return "Falta pesquisar %s." % sim.data.get_item("tech", p.tech).name
	if m.is_empty():
		return "Escolha o modelo da casa antes."
	if float(m.capability) < capability_for(sim, team, p):
		return "O modelo da casa precisa de capacidade %d nesta equipe. O %s tem %d." % [int(capability_for(sim, team, p)), m.name, int(m.capability)]
	return ""


static func max_level(sim: Simulation, team: String, m: Dictionary = model(sim)) -> int:
	var best := 0
	for p in phases(sim):
		if level_block_reason(sim, team, int(p.level), m) == "":
			best = int(p.level)
	return best


# --- Ações do jogador -------------------------------------------------------------

## model_id vazio dispensa o modelo, e todas as equipes voltam a ser só gente.
static func set_model(sim: Simulation, model_id: String) -> String:
	if model_id != "" and not usable_models(sim).any(func(m): return m.id == model_id):
		return "Só um modelo já avaliado pode trabalhar no lab."
	var a := sim.state.automation
	a.model_id = model_id
	for team in TEAMS:
		a.teams[team].level = mini(level_of(sim, team), max_level(sim, team))
	_settle(sim)
	return ""


static func set_level(sim: Simulation, team: String, level: int) -> String:
	if not team in TEAMS:
		return "Equipe inválida."
	var why := level_block_reason(sim, team, level)
	if why != "":
		return why
	sim.state.automation.teams[team].level = level
	_settle(sim)
	return ""


static func set_compute_share(sim: Simulation, share: float) -> String:
	sim.state.automation.compute_share = clampf(share, 0.0, float(cfg(sim).max_compute_share))
	_settle(sim)
	return ""


# --- Compute interno --------------------------------------------------------------

## PFLOPS que uma equipe pede na autonomia dada, com o modelo da casa.
static func team_need(sim: Simulation, team: String, level: int) -> float:
	return _busy_seats(sim, team, level) * seat_need(sim, level)


## PFLOPS de cada pessoa ou posto na autonomia dada.
static func seat_need(sim: Simulation, level: int) -> float:
	var m := model(sim)
	var p := phase(sim, level)
	if m.is_empty() or p.is_empty():
		return 0.0
	return float(p.tokens_m) * maxf(float(m.inference_cost), 0.01) / float(sim.cfg.market.tokens_m_per_pflops_month)


static func compute_need(sim: Simulation) -> float:
	return TEAMS.reduce(func(acc, team): return acc + team_need(sim, team, level_of(sim, team)), 0.0)


## Fatia que cobre todo o pedido, no passo do controle da interface.
static func share_needed(sim: Simulation) -> float:
	var total := ComputeSystem.total_pflops(sim)
	if total <= 0.0:
		return 0.0
	return clampf(ceilf(compute_need(sim) / total * 100.0) / 100.0, 0.0, float(cfg(sim).max_compute_share))


## Parte do pedido que o compute interno atende (0 a 1).
static func coverage(sim: Simulation) -> float:
	var need := compute_need(sim)
	return clampf(ComputeSystem.internal_pflops(sim) / need, 0.0, 1.0) if need > 0.0 else 1.0


# --- Efeitos ----------------------------------------------------------------------

static func target_work(sim: Simulation, team: String) -> float:
	return float(phase(sim, level_of(sim, team)).get("share", 0.0)) * coverage(sim)


## Parte do trabalho que o modelo faz hoje. Faltou compute hoje, cai hoje.
static func work_of(sim: Simulation, team: String) -> float:
	return minf(float(sim.state.automation.teams.get(team, {}).get("work", 0.0)), target_work(sim, team)) if sim.state.automation.has("teams") else 0.0


## Quanto o modelo é mais rápido que gente. Um modelo melhor que o mínimo e o
## foco certo ajudam, até um teto.
static func speed_of(sim: Simulation, team: String, level: int) -> float:
	var p := phase(sim, level)
	var m := model(sim)
	if p.is_empty() or m.is_empty():
		return 1.0
	var better := minf(float(m.capability) / capability_for(sim, team, p), float(cfg(sim).capability_speed_max))
	var focus := float(cfg(sim).focus_speed.get(str(m.get("focus", "")), {}).get(team, 1.0))
	if str(m.get("focus", "")) == AGENTS_FOCUS and level >= int(cfg(sim).agents_focus_from):
		focus = float(cfg(sim).agents_focus_speed)
	return float(p.speed) * better * focus


static func amdahl(work: float, speed: float) -> float:
	return 1.0 / ((1.0 - work) + work / maxf(speed, 0.01))


## Multiplicador de produção da equipe. Entra depois dos tetos de treino e de
## produto, senão equipe grande não ganharia nada.
static func output_mult(sim: Simulation, team: String) -> float:
	var level := level_of(sim, team)
	return _mult(sim, team, level, work_of(sim, team))


## Média entre quem espera uma pessoa conferir e os postos sozinhos. Posto sem
## compute, ou que a equipe ainda não adaptou, não entra na média.
static func _mult(sim: Simulation, team: String, level: int, work: float) -> float:
	if work <= 0.0:
		return 1.0
	var speed := speed_of(sim, team, level)
	var active := work / float(phase(sim, level).share)
	var lone := alone(sim, team, level) * active
	var seats := PeopleSystem.team(sim, team).size() + agents(sim, team, level) * active
	return lerpf(amdahl(work, speed), speed, lone / seats if seats > 0.0 else 0.0)


## Quanto da fase escolhida a equipe já delegou (0 a 1).
static func delegated(sim: Simulation, team: String) -> float:
	var p := phase(sim, level_of(sim, team))
	return work_of(sim, team) / float(p.share) if not p.is_empty() else 0.0


## Pontos perdidos por erros do modelo que passam pela revisão.
static func error_points(sim: Simulation, team: String) -> float:
	var p := phase(sim, level_of(sim, team))
	var work := work_of(sim, team)
	if p.is_empty() or work <= 0.0:
		return 0.0
	return float(p.error) * delegated(sim, team) * alone_mult(sim, team, "alone_error") * (1.0 - AuditSystem.real_safety(model(sim)) / 100.0) * AuditSystem.error_mult(sim)


## Variação do aprendizado e da moral, na proporção do que já foi delegado.
static func side_effect(sim: Simulation, team: String, key: String) -> float:
	var p := phase(sim, level_of(sim, team))
	return float(p[key]) * delegated(sim, team) if not p.is_empty() else 0.0


## Produção e erros que a equipe teria já adaptada: {mult, need, error}.
static func forecast(sim: Simulation, team: String, level: int) -> Dictionary:
	var p := phase(sim, level)
	if p.is_empty() or model(sim).is_empty():
		return {"mult": 1.0, "need": 0.0, "error": 0.0}
	return {"mult": _mult(sim, team, level, float(p.share)), "need": team_need(sim, team, level),
		"error": float(p.error) * (1.0 + float(cfg(sim).alone_error) * alone_share(sim, team, level)) * (1.0 - AuditSystem.safety_range(sim, model(sim))[0] / 100.0) * AuditSystem.error_mult(sim)}


# --- Estações de agentes ------------------------------------------------------------

## Postos das estações ligadas a uma equipe, trabalhando ou não.
static func posts(sim: Simulation, team: String) -> int:
	var total := 0
	for it in sim.state.campus.get("items", []):
		if it.get("team", "") == team:
			total += int(CampusSystem.def_of(sim, it).get("agents", 0))
	return total


## A autonomia dada aceita estações?
static func uses_stations(sim: Simulation, level: int) -> bool:
	return bool(phase(sim, level).get("stations", false))


## Postos que a equipe usa na autonomia dada.
static func agents(sim: Simulation, team: String, level: int) -> int:
	return posts(sim, team) if uses_stations(sim, level) else 0


## Postos que trabalham hoje, em pessoas equivalentes: sem compute ou no começo
## da adaptação, só uma parte deles.
static func units(sim: Simulation, team: String) -> float:
	var n := agents(sim, team, level_of(sim, team))
	return n * delegated(sim, team) if n > 0 else 0.0


## Postos que ninguém da equipe consegue acompanhar.
static func alone(sim: Simulation, team: String, level: int) -> int:
	return maxi(0, agents(sim, team, level) - PeopleSystem.team(sim, team).size() * int(cfg(sim).span))


## Parte da equipe (gente e postos) que trabalha sem ninguém por perto (0 a 1).
static func alone_share(sim: Simulation, team: String, level: int) -> float:
	var n := alone(sim, team, level)
	return float(n) / (PeopleSystem.team(sim, team).size() + agents(sim, team, level)) if n > 0 else 0.0


## Quanto os postos sozinhos aumentam erros ou lacuna (`key` em balance.json).
static func alone_mult(sim: Simulation, team: String, key: String) -> float:
	return 1.0 + float(cfg(sim)[key]) * alone_share(sim, team, level_of(sim, team))


## Gente e postos que pedem compute. Posto sozinho trabalha sem parar.
static func _busy_seats(sim: Simulation, team: String, level: int) -> float:
	return PeopleSystem.team(sim, team).size() + agents(sim, team, level) \
		+ alone(sim, team, level) * (float(cfg(sim).alone_tokens) - 1.0)


## Alguém trabalha nesta equipe hoje, gente ou agente?
static func staffed(sim: Simulation, team: String) -> bool:
	return not PeopleSystem.available(sim, team).is_empty() or units(sim, team) > 0.0


## Equipe que funciona sem ninguém.
static func is_unmanned(sim: Simulation, team: String) -> bool:
	return PeopleSystem.team(sim, team).is_empty() and units(sim, team) > 0.0


# --- Tempo ------------------------------------------------------------------------

## O que baixou vale na hora; o que subiu espera a adaptação do dia.
static func _settle(sim: Simulation) -> void:
	for team in TEAMS:
		sim.state.automation.teams[team].work = work_of(sim, team)


static func tick_day(sim: Simulation) -> void:
	for team in TEAMS:
		var target := target_work(sim, team)
		var step := float(cfg(sim).adapt_per_month) / 30.0
		sim.state.automation.teams[team].work = minf(target, float(sim.state.automation.teams[team].work) + step)


## Avisa uma vez quando algum modelo do lab alcança uma fase nova.
static func tick_month(sim: Simulation) -> void:
	var best := 0
	for m in usable_models(sim):
		for team in TEAMS:
			best = maxi(best, max_level(sim, team, m))
	if best <= int(sim.state.automation.seen):
		return
	sim.state.automation.seen = best
	var p := phase(sim, best)
	sim.notify("Autonomia nova: %s. %s Escolha o modelo da casa na aba Pessoas." % [p.name, p.description], "success", true)
