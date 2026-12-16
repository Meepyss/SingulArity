class_name AutoPlayer
extends RefCounted
## Jogador automático simples, para testes e balanceamento headless.
##
## Não é a IA dos rivais: ele usa as mesmas ações que a interface (os métodos
## públicos da Simulation), então serve de teste de integração do loop inteiro
## e gera telemetria parecida com a de uma pessoa jogando "no básico".
## Existem estilos para comparar estratégias pela telemetria:
##   cauteloso: cresce devagar e guarda caixa
##   agressivo: contrata e aluga mais, aposta em modelos grandes

const STYLES := {
	"cauteloso": {"funding": "anjos", "team": {"research": 2, "training": 2, "product": 1}, "max_burn_share": 0.04, "budget": 1, "price_mult": 1.0, "max_eta": 120},
	"equilibrado": {"funding": "aceleradora", "team": {"research": 3, "training": 3, "product": 2}, "max_burn_share": 0.05, "budget": 2, "price_mult": 0.9, "max_eta": 100},
	"agressivo": {"funding": "fundo_vc", "team": {"research": 4, "training": 5, "product": 3}, "max_burn_share": 0.07, "budget": 2, "price_mult": 0.8, "max_eta": 90},
}

var style: Dictionary
var style_name: String


func _init(p_style: String = "equilibrado") -> void:
	style_name = p_style if STYLES.has(p_style) else "equilibrado"
	style = STYLES[style_name]


## Para ligar direto no sinal month_closed: sim.month_closed.connect(bot.on_month_closed.bind(sim)).
func on_month_closed(_row: Dictionary, sim: Simulation) -> void:
	act(sim)


## Uma rodada de decisões. Chame no início e a cada mês fechado.
func act(sim: Simulation) -> void:
	if sim.state.is_game_over():
		return
	var s := sim.state
	if not s.is_funded():
		sim.accept_funding(style.funding)
	_manage_people(sim)
	_manage_compute(sim)
	_manage_research(sim)
	_manage_models(sim)


func _budget_ok(sim: Simulation, extra_monthly: int) -> bool:
	var s := sim.state
	var revenue := 0
	if not s.statements.is_empty():
		revenue = int(s.statements.back().revenue)
	var burn := FinanceSystem.run_rate(sim) + extra_monthly - revenue
	return burn <= 0 or burn <= float(s.cash) * float(style.max_burn_share)


func _manage_people(sim: Simulation) -> void:
	var s := sim.state
	for team in style.team:
		var want: int = style.team[team]
		while PeopleSystem.team(sim, team).size() < want and not s.candidates.is_empty():
			var best: Dictionary = _best_candidate(sim, team)
			if not _budget_ok(sim, int(best.salary)):
				break
			sim.hire(best.id, team)
	# Aumento para quem está desmotivado por salário.
	for e in s.employees:
		if e.morale < 45:
			var fair := PeopleSystem.market_salary(sim, e)
			if e.salary < fair:
				sim.set_salary(e.id, fair)
	# Se o caixa apertar, demite a pessoa mais cara.
	if FinanceSystem.runway_months(sim) >= 0 and FinanceSystem.runway_months(sim) < 3 and s.employees.size() > 2:
		var priciest: Dictionary = s.employees[0]
		for e in s.employees:
			if e.salary > priciest.salary:
				priciest = e
		sim.fire(priciest.id)


func _best_candidate(sim: Simulation, team: String) -> Dictionary:
	var key: String = {"research": "research", "training": "engineering", "product": "engineering"}[team]
	var best: Dictionary = sim.state.candidates[0]
	for c in sim.state.candidates:
		if float(c.skills[key]) / c.salary > float(best.skills[key]) / best.salary:
			best = c
	return best


func _manage_compute(sim: Simulation) -> void:
	var offers := ComputeSystem.available_offers(sim)
	var best: Dictionary = offers.back()
	_split_compute(sim)
	var guard := 0
	while _budget_ok(sim, int(best.monthly_cost)) and guard < 20:
		sim.rent_compute(best.id, 1)
		guard += 1
	# Aperto de caixa: primeiro para de treinar e põe todo o compute na API
	# (que gera receita); só devolve GPUs se ainda assim estiver queimando caixa.
	var runway := FinanceSystem.runway_months(sim)
	if runway >= 0 and runway < 4:
		if not sim.state.training.is_empty():
			sim.cancel_training()
		sim.set_training_share(0.0)
		if runway < 2:
			for c in sim.state.clusters.duplicate():
				if c.qty > 1:
					sim.release_compute(c.id, int(c.qty / 4) + 1)


## Reserva para a API o compute que a demanda do último mês pediria (+20% de
## folga) e manda o resto para o treino.
func _split_compute(sim: Simulation) -> void:
	var total := ComputeSystem.total_pflops(sim)
	var model := sim.state.active_model()
	if total <= 0.0 or model.is_empty():
		sim.set_training_share(1.0)
		return
	var demand := maxf(float(sim.state.last_market.get("player_demand", 0.0)), float(sim.state.last_market.get("player_demand_target", 0.0)))
	var per_pflops := MarketSystem.player_capacity(sim, model) / maxf(ComputeSystem.inference_pflops(sim), 0.0001)
	if ComputeSystem.inference_pflops(sim) <= 0.0:
		sim.set_training_share(0.5)
		per_pflops = MarketSystem.player_capacity(sim, model) / maxf(ComputeSystem.inference_pflops(sim), 0.0001)
	var need := demand * 1.2 / maxf(per_pflops, 0.0001)
	sim.set_training_share(clampf(1.0 - need / total, 0.0, 0.95))


func _manage_research(sim: Simulation) -> void:
	if ResearchSystem.current_target(sim) != "":
		return
	var cheapest := {}
	for t in sim.data.get_all("tech"):
		if ResearchSystem.status(sim, t.id) == ResearchSystem.Status.AVAILABLE:
			if cheapest.is_empty() or t.research_cost < cheapest.research_cost:
				cheapest = t
	if not cheapest.is_empty():
		sim.enqueue_research(cheapest.id)


func _manage_models(sim: Simulation) -> void:
	var s := sim.state
	# Lança o melhor modelo treinado se ele supera o que está no ar.
	for m in s.models:
		if not m.launched and m.capability > s.active_model().get("capability", 0.0):
			sim.launch_model(m.id)
	var ref := MarketSystem.reference_price(sim, sim.clock.date)
	sim.set_api_price(ref * float(style.price_mult))
	if not s.training.is_empty():
		return
	var techs := ResearchSystem.model_techs(sim, s.researched).filter(
		func(id): return float(sim.data.get_item("tech", id).effects.get("capability", 0.0)) > 0.0)
	var sizes := sim.data.get_all("model_size").filter(func(z): return int(z.unlock_year) <= sim.clock.date.year)
	sizes.sort_custom(func(a, b): return a.params_b > b.params_b)
	for z in sizes:
		var spec := {"size_id": z.id, "budget_mult": style.budget, "alignment_share": 0.1, "techs": techs}
		var est := ModelSystem.estimate(sim, spec)
		if est.errors.is_empty() and est.eta_days <= int(style.max_eta) and est.capability > s.active_model().get("capability", 0.0) + 3.0:
			sim.start_training(spec)
			return
