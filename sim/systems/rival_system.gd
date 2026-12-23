class_name RivalSystem
extends RefCounted
## Labs rivais com personalidade (Fase 2).
##
## Cada rival tem um arquétipo (data/rivals/arquetipos.json) que decide como
## ele age; os números do lab em si continuam em data/rivals/rivais_iniciais.json.
##
## - Economia própria: caixa, receita (a do mercado, a mesma fórmula do
##   jogador), gasto mensal (piso que cresce com o tempo + parte da receita
##   reinvestida, `reinvest`) e custo de treino por lançamento. Sem dinheiro para treinar, o rival adia ou treina menor.
## - Financiamento: big tech tem a matriz por trás e nunca quebra; os outros
##   tentam rodadas quando o caixa aperta. Caixa negativo por
##   `bankrupt_months` meses seguidos: o rival quebra e sai do mercado.
## - Surgem ao longo da partida: rivais com "entry" (AAAA-MM) entram nessa data.
## - Reagem ao jogador:
##     preço: se você cobra menos e tem mais share, o rival corta preço em
##       direção ao seu (`price_reaction` diz quanto por mês); senão volta
##       devagar ao preço do arquétipo;
##     lançamento: se você lança um modelo melhor que o melhor dele, quem tem
##       `launch_reaction_months` antecipa o próximo lançamento e pode treinar
##       com mais orçamento.
## - Ramos exclusivos: cada rival segue até `max_branches` ramos, um lado de
##   cada par, pela preferência do arquétipo. Técnicas de ramo chegam a ele com
##   `branch_lag_months` a mais de atraso (é pesquisa que ele faz sozinho).
## - Papers e pesos: arquétipos abertos publicam técnicas (que ficam mais baratas
##   para você pesquisar) e lançam modelos com pesos abertos.
##
## Por quê: na Fase 1 os rivais eram um calendário. Com caixa e reação, preço e
## ritmo de lançamento do jogador passam a ter resposta, e o mercado muda de
## forma ao longo da partida. Custo: mais variância entre seeds, e a força dos
## rivais depende do balance de `burn_base` e `start_cash`.


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.rivals


static func archetype(sim: Simulation, rival: Dictionary) -> Dictionary:
	return sim.data.get_item("rival_archetype", str(rival.archetype))


static func has_entered(rival: Dictionary, date: SimDate) -> bool:
	var entry := str(rival.get("entry", ""))
	return entry == "" or date.to_iso() >= entry + "-01"


## Labs que podem aparecer nesta partida: os `max_labs` que entram primeiro, a
## começar pelos que já existem em 2017. A ordem devolvida é a do DataRegistry
## (por id), para o limite não mudar a ordem dos sorteios.
static func in_game(sim: Simulation) -> Array:
	var all := sim.data.get_all("rival")
	var by_entry := all.duplicate()
	by_entry.sort_custom(func(a, b): return [str(a.get("entry", "")), a.id] < [str(b.get("entry", "")), b.id])
	var chosen := by_entry.slice(0, int(cfg(sim).max_labs)).map(func(r): return r.id)
	return all.filter(func(r): return r.id in chosen)


static func _new_state(rival: Dictionary) -> Dictionary:
	return {
		"next_release": str(rival.first_release) + "-01",
		"releases": 0,
		"cash": int(rival.start_cash),
		"alive": true,
		"months_negative": 0,
		"branches": [],
		"price": -1.0,
		"budget_boost": 1.0,
		"last_raise": "",
		"intel": 0.0,
		"relation": 0.0,
		"history": [],
		"analysts": false,
		"partner_until": "",
		"warned_release": "",
		"last_incident": "",
		"autonomy": 0,
		"gap": 0.0,
	}


## Saves da Fase 1 só têm next_release e releases.
static func _ensure(st: Dictionary, rival: Dictionary) -> void:
	var fresh := _new_state(rival)
	for k in fresh:
		if not st.has(k):
			st[k] = fresh[k]


## Completa os rivais de saves antigos ao carregar, antes de qualquer tela ler.
static func ensure_all(sim: Simulation) -> void:
	for r in sim.data.get_all("rival"):
		if sim.state.rivals.has(r.id):
			_ensure(sim.state.rivals[r.id], r)


static func init_rivals(sim: Simulation) -> void:
	for r in in_game(sim):
		if has_entered(r, sim.clock.date):
			sim.state.rivals[r.id] = _new_state(r)


static func is_active(sim: Simulation, lab_id: String) -> bool:
	var st: Dictionary = sim.state.rivals.get(lab_id, {})
	return not st.is_empty() and bool(st.get("alive", true))


static func active_rivals(sim: Simulation) -> Array:
	return sim.data.get_all("rival").filter(func(r): return is_active(sim, r.id))


static func years(sim: Simulation, date: SimDate) -> float:
	return (date.year - sim.clock.start_date.year) + (date.month - 1) / 12.0


static func monthly_burn(sim: Simulation, rival: Dictionary, date: SimDate) -> int:
	return int(float(archetype(sim, rival).burn_base) * pow(float(cfg(sim).burn_growth_per_year), years(sim, date)))


## Custo de um PF-dia na nuvem mais barata disponível no ano.
static func pflop_day_cost(sim: Simulation, date: SimDate) -> float:
	var best := INF
	for g in sim.data.get_all("gpu"):
		if int(g.unlock_year) <= date.year:
			best = minf(best, float(g.monthly_cost) / (float(g.pflops) * 30.0))
	return best * float(SupplierSystem.cfg(sim).gpu_price_mult) if best < INF else 1000.0


static func tick_month(sim: Simulation, date: SimDate) -> void:
	for r in in_game(sim):
		if not sim.state.rivals.has(r.id):
			if has_entered(r, date):
				sim.state.rivals[r.id] = _new_state(r)
				sim.notify("Novo lab no mercado: %s (%s). %s" % [r.name, archetype(sim, r).get("name", r.archetype), r.get("description", "")], "rival", true)
			continue
		var st: Dictionary = sim.state.rivals[r.id]
		_ensure(st, r)
		if not st.alive:
			continue
		_finances(sim, r, st, date)
		if not st.alive:
			continue
		_react_price(sim, r, st, date)
		_automate(sim, r, st, date)
		var due := SimDate.from_iso(st.next_release)
		# Quem cumpre o pacto de ritmo lança mais devagar.
		var wait := int(LoopSystem.cfg(sim).pact_release_delay_months) if LoopSystem.pact_holds(sim, r.id) else 0
		if due == null or date.months_since(due) < wait:
			continue
		release(sim, r, st, date)


# --- Economia ---------------------------------------------------------------

static func _finances(sim: Simulation, rival: Dictionary, st: Dictionary, date: SimDate) -> void:
	var c := cfg(sim)
	var arch := archetype(sim, rival)
	var revenue := int(roundf(float(sim.state.last_market.get("revenue", {}).get(rival.id, 0.0))))
	# Gasto = piso que cresce com o tempo + a fração da receita que o arquétipo
	# reinveste (equipe, compute de pesquisa, vendas). Startups reinvestem tudo e
	# vivem de rodadas; quem reinveste menos acumula caixa.
	var burn := monthly_burn(sim, rival, date)
	st.cash = int(st.cash) + revenue - burn - int(revenue * float(arch.reinvest))
	if int(st.cash) < burn * int(c.runway_months_to_raise):
		if bool(arch.parent_backing):
			st.cash = int(st.cash) + burn * int(c.raise_months_of_burn)
		elif _can_try_raise(sim, st, date):
			st.last_raise = date.to_iso()
			var share := float(sim.state.last_market.get("shares", {}).get(rival.id, 0.0))
			var chance := float(arch.raise_chance) * clampf(0.4 + share * 4.0, 0.0, 1.0)
			if sim.rng.stream("rivals").randf() < chance:
				var amount := maxi(burn * int(c.raise_months_of_burn), revenue * 24)
				st.cash = int(st.cash) + amount
				sim.notify("%s captou %s com investidores." % [rival.name, FinanceSystem.format_money_short(amount)], "rival")
				IntelSystem.log_event(sim, rival.id, "Captou %s" % FinanceSystem.format_money_short(amount))
	if int(st.cash) < 0:
		st.months_negative = int(st.months_negative) + 1
		if int(st.months_negative) >= int(c.bankrupt_months):
			st.alive = false
			sim.notify("%s quebrou e saiu do mercado. Os clientes dele procuram outro fornecedor." % rival.name, "rival")
			PressSystem.report(sim, "rival_bankrupt", {"lab": rival.name})
			IntelSystem.log_event(sim, rival.id, "Quebrou e saiu do mercado")
	else:
		st.months_negative = 0


static func _can_try_raise(sim: Simulation, st: Dictionary, date: SimDate) -> bool:
	if str(st.last_raise) == "":
		return true
	var last := SimDate.from_iso(st.last_raise)
	return last == null or date.months_since(last) >= int(cfg(sim).raise_interval_months)


# --- Automação --------------------------------------------------------------

## Rivais passam o trabalho aos modelos no ritmo do arquétipo: a fase chega
## `automation_lag_months` depois da técnica dela, se o modelo no ar tiver a
## capacidade. Ganham capacidade, e o que não revisam vira lacuna.
static func _automate(sim: Simulation, rival: Dictionary, st: Dictionary, date: SimDate) -> void:
	var arch := archetype(sim, rival)
	var own := latest_entry(sim, rival.id)
	if own.is_empty():
		return
	var limite := int(LoopSystem.cfg(sim).pact_max_level) if LoopSystem.pact_holds(sim, rival.id) else AutomationSystem.phases(sim).size()
	st.autonomy = mini(int(st.autonomy), limite)
	for p in AutomationSystem.phases(sim):
		var since := SimDate.new(int(sim.data.get_item("tech", p.tech).unlock_year), 1, 1)
		if int(p.level) > limite:
			continue
		if int(p.level) == int(st.autonomy) + 1 and date.months_since(since) >= int(arch.automation_lag_months) and float(own.capability) >= float(p.min_capability):
			st.autonomy = int(p.level)
			IntelSystem.log_event(sim, rival.id, "Equipes na fase %s" % p.name)
			if float(p.gap) > 0.0:
				sim.notify(("%s já tem equipes inteiras só de agentes." if p.get("stations", false) else "%s entregou a maior parte do trabalho das equipes aos próprios modelos.") % rival.name, "rival")
			break
	var opened := float(AutomationSystem.phase(sim, int(st.autonomy)).get("gap", 0.0))
	st.gap = minf(float(st.gap) + opened * (1.0 - float(arch.automation_review)) * (1.0 - AuditSystem.real_safety(own) / 100.0), float(AuditSystem.cfg(sim).gap_max))


# --- Preço ------------------------------------------------------------------

static func base_price(sim: Simulation, rival: Dictionary, date: SimDate) -> float:
	return MarketSystem.reference_price(sim, date) * float(rival.price_mult)


static func latest_entry(sim: Simulation, lab_id: String) -> Dictionary:
	for i in range(sim.state.leaderboard.size() - 1, -1, -1):
		if sim.state.leaderboard[i].lab_id == lab_id:
			return sim.state.leaderboard[i]
	return {}


static func _react_price(sim: Simulation, rival: Dictionary, st: Dictionary, date: SimDate) -> void:
	var entry := latest_entry(sim, rival.id)
	if entry.is_empty():
		return
	var c := cfg(sim)
	var price := float(entry.price)
	var base := base_price(sim, rival, date)
	var shares: Dictionary = sim.state.last_market.get("shares", {})
	var mine := sim.state.api_price
	var player_on := not sim.state.active_model().is_empty()
	var reaction := minf(1.0, float(archetype(sim, rival).price_reaction) * IntelSystem.price_reaction_mult(sim, rival.id))
	var new_price := price
	if player_on and mine < price and float(shares.get("player", 0.0)) > float(shares.get(rival.id, 0.0)) and reaction > 0.0:
		var target := maxf(mine * float(c.undercut), MarketSystem.reference_price(sim, date) * float(c.price_floor_mult))
		new_price = price + (target - price) * reaction
		if new_price < price * 0.9:
			sim.notify("%s cortou o preço para $%s por milhão de tokens em resposta ao seu." % [rival.name, Simulation.fmt(new_price, 2)], "rival")
			IntelSystem.log_event(sim, rival.id, "Cortou o preço para $%s em resposta ao seu" % Simulation.fmt(new_price, 2))
	else:
		new_price = price + (base - price) * float(c.price_recovery)
	entry.price = snappedf(maxf(new_price, 0.01), 0.01)
	st.price = entry.price


# --- Lançamentos ------------------------------------------------------------

static func release(sim: Simulation, rival: Dictionary, st: Dictionary, date: SimDate) -> void:
	var rng := sim.rng.stream("rivals")
	var arch := archetype(sim, rival)
	var sizes := sim.data.get_all("model_size").filter(func(s): return int(s.unlock_year) <= date.year)
	sizes.sort_custom(func(a, b): return a.params_b < b.params_b)
	var idx := clampi(sizes.size() - 1 + int(rival.size_offset), 0, sizes.size() - 1)
	var techs := techs_for(sim, rival, st, date)
	var team_mult := float(rival.team_quality) * rng.randf_range(0.95, 1.05) * (1.0 + int(st.autonomy) * float(cfg(sim).automation_capability))
	var budget := float(rival.budget_mult) * float(st.budget_boost)
	var cost_per := pflop_day_cost(sim, date)
	var size: Dictionary = sizes[idx]
	var scores := ModelSystem.scores_for(sim, size, budget, float(rival.alignment_share), techs, team_mult, 50.0)
	var cost := int(scores.compute_pflop_days * cost_per)
	# Sem caixa: tenta um tamanho abaixo; se nem assim, adia um mês.
	if cost > int(st.cash) and not bool(arch.parent_backing) and idx > 0:
		size = sizes[idx - 1]
		scores = ModelSystem.scores_for(sim, size, budget, float(rival.alignment_share), techs, team_mult, 50.0)
		cost = int(scores.compute_pflop_days * cost_per)
	if cost > int(st.cash) and not bool(arch.parent_backing):
		st.next_release = _add_month(date).to_iso()
		return
	st.cash = int(st.cash) - cost
	st.budget_boost = 1.0
	st.releases += 1
	var model := {
		"id": "%s_%d" % [rival.id, st.releases],
		"lab_id": rival.id,
		"name": "%s %d" % [rival.name.split(" ")[0], st.releases],
		"size_name": size.name,
		"capability": scores.capability,
		"safety": scores.safety,
		"inference_cost": scores.inference_cost,
	}
	var price := snappedf(base_price(sim, rival, date), 0.01)
	var previous_best := SpotlightSystem.best_capability(sim)
	MarketSystem.publish(sim, model, rival.name, price)
	sim.state.leaderboard.back().gap = float(st.gap)
	SpotlightSystem.on_launch(sim, rival.id, model, previous_best)
	SpotlightSystem.check_milestones(sim, rival.id, model)
	st.price = price
	var open := bool(arch.open_weights)
	if open:
		sim.state.leaderboard.back().open_weights = true
		SpotlightSystem.on_open_weights(sim, rival.id, model.name)
	var interval := int(rival.release_interval_months) + rng.randi_range(-1, 2)
	var next := date.copy()
	for i in maxi(interval, 1):
		next = _add_month(next)
	st.next_release = next.to_iso()
	sim.notify("%s lançou %s (capacidade %s, $%s por milhão de tokens%s)." % [rival.name, model.name, Simulation.fmt(model.capability), Simulation.fmt(price, 2), ", pesos abertos" if open else ""], "rival")
	IntelSystem.log_event(sim, rival.id, "Lançou %s (capacidade %s)" % [model.name, Simulation.fmt(model.capability)])
	if rng.randf() < float(arch.paper_chance):
		_publish_paper(sim, rival, techs)


## Técnicas que o rival usa: as que o mundo já conhece com o atraso dele,
## respeitando os ramos que ele escolheu, mais as que o jogador publicou.
static func techs_for(sim: Simulation, rival: Dictionary, st: Dictionary, date: SimDate) -> Array:
	var known := ResearchSystem.known_by(sim, date, int(rival.tech_lag_months))
	# Ramos exclusivos chegam aos rivais com atraso extra: é pesquisa de fronteira,
	# que o rival precisa desenvolver sozinho, e cada rival segue poucos ramos.
	var branch_known := ResearchSystem.known_by(sim, date, int(rival.tech_lag_months) + int(cfg(sim).branch_lag_months))
	_choose_branches(sim, rival, st, branch_known)
	var out := known.filter(func(id):
		var b := IdentitySystem.branch_of(sim, id)
		return b.is_empty() or (b.id in st.branches and id in branch_known))
	for id in OpennessSystem.leaked_techs(sim, date) + IntelSystem.shared_techs(sim, rival.id):
		if not id in out:
			out.append(id)
	return out


static func _choose_branches(sim: Simulation, rival: Dictionary, st: Dictionary, known: Array) -> void:
	var prefs: Array = archetype(sim, rival).get("branch_preferences", [])
	for b in sim.data.get_all("research_branch"):
		if st.branches.size() >= int(cfg(sim).max_branches):
			return
		if b.id in st.branches:
			continue
		var taken := false
		for ex in b.excludes:
			if ex in st.branches:
				taken = true
		if taken or Array(b.techs).filter(func(t): return t in known).is_empty():
			continue
		var pair: Array = [b.id] + Array(b.excludes)
		var pick := ""
		for p in prefs:
			if p in pair:
				pick = p
				break
		if pick == "":
			pick = pair[sim.rng.stream("rivals").randi_range(0, pair.size() - 1)]
		st.branches.append(pick)


static func _publish_paper(sim: Simulation, rival: Dictionary, techs: Array) -> void:
	var fresh := techs.filter(func(id): return not id in sim.state.rival_papers)
	if fresh.is_empty():
		return
	fresh.sort_custom(func(a, b): return int(sim.data.get_item("tech", a).unlock_year) > int(sim.data.get_item("tech", b).unlock_year))
	var id: String = fresh[0]
	sim.state.rival_papers.append(id)
	SpotlightSystem.on_paper(sim, rival.id, sim.data.get_item("tech", id).name)
	var note := "" if id in sim.state.researched else " Pesquisar essa técnica fica %d%% mais barato para você." % int(100 * float(cfg(sim).paper_discount))
	sim.notify("%s publicou um paper sobre %s.%s" % [rival.name, sim.data.get_item("tech", id).name, note], "rival")


## Resposta a um lançamento do jogador: quem reage antecipa o próximo modelo.
static func on_player_launch(sim: Simulation, model: Dictionary) -> void:
	var next_month := _add_month(sim.clock.date)
	var beaten := []
	for r in active_rivals(sim):
		var top := 0.0
		var has_model := false
		for e in sim.state.leaderboard:
			if e.lab_id == r.id:
				top = maxf(top, float(e.capability))
				has_model = true
		if has_model and float(model.capability) > top:
			beaten.append(r.id)
	IntelSystem.on_player_launch(sim, model, beaten)
	for r in active_rivals(sim):
		var arch := archetype(sim, r)
		var months := int(arch.launch_reaction_months)
		if months <= 0:
			continue
		var best := 0.0
		for e in sim.state.leaderboard:
			if e.lab_id == r.id:
				best = maxf(best, float(e.capability))
		if float(model.capability) <= best:
			continue
		var st: Dictionary = sim.state.rivals[r.id]
		var due := SimDate.from_iso(st.next_release)
		if due == null:
			continue
		var target := due
		for i in months:
			target = _sub_month(target)
		if target.to_iso() < next_month.to_iso():
			target = next_month
		if target.to_iso() >= due.to_iso():
			continue
		st.next_release = target.to_iso()
		st.budget_boost = float(arch.launch_budget_boost)
		sim.notify("%s reage ao %s e antecipa o próximo lançamento para %s." % [r.name, model.name, target.to_year_month()], "rival")


## Desconto de pesquisa para técnicas que algum rival publicou.
static func research_discount(sim: Simulation, tech_id: String) -> float:
	return 1.0 - float(cfg(sim).paper_discount) if tech_id in sim.state.rival_papers else 1.0


static func _add_month(d: SimDate) -> SimDate:
	if d.month == 12:
		return SimDate.new(d.year + 1, 1, 1)
	return SimDate.new(d.year, d.month + 1, 1)


static func _sub_month(d: SimDate) -> SimDate:
	if d.month == 1:
		return SimDate.new(d.year - 1, 12, 1)
	return SimDate.new(d.year, d.month - 1, 1)
