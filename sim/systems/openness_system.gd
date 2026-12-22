class_name OpennessSystem
extends RefCounted
## Aberto ou fechado: publicar papers e liberar pesos de modelos.
##
## Publicar paper de uma técnica pesquisada:
##   + reputação científica (maior para técnicas caras) e um pouco de público;
##   + bônus temporário de talento (pesquisadores querem estar onde se publica);
##   - os rivais passam a usar a técnica `paper_rival_lag_months` depois, em vez
##     de esperar o atraso normal do arquétipo deles.
## Liberar os pesos de um modelo lançado:
##   + reputação científica e pública, e o modelo passa a alimentar o
##     ecossistema (desenvolvedores constroem em cima dele);
##   - a receita da API desse modelo cai para `weights_revenue_mult` (muita
##     gente roda o modelo por conta própria);
##   - se a segurança do modelo for baixa, o governo não gosta.
## As duas ações são irreversíveis, de propósito: não dá para "despublicar".
##
## Ecossistema (0 a 100): cresce com o melhor modelo aberto, proporcional a quão
## perto ele está da fronteira do leaderboard, e decai todo mês. Dá utilidade no
## mercado (apps e ferramentas já falam com a sua API) e atrai talento.


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.openness


static func is_published(sim: Simulation, tech_id: String) -> bool:
	for p in sim.state.papers:
		if p.tech_id == tech_id:
			return true
	return false


static func paper_reputation(sim: Simulation, tech_id: String) -> float:
	var c := cfg(sim)
	var cost := float(sim.data.get_item("tech", tech_id).get("research_cost", 0))
	var rep := minf(float(c.paper_reputation_base) + cost * float(c.paper_reputation_per_cost), float(c.paper_reputation_max))
	return rep * IdentitySystem.modifier(sim, "paper_reputation") * FounderSystem.mult(sim, "paper_reputation")


static func publish_paper(sim: Simulation, tech_id: String, override: bool = false) -> String:
	var t := sim.data.get_item("tech", tech_id)
	if t.is_empty():
		return "Tecnologia não encontrada."
	if not tech_id in sim.state.researched:
		return "Só dá para publicar o que o lab já pesquisou."
	if is_published(sim, tech_id):
		return "O paper sobre %s já foi publicado." % t.name
	var veto := InvestorSystem.veto_check(sim, "publish_paper", override)
	if veto != "":
		return veto
	var c := cfg(sim)
	var applied := ReputationSystem.apply(sim, {"scientific": paper_reputation(sim, tech_id), "public": float(c.paper_public_reputation)}, "Paper sobre %s" % t.name)
	var until := sim.clock.date.copy()
	for i in int(c.paper_talent_months):
		until = RivalSystem._add_month(until)
	sim.state.papers.append({"tech_id": tech_id, "date": sim.clock.date.to_iso()})
	SpotlightSystem.on_paper(sim, SpotlightSystem.PLAYER, t.name)
	sim.state.talent_boosts.append({"until": until.to_iso(), "value": float(c.paper_talent_bonus), "source": tech_id})
	sim.notify("Paper publicado: %s (%s). Os rivais vão usar a técnica em %d meses." % [t.name, ReputationSystem.describe(applied), int(c.paper_rival_lag_months)], "success")
	IntelSystem.on_player_paper(sim)
	FounderSystem.gain_xp(sim, "pesquisa", "paper")
	return ""


## Técnicas que os rivais já conhecem por causa de papers do jogador.
static func leaked_techs(sim: Simulation, date: SimDate) -> Array:
	var out := []
	var lag := int(cfg(sim).paper_rival_lag_months)
	for p in sim.state.papers:
		var d := SimDate.from_iso(p.date)
		if d != null and date.months_since(d) >= lag:
			out.append(p.tech_id)
	return out


static func is_open(model: Dictionary) -> bool:
	return bool(model.get("open_weights", false))


static func release_weights(sim: Simulation, model_id: String, override: bool = false) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty():
		return "Modelo não encontrado."
	if not m.launched:
		return "Lance o modelo antes de liberar os pesos."
	if is_open(m):
		return "Os pesos de %s já são abertos." % m.name
	var veto := InvestorSystem.veto_check(sim, "release_weights", override)
	if veto != "":
		return veto
	var c := cfg(sim)
	var deltas: Dictionary = c.weights_reputation.duplicate()
	var safe := float(m.safety) >= float(c.weights_safe_threshold)
	deltas["government"] = float(c.weights_government_safe if safe else c.weights_government_unsafe)
	var applied := ReputationSystem.apply(sim, deltas, "Pesos abertos de %s" % m.name)
	m.open_weights = true
	m.open_date = sim.clock.date.to_iso()
	for entry in sim.state.leaderboard:
		if entry.id == model_id:
			entry.open_weights = true
	SpotlightSystem.on_open_weights(sim, SpotlightSystem.PLAYER, m.name)
	var extra := "" if safe else " O governo se preocupa com um modelo pouco seguro solto por aí."
	sim.notify("Pesos de %s liberados (%s). A receita da API desse modelo cai para %d%%.%s" % [m.name, ReputationSystem.describe(applied), int(100 * float(c.weights_revenue_mult)), extra], "success")
	return ""


## Multiplicador de receita da API para o modelo servido.
static func revenue_mult(sim: Simulation, model: Dictionary) -> float:
	return float(cfg(sim).weights_revenue_mult) if is_open(model) else 1.0


static func talent_bonus(sim: Simulation) -> float:
	var total := sim.state.ecosystem * float(cfg(sim).ecosystem_talent)
	for b in sim.state.talent_boosts:
		total += float(b.value)
	return total


static func market_utility(sim: Simulation) -> float:
	return sim.state.ecosystem * float(cfg(sim).ecosystem_market_utility)


static func tick_month(sim: Simulation, date: SimDate) -> void:
	var c := cfg(sim)
	var s := sim.state
	var today := date.to_iso()
	s.talent_boosts = s.talent_boosts.filter(func(b): return b.until > today)
	var best_open := 0.0
	for m in s.models:
		if is_open(m):
			best_open = maxf(best_open, float(m.capability))
	var frontier := 0.0
	for e in s.leaderboard:
		frontier = maxf(frontier, float(e.capability))
	var relevance := clampf(best_open / frontier, 0.0, 1.0) if frontier > 0.0 else 0.0
	var growth := best_open * float(c.ecosystem_gain_per_capability) * relevance * relevance * IdentitySystem.modifier(sim, "ecosystem_growth")
	s.ecosystem = clampf(s.ecosystem * (1.0 - float(c.ecosystem_decay)) + growth, 0.0, float(c.ecosystem_max))
