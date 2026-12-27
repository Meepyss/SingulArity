class_name ProductSystem
extends RefCounted
## Produtos além da API: chat para consumidor, contratos enterprise, foco
## (especialização) dos modelos e o ecossistema de apps sobre a API.
## Números em `balance.json` (bloco `products`), focos em
## `data/products/focos.json` e clientes em `data/products/clientes.json`.
##
## Chat para consumidor: assinatura mensal. A fatia do público que assina segue
## uma logística da atratividade:
##     u = base + a·(capacidade − melhor rival) + r·(rep. pública − 50)
##         + h·holofote + apelo do foco − e·ln(preço / preço de referência)
##     alvo = usuários potenciais × fatia máxima × 1 / (1 + e^−u)
## Os usuários andam `1 − chat_inertia` do caminho por mês até o alvo. Cada
## usuário consome tokens de inferência: chat e contratos usam o compute antes
## da API. Sem compute para todos, parte dos usuários vai embora.
##
## Contratos enterprise: ofertas aparecem por sorteio (stream "enterprise"),
## cada uma com capacidade, segurança e às vezes foco mínimos. Aceito, o
## contrato paga todo mês enquanto o modelo ativo cumprir as exigências, estiver
## no ar e houver compute. Se falhar num fechamento: multa, reputação pública e
## fim do contrato. Concluído, alguns dão reputação.
##
## Ecossistema de apps: desenvolvedores criam apps sobre a API conforme a
## fatia da API e o preço (mais barato, mais apps). Os apps somam utilidade da
## API no logit do mercado, com retorno decrescente.
##
## Por quê: a API era a única receita. Agora há receitas mais estáveis, mas que
## prendem compute e trazem obrigações.

const FOCUS_DEFAULT := "generalista"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.products


static func ensure_state(sim: Simulation) -> void:
	var s := sim.state
	if s.chat.is_empty():
		s.chat = {"launched": false, "price": float(cfg(sim).chat_reference_price), "users": 0.0, "launched_on": "", "served": 1.0}


# --- Foco do modelo -----------------------------------------------------------------------

static func focus_of(sim: Simulation, model: Dictionary) -> Dictionary:
	var f := sim.data.get_item("model_focus", str(model.get("focus", FOCUS_DEFAULT)))
	return f if not f.is_empty() else sim.data.get_item("model_focus", FOCUS_DEFAULT)


static func available_focuses(sim: Simulation) -> Array:
	return sim.data.get_all("model_focus").filter(func(f): return int(f.unlock_year) <= sim.clock.date.year)


# --- Capacidade reservada -----------------------------------------------------------------

## Milhões de tokens por mês que chat e contratos pedem.
static func reserved_tokens(sim: Simulation) -> float:
	var total := 0.0
	if sim.state.chat.get("launched", false):
		total += float(sim.state.chat.users) * float(cfg(sim).chat_tokens_m_per_user)
	for k in sim.state.enterprise_contracts:
		total += float(k.tokens_m)
	return total + ProjectSystem.reserved_tokens(sim)


## Capacidade que sobra para a API depois de chat e contratos, com a inferência de
## hoje ou com `pflops`.
static func api_capacity(sim: Simulation, model: Dictionary, pflops: float = -1.0) -> float:
	return maxf(0.0, MarketSystem.player_capacity(sim, model, pflops) - reserved_tokens(sim))


## Fração do pedido de chat e contratos que o compute atende (0 a 1).
static func served_fraction(sim: Simulation) -> float:
	var need := reserved_tokens(sim)
	if need <= 0.0:
		return 1.0
	return clampf(MarketSystem.player_capacity(sim, sim.state.active_model()) / need, 0.0, 1.0)


## Custo fixo mensal dos produtos (entra no run rate).
static func monthly_fixed(sim: Simulation) -> int:
	return (int(cfg(sim).chat_monthly_fixed) if sim.state.chat.get("launched", false) else 0) + ProjectSystem.monthly_fixed(sim)


## Fração atendida se um contrato pedindo `extra_tokens` fosse aceito agora.
static func served_after(sim: Simulation, extra_tokens: float) -> float:
	var need := reserved_tokens(sim) + extra_tokens
	if need <= 0.0:
		return 1.0
	return clampf(MarketSystem.player_capacity(sim, sim.state.active_model()) / need, 0.0, 1.0)


# --- Chat para consumidor -----------------------------------------------------------------

static func chat_block_reason(sim: Simulation) -> String:
	var c := cfg(sim)
	if sim.state.chat.get("launched", false):
		return "O chat já foi lançado."
	if sim.clock.date.year < int(c.chat_unlock_year):
		return "Chat para consumidor só faz sentido a partir de %d." % int(c.chat_unlock_year)
	var m := sim.state.active_model()
	if m.is_empty() or float(m.capability) < float(c.chat_min_capability):
		return "Precisa de um modelo na API com capacidade %d ou mais." % int(c.chat_min_capability)
	if int(c.chat_launch_cost) > sim.state.cash:
		return "Caixa insuficiente: lançar o chat custa %s." % FinanceSystem.format_money(int(c.chat_launch_cost))
	return ""


static func launch_chat(sim: Simulation, price: float) -> String:
	var err := chat_block_reason(sim)
	if err != "":
		return err
	if price <= 0.0:
		return "O preço precisa ser positivo."
	sim.state.month_acc.products = int(sim.state.month_acc.get("products", 0)) + int(cfg(sim).chat_launch_cost)
	sim.state.chat.launched = true
	sim.state.chat.price = snappedf(price, 0.5)
	sim.state.chat.launched_on = sim.clock.date.to_iso()
	sim.notify("Chat para consumidor lançado a %s por mês." % FinanceSystem.format_money(int(price)), "success")
	return ""


static func set_chat_price(sim: Simulation, price: float) -> String:
	if not sim.state.chat.get("launched", false):
		return "O chat ainda não foi lançado."
	if price <= 0.0:
		return "O preço precisa ser positivo."
	sim.state.chat.price = snappedf(price, 0.5)
	return ""


static func potential_users(sim: Simulation, date: SimDate) -> float:
	var c := cfg(sim)
	var years := maxf(0.0, (date.year - int(c.chat_unlock_year)) + (date.month - 1) / 12.0)
	return float(c.chat_base_users) * pow(float(c.chat_growth_per_year), years) * SpotlightSystem.market_mult(sim, date) * WorldSystem.demand_mult(sim, date)


static func best_rival_capability(sim: Simulation) -> float:
	var best := 0.0
	for e in sim.state.leaderboard:
		if e.lab_id != MarketSystem.PLAYER and RivalSystem.is_active(sim, e.lab_id):
			best = maxf(best, float(e.capability))
	return best


## Usuários-alvo do chat num mês, com o preço dado (a interface usa para prever).
static func chat_target(sim: Simulation, date: SimDate, price: float) -> float:
	var c := cfg(sim)
	var m := sim.state.active_model()
	if m.is_empty():
		return 0.0
	var u := float(c.chat_base_utility) \
		+ float(c.chat_capability_weight) * (float(m.capability) - best_rival_capability(sim)) \
		+ float(c.chat_reputation_weight) * (ReputationSystem.value(sim, "public") - 50.0) \
		+ float(c.chat_spotlight_weight) * SpotlightSystem.value(sim) \
		+ float(focus_of(sim, m).chat_appeal) \
		- float(c.chat_price_elasticity) * log(maxf(price, 0.01) / float(c.chat_reference_price))
	return potential_users(sim, date) * float(c.chat_max_share) / (1.0 + exp(-u)) * (1.0 - CustomerSystem.gone_share(sim))


static func _tick_chat(sim: Simulation, closed: SimDate, served: float) -> void:
	var chat: Dictionary = sim.state.chat
	if not chat.get("launched", false):
		return
	var c := cfg(sim)
	var online := not sim.state.active_model().is_empty() and not IncidentSystem.is_offline(sim, closed)
	var users := float(chat.users)
	var revenue := 0.0
	if online:
		revenue = users * float(chat.price) * served * FounderSystem.mult(sim, "revenue")
		var target := chat_target(sim, closed, float(chat.price))
		var inertia := float(c.chat_inertia)
		users = inertia * users + (1.0 - inertia) * target
		users *= 1.0 - float(c.chat_unserved_churn) * (1.0 - served)
	else:
		users *= 1.0 - float(c.chat_unserved_churn)
	chat.users = snappedf(users, 1.0)
	chat.served = snappedf(served, 0.001)
	var acc := sim.state.month_acc
	acc.chat_revenue = int(acc.get("chat_revenue", 0)) + int(roundf(revenue))
	acc.products = int(acc.get("products", 0)) + int(c.chat_monthly_fixed)


# --- Contratos enterprise -----------------------------------------------------------------

## Por que o modelo ativo não cumpre o cliente ("" = cumpre).
static func requirement_gap(sim: Simulation, k: Dictionary, model: Dictionary = {}) -> String:
	var m := model if not model.is_empty() else sim.state.active_model()
	if m.is_empty():
		return "nenhum modelo na API"
	if float(m.capability) < float(k.min_capability):
		return "capacidade %s abaixo de %d" % [Simulation.fmt(float(m.capability)), int(k.min_capability)]
	if float(m.safety) < float(k.min_safety):
		return "segurança %s abaixo de %d" % [Simulation.fmt(float(m.safety)), int(k.min_safety)]
	var need := str(k.get("focus", ""))
	if need != "" and str(m.get("focus", FOCUS_DEFAULT)) != need:
		return "precisa de modelo com foco em %s" % str(sim.data.get_item("model_focus", need).get("name", need)).to_lower()
	return ""


static func accept_offer(sim: Simulation, offer_id: String) -> String:
	var o := sim.state.find_by_id(sim.state.enterprise_offers, offer_id)
	if o.is_empty():
		return "Oferta não encontrada."
	var gap := requirement_gap(sim, o)
	if gap != "":
		return "O cliente recusa: %s." % gap
	var k := _normalize(o.duplicate(true))
	k.erase("expires")
	k.months_left = int(o.months)
	k.started = sim.clock.date.to_iso()
	sim.state.enterprise_contracts.append(k)
	sim.state.enterprise_offers.erase(o)
	FounderSystem.gain_xp(sim, "negocios", "contract")
	sim.notify("Contrato fechado com %s: %s por mês durante %d meses." % [o.name, FinanceSystem.format_money(int(o.monthly_value)), int(o.months)], "success")
	return ""


static func decline_offer(sim: Simulation, offer_id: String) -> String:
	var o := sim.state.find_by_id(sim.state.enterprise_offers, offer_id)
	if o.is_empty():
		return "Oferta não encontrada."
	sim.state.enterprise_offers.erase(o)
	return ""


## Campos inteiros como int (JSON chega como float), igual ao que o save devolve.
static func _normalize(k: Dictionary) -> Dictionary:
	for f in ["months", "monthly_value", "penalty", "min_capability", "min_safety"]:
		if k.has(f):
			k[f] = int(k[f])
	return k


static func _log(sim: Simulation, text: String) -> void:
	sim.state.enterprise_log.append({"date": sim.clock.date.to_iso(), "text": text})
	while sim.state.enterprise_log.size() > int(cfg(sim).enterprise_log_size):
		sim.state.enterprise_log.pop_front()


static func _tick_contracts(sim: Simulation, closed: SimDate, served: float) -> void:
	var c := cfg(sim)
	var acc := sim.state.month_acc
	var offline := IncidentSystem.is_offline(sim, closed)
	for k in sim.state.enterprise_contracts.duplicate():
		var gap := requirement_gap(sim, k)
		if gap == "" and offline:
			gap = "modelo fora do ar"
		if gap == "" and served < float(c.enterprise_min_served):
			gap = "faltou compute para atender"
		if gap != "":
			acc.products = int(acc.get("products", 0)) + int(k.penalty)
			var applied := ReputationSystem.apply(sim, {"public": -float(c.enterprise_breach_public)}, "Contrato quebrado com %s" % k.name)
			sim.notify("%s rompeu o contrato (%s). Multa de %s e %s." % [k.name, gap, FinanceSystem.format_money(int(k.penalty)), ReputationSystem.describe(applied)], "error", true)
			_log(sim, "Rompido: %s (%s)" % [k.name, gap])
			sim.state.enterprise_contracts.erase(k)
			continue
		acc.enterprise_revenue = int(acc.get("enterprise_revenue", 0)) + int(k.monthly_value)
		k.months_left = int(k.months_left) - 1
		if int(k.months_left) <= 0:
			var rep: Dictionary = k.get("reputation_done", {})
			var text := ""
			if not rep.is_empty():
				text = " " + ReputationSystem.describe(ReputationSystem.apply(sim, rep, "Contrato cumprido com %s" % k.name))
			sim.notify("Contrato com %s concluído.%s" % [k.name, text], "success")
			_log(sim, "Concluído: %s" % k.name)
			sim.state.enterprise_contracts.erase(k)


static func _tick_offers(sim: Simulation, date: SimDate) -> void:
	var c := cfg(sim)
	var s := sim.state
	for o in s.enterprise_offers.duplicate():
		if date.to_iso() >= str(o.expires):
			s.enterprise_offers.erase(o)
	if s.enterprise_offers.size() >= int(c.enterprise_max_offers) or s.active_model().is_empty():
		return
	var rng := sim.rng.stream("enterprise")
	if rng.randf() >= float(c.enterprise_offer_chance):
		return
	var busy := {}
	for k in s.enterprise_offers + s.enterprise_contracts:
		busy[k.client_id] = true
	var pool := sim.data.get_all("enterprise_client").filter(func(cl): return int(cl.unlock_year) <= date.year and not busy.has(cl.id))
	if pool.is_empty():
		return
	var cl: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	var jitter := float(c.enterprise_value_jitter)
	var expires := date.copy()
	for i in int(c.enterprise_offer_months):
		expires = RivalSystem._add_month(expires)
	var o := cl.duplicate(true)
	o.erase("unlock_year")
	o.client_id = cl.id
	o.id = s.new_id("ent")
	o.monthly_value = int(roundf(float(cl.monthly_value) * (1.0 + rng.randf_range(-jitter, jitter)) / 1000.0) * 1000)
	o.expires = expires.to_iso()
	s.enterprise_offers.append(_normalize(o))
	var gap := requirement_gap(sim, o)
	sim.notify("Proposta enterprise de %s: %s por mês, %d meses.%s" % [o.name, FinanceSystem.format_money(int(o.monthly_value)), int(o.months),
		"" if gap == "" else " Hoje não dá: %s." % gap], "info", gap == "")


# --- Ecossistema de apps ------------------------------------------------------------------

## Utilidade extra da API do jogador no logit: apps sobre a API + foco do modelo.
static func api_utility(sim: Simulation, model: Dictionary) -> float:
	var c := cfg(sim)
	var apps := minf(float(c.apps_utility_max), float(c.apps_utility) * log(1.0 + float(sim.state.api_apps) / float(c.apps_scale)))
	return apps + float(focus_of(sim, model).api_utility)


static func _tick_apps(sim: Simulation, closed: SimDate) -> void:
	var c := cfg(sim)
	var share := float(sim.state.market_share)
	var target := 0.0
	if share > 0.0:
		var ratio := MarketSystem.reference_price(sim, closed) / maxf(float(sim.state.api_price), 0.0001)
		target = float(c.apps_per_share) * share * pow(ratio, float(c.apps_price_exponent))
	var inertia := float(c.apps_inertia)
	sim.state.api_apps = snappedf(inertia * float(sim.state.api_apps) + (1.0 - inertia) * target, 0.1)


# --- Mês --------------------------------------------------------------------------------------

## Fecha produtos do mês (antes da DRE): receita e custos vão para `month_acc`.
static func tick_month(sim: Simulation, closed: SimDate, date: SimDate) -> void:
	var served := served_fraction(sim)
	_tick_chat(sim, closed, served)
	_tick_contracts(sim, closed, served)
	ProjectSystem.tick_products(sim, closed, served)
	_tick_apps(sim, closed)
	_tick_offers(sim, date)
