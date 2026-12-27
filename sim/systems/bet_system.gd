class_name BetSystem
extends RefCounted
## Apostas grandes (`data/bets/apostas.json`): dinheiro preso por meses atrás de
## um resultado que pode não vir.
##
## - Preço: uma fração do valuation no dia da assinatura. Assim a aposta pesa no
##   lab de garagem e no gigante, em vez de virar troco quando a receita cresce.
## - Pagamento: entrada na hora e o resto em parcelas mensais iguais. As parcelas
##   entram no custo mensal, então o runway já mostra o aperto antes de assinar.
## - Uma por vez, com um descanso entre elas.
## - No fim, a meta é conferida (`kind`): modelo recorde, fatia de mercado,
##   sorteio de pesquisa ou entrega ao governo. Perder só custa o que foi pago.
## - Desistir perde o que já foi pago e cobra uma multa sobre o que falta. Fechar
##   o mês no vermelho derruba a aposta e arranha a reputação.
##
## Estado em `state.bets`: {active, perks, log, ended}
## - active: {bet_id, total, installment, paid, months_left, started, start_share, hit}
## - perks: prêmios que duram meses, [{bet_id, reward, until, income}]
## - log: [{date, bet_id, result, paid}], result = "ganha", "perdida", "desistiu" ou "quebrou"

const WON := "ganha"
const LOST := "perdida"
const QUIT := "desistiu"
const BROKE := "quebrou"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.bets


static func ensure_state(sim: Simulation) -> void:
	sim.state.bets.merge({"active": {}, "perks": [], "log": [], "ended": ""})


static func list(sim: Simulation) -> Array:
	var out := sim.data.get_all("bet")
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


static func active(sim: Simulation) -> Dictionary:
	return sim.state.bets.get("active", {})


static func def_of(sim: Simulation, bet_id: String) -> Dictionary:
	return sim.data.get_item("bet", bet_id)


## Quanto custaria hoje: {total, upfront, installment, months}.
static func quote(sim: Simulation, bet_id: String) -> Dictionary:
	var def := def_of(sim, bet_id)
	var step := float(cfg(sim).price_step)
	var total := int(maxf(roundf(InvestorSystem.valuation(sim) * float(def.valuation_share) * float(cfg(sim).price_mult) / step), 1.0) * step)
	var months := int(def.months)
	var installment := int(roundf(total * (1.0 - float(cfg(sim).upfront_share)) / months))
	return {"total": total, "upfront": total - installment * months, "installment": installment, "months": months}


## Parcela que entra no custo mensal.
static func monthly_cost(sim: Simulation) -> int:
	return int(active(sim).get("installment", 0))


## O que ainda falta pagar.
static func remaining(sim: Simulation) -> int:
	return int(active(sim).get("installment", 0)) * int(active(sim).get("months_left", 0))


static func quit_fee(sim: Simulation) -> int:
	return int(remaining(sim) * float(cfg(sim).quit_share))


## Caixa mês a mês se todo mês repetir o resultado do último: {months, without,
## with, won}. `without` só existe antes de assinar, e `won` só na aposta que
## devolve dinheiro, com os meses em que ele entra.
static func forecast(sim: Simulation, bet_id: String) -> Dictionary:
	var def := def_of(sim, bet_id)
	var b := active(sim)
	var running: bool = b.get("bet_id", "") == bet_id
	var q := quote(sim, bet_id)
	var left := int(b.months_left) if running else int(q.months)
	var part := int(b.installment) if running else int(q.installment)
	var upfront := 0 if running else int(q.upfront)
	var back := float(b.total if running else q.total) * float(def.reward.get("income_mult", 0.0))
	var back_months := int(def.reward.get("months", 0)) if back > 0.0 else 0
	var pace := 0
	if not sim.state.statements.is_empty():
		var row: Dictionary = sim.state.statements.back()
		pace = int(row.net_income) + int(row.depreciation) + int(row.get("bets", 0))
	var cash := sim.state.cash - InfraSystem.committed(sim) - int(sim.state.month_acc.get("bets", 0))
	var out := {"months": [], "without": [], "with": [], "won": []}
	for i in left + back_months + 1:
		var free := cash + pace * i
		var paying := free - upfront - part * mini(i, left)
		out.months.append(InvestorSystem._plus_months(sim.clock.date, i).to_year_month())
		out.with.append(paying)
		if not running:
			out.without.append(free)
		if back > 0.0:
			out.won.append(paying + int(back / back_months) * maxi(0, i - left))
	return out


## Meses que faltam para poder apostar de novo.
static func rest_months(sim: Simulation) -> int:
	var ended := SimDate.from_iso(str(sim.state.bets.get("ended", "")))
	return maxi(0, int(cfg(sim).rest_months) - sim.clock.date.months_since(ended)) if ended != null else 0


## "" = dá para assinar.
static func block_reason(sim: Simulation, bet_id: String) -> String:
	var def := def_of(sim, bet_id)
	if def.is_empty():
		return "Aposta não encontrada."
	if not sim.state.is_funded():
		return "Capte a rodada seed primeiro."
	if not active(sim).is_empty():
		return "Já existe uma aposta em andamento."
	if int(def.from_year) > sim.clock.date.year:
		return "Só a partir de %d." % int(def.from_year)
	var rest := rest_months(sim)
	if rest > 0:
		return "O lab precisa de fôlego: %s até a próxima." % ("falta 1 mês" if rest == 1 else "faltam %d meses" % rest)
	match str(def.kind):
		"record":
			if not Array(sim.cfg.training.get("required_techs", [])).all(func(id): return id in sim.state.researched):
				return "A pesquisa ainda não domina o básico para treinar."
		"share", "contract":
			if sim.state.active_model().is_empty():
				return "Precisa de um modelo na API."
		"research":
			if research_target(sim).is_empty():
				return "Nenhuma técnica ao alcance agora."
	if int(quote(sim, bet_id).upfront) > sim.state.cash - InfraSystem.committed(sim):
		return "O caixa não paga nem a entrada."
	return ""


static func start(sim: Simulation, bet_id: String) -> String:
	var err := block_reason(sim, bet_id)
	if err != "":
		return err
	var q := quote(sim, bet_id)
	sim.state.bets.active = {
		"bet_id": bet_id,
		"total": q.total,
		"installment": q.installment,
		"paid": q.upfront,
		"months_left": q.months,
		"started": sim.clock.date.to_iso(),
		"start_share": sim.state.market_share,
		"hit": false,
	}
	_pay(sim, int(q.upfront))
	sim.notify("Aposta feita: %s. %s de entrada e %d parcelas de %s." % [def_of(sim, bet_id).name, FinanceSystem.format_money_short(q.upfront), q.months, FinanceSystem.format_money_short(q.installment)], "warning")
	return ""


static func quit(sim: Simulation) -> String:
	if active(sim).is_empty():
		return "Nenhuma aposta em andamento."
	var fee := quit_fee(sim)
	_pay(sim, fee)
	sim.state.bets.active.paid += fee
	sim.notify("Você desistiu de %s. Multa de %s." % [def_of(sim, active(sim).bet_id).name, FinanceSystem.format_money_short(fee)], "warning")
	_close(sim, QUIT)
	return ""


static func _pay(sim: Simulation, amount: int) -> void:
	sim.state.month_acc["bets"] = int(sim.state.month_acc.get("bets", 0)) + amount


static func _close(sim: Simulation, result: String) -> void:
	var b := active(sim)
	sim.state.bets.log.append({"date": sim.clock.date.to_iso(), "bet_id": b.bet_id, "result": result, "paid": int(b.paid)})
	sim.state.bets.active = {}
	sim.state.bets.ended = sim.clock.date.to_iso()


# --- Efeitos ------------------------------------------------------------------

## Soma de um efeito: o da aposta em andamento mais os prêmios que ainda valem.
static func effect(sim: Simulation, key: String) -> float:
	var total := 0.0
	if not active(sim).is_empty():
		total += float(def_of(sim, active(sim).bet_id).during.get(key, 0.0))
	for p in sim.state.bets.get("perks", []):
		total += float(def_of(sim, p.bet_id).reward.get(key, 0.0))
	return total


# --- Metas --------------------------------------------------------------------

## Técnica que o salto de pesquisa entrega: a mais cara que já dá para pesquisar.
## Técnica de ramo só entra se o lab já escolheu o ramo: a aposta não decide por ele.
static func research_target(sim: Simulation) -> Dictionary:
	var best := {}
	for t in sim.data.get_all("tech"):
		if not ResearchSystem.status(sim, t.id) in [ResearchSystem.Status.AVAILABLE, ResearchSystem.Status.RESEARCHING]:
			continue
		var branch := IdentitySystem.branch_of(sim, t.id)
		if not branch.is_empty() and not branch.id in sim.state.branches:
			continue
		if best.is_empty() or float(t.research_cost) > float(best.research_cost):
			best = t
	return best


static func research_chance(sim: Simulation) -> float:
	var t := research_target(sim)
	if t.is_empty():
		return 0.0
	var c := cfg(sim)
	return clampf(float(c.research_base) + float(c.research_per_level) * ResearchSystem.effective_area_level(sim, ResearchSystem.area_of(sim, t.id)), 0.0, float(c.research_max))


static func target_share(sim: Simulation) -> float:
	var b := active(sim)
	return minf(float(b.start_share) * float(def_of(sim, b.bet_id).target_mult), float(cfg(sim).share_target_max))


## Como a meta está hoje: {text, share (0 a 1), done}. Em `research`, share é a chance.
static func progress(sim: Simulation) -> Dictionary:
	var b := active(sim)
	var def := def_of(sim, b.bet_id)
	match str(def.kind):
		"record":
			return {"text": "Modelo recorde já lançado" if b.hit else "Nenhum modelo recorde lançado ainda", "share": 1.0 if b.hit else 0.0, "done": bool(b.hit)}
		"share":
			var goal := target_share(sim)
			return {"text": "%s%% do mercado, a meta é %s%%" % [Simulation.fmt(100.0 * sim.state.market_share), Simulation.fmt(100.0 * goal)],
				"share": clampf(sim.state.market_share / maxf(goal, 0.0001), 0.0, 1.0), "done": sim.state.market_share >= goal}
		"research":
			var t := research_target(sim)
			return {"text": "%d%% de chance de sair %s" % [int(roundf(100.0 * research_chance(sim))), t.get("name", "uma técnica")], "share": research_chance(sim), "done": false}
	var safety := float(sim.state.active_model().get("safety", 0.0))
	var gov := ReputationSystem.value(sim, "government")
	var ok := not sim.state.active_model().is_empty() and not IncidentSystem.is_offline(sim) and safety >= float(def.min_safety) and gov >= float(def.min_government)
	return {"text": "Segurança %d de %d, governo %d de %d" % [int(safety), int(def.min_safety), int(gov), int(def.min_government)],
		"share": minf(minf(safety / float(def.min_safety), gov / float(def.min_government)), 1.0), "done": ok}


## Um modelo do jogador saiu. Chamado antes de ele entrar no leaderboard.
static func on_launch(sim: Simulation, model: Dictionary) -> void:
	var b := active(sim)
	if b.is_empty() or str(def_of(sim, b.bet_id).kind) != "record" or bool(b.hit):
		return
	if float(model.capability) > ProductSystem.best_rival_capability(sim):
		b.hit = true
		sim.notify("%s passou todos os rivais: a meta do %s está garantida." % [model.name, def_of(sim, b.bet_id).name], "success")


# --- Mês ----------------------------------------------------------------------

## Parcela e prêmios do mês, antes da DRE.
static func charge(sim: Simulation) -> void:
	var b := active(sim)
	if not b.is_empty():
		_pay(sim, int(b.installment))
		b.paid += int(b.installment)
		b.months_left -= 1
	for p in sim.state.bets.perks:
		if int(p.income) > 0:
			sim.state.month_acc["bet_income"] = int(sim.state.month_acc.get("bet_income", 0)) + int(p.income)


## Depois da DRE: prêmios que venceram, aposta que quebrou ou chegou ao fim.
static func tick_month(sim: Simulation) -> void:
	var today := sim.clock.date.to_iso()
	sim.state.bets.perks = sim.state.bets.perks.filter(func(p): return str(p.until) > today)
	var b := active(sim)
	if b.is_empty():
		return
	if sim.state.cash < 0:
		var applied := ReputationSystem.apply(sim, {"public": -float(cfg(sim).broke_public)}, "Aposta abandonada: %s" % def_of(sim, b.bet_id).name)
		sim.notify("O caixa acabou e a aposta %s caiu. Os %s já pagos se perderam, com %s." % [def_of(sim, b.bet_id).name, FinanceSystem.format_money_short(b.paid), ReputationSystem.describe(applied)], "error", true)
		_close(sim, BROKE)
	elif int(b.months_left) <= 0:
		_resolve(sim)


static func _resolve(sim: Simulation) -> void:
	var b := active(sim)
	var def := def_of(sim, b.bet_id)
	var won: bool = progress(sim).done
	var extra := ""
	if str(def.kind) == "research":
		var t := research_target(sim)
		won = not t.is_empty() and sim.rng.stream("bets").randf() < research_chance(sim)
		if won:
			ResearchSystem.complete(sim, t.id, false)
			extra = " %s está pronta." % t.name
		elif not t.is_empty():
			var kept := ResearchSystem.cost_of(sim, t.id) * float(cfg(sim).research_fail_keep)
			sim.state.research_progress[t.id] = maxf(float(sim.state.research_progress.get(t.id, 0.0)), kept)
	if won:
		var reward: Dictionary = def.reward
		SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, float(reward.get("spotlight", 0.0)), "aposta ganha")
		if reward.has("months"):
			var income := int(float(b.total) * float(reward.get("income_mult", 0.0)) / float(reward.months))
			sim.state.bets.perks.append({"bet_id": def.id, "until": InvestorSystem._plus_months(sim.clock.date, int(reward.months)).to_iso(), "income": income})
			if income > 0:
				extra = " O governo paga %s por mês durante %d meses." % [FinanceSystem.format_money_short(income), int(reward.months)]
		sim.notify("Aposta ganha: %s.%s" % [def.name, extra], "success", true)
	else:
		sim.notify("Aposta perdida: %s. Foram %s." % [def.name, FinanceSystem.format_money_short(b.paid)], "error", true)
	_close(sim, WON if won else LOST)
