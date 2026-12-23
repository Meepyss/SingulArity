class_name MarketSystem
extends RefCounted
## Mercado de API, benchmarks e leaderboard.
##
## Demanda estatística (logit multinomial), não agentes:
##   utilidade_i = a·capacidade + g·segurança − b·ln(preço / preço_ref) + bônus de produto
##   share_i     = e^u_i / (e^u_0 + Σ e^u_j)
## u_0 é a "opção de fora" (não usar LLM). Com modelos fracos, muita gente fica
## de fora; conforme a capacidade sobe, o mercado todo adota.
## Por quê: é barato de rodar, fácil de balancear e já cria o dilema preço vs.
## volume.
## Inércia: clientes não trocam de fornecedor de uma vez. A fatia de cada lab
## anda `share_inertia` (padrão 50%) do caminho por mês em direção ao alvo do
## logit. Um lançamento rival tira metade do efeito no primeiro mês, o que dá
## tempo de reagir. Custo: um modelo novo também demora para pegar tração.
## Saída mais rápida que a chegada: quando o alvo do jogador cai, a fatia dele
## anda `customers.leave_rate`. A demanda que ele não atende por falta de compute
## vai em parte para os rivais (`customers.unserved_to_rivals`). Chat e contratos enterprise usam o compute
## antes da API (`ProductSystem.api_capacity`).

const PLAYER := "player"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.market


static func _years(sim: Simulation, date: SimDate) -> float:
	return (date.year - sim.clock.start_date.year) + (date.month - 1) / 12.0


## Anos de crescimento cheio até a data. O mercado cresce no ritmo cheio até
## `growth_full_years`; depois, cada ano rende `growth_slowdown` do anterior.
## Sem isso o mercado dobraria de valor todo ano para sempre.
static func growth_years(sim: Simulation, date: SimDate) -> float:
	var full := float(cfg(sim).growth_full_years)
	var years := _years(sim, date)
	if years <= full:
		return years
	var slow := float(cfg(sim).growth_slowdown)
	return full + (pow(slow, years - full) - 1.0) / log(slow)


## Ritmo de crescimento do mercado hoje, de 1 (cheio) a perto de 0 (maduro).
static func growth_pace(sim: Simulation, date: SimDate) -> float:
	return pow(float(cfg(sim).growth_slowdown), maxf(_years(sim, date) - float(cfg(sim).growth_full_years), 0.0))


## Tamanho potencial do mercado (milhões de tokens por mês).
static func potential_tokens(sim: Simulation, date: SimDate) -> float:
	return float(cfg(sim).base_tokens_m) * pow(float(cfg(sim).growth_per_year), growth_years(sim, date)) * SpotlightSystem.market_mult(sim, date) * WorldSystem.demand_mult(sim, date)


## Preço de referência do mercado ($ por milhão de tokens). Cai com o tempo.
static func reference_price(sim: Simulation, date: SimDate) -> float:
	return float(cfg(sim).reference_price) * pow(float(cfg(sim).price_decay_per_year), _years(sim, date))


static func product_bonus(sim: Simulation) -> float:
	var c := cfg(sim)
	var total := AutomationSystem.units(sim, "product") * float(c.product_bonus_per_person) * float(AutomationSystem.cfg(sim).agent_skill) / 100.0 * 2.0
	for e in PeopleSystem.available(sim, "product"):
		total += float(c.product_bonus_per_person) * (0.5 * e.skills.engineering + 0.3 * e.skills.data + 0.2 * e.skills.research) / 100.0 * PeopleSystem.productivity(sim, e) * 2.0
	return minf(total, float(c.product_bonus_max)) * AutomationSystem.output_mult(sim, "product")


## Milhões de tokens por mês que o compute de inferência consegue servir.
## A equipe de produto otimiza o serving e aumenta a capacidade.
static func player_capacity(sim: Simulation, model: Dictionary, pflops: float = -1.0) -> float:
	return (ComputeSystem.inference_pflops(sim) if pflops < 0.0 else pflops) * capacity_per_pflops(sim, model)


static func capacity_per_pflops(sim: Simulation, model: Dictionary) -> float:
	if model.is_empty():
		return 0.0
	var c := cfg(sim)
	var boost := 1.0 + float(c.product_capacity_bonus) * product_bonus(sim) / float(c.product_bonus_max) * (1.0 + TeamSystem.focus_effect(sim, "product", "capacity"))
	boost *= 1.0 + SupplierSystem.perk(sim, "inference_capacity")
	return float(c.tokens_m_per_pflops_month) / maxf(float(model.inference_cost), 0.01) * boost


## Ofertas ativas: o último modelo de cada rival e o modelo ativo do jogador.
static func offerings(sim: Simulation, player_price: float, date: SimDate = null) -> Array:
	var out := []
	var latest := {}
	for m in sim.state.leaderboard:
		if m.lab_id != PLAYER and RivalSystem.is_active(sim, m.lab_id):
			latest[m.lab_id] = m
	for lab_id in latest:
		out.append({"lab_id": lab_id, "model": latest[lab_id], "price": float(latest[lab_id].price)})
	var mine := sim.state.active_model()
	if not mine.is_empty() and not IncidentSystem.is_offline(sim, date):
		out.append({"lab_id": PLAYER, "model": mine, "price": player_price})
	return out


## Calcula demanda e tokens servidos de cada lab num mês. Não muda o estado:
## o painel de preço usa a mesma função para mostrar a previsão.
static func simulate(sim: Simulation, date: SimDate, player_price: float) -> Dictionary:
	var c := cfg(sim)
	var ref := reference_price(sim, date)
	var offers := offerings(sim, player_price, date)
	var exp_sum := exp(float(c.outside_option_utility))
	var utils := {}
	for o in offers:
		var u: float = float(c.capability_weight) * o.model.capability + float(c.safety_weight) * o.model.safety \
			- float(c.price_elasticity) * log(maxf(o.price, 0.0001) / ref)
		if o.lab_id == PLAYER:
			u += product_bonus(sim) * (1.0 + TeamSystem.focus_effect(sim, "product", "appeal")) + ReputationSystem.market_utility(sim) + OpennessSystem.market_utility(sim) + ProductSystem.api_utility(sim, o.model) + BetSystem.effect(sim, "appeal")
		utils[o.lab_id] = u
		exp_sum += exp(u)
	var potential := potential_tokens(sim, date)
	var inertia := float(c.get("share_inertia", 0.0))
	var prev: Dictionary = sim.state.last_market.get("fractions", {})
	var fractions := {}
	var targets := {}
	var demand := {}
	var served := {}
	var revenue := {}
	var total_served := 0.0
	var unserved := 0.0
	# Clientes que assinaram com um rival não voltam antes do fim do contrato.
	var gone := CustomerSystem.gone_share(sim)
	var wish: float = exp(utils.get(PLAYER, -INF)) / exp_sum
	for o in offers:
		var target: float = exp(utils[o.lab_id]) / exp_sum
		if o.lab_id == PLAYER:
			target *= 1.0 - gone
		else:
			target += wish * _gone_to(sim, o.lab_id, gone)
		var before := float(prev.get(o.lab_id, 0.0))
		var move := 1.0 - inertia
		if o.lab_id == PLAYER and target < before:
			move = CustomerSystem.leave_rate(sim)
		var frac: float = before + move * (target - before)
		fractions[o.lab_id] = frac
		targets[o.lab_id] = potential * target
		var d: float = potential * frac
		var sv := d
		if o.lab_id == PLAYER:
			sv = minf(d, ProductSystem.api_capacity(sim, o.model))
			unserved = d - sv
		demand[o.lab_id] = d
		served[o.lab_id] = sv
		revenue[o.lab_id] = sv * o.price
		if o.lab_id == PLAYER:
			# Pesos abertos: muita gente roda o modelo por conta própria.
			revenue[o.lab_id] *= OpennessSystem.revenue_mult(sim, o.model) * IdentitySystem.modifier(sim, "revenue") * FounderSystem.mult(sim, "revenue")
		total_served += sv
	# Quem ficou sem resposta procura outro lab, na proporção do tamanho de cada um.
	var others: float = demand.keys().reduce(func(a, id): return a + (0.0 if id == PLAYER else demand[id]), 0.0)
	if unserved > 0.0 and others > 0.0:
		var moved := unserved * float(CustomerSystem.cfg(sim).unserved_to_rivals)
		for o in offers:
			if o.lab_id != PLAYER:
				var extra: float = moved * demand[o.lab_id] / others
				served[o.lab_id] += extra
				revenue[o.lab_id] += extra * o.price
		total_served += moved
	var shares := {}
	for lab_id in served:
		shares[lab_id] = served[lab_id] / total_served if total_served > 0.0 else 0.0
	return {
		"potential": potential,
		"reference_price": ref,
		"demand": demand,
		"served": served,
		"revenue": revenue,
		"shares": shares,
		"adoption": (exp_sum - exp(float(c.outside_option_utility))) / exp_sum,
		"fractions": fractions,
		"player_demand": demand.get(PLAYER, 0.0),
		"player_demand_target": targets.get(PLAYER, 0.0),
		"player_served": served.get(PLAYER, 0.0),
		"player_capacity": ProductSystem.api_capacity(sim, sim.state.active_model()),
		"product_reserved": ProductSystem.reserved_tokens(sim),
		"player_revenue": int(roundf(revenue.get(PLAYER, 0.0))),
	}


## Parte dos clientes do jogador presa neste rival. Se os contratos passam do
## limite, cada rival fica com a sua proporção dele.
static func _gone_to(sim: Simulation, lab_id: String, limit: float) -> float:
	var all := 0.0
	var mine := 0.0
	for g in sim.state.customers.gone:
		all += float(g.slice)
		if g.rival_id == lab_id:
			mine += float(g.slice)
	return mine * minf(1.0, limit / all) if all > 0.0 else 0.0


## Previsão para o painel de preço: mês corrente, preço hipotético.
static func preview(sim: Simulation, price: float) -> Dictionary:
	return simulate(sim, sim.clock.date, price)


static func set_price(sim: Simulation, price: float) -> String:
	if price <= 0.0:
		return "O preço precisa ser positivo."
	var cap := CustomerSystem.price_cap(sim)
	if cap > 0.0 and price > cap:
		return "Você prometeu aos clientes manter $%s até %s." % [Simulation.fmt(cap, 2), str(sim.state.customers.cap_until).left(7)]
	sim.state.api_price = snappedf(price, 0.01)
	return ""


## Fecha o mercado do mês e guarda o resultado. Devolve a receita do jogador.
static func tick_month(sim: Simulation, closed: SimDate) -> int:
	var s := sim.state
	var result := simulate(sim, closed, s.api_price)
	s.last_market = result
	s.market_share = result.shares.get(PLAYER, 0.0)
	var labs: Array = [PLAYER] + RivalSystem.in_game(sim).map(func(r): return r.id)
	for lab_id in labs:
		var series: Array = s.share_history.get_or_add(lab_id, [])
		series.append(result.shares.get(lab_id, 0.0))
	if result.player_demand > result.player_capacity * 1.05 and not s.active_model().is_empty():
		sim.notify("Demanda acima da capacidade: %d%% dos pedidos ficaram sem resposta. Aumente a inferência ou o preço." % int(100.0 * (1.0 - result.player_capacity / result.player_demand)), "warning")
	return result.player_revenue


# --- Leaderboard e benchmarks -----------------------------------------------

## Publica um modelo no leaderboard, com o ruído de cada benchmark sorteado uma
## vez só (o mesmo modelo não muda de nota a cada vez que a tela abre).
static func publish(sim: Simulation, model: Dictionary, lab_name: String, price: float = -1.0) -> void:
	var rng := sim.rng.stream("benchmarks")
	var noise := {}
	for b in sim.data.get_all("benchmark"):
		noise[b.id] = rng.randf_range(-3.0, 3.0)
	sim.state.leaderboard.append({
		"id": model.id,
		"lab_id": model.lab_id,
		"lab_name": lab_name,
		"name": model.name,
		"size_name": model.get("size_name", ""),
		"date": sim.clock.date.to_iso(),
		"capability": model.capability,
		"safety": model.safety,
		"inference_cost": model.inference_cost,
		"price": price,
		"noise": noise,
	})


## Nota de 0 a 100. Benchmarks saturam: um modelo bom tira quase 100 num teste
## fácil, e os testes difíceis (que surgem depois) voltam a separar os labs.
static func benchmark_score(bench: Dictionary, entry: Dictionary) -> float:
	var x: float = float(bench.capability_weight) * entry.capability + float(bench.safety_weight) * entry.safety
	var score := 100.0 * (1.0 - exp(-x / float(bench.difficulty)))
	return clampf(score + float(entry.noise.get(bench.id, 0.0)), 0.0, 100.0)


static func visible_benchmarks(sim: Simulation) -> Array:
	var year := sim.clock.date.year
	return sim.data.get_all("benchmark").filter(func(b): return int(b.intro_year) <= year)


## Leaderboard ordenado por capacidade (o "índice geral").
static func ranking(sim: Simulation) -> Array:
	var rows := sim.state.leaderboard.duplicate()
	rows.sort_custom(func(a, b): return a.capability > b.capability)
	return rows
