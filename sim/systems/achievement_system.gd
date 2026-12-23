class_name AchievementSystem
extends RefCounted
## Conquistas da partida (`data/achievements/conquistas.json`).
##
## Cada conquista é uma lista de condições sobre as métricas de
## `WorldState.metrics()`, as mesmas da telemetria. Todas precisam valer:
##   {"metric": "revenue", "min": 1000000}   pelo menos
##   {"metric": "headcount", "max": 10}      no máximo
##   {"metric": "office", "is": "garagem"}   igual a este texto
##   "past": true na condição                valeu em algum mês fechado
##   "streak": 12 na conquista               vale nos últimos 12 meses fechados
## Use "streak": 1 quando as condições misturam o que fecha no mês (receita,
## mercado) com o que muda na hora (pessoas, filosofia): sem isso, demitir gente
## depois de um mês bom cumpriria a meta sem nenhum mês ter fechado assim.
##
## `state.achievements` guarda conquista -> data. A coleção do jogador, que
## atravessa as partidas, é da interface (ver Colecao).
##
## Conquista não dá dinheiro nem bônus de regra. Algumas dão um objeto para o
## escritório (`item`), que CampusSystem libera.


## Save antigo: o que ele já cumpre entra em silêncio, com a data de hoje. Os
## objetos que já tinha ganho mantêm a data deles.
static func init_silent(sim: Simulation) -> void:
	var s := sim.state
	for item_id in s.campus.get("awards", {}):
		var def := of_item(sim, item_id)
		if not def.is_empty():
			s.achievements[def.id] = str(s.campus.awards[item_id])
	s.campus.erase("awards")
	sim._update_summary()
	check(sim, true)


static func has(sim: Simulation, id: String) -> bool:
	return sim.state.achievements.has(id)


## Conquista que dá este objeto do escritório.
static func of_item(sim: Simulation, item_id: String) -> Dictionary:
	for def in sim.data.get_all("achievement"):
		if def.get("item", "") == item_id:
			return def
	return {}


## Entrega o que foi cumprido. Roda depois de cada ação e no fechamento do mês.
static func check(sim: Simulation, silent: bool = false) -> void:
	var row := {}
	for def in sim.data.get_all("achievement"):
		if has(sim, def.id) or def.id in sim.state.scenario.get("inherited", []):
			continue
		if row.is_empty():
			row = sim.state.metrics()
		if not is_met(sim, def, row):
			continue
		sim.state.achievements[def.id] = sim.clock.date.to_iso()
		if silent:
			continue
		var extra := ""
		if def.has("item"):
			extra = " %s já pode ir para o escritório (Construir)." % sim.data.get_item("campus_item", def.item).name
		sim.notify("Conquista: %s. %s%s" % [def.name, def.description, extra], "success")
		sim.achieved.emit(def)


static func is_met(sim: Simulation, def: Dictionary, row: Dictionary) -> bool:
	if def.has("streak"):
		return _streak(sim, def) >= int(def.streak)
	return def.conditions.all(func(c): return _holds(sim, c, row))


static func _holds(sim: Simulation, c: Dictionary, row: Dictionary) -> bool:
	if c.get("past", false):
		return sim.state.history.any(func(r): return _matches(c, r))
	return _matches(c, row)


## Métrica que a linha não tem (mês fechado por uma versão antiga) não cumpre.
static func _matches(c: Dictionary, row: Dictionary) -> bool:
	if not row.has(c.metric):
		return false
	var v = row[c.metric]
	if c.has("is"):
		return str(v) == str(c.is)
	return float(v) >= float(c.get("min", -INF)) and float(v) <= float(c.get("max", INF))


## Meses fechados seguidos, até o último, em que todas as condições valem.
static func _streak(sim: Simulation, def: Dictionary) -> int:
	var h := sim.state.history
	var n := 0
	while n < mini(int(def.streak), h.size()) and def.conditions.all(func(c): return _matches(c, h[-1 - n])):
		n += 1
	return n


## Quanto falta: {value, target, metric}. `metric` vazia = o valor conta meses ou
## condições. {} quando não há meio-termo, como nos finais.
static func progress(sim: Simulation, def: Dictionary, row: Dictionary) -> Dictionary:
	if int(def.get("streak", 0)) > 1:
		return {"value": _streak(sim, def), "target": int(def.streak), "metric": "", "unit": "meses"}
	if def.has("streak"):
		row = sim.state.history[-1] if not sim.state.history.is_empty() else {}
	if def.conditions.size() > 1:
		return {"value": def.conditions.filter(func(c): return _holds(sim, c, row)).size(), "target": def.conditions.size(), "metric": "", "unit": "condições"}
	var c: Dictionary = def.conditions[0]
	if not c.has("min") or is_equal_approx(float(c.min), 1.0):  # é ou não é
		return {}
	return {"value": clampf(float(row.get(c.metric, 0.0)), 0.0, float(c.min)), "target": float(c.min), "metric": str(c.metric), "unit": ""}


## As que estão mais perto de sair, da mais próxima para a menos.
static func nearest(sim: Simulation, n: int) -> Array:
	var row := sim.state.metrics()
	var out := []
	for def in sim.data.get_all("achievement"):
		if has(sim, def.id) or def.get("secret", false) or def.id in sim.state.scenario.get("inherited", []):
			continue
		var p := progress(sim, def, row)
		if not p.is_empty() and float(p.value) > 0.0:
			out.append({"def": def, "share": float(p.value) / float(p.target)})
	out.sort_custom(func(a, b): return a.share > b.share or (a.share == b.share and a.def.id < b.def.id))
	return out.slice(0, n).map(func(x): return x.def)
