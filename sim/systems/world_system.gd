class_name WorldSystem
extends RefCounted
## Calendário do mundo e eras.
##
## - **Eras** (`data/world/eras.json`): a partida passa por fases com metas
##   opcionais. Cumprir uma meta dá recompensa na hora; no fim da era sai um
##   relatório com quantas metas o lab cumpriu.
## - **Calendário** (`data/world/calendario.json`): eventos anuais (conferência,
##   feira, audiência, cúpula) que pedem uma decisão. A decisão fica aberta até
##   o fechamento do mês seguinte; quem não decide fica com a escolha padrão.
## - **Ciclos de hype e inverno** (`data/world/ciclos.json`): períodos fixos
##   que multiplicam a demanda de API e o valuation.

const LOG_SIZE := 40


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.world


# --- Eras ---------------------------------------------------------------------

static func eras(sim: Simulation) -> Array:
	var out := sim.data.get_all("era")
	out.sort_custom(func(a, b): return str(a.start) < str(b.start))
	return out


static func era_at(sim: Simulation, date: SimDate) -> Dictionary:
	var ym := date.to_year_month()
	var found := {}
	for e in eras(sim):
		if str(e.start) <= ym:
			found = e
	return found


static func current_era(sim: Simulation) -> Dictionary:
	return sim.data.get_item("era", sim.state.era_id)


## Próxima era depois da atual (vazio se for a última).
static func next_era(sim: Simulation) -> Dictionary:
	var list := eras(sim)
	for i in list.size():
		if list[i].id == sim.state.era_id and i + 1 < list.size():
			return list[i + 1]
	return {}


## Valor atual de uma métrica de meta.
static func metric(sim: Simulation, name: String) -> float:
	var s := sim.state
	match name:
		"models_launched":
			return s.models.filter(func(m): return m.launched).size()
		"capability":
			return DataSystem.best_launched_capability(sim)
		"papers":
			return s.papers.size()
		"techs_researched":
			return s.researched.size()
		"market_share":
			return s.market_share
		"spotlight":
			return SpotlightSystem.value(sim)
		"area_level":
			var best := 0
			for a in sim.data.get_all("research_area"):
				best = maxi(best, ResearchSystem.area_level(sim, a.id))
			return best
		"safety":
			return float(s.active_model().get("safety", 0.0))
		"milestones_won":
			return s.milestones.values().filter(func(m): return m.lab_id == SpotlightSystem.PLAYER).size()
		"rep_public":
			return ReputationSystem.value(sim, "public")
		"rep_scientific":
			return ReputationSystem.value(sim, "scientific")
		"rep_government":
			return ReputationSystem.value(sim, "government")
		"annual_revenue":
			return InvestorSystem.annual_revenue(sim)
	return 0.0


static func goal_done(sim: Simulation, goal: Dictionary) -> bool:
	return sim.state.era_goals.has(goal.id)


## Começa a partida (ou carrega um save antigo) na era certa, sem relatório.
static func ensure_state(sim: Simulation) -> void:
	if sim.state.era_id == "":
		sim.state.era_id = str(era_at(sim, sim.clock.date).get("id", ""))


static func _check_goals(sim: Simulation) -> void:
	var era := current_era(sim)
	for g in era.get("goals", []):
		if goal_done(sim, g) or metric(sim, g.metric) < float(g.target):
			continue
		sim.state.era_goals[g.id] = sim.clock.date.to_iso()
		var text := apply_effects(sim, g.get("reward", {}), "Meta da era: %s" % g.name)
		sim.notify("Meta da era cumprida: %s.%s" % [g.name, (" Recompensa: " + text + ".") if text != "" else ""], "success")


static func _advance_era(sim: Simulation, date: SimDate) -> void:
	var era := era_at(sim, date)
	if era.is_empty() or era.id == sim.state.era_id:
		return
	var old := current_era(sim)
	if not old.is_empty():
		var total: int = old.goals.size()
		var done := sim.state.era_goals.size()
		sim.state.era_history.append({"era_id": old.id, "done": done, "total": total, "ended": date.to_iso()})
		var grade := "excelente" if done >= total - 1 else ("boa" if done * 2 >= total else "fraca")
		sim.notify("Fim da %s: %d de %d metas cumpridas (campanha %s). Começa a %s: %s" % [old.name, done, total, grade, era.name, era.description], "info", true)
	sim.state.era_id = era.id
	sim.state.era_goals.clear()


# --- Efeitos -------------------------------------------------------------------

## Aplica efeitos de metas e escolhas. Devolve o texto do que mudou.
static func apply_effects(sim: Simulation, effects: Dictionary, source: String) -> String:
	var parts := []
	var rep := {}
	for k in effects:
		var v := float(effects[k])
		match k:
			"cash":
				if v >= 0.0:
					sim.state.month_acc.awards = int(sim.state.month_acc.get("awards", 0)) + int(v)
				else:
					sim.state.month_acc.events = int(sim.state.month_acc.get("events", 0)) - int(v)
				parts.append("%s%s" % ["+" if v >= 0.0 else "-", FinanceSystem.format_money(int(absf(v)))])
			"spotlight":
				if v > 0.0:
					var got := SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, v, source)
					parts.append("+%s de holofote" % Simulation.fmt(got))
				else:
					sim.state.spotlight[SpotlightSystem.PLAYER] = maxf(SpotlightSystem.value(sim) + v, 0.0)
					parts.append("%s de holofote" % Simulation.fmt(v))
			"public", "scientific", "government":
				rep[k] = v
			"board_pressure":
				if not sim.state.board.is_empty():
					InvestorSystem.add_pressure(sim, v)
					parts.append("%s%s de pressão do board" % ["+" if v > 0 else "", Simulation.fmt(v)])
	if not rep.is_empty():
		var applied := ReputationSystem.apply(sim, rep, source)
		var text := ReputationSystem.describe(applied)
		if text != "":
			parts.append(text)
	return ", ".join(parts)


# --- Calendário -----------------------------------------------------------------

static func occurs_in(ev: Dictionary, year: int, month: int) -> bool:
	if int(ev.month) != month or year < int(ev.from_year):
		return false
	if ev.has("to_year") and year > int(ev.to_year):
		return false
	return (year - int(ev.from_year)) % maxi(int(ev.get("every_years", 1)), 1) == 0


static func choice_of(sim: Simulation, event_id: String, choice_id: String) -> Dictionary:
	for c in sim.data.get_item("world_event", event_id).get("choices", []):
		if c.id == choice_id:
			return c
	return {}


## Motivo para não poder escolher ("" = pode).
static func choice_blocked(sim: Simulation, choice: Dictionary) -> String:
	var req: Dictionary = choice.get("requires", {})
	if req.has("researched") and sim.state.researched.size() < int(req.researched):
		return "Precisa de pelo menos %d técnica pesquisada." % int(req.researched)
	if bool(req.get("launched_model", false)) and sim.state.active_model().is_empty():
		return "Precisa de um modelo na API."
	if int(choice.get("cost", 0)) > 0 and sim.state.cash < int(choice.cost):
		return "Caixa insuficiente."
	return ""


## Chance de dar certo (1 = sem sorteio).
static func choice_chance(sim: Simulation, choice: Dictionary, event_id: String = "") -> float:
	if not choice.has("chance"):
		return 1.0
	var bonus := ThresholdSystem.event_chance_bonus(sim, event_id) if event_id != "" else 0.0
	var ch: Dictionary = choice.chance
	var axis := str(ch.axis)
	var value := 0.0
	match axis:
		"model_safety":
			value = float(sim.state.active_model().get("safety", 0.0))
		"review":
			value = 100.0 * AuditSystem.coverage(sim)
		_:
			value = ReputationSystem.value(sim, axis)
	return clampf(float(ch.base) + float(ch.per_point) * value + bonus, float(cfg(sim).chance_min), float(cfg(sim).chance_max))


static func find_pending(sim: Simulation, key: String) -> Dictionary:
	for p in sim.state.pending_events:
		if p.key == key:
			return p
	return {}


## Decide um evento do calendário.
static func resolve(sim: Simulation, key: String, choice_id: String, by_default: bool = false) -> String:
	var p := find_pending(sim, key)
	if p.is_empty():
		return "Esse evento já foi decidido ou não existe."
	var ev := sim.data.get_item("world_event", p.event_id)
	var choice := choice_of(sim, p.event_id, choice_id)
	if choice.is_empty():
		return "Escolha inválida."
	var blocked := choice_blocked(sim, choice)
	if blocked != "":
		return blocked
	sim.state.pending_events.erase(p)
	var cost := int(choice.get("cost", 0))
	if cost > 0:
		sim.state.month_acc.events = int(sim.state.month_acc.get("events", 0)) + cost
	var chance := choice_chance(sim, choice, ev.id)
	var success := chance >= 1.0 or sim.rng.stream("world").randf() < chance
	var effects: Dictionary = choice.get("effects", {}) if success else choice.get("fail_effects", {})
	var text := apply_effects(sim, effects, "%s: %s" % [ev.name, choice.name])
	if choice.has("pact_months"):
		LoopSystem.sign_pact(sim, int(choice.pact_months))
	if choice.id != ev.default_choice:
		sim.state.events_joined += 1
		PressSystem.report(sim, "event_success" if success else "event_fail", {"lab": sim.state.company_name, "event": ev.name, "choice": choice.name.to_lower()})
	var log: Array = sim.state.event_log
	log.append({"date": sim.clock.date.to_iso(), "event_id": ev.id, "choice_id": choice.id, "success": success,
		"joined": choice.id != ev.default_choice, "default": by_default})
	while log.size() > LOG_SIZE:
		log.pop_front()
	var head := "%s: %s" % [ev.name, choice.name]
	if by_default:
		head += " (sem decisão até o prazo)"
	if choice.has("chance"):
		head += " deu certo" if success else " não deu certo"
	sim.notify("%s.%s" % [head, (" " + text + ".") if text != "" else ""], "success" if success and text != "" else ("warning" if not success else "info"))
	return ""


static func _spawn_events(sim: Simulation, date: SimDate) -> void:
	for ev in sim.data.get_all("world_event"):
		if not occurs_in(ev, date.year, date.month):
			continue
		var key := "%s_%d" % [ev.id, date.year]
		if not find_pending(sim, key).is_empty():
			continue
		sim.state.pending_events.append({"key": key, "event_id": ev.id, "created": date.to_iso()})
		sim.notify("%s: %s Decida na aba Mundo até o fim do mês." % [ev.name, ev.description], "info", true)


## Eventos criados antes deste mês e ainda abertos ficam com a escolha padrão.
static func _expire_events(sim: Simulation, date: SimDate) -> void:
	var first := SimDate.new(date.year, date.month, 1).to_iso()
	for p in sim.state.pending_events.duplicate():
		if str(p.created) < first:
			var ev := sim.data.get_item("world_event", p.event_id)
			var err := resolve(sim, p.key, ev.default_choice, true)
			if err != "":
				sim.state.pending_events.erase(p)


# --- Hype e inverno ----------------------------------------------------------------

static func cycle_at(sim: Simulation, date: SimDate) -> Dictionary:
	var idx := date.year * 12 + date.month - 1
	for c in sim.data.get_all("hype_cycle"):
		var start := SimDate.from_iso(str(c.start) + "-01")
		var s_idx := start.year * 12 + start.month - 1
		if idx >= s_idx and idx < s_idx + int(c.months):
			return c
	return {}


static func demand_mult(sim: Simulation, date: SimDate) -> float:
	return float(cycle_at(sim, date).get("demand_mult", 1.0))


static func valuation_mult(sim: Simulation) -> float:
	return float(cycle_at(sim, sim.clock.date).get("valuation_mult", 1.0))


static func _announce_cycle(sim: Simulation, date: SimDate) -> void:
	var now := cycle_at(sim, date)
	var before := cycle_at(sim, date.previous_month())
	if now.get("id", "") == before.get("id", ""):
		return
	if not before.is_empty():
		sim.notify("Fim do ciclo \"%s\": demanda e valuations voltam ao normal." % before.name, "info")
	if not now.is_empty():
		var kind := "Hype" if now.kind == "hype" else "Inverno"
		sim.notify("%s: %s. %s Demanda de API %s%d%% e valuations %s%d%% por %d meses." % [kind, now.name, now.get("description", ""),
			"+" if float(now.demand_mult) >= 1.0 else "", int(roundf((float(now.demand_mult) - 1.0) * 100)),
			"+" if float(now.valuation_mult) >= 1.0 else "", int(roundf((float(now.valuation_mult) - 1.0) * 100)), int(now.months)],
			"warning" if now.kind == "inverno" else "success", true)


# --- Mês -----------------------------------------------------------------------------

## `date` é o primeiro dia do mês novo.
static func tick_month(sim: Simulation, date: SimDate) -> void:
	_expire_events(sim, date)
	_check_goals(sim)
	_advance_era(sim, date)
	_announce_cycle(sim, date)
	_spawn_events(sim, date)


## Próximos eventos do calendário nos `months` meses seguintes: [{date, text}].
static func upcoming(sim: Simulation, months: int) -> Array:
	var out := []
	var d := sim.clock.date
	for i in range(1, months + 1):
		var y := d.year + (d.month - 1 + i) / 12
		var m := (d.month - 1 + i) % 12 + 1
		var first := SimDate.new(y, m, 1)
		for ev in sim.data.get_all("world_event"):
			if occurs_in(ev, y, m):
				out.append({"date": first.to_iso(), "text": ev.name})
		var era := era_at(sim, first)
		if not era.is_empty() and str(era.start) == first.to_year_month() and era.id != sim.state.era_id:
			out.append({"date": first.to_iso(), "text": "Começa a %s" % era.name})
		for c in sim.data.get_all("hype_cycle"):
			if str(c.start) == first.to_year_month():
				out.append({"date": first.to_iso(), "text": "Ciclo: %s" % c.name})
	return out
