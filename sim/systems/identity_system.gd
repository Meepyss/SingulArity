class_name IdentitySystem
extends RefCounted
## Identidade do lab: filosofia e ramos exclusivos da árvore de pesquisa.
##
## Filosofia: escolhida no início ou no meio da partida. Cada uma traz
## modificadores (bônus e custos) e restrições, tudo em
## data/strategy/filosofias.json. Começar sem filosofia é permitido: nenhum
## bônus, nenhuma restrição.
## Trocar depois custa reputação nos três eixos e moral da equipe, e só pode de
## novo depois de `switch_cooldown_months`. Por quê: sem custo, o jogador
## trocaria de filosofia a cada decisão e ela deixaria de ser identidade.
##
## Ramos exclusivos: pares de ramos (data/strategy/ramos_exclusivos.json). O
## primeiro ponto de pesquisa gasto numa técnica de um ramo escolhe o ramo.
## O ramo rival fica mais caro ("delay") ou fechado de vez ("lock").


static func current(sim: Simulation) -> Dictionary:
	if sim.state.philosophy == "":
		return {}
	return sim.data.get_item("philosophy", sim.state.philosophy)


## Modificador da filosofia atual. Multiplicadores têm padrão 1; "safety" é
## aditivo e tem padrão 0.
static func modifier(sim: Simulation, key: String) -> float:
	var default := 0.0 if key == "safety" else 1.0
	return float(current(sim).get("modifiers", {}).get(key, default))


static func restriction(sim: Simulation, key: String, default = null):
	return current(sim).get("restrictions", {}).get(key, default)


static func months_since_choice(sim: Simulation) -> int:
	if sim.state.philosophy_since == "":
		return 9999
	var since := SimDate.from_iso(sim.state.philosophy_since)
	return sim.clock.date.months_since(since) if since != null else 9999


## Meses que faltam para poder trocar de filosofia (0 = pode trocar).
static func cooldown_left(sim: Simulation) -> int:
	if sim.state.philosophy == "":
		return 0
	return maxi(0, int(sim.cfg.strategy.identity.switch_cooldown_months) - months_since_choice(sim))


static func choose(sim: Simulation, philosophy_id: String, override: bool = false) -> String:
	var s := sim.state
	var p := sim.data.get_item("philosophy", philosophy_id)
	if p.is_empty():
		return "Filosofia não encontrada."
	if philosophy_id == s.philosophy:
		return "Essa já é a filosofia do lab."
	var switching := s.philosophy != ""
	if switching:
		var left := cooldown_left(sim)
		if left > 0:
			return "A filosofia foi escolhida há pouco: dá para trocar de novo em %d %s." % [left, "mês" if left == 1 else "meses"]
		var veto := InvestorSystem.veto_check(sim, "change_philosophy", override)
		if veto != "":
			return veto
	var c: Dictionary = sim.cfg.strategy.identity
	var msg := "O lab agora segue a filosofia %s." % p.name
	if switching:
		var applied := ReputationSystem.apply(sim, c.switch_reputation, "Troca de filosofia para %s" % p.name)
		for e in s.employees:
			e.morale = maxf(0.0, e.morale - float(c.switch_morale_hit))
		PressSystem.report(sim, "philosophy", {"lab": s.company_name, "name": p.name})
		msg = "Mudança de rumo: o lab troca para %s. Quem acreditava na filosofia anterior se sente traído (%s; moral da equipe -%d)." % [p.name, ReputationSystem.describe(applied), int(c.switch_morale_hit)]
	s.philosophy = philosophy_id
	s.philosophy_since = sim.clock.date.to_iso()
	s.philosophy_history.append({"id": philosophy_id, "date": s.philosophy_since})
	sim.notify(msg, "warning" if switching else "success")
	return ""


# --- Ramos exclusivos -------------------------------------------------------

static func branch_of(sim: Simulation, tech_id: String) -> Dictionary:
	for b in sim.data.get_all("research_branch"):
		if tech_id in b.techs:
			return b
	return {}


## "chosen", "open", "delayed" ou "locked".
static func branch_state(sim: Simulation, branch_id: String) -> String:
	if branch_id in sim.state.branches:
		return "chosen"
	var blocker := blocking_branch(sim, branch_id)
	if blocker.is_empty():
		return "open"
	return "locked" if blocker.exclusion == "lock" else "delayed"


## Ramo já escolhido que exclui este (vazio = nenhum).
static func blocking_branch(sim: Simulation, branch_id: String) -> Dictionary:
	for chosen_id in sim.state.branches:
		var chosen := sim.data.get_item("research_branch", chosen_id)
		if branch_id in chosen.get("excludes", []):
			return chosen
	return {}


static func can_research(sim: Simulation, tech_id: String) -> bool:
	var b := branch_of(sim, tech_id)
	return b.is_empty() or branch_state(sim, b.id) != "locked"


## Multiplicador do custo de pesquisa: filosofia × atraso do ramo rival.
static func research_cost_mult(sim: Simulation, tech_id: String) -> float:
	var b := branch_of(sim, tech_id)
	if b.is_empty():
		return 1.0
	var mult := float(current(sim).get("branch_cost_mult", {}).get(b.id, 1.0))
	var blocker := blocking_branch(sim, b.id)
	if not blocker.is_empty() and not b.id in sim.state.branches:
		mult *= float(blocker.delay_cost_mult)
	return mult


## Chamado quando a pesquisa de uma técnica começa. A primeira técnica de um
## ramo escolhe o ramo, se nenhum ramo escolhido o exclui. Pesquisar uma
## técnica de um ramo atrasado não muda nada: o ramo continua atrasado.
static func on_research_started(sim: Simulation, tech_id: String) -> void:
	var b := branch_of(sim, tech_id)
	if b.is_empty() or branch_state(sim, b.id) != "open":
		return
	sim.state.branches.append(b.id)
	var others := []
	for ex in b.excludes:
		var other := sim.data.get_item("research_branch", ex)
		if not ex in sim.state.branches:
			others.append("%s fica %s" % [other.name, "fechado" if b.exclusion == "lock" else "%sx mais caro" % Simulation.fmt(float(b.delay_cost_mult))])
	var tail := "; ".join(others)
	if tail != "":
		tail = " %s%s." % [tail.left(1).to_upper(), tail.substr(1)]
	sim.notify("O lab seguiu pelo ramo %s.%s" % [b.name, tail], "info")


# --- Lançamento -------------------------------------------------------------

static func check_launch(sim: Simulation, model: Dictionary) -> String:
	var min_safety = restriction(sim, "min_launch_safety")
	if min_safety != null and float(model.safety) < float(min_safety):
		return "A filosofia %s não permite lançar modelos com segurança abaixo de %d (este tem %s)." % [current(sim).name, int(min_safety), Simulation.fmt(model.safety)]
	return ""


## Reação ao lançamento: filosofias abertas cobram por modelos fechados.
static func on_launch(sim: Simulation, model: Dictionary, open_weights: bool) -> void:
	var penalty = restriction(sim, "closed_launch_reputation")
	if open_weights or penalty == null:
		return
	var applied := ReputationSystem.apply(sim, penalty, "%s lançado fechado" % model.name)
	sim.notify("%s saiu fechado. A comunidade cobra a promessa de ciência aberta (%s)." % [model.name, ReputationSystem.describe(applied)], "warning")
