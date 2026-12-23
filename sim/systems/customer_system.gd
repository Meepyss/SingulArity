class_name CustomerSystem
extends RefCounted
## Clientes: o que custa atender, e os rivais que tentam levá-los.
##
## Atendimento (`data/market/atendimento.json`): suporte, vendas e cobrança levam
## uma parte da receita, que cresce com o tamanho do lab. Os rivais já reinvestem
## quase tudo o que ganham; antes disto o jogador guardava 80% de cada venda. O
## nível escolhido troca margem por fidelidade.
##
## Saída de clientes: quem tem coisa melhor na praça perde clientes mais rápido
## do que ganha (`leave_rate`), e o pedido que fica sem resposta vai para os
## rivais, em vez de sumir (ver MarketSystem.simulate).
##
## Investida: um rival escolhe parte dos seus clientes e faz uma proposta. A
## chance cresce com a sua fatia e com a vantagem do modelo dele. Até o fim do
## mês seguinte o jogador cobre a oferta (dinheiro), baixa o preço (margem, por
## meses) ou deixa ir. Quem vai assina com o rival por `gone_months`.
##
## Estado em `state.customers`: {service, service_since, raids, gone, last_raid,
## price_cap, cap_until, raids_total, raids_held, log}
## - raids: [{key, rival_id, slice, value, cost, created, deadline}]
## - gone: [{rival_id, slice, until}] clientes presos em contrato com um rival

const DEFAULT := "padrao"
const COVER := "cobrir"
const CUT := "baixar"
const LET_GO := "deixar"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.customers


static func ensure_state(sim: Simulation) -> void:
	sim.state.customers.merge({"service": DEFAULT, "service_since": "", "raids": [], "gone": [], "last_raid": "",
		"price_cap": 0.0, "cap_until": "", "raids_total": 0, "raids_held": 0, "log": []})


# --- Atendimento --------------------------------------------------------------

static func levels(sim: Simulation) -> Array:
	var out := sim.data.get_all("service_level")
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


static func level(sim: Simulation) -> Dictionary:
	return sim.data.get_item("service_level", str(sim.state.customers.get("service", DEFAULT)))


## Meses até poder trocar de nível de novo.
static func level_wait(sim: Simulation) -> int:
	var since := SimDate.from_iso(str(sim.state.customers.get("service_since", "")))
	return maxi(0, int(cfg(sim).service_lock_months) - sim.clock.date.months_since(since)) if since != null else 0


static func set_level(sim: Simulation, id: String) -> String:
	if sim.data.get_item("service_level", id).is_empty():
		return "Nível de atendimento desconhecido."
	if id == str(sim.state.customers.service):
		return ""
	if level_wait(sim) > 0:
		return "A equipe de atendimento mudou há pouco. Espere mais %s." % ("1 mês" if level_wait(sim) == 1 else "%d meses" % level_wait(sim))
	sim.state.customers.service = id
	sim.state.customers.service_since = sim.clock.date.to_iso()
	sim.notify("Atendimento agora é %s." % str(level(sim).name).to_lower(), "info")
	return ""


## Parte da receita que o atendimento leva, com `revenue` por mês. Vai de
## `cost_min` (lab pequeno) a `cost_max` (gigante), em escala logarítmica.
static func cost_rate(sim: Simulation, revenue: float, level_id: String = "") -> float:
	var c := cfg(sim)
	var lv := level(sim) if level_id == "" else sim.data.get_item("service_level", level_id)
	if revenue <= 0.0:
		return 0.0
	var size := clampf(log(revenue / float(c.cost_from)) / log(float(c.cost_to) / float(c.cost_from)), 0.0, 1.0)
	return lerpf(float(c.cost_min), float(c.cost_max), size) * float(lv.cost_mult)


## Custo mensal na receita do último mês fechado.
static func monthly_cost(sim: Simulation) -> int:
	if sim.state.statements.is_empty():
		return 0
	var revenue := float(sim.state.statements.back().revenue)
	return int(revenue * cost_rate(sim, revenue))


# --- Fidelidade ---------------------------------------------------------------

static func gone_share(sim: Simulation) -> float:
	return minf(sim.state.customers.get("gone", []).reduce(func(a, g): return a + float(g.slice), 0.0), float(cfg(sim).gone_max))


## Parte do caminho que a fatia anda por mês quando o cliente quer sair.
static func leave_rate(sim: Simulation) -> float:
	return clampf(float(cfg(sim).leave_rate) * float(level(sim).leave_mult), 0.0, 1.0)


# --- Investidas ---------------------------------------------------------------

## Vantagem do rival, de 0 a 1: quanto o modelo dele está à frente do seu.
static func edge(sim: Simulation, rival_id: String) -> float:
	var ahead := float(RivalSystem.latest_entry(sim, rival_id).get("capability", 0.0)) - float(sim.state.active_model().get("capability", 0.0))
	return clampf(ahead / float(cfg(sim).edge_full), 0.0, 1.0)


static func _income(sim: Simulation) -> float:
	if sim.state.statements.is_empty():
		return 0.0
	var row: Dictionary = sim.state.statements.back()
	return float(row.get("api_revenue", 0)) + float(row.get("chat_revenue", 0))


static func raid_chance(sim: Simulation, rival_id: String) -> float:
	var c := cfg(sim)
	var hostile := float(c.raid_hostile) if IntelSystem.relation_label(sim, rival_id) == "hostil" else 0.0
	return (float(c.raid_base) + float(c.raid_per_share) * sim.state.market_share + float(c.raid_per_edge) * edge(sim, rival_id) + hostile) \
		* float(level(sim).steal_mult) * clampf(1.0 - BetSystem.effect(sim, "loyalty"), 0.0, 1.0)


static func find_raid(sim: Simulation, key: String) -> Dictionary:
	for r in sim.state.customers.raids:
		if r.key == key:
			return r
	return {}


## Preço da API se o jogador responder baixando.
static func cut_price(sim: Simulation) -> float:
	return snappedf(maxf(sim.state.api_price * (1.0 - float(cfg(sim).cut_share)), 0.01), 0.01)


## Parte dos clientes que ainda sai com o preço menor.
static func slice_after_cut(sim: Simulation, raid: Dictionary) -> float:
	return float(raid.slice) * float(cfg(sim).cut_leak)


## "" = a resposta cabe agora.
static func choice_blocked(sim: Simulation, raid: Dictionary, choice: String) -> String:
	if choice == COVER and int(raid.cost) > sim.state.cash - InfraSystem.committed(sim) - int(sim.state.month_acc.get("service", 0)):
		return "O caixa não paga."
	return ""


static func respond(sim: Simulation, key: String, choice: String) -> String:
	var raid := find_raid(sim, key)
	if raid.is_empty():
		return "Essa investida já passou."
	var err := choice_blocked(sim, raid, choice)
	if err != "":
		return err
	var c := sim.state.customers
	var rival: String = sim.data.get_item("rival", raid.rival_id).name
	match choice:
		COVER:
			sim.state.month_acc["service"] = int(sim.state.month_acc.get("service", 0)) + int(raid.cost)
			c.raids_held = int(c.raids_held) + 1
			sim.notify("Você cobriu a oferta da %s por %s. Ninguém saiu." % [rival, FinanceSystem.format_money_short(raid.cost)], "success")
		CUT:
			sim.state.api_price = cut_price(sim)
			c.price_cap = sim.state.api_price
			c.cap_until = InvestorSystem._plus_months(sim.clock.date, int(cfg(sim).cap_months)).to_iso()
			_lose(sim, raid, slice_after_cut(sim, raid))
			c.raids_held = int(c.raids_held) + 1
			sim.notify("Preço da API em $%s até %s. A maior parte dos clientes ficou." % [Simulation.fmt(sim.state.api_price, 2), str(c.cap_until).left(7)], "warning")
		LET_GO:
			_lose(sim, raid, float(raid.slice))
			sim.notify("%d%% dos seus clientes foram para a %s." % [int(roundf(100.0 * float(raid.slice))), rival], "warning")
		_:
			return "Resposta desconhecida."
	c.raids.erase(raid)
	c.log.append({"date": sim.clock.date.to_iso(), "rival_id": raid.rival_id, "slice": raid.slice, "choice": choice})
	while c.log.size() > int(cfg(sim).log_size):
		c.log.pop_front()
	return ""


## Os clientes mudam de lado na hora e ficam presos ao rival por um tempo.
static func _lose(sim: Simulation, raid: Dictionary, slice: float) -> void:
	sim.state.customers.gone.append({"rival_id": raid.rival_id, "slice": slice,
		"until": InvestorSystem._plus_months(sim.clock.date, int(cfg(sim).gone_months)).to_iso()})
	var fractions: Dictionary = sim.state.last_market.get("fractions", {})
	var moved := float(fractions.get(MarketSystem.PLAYER, 0.0)) * slice
	if moved > 0.0:
		fractions[MarketSystem.PLAYER] -= moved
		fractions[raid.rival_id] = float(fractions.get(raid.rival_id, 0.0)) + moved
	if sim.state.chat.get("launched", false):
		sim.state.chat.users = snappedf(float(sim.state.chat.users) * (1.0 - slice), 1.0)


# --- Mês ----------------------------------------------------------------------

## Teto de preço prometido numa investida (0 = nenhum).
static func price_cap(sim: Simulation) -> float:
	return float(sim.state.customers.get("price_cap", 0.0))


## Atendimento do mês sobre a receita que acabou de entrar, antes da DRE.
static func charge(sim: Simulation, revenue: float) -> void:
	sim.state.month_acc["service"] = int(sim.state.month_acc.get("service", 0)) + int(revenue * cost_rate(sim, revenue))


static func tick_month(sim: Simulation) -> void:
	var c := sim.state.customers
	var today := sim.clock.date.to_iso()
	for raid in c.raids.duplicate():
		if str(raid.deadline) <= today:
			respond(sim, raid.key, LET_GO)
	c.gone = c.gone.filter(func(g): return str(g.until) > today and RivalSystem.is_active(sim, g.rival_id))
	if str(c.cap_until) != "" and str(c.cap_until) <= today:
		c.price_cap = 0.0
		c.cap_until = ""
	_maybe_raid(sim)


## O rival que ataca se o sorteio do mês deixar: {rival_id, chance, wait}, com os
## meses que faltam para poder vir. Vazio = ninguém tem motivo para tentar.
static func next_threat(sim: Simulation) -> Dictionary:
	var s := sim.state
	var k := cfg(sim)
	if s.active_model().is_empty() or IncidentSystem.is_offline(sim) or s.market_share < float(k.raid_min_share) or _income(sim) < float(k.raid_min_income):
		return {}
	# Quem tem o melhor argumento ataca: o sorteio decide só se é este mês.
	var best := ""
	for r in RivalSystem.active_rivals(sim):
		if not RivalSystem.latest_entry(sim, r.id).is_empty() and (best == "" or raid_chance(sim, r.id) > raid_chance(sim, best)):
			best = r.id
	if best == "":
		return {}
	var last := SimDate.from_iso(str(s.customers.last_raid))
	return {"rival_id": best, "chance": raid_chance(sim, best),
		"wait": maxi(0, int(k.raid_gap_months) - sim.clock.date.months_since(last)) if last != null else 0}


static func _maybe_raid(sim: Simulation) -> void:
	var s := sim.state
	var k := cfg(sim)
	var threat := next_threat(sim)
	if threat.is_empty() or int(threat.wait) > 0 or not s.customers.raids.is_empty():
		return
	var best: String = threat.rival_id
	var rng := sim.rng.stream("customers")
	if rng.randf() >= float(threat.chance):
		return
	var slice := clampf((float(k.slice_base) + float(k.slice_per_edge) * edge(sim, best) + float(k.slice_per_share) * s.market_share) * float(level(sim).steal_mult) * rng.randf_range(1.0 - float(k.slice_spread), 1.0 + float(k.slice_spread)), float(k.slice_min), float(k.slice_max))
	var value := int(_income(sim) * slice)
	s.customers.last_raid = sim.clock.date.to_iso()
	s.customers.raids_total = int(s.customers.raids_total) + 1
	s.customers.raids.append({"key": s.new_id("raid"), "rival_id": best, "slice": snappedf(slice, 0.001), "value": value,
		"cost": int(value * float(k.cover_months)), "created": sim.clock.date.to_iso(), "deadline": RivalSystem._add_month(sim.clock.date).to_iso()})
	sim.notify("%s está atrás dos seus clientes: %d%% deles receberam uma proposta." % [sim.data.get_item("rival", best).name, int(roundf(100.0 * slice))], "error", true)
