class_name InvestorSystem
extends RefCounted
## Investidores depois da seed: rodadas com valuation e diluição, board com
## metas e pressão, vetos e IPO opcional.
##
## Valuation = max(mínimo, receita anual × múltiplo + capacidade do melhor
## modelo lançado × valor por ponto). Simples de propósito: dá para o jogador
## entender o que move o número.
##
## Rodada: o jogador abre a rodada (Série A, B...) quando cumpre os requisitos.
## Até `offers_per_round` investidores elegíveis mandam propostas, cada um com o
## seu prêmio sobre o valuation, metas e vetos. Aceitar uma fecha a rodada;
## recusar todas é sempre possível (crescer só com receita também é caminho).
##
## Board: cada investidor com assento traz metas com prazo. Bater a meta alivia
## a pressão; perder o prazo aumenta (vezes a impaciência dele e o modificador
## da filosofia). Pressão:
##   >= pressure_warning: aviso;
##   >= pressure_lockdown: toda ação vetável precisa de "fazer mesmo assim" e
##       nenhuma rodada nova abre;
##   >= pressure_max: o board tira o CEO (fim de jogo), a não ser que o
##       fundador ainda tenha `founder_control_equity` da empresa.
## Diluir traz caixa e tira controle: é o trade-off central.
##
## Vetos: uma ação vetada (pesos abertos, paper, troca de filosofia) pode ser
## feita mesmo assim, ao custo de `disobey_pressure` de pressão.
##
## IPO: opcional, com requisitos de valuation, receita e reputação no governo.
## Levanta caixa vendendo `float` da empresa. Depois disso, todo trimestre o
## mercado compara a receita com o trimestre anterior; crescer menos que o
## esperado derruba o valuation e aumenta a pressão.


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.investors


static func annual_revenue(sim: Simulation) -> int:
	if sim.state.statements.is_empty():
		return 0
	return int(sim.state.statements.back().revenue) * 12


static func valuation(sim: Simulation) -> float:
	var c := cfg(sim)
	var v := annual_revenue(sim) * float(c.revenue_multiple) + DataSystem.best_launched_capability(sim) * float(c.value_per_capability) \
		+ SpotlightSystem.valuation_bonus(sim)
	# Hype e inverno mexem no humor dos investidores.
	return maxf(v * WorldSystem.valuation_mult(sim) * ThresholdSystem.valuation_mult(sim), float(c.min_valuation))


static func is_public(sim: Simulation) -> bool:
	return not sim.state.ipo.is_empty()


static func months_since(sim: Simulation, iso: String) -> int:
	var d := SimDate.from_iso(iso)
	return sim.clock.date.months_since(d) if d != null else 9999


# --- Rodadas ----------------------------------------------------------------

## Índice da próxima rodada na lista do config (-1 = acabaram).
static func next_round_index(sim: Simulation) -> int:
	var rounds: Array = cfg(sim).rounds
	var done := sim.state.funding_rounds.size()
	return done if done < rounds.size() else -1


## {round, index, errors}: o que falta para abrir a próxima rodada.
static func round_status(sim: Simulation) -> Dictionary:
	var idx := next_round_index(sim)
	if idx < 0:
		return {"round": {}, "index": -1, "errors": ["Não há mais rodadas privadas. O próximo passo, se quiser, é o IPO."]}
	var r: Dictionary = cfg(sim).rounds[idx]
	var errors := []
	if is_public(sim):
		errors.append("A empresa já é de capital aberto.")
	var last := sim.clock.start_date.to_iso() if sim.state.funding_rounds.is_empty() else str(sim.state.funding_rounds.back().date)
	var wait := int(r.min_month) - months_since(sim, last)
	if wait > 0:
		errors.append("Investidores esperam pelo menos %d meses %s: faltam %d." % [int(r.min_month), "de operação" if sim.state.funding_rounds.is_empty() else "desde a última rodada", wait])
	# Tração: receita OU holofote. No começo, quase ninguém tem receita, e quem
	# chama atenção consegue rodada mesmo assim.
	var rev := annual_revenue(sim)
	var spot := SpotlightSystem.value(sim)
	if rev < int(r.min_annual_revenue) and spot < float(r.get("min_spotlight", 101.0)):
		errors.append("Falta tração: receita anualizada de %s (a %s pede %s) ou holofote de %d (pede %d)." % [
			FinanceSystem.format_money_short(rev), r.name, FinanceSystem.format_money_short(float(r.min_annual_revenue)), int(spot), int(r.get("min_spotlight", 101.0))])
	if is_locked_down(sim):
		errors.append("Com o board em crise, nenhum investidor novo entra.")
	if not sim.state.round_offers.is_empty():
		errors.append("Já existem propostas na mesa.")
	return {"round": r, "index": idx, "errors": errors}


static func eligible(sim: Simulation, investor: Dictionary, round_index: int) -> bool:
	if int(investor.min_round) > round_index:
		return false
	var phil: Array = investor.get("requires_philosophy", [])
	if not phil.is_empty() and not sim.state.philosophy in phil:
		return false
	var rep: Dictionary = investor.get("requires_reputation", {})
	for axis in rep:
		if ReputationSystem.value(sim, axis) < float(rep[axis]):
			return false
	return true


static func open_round(sim: Simulation) -> String:
	var st := round_status(sim)
	if not st.errors.is_empty():
		return st.errors[0]
	var c := cfg(sim)
	var rng := sim.rng.stream("investors")
	var pool := sim.data.get_all("investor").filter(func(i): return eligible(sim, i, st.index))
	# Embaralha com o stream próprio para a seed reproduzir as mesmas propostas.
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	pool = pool.slice(0, int(c.offers_per_round))
	if pool.is_empty():
		return "Nenhum investidor se interessou agora. Melhore a reputação ou a receita e tente de novo."
	var base := valuation(sim)
	for inv in pool:
		var pre := base * float(inv.valuation_premium) * FounderSystem.mult(sim, "raise_amount") * rng.randf_range(0.9, 1.1)
		var dilution := float(st.round.dilution) * rng.randf_range(0.85, 1.15)
		var amount := int(roundf(pre * dilution / (1.0 - dilution)))
		sim.state.round_offers.append({
			"round_id": st.round.id,
			"round_name": st.round.name,
			"investor_id": inv.id,
			"amount": amount,
			"pre_money": int(roundf(pre)),
			"dilution": float(amount) / (pre + amount),
			"expires": _plus_months(sim.clock.date, int(c.offer_valid_months)).to_iso(),
		})
	sim.state.round_offers.sort_custom(func(a, b): return a.amount > b.amount)
	sim.notify("%s aberta: %d %s na mesa." % [st.round.name, sim.state.round_offers.size(), "proposta" if sim.state.round_offers.size() == 1 else "propostas"], "info")
	return ""


static func accept_offer(sim: Simulation, index: int) -> String:
	var s := sim.state
	if index < 0 or index >= s.round_offers.size():
		return "Proposta não encontrada."
	if is_public(sim):
		s.round_offers = []
		return "A empresa já é de capital aberto: propostas privadas não valem mais."
	var offer: Dictionary = s.round_offers[index]
	var inv := sim.data.get_item("investor", offer.investor_id)
	s.cash += int(offer.amount)
	s.month_acc.funding += int(offer.amount)
	s.founder_equity *= 1.0 - float(offer.dilution)
	var record := offer.duplicate()
	record.erase("expires")
	record["date"] = sim.clock.date.to_iso()
	s.funding_rounds.append(record)
	s.round_offers = []
	if bool(inv.board_seat) and not inv.id in s.board:
		s.board.append(inv.id)
	for goal_id in inv.goals:
		add_goal(sim, goal_id, inv.id)
	FounderSystem.gain_xp(sim, "comunicacao", "round")
	var vetoes := ""
	if not inv.vetoes.is_empty():
		vetoes = " Atenção: %s veta %s." % [inv.name, ", ".join(Array(inv.vetoes).map(func(v): return ACTION_NAMES.get(v, v)))]
	sim.notify("%s fechada com %s: +%s por %s da empresa (valuation pré %s).%s" % [offer.round_name, inv.name,
		FinanceSystem.format_money(int(offer.amount)), _pct(float(offer.dilution)), FinanceSystem.format_money_short(float(offer.pre_money)), vetoes], "success")
	return ""


static func decline_offers(sim: Simulation) -> String:
	if sim.state.round_offers.is_empty():
		return "Não há propostas na mesa."
	sim.state.round_offers = []
	sim.notify("Propostas recusadas. O lab segue com o caixa que tem.", "info")
	return ""


# --- Board ------------------------------------------------------------------

const ACTION_NAMES := {
	"release_weights": "liberar pesos",
	"publish_paper": "publicar papers",
	"change_philosophy": "trocar de filosofia",
}


static func metric(sim: Simulation, name: String) -> float:
	var s := sim.state
	match name:
		"annual_revenue":
			return float(annual_revenue(sim))
		"models_launched":
			return float(s.models.filter(func(m): return m.launched).size())
		"safety":
			return float(s.active_model().get("safety", 0.0))
		"capability":
			return DataSystem.best_launched_capability(sim)
		"market_share":
			return s.market_share
	return 0.0


static func add_goal(sim: Simulation, goal_id: String, investor_id: String) -> void:
	var g := sim.data.get_item("board_goal", goal_id)
	if g.is_empty():
		return
	var base := metric(sim, g.metric)
	var target := float(g.target)
	var name := str(g.name)
	match str(g.mode):
		"multiply":
			# Receita zero vezes 1,5 é zero: a meta usa pelo menos $1 mi como base.
			# Num mercado que cresce menos, o board também espera menos.
			var pace := MarketSystem.growth_pace(sim, sim.clock.date)
			var mult := 1.0 + (float(g.target) - 1.0) * pace
			if pace < 1.0:
				name = "Receita anual %sx maior em %d meses" % [Simulation.fmt(mult, 2), int(g.months)]
			target = maxf(base, 1000000.0 if g.metric == "annual_revenue" else 1.0) * mult
		"add":
			target = base + float(g.target)
	sim.state.board_goals.append({
		"goal_id": goal_id,
		"investor_id": investor_id,
		"name": name,
		"metric": g.metric,
		"baseline": base,
		"target": target,
		"deadline": _plus_months(sim.clock.date, int(g.months)).to_iso(),
	})


static func pressure_mult(sim: Simulation, investor_id: String) -> float:
	var inv := sim.data.get_item("investor", investor_id)
	return float(inv.get("patience", 1.0)) * IdentitySystem.modifier(sim, "board_pressure") * FounderSystem.mult(sim, "board_pressure")


## Toda mudança de pressão passa por aqui, para os limiares (aviso, crise,
## afastamento) valerem na hora, e não só no fechamento do mês.
static func add_pressure(sim: Simulation, amount: float) -> void:
	var before := sim.state.board_pressure
	sim.state.board_pressure = clampf(before + amount, 0.0, float(cfg(sim).pressure_max))
	_check_pressure(sim, before)


static func has_control(sim: Simulation) -> bool:
	return sim.state.founder_equity >= float(cfg(sim).founder_control_equity)


static func is_locked_down(sim: Simulation) -> bool:
	return sim.state.board_pressure >= float(cfg(sim).pressure_lockdown)


## Quem veta a ação (nomes). Em crise, o board inteiro veta tudo que é vetável.
static func vetoed_by(sim: Simulation, action: String) -> Array:
	var names := []
	for r in sim.state.funding_rounds:
		var inv := sim.data.get_item("investor", r.investor_id)
		if action in inv.get("vetoes", []) and not inv.name in names:
			names.append(inv.name)
	if names.is_empty() and is_locked_down(sim) and not sim.state.board.is_empty():
		names.append("o board (em crise)")
	return names


## "" = pode seguir. Com override, a ação segue e a pressão sobe.
static func veto_check(sim: Simulation, action: String, override: bool) -> String:
	var names := vetoed_by(sim, action)
	if names.is_empty():
		return ""
	var cost := float(cfg(sim).disobey_pressure) * IdentitySystem.modifier(sim, "board_pressure") * FounderSystem.mult(sim, "board_pressure")
	if not override:
		return "%s veta %s. Fazer mesmo assim aumenta a pressão do board em %d." % [" e ".join(names), ACTION_NAMES.get(action, action), int(roundf(cost))]
	add_pressure(sim, cost)
	sim.notify("Você ignorou o veto de %s para %s. Pressão do board: %d." % [" e ".join(names), ACTION_NAMES.get(action, action), int(sim.state.board_pressure)], "warning")
	return ""


static func tick_month(sim: Simulation, date: SimDate) -> void:
	var s := sim.state
	var c := cfg(sim)
	var today := date.to_iso()
	if not s.round_offers.is_empty() and str(s.round_offers[0].expires) <= today:
		s.round_offers = []
		sim.notify("As propostas de investimento expiraram.", "warning")
	var before := s.board_pressure
	_check_goals(sim, today)
	if is_public(sim):
		_check_quarter(sim, date)
	if s.board_pressure == before:
		add_pressure(sim, -float(c.pressure_relief_per_month))
	s.valuation = valuation(sim) if not is_public(sim) else s.valuation


static func _check_goals(sim: Simulation, today: String) -> void:
	var s := sim.state
	var keep := []
	var renew := []
	for goal in s.board_goals:
		var g := sim.data.get_item("board_goal", goal.goal_id)
		var inv := sim.data.get_item("investor", goal.investor_id)
		if metric(sim, goal.metric) >= float(goal.target):
			add_pressure(sim, -float(g.success_relief))
			sim.notify("Meta do board cumprida: %s (%s)." % [goal.name, inv.name], "success")
		elif str(goal.deadline) <= today:
			add_pressure(sim, float(g.fail_pressure) * pressure_mult(sim, goal.investor_id) * SpotlightSystem.board_mult(sim))
			sim.notify("Meta do board perdida: %s. %s cobra resultados (pressão %d)." % [goal.name, inv.name, int(s.board_pressure)], "warning", true)
		else:
			keep.append(goal)
			continue
		if bool(g.get("recurring", false)):
			renew.append(goal)
	s.board_goals = keep
	# Metas recorrentes voltam com base nova: "1,5x a receita de hoje".
	for goal in renew:
		add_goal(sim, goal.goal_id, goal.investor_id)


static func _check_pressure(sim: Simulation, before: float) -> void:
	var s := sim.state
	var c := cfg(sim)
	var p := s.board_pressure
	if s.is_game_over():
		return
	if p >= float(c.pressure_max) and not has_control(sim) and not s.board.is_empty():
		s.game_over = {
			"reason": "board",
			"title": "Afastado pelo board",
			"message": "Com %s da empresa, o fundador não tem mais maioria. Depois de metas perdidas e vetos ignorados, o board votou pela troca do CEO." % _pct(s.founder_equity),
			"date": sim.clock.date.to_iso(),
		}
		sim.notify("O board tirou você do comando.", "error")
	elif p >= float(c.pressure_lockdown) and before < float(c.pressure_lockdown):
		var why := "Você ainda tem a maioria e não pode ser afastado, mas o board trava tudo o que pode." if has_control(sim) else "Se a pressão chegar a %d, o board troca o CEO." % int(c.pressure_max)
		sim.notify("Board em crise: ações vetáveis exigem confronto e nenhuma rodada nova abre. %s" % why, "error")
	elif p >= float(c.pressure_warning) and before < float(c.pressure_warning):
		sim.notify("O board está impaciente (pressão %d). Cumpra metas para acalmar." % int(p), "warning")


# --- IPO --------------------------------------------------------------------

static func ipo_errors(sim: Simulation) -> Array:
	var c: Dictionary = cfg(sim).ipo
	var errors := []
	if is_public(sim):
		return ["A empresa já é de capital aberto."]
	if valuation(sim) < float(c.min_valuation):
		errors.append("Valuation de %s; o IPO pede %s." % [FinanceSystem.format_money_short(valuation(sim)), FinanceSystem.format_money_short(float(c.min_valuation))])
	if annual_revenue(sim) < int(c.min_annual_revenue):
		errors.append("Receita anualizada de %s; o IPO pede %s." % [FinanceSystem.format_money_short(annual_revenue(sim)), FinanceSystem.format_money_short(float(c.min_annual_revenue))])
	if ReputationSystem.value(sim, "government") < float(c.min_government):
		errors.append("O regulador exige reputação no governo de pelo menos %d." % int(c.min_government))
	return errors


static func go_public(sim: Simulation) -> String:
	var errors := ipo_errors(sim)
	if not errors.is_empty():
		return errors[0]
	var c: Dictionary = cfg(sim).ipo
	var s := sim.state
	var v := valuation(sim)
	var amount := int(roundf(v * float(c.float)))
	s.cash += amount
	s.month_acc.funding += amount
	s.founder_equity *= 1.0 - float(c.float)
	s.valuation = v + amount
	s.round_offers = []
	s.ipo = {"date": sim.clock.date.to_iso(), "amount": amount, "valuation": s.valuation, "last_quarter_revenue": _last_quarter_revenue(sim)}
	sim.notify("IPO concluído: %s levantados, valor de mercado de %s. Agora o mercado cobra crescimento todo trimestre." % [FinanceSystem.format_money(amount), FinanceSystem.format_money_short(s.valuation)], "success")
	return ""


static func _last_quarter_revenue(sim: Simulation) -> int:
	var total := 0
	for row in sim.state.statements.slice(maxi(0, sim.state.statements.size() - 3)):
		total += int(row.revenue)
	return total


static func _check_quarter(sim: Simulation, date: SimDate) -> void:
	var s := sim.state
	var months := months_since(sim, s.ipo.date)
	if months <= 0 or months % 3 != 0:
		return
	var c: Dictionary = cfg(sim).ipo
	var rev := _last_quarter_revenue(sim)
	var prev := int(s.ipo.last_quarter_revenue)
	var growth := float(rev) / prev - 1.0 if prev > 0 else 1.0
	s.ipo.last_quarter_revenue = rev
	var fair := valuation(sim)
	var expected := float(c.quarterly_growth_expected) * MarketSystem.growth_pace(sim, date)
	if growth >= expected:
		s.valuation = maxf(s.valuation, fair)
		sim.notify("Resultado trimestral: receita %s%s. O mercado gostou." % ["+" if growth >= 0 else "", _pct(growth)], "success")
	else:
		s.valuation = minf(s.valuation, fair) * (1.0 - float(c.miss_valuation_drop))
		add_pressure(sim, float(c.miss_pressure) * IdentitySystem.modifier(sim, "board_pressure") * FounderSystem.mult(sim, "board_pressure"))
		sim.notify("Resultado trimestral abaixo do esperado (receita %s%s; o mercado esperava +%s). Ações caem e o board cobra." % ["+" if growth >= 0 else "", _pct(growth), _pct(expected)], "warning")


# --- Utilidades -------------------------------------------------------------

static func _plus_months(d: SimDate, n: int) -> SimDate:
	var out := d.copy()
	for i in n:
		out = RivalSystem._add_month(out)
	return out


static func _pct(v: float) -> String:
	return "%s%%" % Simulation.fmt(v * 100.0)
