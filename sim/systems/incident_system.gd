class_name IncidentSystem
extends RefCounted
## Segurança e incidentes depois do lançamento (`data/strategy/incidentes.json`).
##
## Todo mês, o modelo do jogador na API pode sofrer um incidente (jailbreak,
## alucinação em público, vazamento). Modelos com pesos abertos podem ser usados
## de forma maliciosa. A chance cai com o quadrado da falta de segurança e
## sobe com a maturidade do mercado (mais usuários, mais exposição):
##
##     chance = base × ((100 - segurança) / 100) ^ expoente × exposição
##     exposição = mínimo + maturidade / 100
##
## O incidente tem um efeito imediato (reputação, que pode virar cicatriz) e
## pede uma resposta, que pausa o jogo e fica aberta até o fechamento do mês
## seguinte, como os eventos do calendário. Respostas podem custar caixa,
## tirar o modelo do ar por um tempo (sem receita da API) ou corrigir o modelo
## (`safety_patch` soma segurança). Depois de um incidente há um intervalo
## (`cooldown_months`) sem outro, para não empilhar crises.
##
## Do lado de dentro, agentes com autonomia de equipe mista em diante podem sair
## do escopo (`source` "internal"); a chance está em AuditSystem. A crise do laço de
## autoaperfeiçoamento (`source` "control") tem etapas e começa em LoopSystem.
##
## Rivais também sofrem incidentes, com a mesma fórmula: vira manchete e entra
## no histórico do rival.
##
## Por quê: red teaming e segurança já existiam, mas não havia risco depois do
## lançamento. Agora lançar rápido e inseguro tem um custo que aparece com o
## tempo, e a reputação com memória faz o custo durar.

static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.incidents


static func exposure(sim: Simulation) -> float:
	return float(cfg(sim).min_exposure) + SpotlightSystem.maturity(sim) / 100.0


## Chance mensal de incidente de API para um modelo com essa segurança.
static func api_chance(sim: Simulation, safety: float) -> float:
	var gap := clampf((100.0 - safety) / 100.0, 0.0, 1.0)
	return float(cfg(sim).base_chance) * pow(gap, float(cfg(sim).safety_exponent)) * exposure(sim)


static func weights_chance(sim: Simulation, safety: float) -> float:
	var gap := clampf((100.0 - safety) / 100.0, 0.0, 1.0)
	return float(cfg(sim).open_weights_chance) * gap * exposure(sim)


## A API está fora do ar no mês de `date` (padrão: hoje)? O fechamento passa o
## mês que está sendo fechado: o incidente nasce no dia 1 e o prazo acaba no
## dia 1 de outro mês, então comparar com "hoje" no fechamento devolveria a
## oferta antes de cobrar o mês parado.
static func is_offline(sim: Simulation, date: SimDate = null) -> bool:
	var until := str(sim.state.model_offline_until)
	var when := date if date != null else sim.clock.date
	return until != "" and when.to_iso() < until


static func response_of(sim: Simulation, incident_id: String, response_id: String) -> Dictionary:
	for r in sim.data.get_item("incident", incident_id).get("responses", []):
		if r.id == response_id:
			return r
	return {}


static func find_pending(sim: Simulation, key: String) -> Dictionary:
	for p in sim.state.pending_incidents:
		if p.key == key:
			return p
	return {}


static func _in_cooldown(sim: Simulation, last: String) -> bool:
	if last == "":
		return false
	var d := SimDate.from_iso(last)
	return d != null and sim.clock.date.months_since(d) < int(cfg(sim).cooldown_months)


## Intervalo dos casos de dentro do lab, à parte dos da API.
static func in_internal_cooldown(sim: Simulation) -> bool:
	return _in_cooldown(sim, str(sim.state.automation.last_incident))


static func _pick(sim: Simulation, source: String, rng: RandomNumberGenerator) -> Dictionary:
	var year := sim.clock.date.year
	var options := sim.data.get_all("incident").filter(func(i): return i.source == source and int(i.from_year) <= year)
	if options.is_empty():
		return {}
	options.sort_custom(func(a, b): return a.id < b.id)
	var total := 0.0
	for i in options:
		total += float(i.weight)
	var roll := rng.randf() * total
	for i in options:
		roll -= float(i.weight)
		if roll <= 0.0:
			return i
	return options.back()


# --- Mês ---------------------------------------------------------------------------

static func tick_month(sim: Simulation) -> void:
	_expire(sim)
	var rng := sim.rng.stream("incidents")
	_player_incidents(sim, rng)
	_rival_incidents(sim, rng)
	_internal_incidents(sim)


static func _player_incidents(sim: Simulation, rng: RandomNumberGenerator) -> void:
	if _in_cooldown(sim, str(sim.state.last_incident)) or not sim.state.pending_incidents.is_empty():
		return
	var m := sim.state.active_model()
	if not m.is_empty() and not is_offline(sim) and rng.randf() < api_chance(sim, AuditSystem.real_safety(m)):
		start(sim, _pick(sim, "api", rng), m)
		return
	for w in sim.state.models:
		if bool(w.get("open_weights", false)) and rng.randf() < weights_chance(sim, AuditSystem.real_safety(w)):
			start(sim, _pick(sim, "open_weights", rng), w)
			return


## Agentes que saem do escopo dentro do lab. Stream e intervalo próprios: não
## mudam os sorteios da API. O caso não vai para a imprensa.
static func _internal_incidents(sim: Simulation) -> void:
	var chance := AuditSystem.internal_chance(sim)
	if chance <= 0.0 or in_internal_cooldown(sim) or not sim.state.pending_incidents.is_empty():
		return
	var rng := sim.rng.stream("internal_incidents")
	if rng.randf() < chance:
		start(sim, _pick(sim, "internal", rng), AutomationSystem.model(sim))


static func start(sim: Simulation, inc: Dictionary, model: Dictionary) -> void:
	if inc.is_empty():
		return
	var internal := str(inc.source) in ["internal", LoopSystem.CRISIS]
	var key := "%s_%s" % [inc.id, sim.clock.date.to_iso()]
	sim.state.pending_incidents.append({"key": key, "incident_id": inc.id, "model_id": model.id, "created": sim.clock.date.to_iso()})
	if internal:
		sim.state.automation.last_incident = sim.clock.date.to_iso()
	else:
		sim.state.last_incident = sim.clock.date.to_iso()
	sim.state.incidents_total += 1
	var desc := str(inc.description).replace("{model}", str(model.name))
	var text := WorldSystem.apply_effects(sim, inc.get("effects", {}), "Incidente: %s" % inc.name)
	if not internal or bool(inc.get("public", false)):
		PressSystem.report(sim, "incident", {"lab": sim.state.company_name, "model": model.name, "name": inc.name.to_lower()})
	sim.notify("Incidente: %s. %s%s Decida a resposta na aba Mundo até o fim do mês." % [inc.name, desc, (" (" + text + ")") if text != "" else ""], "error", true)


static func _rival_incidents(sim: Simulation, rng: RandomNumberGenerator) -> void:
	var mult := float(cfg(sim).rival_chance_mult)
	for r in RivalSystem.active_rivals(sim):
		var entry := RivalSystem.latest_entry(sim, r.id)
		if entry.is_empty():
			continue
		var st: Dictionary = sim.state.rivals[r.id]
		if _in_cooldown(sim, str(st.get("last_incident", ""))):
			continue
		if rng.randf() >= api_chance(sim, AuditSystem.real_safety(entry)) * mult:
			continue
		var inc := _pick(sim, "api", rng)
		if inc.is_empty():
			continue
		st.last_incident = sim.clock.date.to_iso()
		PressSystem.report(sim, "rival_incident", {"lab": r.name, "model": entry.name, "name": inc.name.to_lower()})
		IntelSystem.log_event(sim, r.id, "%s com %s" % [inc.name, entry.name])
		sim.notify("%s: %s com %s." % [r.name, inc.name, entry.name], "rival")


## Incidentes abertos antes deste mês ficam com a resposta padrão.
static func _expire(sim: Simulation) -> void:
	var first := SimDate.new(sim.clock.date.year, sim.clock.date.month, 1).to_iso()
	for p in sim.state.pending_incidents.duplicate():
		if str(p.created) < first:
			var inc := sim.data.get_item("incident", p.incident_id)
			if respond(sim, p.key, str(inc.get("default_response", "")), true) != "":
				sim.state.pending_incidents.erase(p)


# --- Resposta -------------------------------------------------------------------------

static func respond(sim: Simulation, key: String, response_id: String, by_default: bool = false) -> String:
	var p := find_pending(sim, key)
	if p.is_empty():
		return "Esse incidente já foi tratado ou não existe."
	var inc := sim.data.get_item("incident", p.incident_id)
	var r := response_of(sim, p.incident_id, response_id)
	if r.is_empty():
		return "Resposta inválida."
	var blocked := WorldSystem.choice_blocked(sim, r)
	if blocked != "":
		return blocked
	sim.state.pending_incidents.erase(p)
	TalentSystem.on_incident_response(sim, response_id)
	var cost := int(r.get("cost", 0))
	if cost > 0:
		sim.state.month_acc.incidents = int(sim.state.month_acc.get("incidents", 0)) + cost
	var chance := WorldSystem.choice_chance(sim, r)
	var success := chance >= 1.0 or sim.rng.stream("incidents").randf() < chance
	var effects: Dictionary = r.get("effects", {}) if success else r.get("fail_effects", {})
	var parts := []
	var text := WorldSystem.apply_effects(sim, effects, "%s: %s" % [inc.name, r.name])
	if text != "":
		parts.append(text)
	var model := sim.state.get_model(str(p.model_id))
	if float(r.get("safety_patch", 0.0)) > 0.0 and not model.is_empty():
		model.safety = minf(100.0, float(model.safety) + float(r.safety_patch))
		parts.append("+%s de segurança em %s" % [Simulation.fmt(float(r.safety_patch)), model.name])
	parts.append_array(AuditSystem.apply_response(sim, r))
	if int(r.get("offline_months", 0)) > 0:
		var until := sim.clock.date.copy()
		for i in int(r.offline_months):
			until = RivalSystem._add_month(until)
		sim.state.model_offline_until = until.to_iso()
		parts.append("API fora do ar até %s" % until.to_year_month())
	var log: Array = sim.state.incident_log
	log.append({"date": sim.clock.date.to_iso(), "incident_id": inc.id, "model": model.get("name", ""), "response_id": r.id,
		"success": success, "default": by_default})
	while log.size() > int(cfg(sim).log_size):
		log.pop_front()
	var head := "%s: %s" % [inc.name, r.name]
	if by_default:
		head += " (sem decisão até o prazo)"
	if r.has("chance"):
		head += " (deu certo)" if success else " (não deu certo)"
	if bool(r.get("stop_loop", false)) and LoopSystem.is_on(sim):
		LoopSystem.stop(sim)
		parts.append("laço desligado")
	sim.notify("%s.%s" % [head, (" " + ", ".join(parts) + ".") if not parts.is_empty() else ""], "info" if success else "warning")
	if not success and bool(r.get("fail_end", false)):
		LoopSystem.intervene(sim, model.get("name", "O modelo"))
	elif not success and r.has("fail_next"):
		start(sim, sim.data.get_item("incident", r.fail_next), model)
	return ""
