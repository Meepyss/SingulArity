class_name RivalSystem
extends RefCounted
## Labs rivais da Fase 1: regras simples, sem economia própria.
##
## Cada rival lança um modelo a cada N meses (com variação sorteada). O modelo
## usa a mesma fórmula do jogador, com parâmetros do arquétipo vindos do JSON:
## quão grande treina, quanto orçamento, quanto alinhamento, com que atraso
## adota técnicas novas e que preço cobra.
## A Fase 2 troca isso por IA de decisão por arquétipo, com caixa e reação ao
## jogador.


static func init_rivals(sim: Simulation) -> void:
	for r in sim.data.get_all("rival"):
		sim.state.rivals[r.id] = {"next_release": str(r.first_release) + "-01", "releases": 0}


static func tick_month(sim: Simulation, date: SimDate) -> void:
	for r in sim.data.get_all("rival"):
		var st: Dictionary = sim.state.rivals.get_or_add(r.id, {"next_release": str(r.first_release) + "-01", "releases": 0})
		var due := SimDate.from_iso(st.next_release)
		if due == null or date.months_since(due) < 0:
			continue
		release(sim, r, st, date)


static func release(sim: Simulation, rival: Dictionary, st: Dictionary, date: SimDate) -> void:
	var rng := sim.rng.stream("rivals")
	var sizes := sim.data.get_all("model_size").filter(func(s): return int(s.unlock_year) <= date.year)
	sizes.sort_custom(func(a, b): return a.params_b < b.params_b)
	var idx := clampi(sizes.size() - 1 + int(rival.size_offset), 0, sizes.size() - 1)
	var size: Dictionary = sizes[idx]
	# Fase 2: os rivais ainda não escolhem ramos exclusivos (isso vem com a IA
	# por arquétipo), então ficam sem as técnicas de ramo, a não ser as que o
	# jogador publicou. Papers do jogador chegam antes do atraso normal.
	var techs := ResearchSystem.known_by(sim, date, int(rival.tech_lag_months)).filter(
		func(id): return IdentitySystem.branch_of(sim, id).is_empty())
	for id in OpennessSystem.leaked_techs(sim, date):
		if not id in techs:
			techs.append(id)
	var team_mult := float(rival.team_quality) * rng.randf_range(0.95, 1.05)
	var scores := ModelSystem.scores_for(sim, size, float(rival.budget_mult), float(rival.alignment_share), techs, team_mult, 50.0)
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
	var price := snappedf(MarketSystem.reference_price(sim, date) * float(rival.price_mult), 0.01)
	MarketSystem.publish(sim, model, rival.name, price)
	var interval := int(rival.release_interval_months) + rng.randi_range(-1, 2)
	var next := date.copy()
	for i in maxi(interval, 1):
		next = _add_month(next)
	st.next_release = next.to_iso()
	sim.notify("%s lançou %s (capacidade %s, $%s por milhão de tokens)." % [rival.name, model.name, Simulation.fmt(model.capability), Simulation.fmt(price, 2)], "rival")


static func _add_month(d: SimDate) -> SimDate:
	if d.month == 12:
		return SimDate.new(d.year + 1, 1, 1)
	return SimDate.new(d.year, d.month + 1, 1)
