class_name FinanceSystem
extends RefCounted
## Caixa, rodada seed, DRE mensal e falência.
##
## Salários e compute são cobrados por dia (pro rata): contratar no dia 20 paga
## só 11 dias, e alugar GPU por uma semana custa uma semana. O escritório é
## cobrado cheio no fechamento. O caixa só muda no fechamento do mês, quando a
## DRE é montada. Isso deixa a DRE e o caixa sempre batendo.


## Proposta com os valores desta partida: o cenário pode mexer no tamanho da rodada.
static func seed_offer(sim: Simulation, offer_id: String) -> Dictionary:
	var offer := sim.data.get_item("funding_offer", offer_id).duplicate()
	for k in ["amount", "compute_credit"]:
		if offer.has(k):
			offer[k] = float(offer[k]) * float(sim.cfg.funding.seed_mult)
	return offer


static func accept_funding(sim: Simulation, offer_id: String) -> String:
	var s := sim.state
	if s.is_funded():
		return "A rodada seed já foi captada."
	var offer := seed_offer(sim, offer_id)
	if offer.is_empty():
		return "Proposta não encontrada."
	s.funding_offer_id = offer_id
	s.cash += int(offer.amount)
	s.compute_credit += int(offer.compute_credit)
	s.founder_equity *= 1.0 - float(offer.equity)
	s.month_acc.funding += int(offer.amount)
	sim.notify("Rodada seed fechada com %s: +%s por %d%% da empresa." % [offer.name, format_money(int(offer.amount)), int(roundf(float(offer.equity) * 100))], "success")
	return ""


static func office_cost(sim: Simulation) -> int:
	return CampusSystem.monthly_cost(sim)


static func run_rate(sim: Simulation) -> int:
	return PeopleSystem.total_salaries(sim) + ComputeSystem.monthly_cost(sim) + office_cost(sim) + InfraSystem.monthly_operating(sim) + ProductSystem.monthly_fixed(sim) + SupplierSystem.monthly_cost(sim) + CustomerSystem.monthly_cost(sim) + BetSystem.monthly_cost(sim)


static func accrue_day(sim: Simulation, date: SimDate) -> void:
	# `date` já é o dia novo; o dia que passou pertence ao mês anterior se virou o mês.
	var days := SimDate.days_in_month(date.year, date.month)
	if date.day == 1:
		var prev := date.previous_month()
		days = SimDate.days_in_month(prev.year, prev.month)
	sim.state.month_acc.salaries += float(PeopleSystem.total_salaries(sim)) / days
	sim.state.month_acc.compute += float(ComputeSystem.monthly_cost(sim)) / days
	sim.state.month_acc["infra"] = float(sim.state.month_acc.get("infra", 0.0)) + float(InfraSystem.monthly_operating(sim)) / days
	sim.state.month_acc["suppliers"] = float(sim.state.month_acc.get("suppliers", 0.0)) + float(SupplierSystem.monthly_cost(sim)) / days
	SupplierSystem.accrue_day(sim, days)
	sim.state.monthly_fixed_costs = run_rate(sim)


## Fecha a DRE do mês e atualiza o caixa. Devolve a linha da DRE.
static func close_month(sim: Simulation, closed: SimDate, revenue: int) -> Dictionary:
	var s := sim.state
	var acc := s.month_acc
	var salaries := int(roundf(acc.salaries))
	var compute_gross := int(roundf(acc.compute))
	var credit_used := mini(s.compute_credit, compute_gross)
	s.compute_credit -= credit_used
	var compute := compute_gross - credit_used
	var office := office_cost(sim)
	var severance: int = acc.severance
	var data_cost := int(acc.get("data", 0))
	var legal := int(acc.get("legal", 0))
	var events := int(acc.get("events", 0))
	var intel := int(acc.get("intel", 0)) + IntelSystem.monthly_cost(sim)
	var incidents := int(acc.get("incidents", 0))
	# Infraestrutura própria: operação (por dia) e depreciação entram na DRE; a
	# obra e a compra de hardware (capex) só mexem no caixa.
	var infra := int(roundf(float(acc.get("infra", 0.0))))
	var depreciation := InfraSystem.depreciation(sim, closed)
	var capex := int(acc.get("capex", 0))
	var products := int(acc.get("products", 0))
	var talent := int(acc.get("talent", 0))
	# Armazenamento, processamento, reuniões e multas. As GPUs ficam no compute.
	var suppliers := int(roundf(float(acc.get("suppliers", 0.0))))
	var bets := int(acc.get("bets", 0))
	var bet_income := int(acc.get("bet_income", 0))
	var api_revenue := revenue
	var chat_revenue := int(acc.get("chat_revenue", 0))
	var enterprise_revenue := int(acc.get("enterprise_revenue", 0))
	var software_revenue := int(acc.get("software_revenue", 0))
	# Receita total = API + chat + contratos enterprise; as partes ficam na DRE.
	revenue = api_revenue + chat_revenue + enterprise_revenue + software_revenue
	CustomerSystem.charge(sim, revenue)
	var service := int(acc.service)
	var total := salaries + compute + office + severance + data_cost + legal + events + intel + incidents + infra + depreciation + products + talent + suppliers + bets + service
	var grants := int(acc.get("grants", 0))
	var awards := int(acc.get("awards", 0))
	var contracts := ThresholdSystem.monthly_contracts(sim)
	var net := revenue + grants + awards + contracts + bet_income - total
	s.cash += net + depreciation - capex
	var row := {
		"month": closed.to_year_month(),
		"revenue": revenue,
		"api_revenue": api_revenue,
		"chat_revenue": chat_revenue,
		"enterprise_revenue": enterprise_revenue,
		"software_revenue": software_revenue,
		"grants": grants,
		"awards": awards,
		"contracts": contracts,
		"bet_income": bet_income,
		"bets": bets,
		"service": service,
		"salaries": salaries,
		"compute": compute,
		"compute_credit_used": credit_used,
		"office": office,
		"severance": severance,
		"data": data_cost,
		"legal": legal,
		"events": events,
		"intel": intel,
		"incidents": incidents,
		"products": products,
		"talent": talent,
		"suppliers": suppliers,
		"infra": infra,
		"depreciation": depreciation,
		"capex": capex,
		"total_costs": total,
		"net_income": net,
		"funding": int(acc.funding),
		"cash_end": s.cash,
	}
	s.statements.append(row)
	s.reset_month_acc()
	_check_cash(sim, net)
	return row


static func _check_cash(sim: Simulation, net: int) -> void:
	var s := sim.state
	var c: Dictionary = sim.cfg.bankruptcy
	if s.cash < 0:
		s.months_negative += 1
		var left := int(c.grace_months) - s.months_negative + 1
		if left <= 0:
			s.game_over = {
				"reason": "bankruptcy",
				"title": "Falência",
				"message": "O caixa ficou negativo por %d meses seguidos e os credores fecharam o lab." % s.months_negative,
				"date": sim.clock.date.to_iso(),
			}
			sim.notify("Falência: o lab fechou as portas.", "error")
		else:
			sim.notify("Caixa negativo! Volte ao azul em %d %s ou o lab vai à falência." % [left, "mês" if left == 1 else "meses"], "error")
		return
	s.months_negative = 0
	var months := runway_months(sim)
	if months >= 0 and months < float(c.low_runway_months):
		sim.notify("Caixa baixo: dura cerca de %s meses no ritmo atual." % Simulation.fmt(months), "warning")


## Meses até o caixa acabar com o resultado do último mês (-1 = não está queimando).
static func runway_months(sim: Simulation) -> float:
	var s := sim.state
	var burn := run_rate(sim)
	if not s.statements.is_empty():
		# Bolsas de pesquisa também são entrada recorrente (decaem devagar com
		# o holofote), então entram no cálculo como a receita.
		burn -= int(s.statements.back().revenue) + int(s.statements.back().get("grants", 0)) + int(s.statements.back().get("bet_income", 0))
	if burn <= 0:
		return -1.0
	# Obras e hardware comprados no mês só saem do caixa no fechamento, mas o
	# dinheiro já está comprometido.
	return maxf(0.0, float(s.cash - InfraSystem.committed(sim)) / burn)


## 1234567 -> "$1.234.567" (separador de milhar no padrão brasileiro).
static func format_money(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "." + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-$" if value < 0 else "$") + digits + out


## Versão curta para cards e eixos: $1,2 mi, $350 mil.
static func format_money_short(value: float) -> String:
	var sign := "-" if value < 0 else ""
	var v := absf(value)
	if v >= 1e9:
		return "%s$%s bi" % [sign, String.num(v / 1e9, 1).replace(".", ",")]
	if v >= 1e6:
		return "%s$%s mi" % [sign, String.num(v / 1e6, 1).replace(".", ",")]
	if v >= 1e3:
		return "%s$%d mil" % [sign, int(v / 1e3)]
	return "%s$%d" % [sign, int(v)]
