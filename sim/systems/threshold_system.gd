class_name ThresholdSystem
extends RefCounted
## Limiares de reputação (`data/strategy/limiares.json`): passar de um nível
## num eixo destrava algo (contratos, convites, parcerias, investidores).
##
## Histerese: o limiar liga ao chegar no mínimo e só desliga `threshold_hysteresis`
## pontos abaixo dele. Por quê: sem isso, o desvio mensal em direção a 50
## ligaria e desligaria o limiar todo mês, com uma notificação a cada vez.

static func is_active(sim: Simulation, id: String) -> bool:
	return sim.state.thresholds_active.has(id)


static func active(sim: Simulation, effect: String) -> Array:
	return sim.data.get_all("reputation_threshold").filter(func(t): return t.effect == effect and is_active(sim, t.id))


## Liga, sem notificar, os limiares que a reputação atual já cumpre. Usado ao
## carregar um save antigo, que não tinha limiares: avisar tudo de uma vez
## logo ao abrir o jogo seria ruído.
static func init_silent(sim: Simulation) -> void:
	for t in sim.data.get_all("reputation_threshold"):
		if ReputationSystem.value(sim, t.axis) >= float(t.min):
			sim.state.thresholds_active[t.id] = sim.clock.date.to_iso()


## Liga e desliga limiares conforme a reputação de agora.
static func check(sim: Simulation) -> void:
	var hyst := float(ReputationSystem.cfg(sim).threshold_hysteresis)
	for t in sim.data.get_all("reputation_threshold"):
		var v := ReputationSystem.value(sim, t.axis)
		var on := is_active(sim, t.id)
		if not on and v >= float(t.min):
			sim.state.thresholds_active[t.id] = sim.clock.date.to_iso()
			sim.notify("Reputação destravou: %s. %s" % [t.name, t.description], "success", true)
			PressSystem.report(sim, "threshold_gain", {"lab": sim.state.company_name, "name": t.name})
		elif on and v < float(t.min) - hyst:
			sim.state.thresholds_active.erase(t.id)
			sim.notify("Reputação abaixo do limiar: %s deixa de valer (%s abaixo de %d)." % [t.name, ReputationSystem.NAMES[t.axis].to_lower(), int(t.min)], "warning")
			PressSystem.report(sim, "threshold_loss", {"lab": sim.state.company_name, "name": t.name})


## Contratos mensais com o governo (entram na DRE no fechamento).
static func monthly_contracts(sim: Simulation) -> int:
	var total := 0
	for t in active(sim, "government_contract"):
		total += int(t.value)
	return total


static func event_chance_bonus(sim: Simulation, event_id: String) -> float:
	var total := 0.0
	for t in active(sim, "event_chance"):
		if t.get("event", "") == event_id:
			total += float(t.value)
	return total


static func data_discount(sim: Simulation, kind: String) -> float:
	var total := 0.0
	for t in active(sim, "data_discount"):
		if t.get("data_kind", "") == kind:
			total += float(t.value)
	return clampf(total, 0.0, 0.9)


static func valuation_mult(sim: Simulation) -> float:
	var m := 1.0
	for t in active(sim, "valuation_mult"):
		m *= float(t.value)
	return m
