class_name AuditSystem
extends RefCounted
## Equipe de Segurança: revisa o trabalho dos modelos dentro do lab e audita
## modelos. Números no bloco `audit` de `balance.json`.
##
## `state.automation` ganha:
##   gap: lacuna do lab, em pontos de segurança que ninguém mediu;
##   audit: auditoria em andamento {model_id, done, needed} ({} = nenhuma);
##   last_incident: data do último incidente interno.
## Em cada modelo: gap (quanto a segurança real fica abaixo da medida; só a
## faixa aparece na tela) e audited (true depois de uma auditoria).
##
## Regras:
## - Cada equipe com autonomia pede revisão (`review` da fase por pessoa). A
##   Segurança cobre o que consegue, conforme habilidade, moral e cultura.
## - Da equipe mista em diante, trabalho sem revisão aumenta a lacuna do lab.
##   Revisão sobrando diminui.
## - Modelo novo nasce com a lacuna do lab e parte da lacuna do modelo da casa.
## - Mercado e investidores veem a segurança medida; incidentes usam a real.
## - Auditoria leva tempo, ocupa parte da revisão, mostra a segurança real e
##   corrige parte do problema.
##
## Por quê: a autonomia cobrava compute e erros visíveis, então bastava pagar.
## Com a lacuna, quem solta sem olhar parece seguro até o dia em que não é.


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.audit


# --- Segurança medida e real -------------------------------------------------------

static func gap_of(m: Dictionary) -> float:
	return float(m.get("gap", 0.0))


## A que os incidentes usam. A tela nunca mostra este número.
static func real_safety(m: Dictionary) -> float:
	return clampf(float(m.get("safety", 0.0)) - gap_of(m), 0.0, 100.0)


## O que o jogador sabe: [mínimo, máximo]. A largura anda em passos, para a
## faixa não entregar o valor exato.
static func safety_range(sim: Simulation, m: Dictionary) -> Array:
	var high := float(m.get("safety", 0.0))
	if gap_of(m) <= 0.0:
		return [high, high]
	var step := float(cfg(sim).range_step)
	return [maxf(0.0, high - (floorf(gap_of(m) / step) + 1.0) * step), high]


static func is_uncertain(m: Dictionary) -> bool:
	return gap_of(m) > 0.0


## Lacuna de um modelo que começa a treinar hoje.
static func gap_for_new_model(sim: Simulation) -> float:
	var inherited := gap_of(AutomationSystem.model(sim)) * float(cfg(sim).inherit) * AutomationSystem.work_of(sim, "training")
	return snappedf(minf(float(sim.state.automation.gap) + inherited, float(cfg(sim).gap_max)), 0.1)


# --- Revisão ----------------------------------------------------------------------

## Trabalho que a equipe de Segurança dá conta por mês, sem auditoria.
static func power(sim: Simulation) -> float:
	var total := 0.0
	for e in PeopleSystem.available(sim, "safety"):
		total += float(cfg(sim).power_per_person) * float(e.skills.safety) / 100.0 * PeopleSystem.productivity(sim, e)
	total *= 1.0 + CampusSystem.supervision(sim)
	return total * (1.0 + TalentSystem.culture_axis(sim) * float(cfg(sim).culture_swing))


## Parte da revisão que sobra enquanto uma auditoria corre.
static func capacity(sim: Simulation) -> float:
	var busy := float(cfg(sim).audit_share) if not current_audit(sim).is_empty() else 0.0
	return power(sim) * (1.0 - busy) * (1.0 + TeamSystem.focus_effect(sim, "safety", "review"))


static func need(sim: Simulation) -> float:
	return AutomationSystem.TEAMS.reduce(func(acc, t): return acc + team_need(sim, t), 0.0)


static func team_need(sim: Simulation, team: String) -> float:
	var p := AutomationSystem.phase(sim, AutomationSystem.level_of(sim, team))
	return _workers(sim, team) * float(p.review) * AutomationSystem.delegated(sim, team) if not p.is_empty() else 0.0


## Gente e postos de agentes: o trabalho dos dois passa pelo modelo.
static func _workers(sim: Simulation, team: String) -> int:
	return PeopleSystem.team(sim, team).size() + AutomationSystem.agents(sim, team, AutomationSystem.level_of(sim, team))


## Parte do trabalho dos modelos que alguém revisa (0 a 1).
static func coverage(sim: Simulation) -> float:
	var have := capacity(sim)
	var wanted := need(sim)
	if wanted <= 0.0:
		return 1.0 if have > 0.0 else 0.0
	return clampf(have / wanted, 0.0, 1.0)


## Quanto dos erros do modelo sobra depois da revisão.
static func error_mult(sim: Simulation) -> float:
	return 1.0 - float(cfg(sim).error_cut) * coverage(sim)


## Alguma equipe já deixa os modelos trabalharem sem supervisão próxima?
static func at_risk(sim: Simulation) -> bool:
	return _exposure(sim) > 0.0


## Média, entre as equipes, da lacuna que a fase abre por mês sem revisão.
## Equipe sem gente nem estação não conta: o modelo também não trabalha nela.
## Posto que ninguém acompanha abre mais.
static func _exposure(sim: Simulation) -> float:
	var total := 0.0
	for t in AutomationSystem.TEAMS:
		if _workers(sim, t) == 0:
			continue
		total += float(AutomationSystem.phase(sim, AutomationSystem.level_of(sim, t)).get("gap", 0.0)) * AutomationSystem.delegated(sim, t) \
			* AutomationSystem.alone_mult(sim, t, "alone_gap")
	return total / AutomationSystem.TEAMS.size()


## Quanto falta de segurança ao modelo da casa. Tem piso: nem nota 100 garante
## que um agente sem revisão fique dentro do que foi pedido.
static func _danger(sim: Simulation) -> float:
	return maxf(float(cfg(sim).min_danger), 1.0 - real_safety(AutomationSystem.model(sim)) / 100.0)


## Quanto a lacuna do lab muda por mês, com as equipes de hoje.
static func gap_change(sim: Simulation) -> float:
	var opened := _exposure(sim) * _danger(sim) * (1.0 - coverage(sim))
	return opened - maxf(0.0, capacity(sim) - need(sim)) * float(cfg(sim).gap_fix)


## Rodada de red teaming rende mais com a equipe de Segurança.
static func red_team_mult(sim: Simulation) -> float:
	return 1.0 + float(cfg(sim).red_team_bonus) * minf(1.0, power(sim))


# --- Auditoria ----------------------------------------------------------------------

static func current_audit(sim: Simulation) -> Dictionary:
	return sim.state.automation.get("audit", {})


static func audit_block_reason(sim: Simulation, model_id: String) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty():
		return "Modelo não encontrado."
	if not m.launched and ModelSystem.stage(m) != "pronto":
		return "%s ainda está %s." % [m.name, ModelSystem.stage_name(m)]
	if not current_audit(sim).is_empty():
		return "A equipe de Segurança já está numa auditoria."
	if not is_uncertain(m):
		return "A segurança de %s já é conhecida." % m.name
	if PeopleSystem.available(sim, "safety").is_empty():
		return "Coloque pelo menos uma pessoa na equipe de Segurança."
	return ""


static func start_audit(sim: Simulation, model_id: String) -> String:
	var why := audit_block_reason(sim, model_id)
	if why != "":
		return why
	sim.state.automation.audit = {"model_id": model_id, "done": 0.0, "needed": audit_work(sim, sim.state.get_model(model_id))}
	return ""


static func cancel_audit(sim: Simulation) -> String:
	if current_audit(sim).is_empty():
		return "Nenhuma auditoria em andamento."
	sim.state.automation.audit = {}
	return ""


## Trabalho de uma auditoria nova. Cada geração do laço é mais difícil de entender.
static func audit_work(sim: Simulation, m: Dictionary) -> float:
	return float(cfg(sim).audit_work) * (1.0 + float(LoopSystem.cfg(sim).audit_growth) * LoopSystem.generation_of(m))


## Interpretabilidade, protocolos de controle e verificação formal encurtam a
## auditoria.
static func _tech_speed(sim: Simulation) -> float:
	var total := 1.0
	for id in cfg(sim).audit_techs:
		if id in sim.state.researched:
			total += float(cfg(sim).audit_techs[id])
	return total


## Trabalho de auditoria por dia.
static func audit_speed(sim: Simulation) -> float:
	return power(sim) * float(cfg(sim).audit_share) * (1.0 + TeamSystem.focus_effect(sim, "safety", "audit")) * _tech_speed(sim) / 30.0


## Dias que faltam, ou os de uma auditoria nova (-1 = ninguém trabalhando nela).
static func audit_days(sim: Simulation, m: Dictionary = {}) -> int:
	var speed := audit_speed(sim)
	var a := current_audit(sim)
	var left := float(a.needed) - float(a.done) if not a.is_empty() else audit_work(sim, m)
	return ceili(left / speed) if speed > 0.0 else -1


static func tick_day(sim: Simulation) -> void:
	var a := current_audit(sim)
	if a.is_empty():
		return
	a.done = float(a.done) + audit_speed(sim)
	if float(a.done) < float(a.needed):
		return
	sim.state.automation.audit = {}
	var m := sim.state.get_model(str(a.model_id))
	if m.is_empty():
		return
	var found := gap_of(m)
	var fixed := snappedf(found * float(cfg(sim).audit_fix), 0.1)
	reveal(sim, m, fixed)
	sim.notify("Auditoria de %s concluída: a segurança real estava %s pontos abaixo da medida. A equipe corrigiu %s, e agora ela é %s." % [
		m.name, Simulation.fmt(found), Simulation.fmt(fixed), Simulation.fmt(m.safety)], "success" if found < float(cfg(sim).suspicious_gap) else "warning", true)


## A segurança medida passa a ser a real, mais o que foi corrigido, também no
## leaderboard, que guarda uma cópia da nota.
static func reveal(sim: Simulation, m: Dictionary, fixed: float = 0.0) -> void:
	m.safety = snappedf(minf(100.0, real_safety(m) + fixed), 0.1)
	m.gap = 0.0
	m.audited = true
	for entry in sim.state.leaderboard:
		if entry.id == m.id:
			entry.safety = m.safety


# --- Mês --------------------------------------------------------------------------

static func tick_month(sim: Simulation) -> void:
	var a := sim.state.automation
	a.gap = clampf(float(a.gap) + gap_change(sim), 0.0, float(cfg(sim).gap_max))


## Sinal que aparece antes da crise, na avaliação do modelo. Alguém precisa
## olhar os testes: sem gente no treino nem na Segurança, ninguém repara.
static func on_evaluated(sim: Simulation, m: Dictionary) -> void:
	if PeopleSystem.available(sim, "training").is_empty() and PeopleSystem.available(sim, "safety").is_empty():
		return
	if gap_of(m) >= float(cfg(sim).suspicious_gap):
		sim.notify("Os testes de segurança de %s saíram bons demais. Pode ser que ele tenha percebido que estava sendo testado. Uma auditoria mostra a segurança real." % m.name, "warning", true)


## Demitir quem o modelo substituiu pega mal com quem fica e fora do lab.
## Devolve os pontos de moral a mais que os colegas perdem.
static func on_fire(sim: Simulation, team: String, person_name: String) -> float:
	if not replaced(sim, team):
		return 0.0
	WorldSystem.apply_effects(sim, cfg(sim).replaced_effects, "Demissão de %s, substituído por modelos" % person_name)
	return float(cfg(sim).replaced_morale)


## Quem sai desta equipe hoje conta como substituído por um modelo?
static func replaced(sim: Simulation, team: String) -> bool:
	return team in AutomationSystem.TEAMS and AutomationSystem.level_of(sim, team) >= int(cfg(sim).replaced_from_level) \
		and AutomationSystem.work_of(sim, team) > 0.0


# --- Incidentes internos ----------------------------------------------------------

static func internal_chance(sim: Simulation) -> float:
	return float(cfg(sim).internal_chance) * _exposure(sim) * _danger(sim) * (1.0 - float(cfg(sim).incident_cut) * coverage(sim))


## O que uma resposta a incidente interno muda dentro do lab.
static func apply_response(sim: Simulation, r: Dictionary) -> Array:
	var parts := []
	if r.has("max_autonomy"):
		for t in AutomationSystem.TEAMS:
			if AutomationSystem.level_of(sim, t) > int(r.max_autonomy):
				AutomationSystem.set_level(sim, t, int(r.max_autonomy))
		parts.append("autonomia das equipes limitada a %s" % AutomationSystem.phase(sim, int(r.max_autonomy)).get("name", "só gente"))
	if r.has("gap_cut"):
		sim.state.automation.gap = float(sim.state.automation.gap) * (1.0 - float(r.gap_cut))
		parts.append("lacuna do lab %d%% menor" % int(roundf(100.0 * float(r.gap_cut))))
	return parts
