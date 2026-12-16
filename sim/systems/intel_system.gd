class_name IntelSystem
extends RefCounted
## Inteligência e relações com rivais (etapa 7 do plano de ritmo).
##
## Inteligência (0 a 100 por rival): quanto você sabe dele. Anda todo mês em
## direção a um alvo que soma uma base, a reputação científica (a comunidade
## conversa), ex-funcionários do rival na sua equipe, analistas contratados e
## parceria ativa. Cada nível revela mais: caixa estimado, pesquisa (ramos e
## técnicas), próximo lançamento e um aviso antes de ele acontecer.
##
## Relação (-100 a 100 por rival): como o rival vê você. Cai quando você o
## passa num lançamento ou leva gente dele; sobe com papers (para labs
## abertos) e parcerias; volta devagar para 0. Rival hostil reage mais forte ao
## seu preço; rival cordial reage menos.
##
## Parceria de pesquisa: custa caixa, exige relação mínima e dura alguns meses.
## Você pesquisa mais rápido e sabe mais do parceiro; em troca, o parceiro
## passa a usar as técnicas que você pesquisou.
##
## Histórico: cada rival guarda a linha do tempo (lançamentos, rodadas, cortes
## de preço, parcerias, falência). As leituras para a interface (painel hoje,
## 3D depois) são `view`, `history` e `relation_label`.

const LEVELS := ["cash", "research", "launch"]


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.intel


static func rcfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.relations


static func _st(sim: Simulation, rival_id: String) -> Dictionary:
	return sim.state.rivals.get(rival_id, {})


# --- Histórico ----------------------------------------------------------------

static func log_event(sim: Simulation, rival_id: String, text: String) -> void:
	var st := _st(sim, rival_id)
	if st.is_empty():
		return
	var h: Array = st.history
	h.append({"date": sim.clock.date.to_iso(), "text": text})
	while h.size() > int(cfg(sim).history_size):
		h.pop_front()


## Linha do tempo do rival, da mais nova para a mais velha.
static func history(sim: Simulation, rival_id: String, n: int = 99) -> Array:
	var h: Array = _st(sim, rival_id).get("history", [])
	var out := []
	for i in range(h.size() - 1, maxi(h.size() - 1 - n, -1), -1):
		out.append(h[i])
	return out


# --- Inteligência ---------------------------------------------------------------

static func intel(sim: Simulation, rival_id: String) -> float:
	return float(_st(sim, rival_id).get("intel", 0.0))


static func ex_employees(sim: Simulation, rival_id: String) -> int:
	return sim.state.employees.filter(func(e): return e.get("from_lab", "") == rival_id).size()


static func is_partner(sim: Simulation, rival_id: String) -> bool:
	var until := str(_st(sim, rival_id).get("partner_until", ""))
	return until != "" and sim.clock.date.to_iso() < until


static func has_analysts(sim: Simulation, rival_id: String) -> bool:
	return bool(_st(sim, rival_id).get("analysts", false))


## Para onde a inteligência anda: cada fonte separada, para a interface mostrar.
static func sources(sim: Simulation, rival_id: String) -> Dictionary:
	var c := cfg(sim)
	var sci := ReputationSystem.value(sim, "scientific")
	return {
		"base": float(c.base),
		"scientific": maxf(0.0, sci - 50.0) * float(c.scientific_per_point),
		"ex_employees": ex_employees(sim, rival_id) * float(c.per_ex_employee),
		"analysts": float(c.analysts_bonus) if has_analysts(sim, rival_id) else 0.0,
		"partner": float(c.partner_bonus) if is_partner(sim, rival_id) else 0.0,
	}


static func target(sim: Simulation, rival_id: String) -> float:
	var total := 0.0
	var s := sources(sim, rival_id)
	for k in s:
		total += float(s[k])
	return clampf(total, 0.0, 100.0)


static func knows(sim: Simulation, rival_id: String, level: String) -> bool:
	return intel(sim, rival_id) >= float(cfg(sim).levels[level])


## Faixa de erro relativa: larga com pouca inteligência, estreita com muita.
static func error_band(sim: Simulation, rival_id: String, max_error: float) -> float:
	return max_error * (1.0 - intel(sim, rival_id) / 100.0)


## O que o jogador sabe do rival agora. Campos ausentes = ainda não sabe.
static func view(sim: Simulation, rival_id: String) -> Dictionary:
	var rival := sim.data.get_item("rival", rival_id)
	var st := _st(sim, rival_id)
	var out := {"intel": intel(sim, rival_id), "relation": float(st.get("relation", 0.0)),
		"relation_label": relation_label(sim, rival_id), "partner": is_partner(sim, rival_id),
		"analysts": has_analysts(sim, rival_id)}
	if st.is_empty() or rival.is_empty():
		return out
	if knows(sim, rival_id, "cash"):
		var err := error_band(sim, rival_id, float(cfg(sim).cash_error))
		out["cash_low"] = int(float(st.cash) * (1.0 - err))
		out["cash_high"] = int(float(st.cash) * (1.0 + err))
	if knows(sim, rival_id, "research"):
		out["branches"] = Array(st.branches).duplicate()
		out["techs"] = RivalSystem.techs_for(sim, rival, st, sim.clock.date).size()
	if knows(sim, rival_id, "launch"):
		out["next_release"] = str(st.next_release).substr(0, 7)
		var best := 0.0
		for e in sim.state.leaderboard:
			if e.lab_id == rival_id:
				best = maxf(best, float(e.capability))
		var err := error_band(sim, rival_id, float(cfg(sim).capability_error))
		var guess := best * (1.0 + float(cfg(sim).capability_step))
		out["next_capability_low"] = guess * (1.0 - err)
		out["next_capability_high"] = guess * (1.0 + err)
	return out


# --- Relações -------------------------------------------------------------------

static func relation(sim: Simulation, rival_id: String) -> float:
	return float(_st(sim, rival_id).get("relation", 0.0))


static func relation_label(sim: Simulation, rival_id: String) -> String:
	var r := relation(sim, rival_id)
	if r <= float(rcfg(sim).hostile_below):
		return "hostil"
	if r >= float(rcfg(sim).cordial_from):
		return "cordial"
	return "neutra"


static func change_relation(sim: Simulation, rival_id: String, delta: float, why: String = "") -> void:
	var st := _st(sim, rival_id)
	if st.is_empty():
		return
	var before := relation_label(sim, rival_id)
	st.relation = clampf(float(st.get("relation", 0.0)) + delta, -100.0, 100.0)
	var after := relation_label(sim, rival_id)
	if after != before:
		var name: String = sim.data.get_item("rival", rival_id).get("name", rival_id)
		var level := "warning" if after == "hostil" else ("success" if after == "cordial" else "info")
		sim.notify("Relação com %s agora é %s%s." % [name, after, (" (%s)" % why) if why != "" else ""], level)
		log_event(sim, rival_id, "Relação com você ficou %s" % after)


## Multiplica a reação de preço do rival: hostil reage mais, cordial menos.
static func price_reaction_mult(sim: Simulation, rival_id: String) -> float:
	match relation_label(sim, rival_id):
		"hostil":
			return float(rcfg(sim).hostile_price_mult)
		"cordial":
			return float(rcfg(sim).cordial_price_mult)
	return 1.0


## Bônus de velocidade de pesquisa enquanto houver parceria ativa.
static func research_mult(sim: Simulation) -> float:
	for r in RivalSystem.active_rivals(sim):
		if is_partner(sim, r.id):
			return 1.0 + float(rcfg(sim).partnership_research_bonus)
	return 1.0


## Técnicas que o parceiro recebe de você (somadas às dele em `techs_for`).
static func shared_techs(sim: Simulation, rival_id: String) -> Array:
	return Array(sim.state.researched).duplicate() if is_partner(sim, rival_id) else []


# --- Ações do jogador -------------------------------------------------------------

static func set_analysts(sim: Simulation, rival_id: String, on: bool) -> String:
	if not RivalSystem.is_active(sim, rival_id):
		return "Esse lab não está no mercado."
	_st(sim, rival_id).analysts = on
	return ""


static func partnership_blocked(sim: Simulation, rival_id: String) -> String:
	var c := rcfg(sim)
	if not RivalSystem.is_active(sim, rival_id):
		return "Esse lab não está no mercado."
	for r in RivalSystem.active_rivals(sim):
		if is_partner(sim, r.id):
			return "Já existe uma parceria ativa (com %s)." % r.name
	if relation(sim, rival_id) < float(c.partnership_min_relation):
		return "A relação com esse lab está ruim demais para uma parceria (mínimo %d)." % int(c.partnership_min_relation)
	if sim.state.cash - int(sim.state.month_acc.get("intel", 0)) < int(c.partnership_cost):
		return "Caixa insuficiente: a parceria custa %s." % FinanceSystem.format_money(int(c.partnership_cost))
	return ""


static func propose_partnership(sim: Simulation, rival_id: String) -> String:
	var err := partnership_blocked(sim, rival_id)
	if err != "":
		return err
	var c := rcfg(sim)
	var cost := int(c.partnership_cost)
	# Como as outras compras do mês, o custo sai do caixa no fechamento.
	sim.state.month_acc["intel"] = int(sim.state.month_acc.get("intel", 0)) + cost
	var until := sim.clock.date.copy()
	for i in int(c.partnership_months):
		until = RivalSystem._add_month(until)
	_st(sim, rival_id).partner_until = until.to_iso()
	change_relation(sim, rival_id, float(c.partnership_relation), "parceria")
	var name: String = sim.data.get_item("rival", rival_id).name
	log_event(sim, rival_id, "Parceria de pesquisa com você até %s" % until.to_year_month())
	sim.notify("Parceria de pesquisa com %s até %s: sua pesquisa rende %d%% a mais, e %s passa a usar as técnicas que você pesquisou." % [
		name, until.to_year_month(), int(100 * float(c.partnership_research_bonus)), name], "success")
	PressSystem.report(sim, "partnership", {"lab": sim.state.company_name, "name": name})
	return ""


## Contratar alguém que veio de um rival: o rival não gosta.
static func on_hire(sim: Simulation, person: Dictionary) -> void:
	var lab := str(person.get("from_lab", ""))
	if lab == "" or not sim.state.rivals.has(lab):
		return
	change_relation(sim, lab, float(rcfg(sim).hire_ex), "você contratou gente de lá")
	log_event(sim, lab, "Perdeu %s para você" % person.name)


## Você lançou: rivais que você passou ficam menos amigáveis; labs abertos
## gostam de papers (chamado pelo OpennessSystem).
static func on_player_launch(sim: Simulation, model: Dictionary, beaten: Array) -> void:
	for id in beaten:
		change_relation(sim, id, float(rcfg(sim).launch_beat), "você passou o modelo deles")


static func on_player_paper(sim: Simulation) -> void:
	for r in RivalSystem.active_rivals(sim):
		if bool(RivalSystem.archetype(sim, r).get("open_weights", false)):
			change_relation(sim, r.id, float(rcfg(sim).paper_open))


## Custo mensal dos analistas (entra na DRE no fechamento).
static func monthly_cost(sim: Simulation) -> int:
	var total := 0
	for r in RivalSystem.active_rivals(sim):
		if has_analysts(sim, r.id):
			total += int(cfg(sim).analysts_cost)
	return total


## Candidato que trabalhava num rival: sorteado num stream próprio, para não
## mudar os outros sorteios do candidato.
static func maybe_ex_rival(sim: Simulation, person: Dictionary) -> void:
	var rivals := RivalSystem.active_rivals(sim)
	if rivals.is_empty():
		return
	var rng := sim.rng.stream("intel")
	if rng.randf() >= float(cfg(sim).ex_rival_chance):
		return
	var r: Dictionary = rivals[rng.randi_range(0, rivals.size() - 1)]
	person["from_lab"] = r.id
	person["salary"] = int(roundf(float(person.salary) * float(cfg(sim).ex_rival_salary_mult) / 100.0) * 100)


# --- Mês ----------------------------------------------------------------------------

static func tick_month(sim: Simulation) -> void:
	var c := cfg(sim)
	var rate := float(c.adjust_rate)
	var drift := float(rcfg(sim).drift_per_month)
	for r in RivalSystem.active_rivals(sim):
		var st := _st(sim, r.id)
		var before_levels := _levels(sim, r.id)
		var t := target(sim, r.id)
		st.intel = snappedf(float(st.intel) + (t - float(st.intel)) * rate, 0.01)
		st.relation = snappedf(float(st.relation) * (1.0 - drift), 0.01)
		var after_levels := _levels(sim, r.id)
		if after_levels > before_levels:
			sim.notify("Inteligência sobre %s: agora você sabe %s." % [r.name, _level_text(LEVELS[after_levels - 1])], "info")
		if str(st.get("partner_until", "")) != "" and sim.clock.date.to_iso() >= str(st.partner_until):
			st.partner_until = ""
			log_event(sim, r.id, "Parceria com você terminou")
			sim.notify("A parceria de pesquisa com %s terminou." % r.name, "info")
		_warn_launch(sim, r, st)


static func _levels(sim: Simulation, rival_id: String) -> int:
	var n := 0
	for l in LEVELS:
		if knows(sim, rival_id, l):
			n += 1
	return n


static func _level_text(level: String) -> String:
	match level:
		"cash":
			return "o caixa estimado"
		"research":
			return "os ramos e o ritmo de pesquisa"
		"launch":
			return "quando sai o próximo modelo"
	return level


## Com inteligência alta, um aviso alguns meses antes do lançamento do rival.
static func _warn_launch(sim: Simulation, rival: Dictionary, st: Dictionary) -> void:
	if not knows(sim, rival.id, "launch"):
		return
	var due := SimDate.from_iso(str(st.next_release))
	if due == null or str(st.get("warned_release", "")) == str(st.next_release):
		return
	var months := due.months_since(sim.clock.date)
	if months < 0 or months > int(cfg(sim).launch_warning_months):
		return
	st.warned_release = str(st.next_release)
	var v := view(sim, rival.id)
	sim.notify("Fontes dizem que %s lança um modelo novo em %s, com capacidade entre %s e %s." % [
		rival.name, due.to_year_month(), Simulation.fmt(v.next_capability_low), Simulation.fmt(v.next_capability_high)], "rival", true)
