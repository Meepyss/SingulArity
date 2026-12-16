class_name ReputationSystem
extends RefCounted
## Reputação em três eixos, de 0 a 100: público, comunidade científica e governo.
##
## Cada eixo pesa num lugar diferente, para nenhuma escolha agradar a todos:
## - público: utilidade no mercado (clientes preferem um lab confiável);
## - científico: chance de candidatos estrela (talento);
## - governo: risco de processos e requisito para o IPO.
## Todo mês cada eixo anda um pouco em direção a 50 (`drift_per_month`). Por
## quê: reputação precisa ser mantida, senão uma decisão de 2018 valeria para
## sempre. Custo: o jogador precisa repetir boas ações para ficar no topo.

const AXES := ["public", "scientific", "government"]
const NAMES := {"public": "Público", "scientific": "Comunidade científica", "government": "Governo"}


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.reputation


static func init(sim: Simulation) -> void:
	sim.state.reputation = {}
	for axis in AXES:
		sim.state.reputation[axis] = float(cfg(sim).start.get(axis, cfg(sim).baseline))


static func value(sim: Simulation, axis: String) -> float:
	return float(sim.state.reputation.get(axis, cfg(sim).baseline))


## Aplica variações. Ganhos (deltas positivos) passam pelo multiplicador da
## filosofia; perdas não, para a filosofia não virar escudo. Devolve o que
## realmente mudou, já com o limite de 0 a 100.
static func apply(sim: Simulation, deltas: Dictionary) -> Dictionary:
	var gains: Dictionary = IdentitySystem.current(sim).get("reputation_gain", {})
	var applied := {}
	for axis in deltas:
		if not axis in AXES:
			continue
		var d := float(deltas[axis])
		if d > 0.0:
			d *= float(gains.get(axis, 1.0))
		var before := value(sim, axis)
		var after := clampf(before + d, 0.0, 100.0)
		sim.state.reputation[axis] = after
		applied[axis] = after - before
	return applied


static func tick_month(sim: Simulation) -> void:
	var base := float(cfg(sim).baseline)
	var rate := float(cfg(sim).drift_per_month)
	for axis in AXES:
		var v := value(sim, axis)
		sim.state.reputation[axis] = v + (base - v) * rate


## Bônus de utilidade no logit do mercado: de -x a +x conforme o público.
static func market_utility(sim: Simulation) -> float:
	return (value(sim, "public") - 50.0) / 50.0 * float(cfg(sim).public_market_utility)


## Multiplicador da chance de candidato estrela: 1 ± range.
static func talent_mult(sim: Simulation) -> float:
	return 1.0 + (value(sim, "scientific") - 50.0) / 50.0 * float(cfg(sim).scientific_talent_range)


## Multiplicador do risco jurídico: governo alto protege, governo baixo expõe.
static func legal_risk_mult(sim: Simulation) -> float:
	return 1.0 - (value(sim, "government") - 50.0) / 50.0 * float(cfg(sim).government_legal_range)


## "+3 científica, -2 governo" para notificações.
static func describe(applied: Dictionary) -> String:
	var parts := []
	for axis in AXES:
		if applied.has(axis) and absf(applied[axis]) >= 0.05:
			parts.append("%s%s %s" % ["+" if applied[axis] > 0 else "", Simulation.fmt(applied[axis]), NAMES[axis].to_lower()])
	return ", ".join(parts)
