class_name GoalSystem
extends RefCounted
## Metas dos cenários e dos finais: condições sobre as métricas de
## `WorldState.metrics()`, a mesma linguagem das conquistas.
##
##   {"metric": "market_share", "min": 0.75, "label": "..."}   vale hoje
##   "max": 30 no lugar de "min"                               no máximo
##   "min_cfg": "loop.agi_capability"                          alvo lido do balance
##   "months": 24                                              24 meses fechados seguidos
##   "format": "pct", "money" ou "flag" (sim ou não)            como mostrar o número
##
## A diferença para as conquistas: aqui cada condição tem a própria contagem de
## meses, e meses de antes de o jogador assumir o lab não contam.


## Uma condição hoje: {label, format, metric, now, goal, at_most, streak, months, share, done}.
## `now` é o valor da métrica; `streak`, os meses seguidos que já valem (de `months`);
## `share`, quanto falta, de 0 a 1.
static func status(sim: Simulation, c: Dictionary, row: Dictionary) -> Dictionary:
	var at_most := c.has("max")
	var goal := float(c.max) if at_most else _min_of(sim, c)
	var months := int(c.get("months", 0))
	# Meta de meses seguidos olha o último mês fechado; as outras, o dia de hoje.
	var rows := played(sim) if months > 0 else []
	var now := float(row.get(c.metric, 0.0)) if months == 0 or rows.is_empty() else float(rows[-1].get(c.metric, 0.0))
	var out := {"label": str(c.label), "format": str(c.get("format", "")), "metric": str(c.metric), "now": now, "goal": goal,
		"at_most": at_most, "streak": 0, "months": months}
	if months > 0:
		while out.streak < mini(months, rows.size()) and _holds(float(rows[-1 - out.streak].get(c.metric, 0.0)), goal, at_most):
			out.streak += 1
		out.done = out.streak >= months
		out.share = float(out.streak) / months
	else:
		out.done = _holds(now, goal, at_most)
		out.share = 1.0 if out.done else (0.0 if at_most or goal <= 0.0 else clampf(now / goal, 0.0, 1.0))
	return out


static func all(sim: Simulation, conditions: Array) -> Array:
	var row := sim.state.metrics()
	return conditions.map(func(c): return status(sim, c, row))


static func met(sim: Simulation, conditions: Array) -> bool:
	return not conditions.is_empty() and all(sim, conditions).all(func(st): return st.done)


## Meses fechados desde que o jogador assumiu o lab.
static func played(sim: Simulation) -> Array:
	var since := ScenarioSystem.start_date(sim).left(7)
	var h := sim.state.history
	var i := h.size()
	while i > 0 and str(h[i - 1].get("month", "")) >= since:
		i -= 1
	return h.slice(i)


static func _min_of(sim: Simulation, c: Dictionary) -> float:
	if not c.has("min_cfg"):
		return float(c.min)
	var node = sim.cfg
	for key in str(c.min_cfg).split("."):
		node = node[key]
	return float(node)


static func _holds(value: float, goal: float, at_most: bool) -> bool:
	return value <= goal if at_most else value >= goal
