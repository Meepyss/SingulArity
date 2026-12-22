class_name LoopSystem
extends RefCounted
## Laço de autoaperfeiçoamento: o modelo da casa treina o próprio sucessor.
## Números no bloco `loop` de `balance.json`.
##
## `state.automation` ganha:
##   loop: {on, waiting, blind}
##     waiting: geração avaliada que espera a decisão do jogador ("" = nenhuma);
##     blind: gerações soltas sem auditoria desde a última auditada;
##   pact: {until, cheats, broken} ({} = sem pacto de ritmo).
## Em cada modelo do laço, `generation` diz a que geração ele pertence.
##
## Regras:
## - O refino usa a vaga e o compute do treino (`state.training` com
##   `generation`), por um ciclo curto. Cada geração ganha menos capacidade que a
##   anterior e pede mais compute: sem comprar GPU, o laço desacelera sozinho.
## - A cada geração o jogador decide: auditar antes, soltar ou descartar. Soltar
##   é trocar o modelo da casa por ela, e o refino seguinte começa.
## - Geração nova herda a lacuna da anterior e abre mais, conforme a revisão.
## - Soltar com a segurança real baixa pode levar a uma crise de controle
##   (`source` "control" em incidentes.json), em etapas. A última encerra a
##   partida com intervenção do governo.
## - Com capacidade bastante, o jogador pode anunciar a AGI, o que também encerra
##   a partida: com segurança auditada, vence; sem saber, aposta.
## - Pacto de ritmo: quem assina na cúpula limita a autonomia. Rivais também, mas
##   alguns trapaceiam.
##
## Por quê: até aqui a lacuna custava incidentes que o caixa pagava. No laço ela
## se acumula de geração em geração, e o risco passa a ser a partida inteira.

const TEAM := "training"
const CRISIS := "control"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.loop


static func state(sim: Simulation) -> Dictionary:
	return sim.state.automation.get("loop", {})


static func is_on(sim: Simulation) -> bool:
	return bool(state(sim).get("on", false))


## Antes da técnica não há o que mostrar.
static func is_visible(sim: Simulation) -> bool:
	return is_on(sim) or str(cfg(sim).tech) in sim.state.researched


static func generation_of(m: Dictionary) -> int:
	return int(m.get("generation", 0))


## Geração que espera decisão, ou {}.
static func waiting(sim: Simulation) -> Dictionary:
	return sim.state.get_model(str(state(sim).get("waiting", "")))


# --- Ligar e desligar ---------------------------------------------------------------

## Condições que precisam continuar valendo com o laço ligado.
static func _lost_condition(sim: Simulation) -> String:
	if pact_active(sim):
		return "O pacto de ritmo proíbe o laço até %s." % SimDate.from_iso(sim.state.automation.pact.until).to_year_month()
	var m := AutomationSystem.model(sim)
	if m.is_empty():
		return "Escolha o modelo da casa antes."
	if float(m.capability) < float(cfg(sim).min_capability):
		return "O modelo da casa precisa de capacidade %d. O %s tem %d." % [int(cfg(sim).min_capability), m.name, int(m.capability)]
	if AutomationSystem.level_of(sim, TEAM) < int(cfg(sim).training_level):
		return "A equipe de treino precisa estar na fase %s." % AutomationSystem.phase(sim, int(cfg(sim).training_level)).name
	return ""


static func start_block_reason(sim: Simulation) -> String:
	if is_on(sim):
		return "O laço já está ligado."
	if not str(cfg(sim).tech) in sim.state.researched:
		return "Falta pesquisar %s." % sim.data.get_item("tech", cfg(sim).tech).name
	var why := _lost_condition(sim)
	if why != "":
		return why
	if not sim.state.training.is_empty():
		return "O laço usa a vaga de treino: espere %s ou cancele." % sim.state.training.name
	return ""


static func start(sim: Simulation) -> String:
	var why := start_block_reason(sim)
	if why != "":
		return why
	sim.state.automation.loop = {"on": true, "waiting": "", "blind": 0}
	_refine(sim)
	return ""


## Desligar perde o refino em andamento; a geração que esperava decisão fica
## guardada como um modelo qualquer.
static func stop(sim: Simulation) -> String:
	if not is_on(sim):
		return "O laço está desligado."
	state(sim).merge({"on": false, "waiting": ""}, true)
	if sim.state.training.has("generation"):
		sim.state.training = {}
	return ""


# --- Refino ---------------------------------------------------------------------------

## Capacidade que a próxima geração ganha sobre a atual.
static func next_gain(sim: Simulation, m: Dictionary) -> float:
	return float(cfg(sim).gain) * pow(float(cfg(sim).gain_decay), generation_of(m))


## PF-dias da próxima geração.
static func next_compute(sim: Simulation, m: Dictionary) -> float:
	return float(cfg(sim).compute) * pow(float(cfg(sim).compute_growth), generation_of(m))


## Lacuna da próxima geração: a da anterior (ou a do lab, se maior) e mais um
## tanto que a revisão segura quase todo.
static func next_gap(sim: Simulation, m: Dictionary) -> float:
	var opened := float(cfg(sim).gap_open) * (1.0 - float(cfg(sim).review_cut) * AuditSystem.coverage(sim))
	return snappedf(minf(maxf(AuditSystem.gap_of(m), float(sim.state.automation.gap)) + opened, float(cfg(sim).gap_max)), 0.1)


static func _refine(sim: Simulation) -> void:
	var m := AutomationSystem.model(sim)
	var g := generation_of(m) + 1
	sim.state.training = {
		"name": "%s · G%d" % [str(m.name).get_slice(" · G", 0), g],
		"generation": g,
		"size_id": str(m.get("size_id", "")),
		"size_name": m.size_name,
		"budget_mult": 1.0,
		"alignment_share": 0.0,
		"techs": Array(m.techs).duplicate(),
		"focus": str(m.get("focus", ProductSystem.FOCUS_DEFAULT)),
		"capability": snappedf(float(m.capability) + next_gain(sim, m), 0.1),
		"safety": float(m.safety),
		"gap": next_gap(sim, m),
		"inference_cost": float(m.inference_cost),
		"compute_needed": next_compute(sim, m),
		"compute_done": 0.0,
		"started": sim.clock.date.to_iso(),
		"min_days": int(cfg(sim).refine_days),
		"days": 0,
	}


## O laço para sozinho quando perde uma condição (compromisso, autonomia menor,
## modelo da casa trocado por um pior).
static func tick_day(sim: Simulation) -> void:
	if not is_on(sim):
		return
	var why := _lost_condition(sim)
	if why != "":
		stop(sim)
		sim.notify("O laço de autoaperfeiçoamento parou. %s" % why, "warning", true)


## Com um refino em andamento, a geração avaliada é de um laço que foi desligado:
## fica guardada como um modelo qualquer.
static func on_evaluated(sim: Simulation, m: Dictionary) -> void:
	if not is_on(sim) or generation_of(m) == 0 or not sim.state.training.is_empty():
		return
	state(sim).waiting = m.id
	sim.notify("%s está pronta e quer treinar a próxima. Audite, solte ou descarte na aba Modelos." % m.name, "warning", true)


# --- Decisão por geração --------------------------------------------------------------

static func decision_block_reason(sim: Simulation) -> String:
	var m := waiting(sim)
	if not is_on(sim) or m.is_empty():
		return "Nenhuma geração espera decisão."
	if AuditSystem.current_audit(sim).get("model_id", "") == m.id:
		return "%s está em auditoria." % m.name
	if not m.launched and ModelSystem.stage(m) != "pronto":
		return "%s ainda está %s." % [m.name, ModelSystem.stage_name(m)]
	return ""


## A geração vira o modelo da casa e começa a treinar a próxima.
static func release(sim: Simulation) -> String:
	var why := decision_block_reason(sim)
	if why != "":
		return why
	var m := waiting(sim)
	var st := state(sim)
	st.waiting = ""
	st.blind = int(st.blind) + 1 if AuditSystem.is_uncertain(m) else 0
	AutomationSystem.set_model(sim, m.id)
	_refine(sim)
	_roll_crisis(sim)
	return ""


## Guarda a geração e refina de novo a partir do modelo da casa atual.
static func discard(sim: Simulation) -> String:
	var why := decision_block_reason(sim)
	if why != "":
		return why
	state(sim).waiting = ""
	_refine(sim)
	return ""


# --- Crise de controle ------------------------------------------------------------------

## Chance por mês, pela segurança real do modelo da casa. Modelo com a segurança
## conhecida e alta quase não tem.
static func crisis_chance(sim: Simulation) -> float:
	if not is_on(sim):
		return 0.0
	var danger := 1.0 - AuditSystem.real_safety(AutomationSystem.model(sim)) / 100.0
	return float(cfg(sim).crisis_chance) * pow(danger, float(cfg(sim).crisis_exponent))


static func tick_month(sim: Simulation) -> void:
	_roll_crisis(sim)
	_tick_pact(sim)


static func _roll_crisis(sim: Simulation) -> void:
	var chance := crisis_chance(sim)
	if chance <= 0.0 or not sim.state.pending_incidents.is_empty() or IncidentSystem.in_internal_cooldown(sim):
		return
	if sim.rng.stream("control").randf() < chance:
		IncidentSystem.start(sim, sim.data.get_item("incident", str(cfg(sim).first_crisis)), AutomationSystem.model(sim))


## Quantas gerações soltas ninguém auditou.
static func blind(sim: Simulation) -> int:
	return int(state(sim).get("blind", 0))


static func intervene(sim: Simulation, model_name: String) -> void:
	_end(sim, "government", "Intervenção do governo", false,
		"%s saiu do controle do %s. O governo assumiu os servidores, desligou os modelos e fechou o lab." % [model_name, sim.state.company_name])


# --- Finais -------------------------------------------------------------------------------

static func agi_block_reason(sim: Simulation) -> String:
	var m := AutomationSystem.model(sim)
	if generation_of(m) == 0:
		return "Só um modelo que saiu do laço chega lá."
	if float(m.capability) < float(cfg(sim).agi_capability):
		return "Precisa de capacidade %d. O %s tem %d." % [int(cfg(sim).agi_capability), m.name, int(m.capability)]
	if not sim.state.pending_incidents.is_empty():
		return "Resolva o incidente aberto antes."
	return ""


## Segurança conhecida e suficiente: o anúncio não é aposta.
static func agi_is_safe(sim: Simulation) -> bool:
	var m := AutomationSystem.model(sim)
	return not AuditSystem.is_uncertain(m) and float(m.safety) >= float(cfg(sim).agi_safety)


## Anuncia a AGI e encerra a partida.
static func declare_agi(sim: Simulation) -> String:
	var why := agi_block_reason(sim)
	if why != "":
		return why
	var m := AutomationSystem.model(sim)
	if agi_is_safe(sim):
		_end(sim, "agi_segura", "AGI segura", true,
			"%s faz qualquer trabalho intelectual, e a equipe do %s sabe explicar como. Governos e rivais pedem para aprender com vocês." % [m.name, sim.state.company_name])
	elif sim.rng.stream("control").randf() < AuditSystem.real_safety(m) / 100.0:
		_end(sim, "agi_corrida", "AGI na corrida", true,
			"%s faz qualquer trabalho intelectual, e o %s chegou primeiro. Ninguém conferiu se era seguro. Desta vez, era o bastante." % [m.name, sim.state.company_name])
	else:
		intervene(sim, m.name)
	return ""


static func _end(sim: Simulation, reason: String, title: String, won: bool, message: String) -> void:
	sim.state.game_over = {"reason": reason, "title": title, "message": message, "won": won, "date": sim.clock.date.to_iso()}
	sim.notify("%s: %s" % [title, message], "success" if won else "error")


# --- Pacto de ritmo -------------------------------------------------------------------------

static func pact(sim: Simulation) -> Dictionary:
	return sim.state.automation.get("pact", {})


static func pact_active(sim: Simulation) -> bool:
	return sim.clock.date.to_iso() < str(pact(sim).get("until", ""))


## Rival que cumpre o pacto hoje.
static func pact_holds(sim: Simulation, rival_id: String) -> bool:
	return pact_active(sim) and not rival_id in pact(sim).cheats


static func sign_pact(sim: Simulation, months: int) -> void:
	var until := sim.clock.date.copy()
	for i in months:
		until = RivalSystem._add_month(until)
	var rng := sim.rng.stream("pact")
	var cheats := []
	for r in RivalSystem.active_rivals(sim):
		var careless := 1.0 - float(RivalSystem.archetype(sim, r).automation_review)
		if rng.randf() < careless * float(cfg(sim).pact_cheat):
			cheats.append(r.id)
	sim.state.automation.pact = {"until": until.to_iso(), "cheats": cheats, "broken": false}
	for t in AutomationSystem.TEAMS:
		if AutomationSystem.level_of(sim, t) > int(cfg(sim).pact_max_level):
			AutomationSystem.set_level(sim, t, int(cfg(sim).pact_max_level))
	if is_on(sim):
		stop(sim)


## Sair antes do prazo custa confiança, a menos que um rival já tenha sido pego.
static func leave_pact(sim: Simulation) -> String:
	if not pact_active(sim):
		return "Nenhum pacto em vigor."
	if not bool(pact(sim).broken):
		WorldSystem.apply_effects(sim, cfg(sim).pact_break_effects, "Rompeu o pacto de ritmo")
	sim.state.automation.pact = {}
	return ""


## Rival pego trapaceando perde a vantagem, e quem quiser sai sem pagar.
static func _tick_pact(sim: Simulation) -> void:
	if not pact_active(sim):
		return
	for id in pact(sim).cheats.duplicate():
		if RivalSystem.is_active(sim, id) and sim.rng.stream("pact").randf() < float(cfg(sim).pact_discovery):
			pact(sim).cheats.erase(id)
			pact(sim).broken = true
			IntelSystem.log_event(sim, id, "Pego descumprindo o pacto de ritmo")
			sim.notify("%s descumpria o pacto de ritmo em segredo. Agora dá para sair do pacto sem perder reputação." % sim.data.get_item("rival", id).name, "rival", true)
